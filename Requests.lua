-- PadSuite Shared Cross-Alt Item Requests Module (v2)
-- Shipped identically in PadBag, PadMail, and PadBank.
-- Coordinates a single live global store (_G.PadSuiteRequests), synchronizes across all loaded
-- Pad* SavedVariables by monotonic revision, renders requested slot badges & tooltip lines,
-- prints a deduplicated login reminder when the current character holds requested items, and
-- provides a themed, gamepad-native Request Menu, Quantity Picker, and Requests Manager popup.
local ADDON, ns = ...

local VERSION = 2
local WHITE = "Interface\\Buttons\\WHITE8X8"
local REQ_ICON = "Interface\\Icons\\INV_Letter_15"
local MAX_REQ_QTY = 99999
local PET_CAGE_ID = 82800

local unpackFn = unpack or table.unpack

local function inCombat()
  if ns.Compat and type(ns.Compat.InCombat) == "function" then
    return ns.Compat.InCombat() == true
  end
  return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function lowerUTF8(addonNs, s)
  if type(s) ~= "string" then return "" end
  if addonNs and addonNs.Compat and type(addonNs.Compat.LowerUTF8) == "function" then
    return addonNs.Compat.LowerUTF8(s)
  end
  return s:lower()
end

local function trimStr(s)
  if type(s) ~= "string" then return "" end
  local out = (s:match("^%s*(.-)%s*$") or ""):gsub("%s+", " ")
  return out
end

local function getPlayerInfo(addonNs)
  local full, first
  if addonNs and addonNs.Compat and type(addonNs.Compat.GetPlayerName) == "function" then
    full, first = addonNs.Compat.GetPlayerName()
  elseif type(UnitName) == "function" then
    full = UnitName("player")
  end
  full = trimStr(full)
  first = trimStr(first or full)
  local classToken = "PRIEST"
  if type(UnitClass) == "function" then
    local _, tok = UnitClass("player")
    if type(tok) == "string" and tok ~= "" then classToken = tok end
  end
  return full, first, classToken
end

local function isCurrentRealmSuffix(addonNs, suffixLow)
  if type(suffixLow) ~= "string" or suffixLow == "" then return false end
  local realm = type(GetRealmName) == "function" and GetRealmName() or nil
  local normRealm = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
  if type(realm) == "string" and realm ~= "" and suffixLow == lowerUTF8(addonNs, realm) then
    return true
  end
  if type(normRealm) == "string" and normRealm ~= "" and suffixLow == lowerUTF8(addonNs, normRealm) then
    return true
  end
  return false
end

local function normalizeSameRealmName(addonNs, name)
  local low = lowerUTF8(addonNs, trimStr(name))
  if low == "" then return "" end
  local regional = addonNs and addonNs.Compat and addonNs.Compat.HasRegionalUniqueNames and addonNs.Compat.HasRegionalUniqueNames()
  if not regional then
    local dashPos = low:find("-", 1, true)
    if dashPos then
      local base = low:sub(1, dashPos - 1)
      local suffix = low:sub(dashPos + 1)
      if base ~= "" and isCurrentRealmSuffix(addonNs, suffix) then
        return base
      end
    end
  end
  return low
end

local function namesMatchOnCurrentRealm(addonNs, a, b)
  local na = normalizeSameRealmName(addonNs, a)
  local nb = normalizeSameRealmName(addonNs, b)
  return na ~= "" and na == nb
end

local function isSelfName(addonNs, name)
  if type(name) ~= "string" or name == "" then return false end
  if addonNs and type(addonNs.IsSelfName) == "function" then
    return addonNs.IsSelfName(name) == true
  end
  local norm = normalizeSameRealmName(addonNs, name)
  if norm == "" then return false end
  local full, first = getPlayerInfo(addonNs)
  if full == "" then return false end
  if norm == lowerUTF8(addonNs, full) then return true end
  if first ~= "" and first ~= full and norm == lowerUTF8(addonNs, first) then return true end
  return false
end

local function getRealmKey(addonNs)
  if addonNs and type(addonNs.RealmKey) == "function" then
    return addonNs.RealmKey()
  end
  local realm = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
  if type(realm) ~= "string" or realm == "" then
    realm = type(GetRealmName) == "function" and GetRealmName() or nil
  end
  if type(realm) ~= "string" or realm == "" then
    if addonNs and addonNs.Compat and addonNs.Compat.HasRegionalUniqueNames and addonNs.Compat.HasRegionalUniqueNames() then
      local region = type(GetCurrentRegionName) == "function" and GetCurrentRegionName() or ""
      local ruleset = (type(addonNs.Compat.GetRegionalRuleset) == "function" and addonNs.Compat.GetRegionalRuleset()) or "RP"
      realm = (type(region) == "string" and region ~= "") and (region .. "-" .. ruleset) or ruleset
    else
      realm = "Default"
    end
  end
  local faction = (type(UnitFactionGroup) == "function" and UnitFactionGroup("player")) or "Neutral"
  return tostring(realm) .. ":" .. tostring(faction)
end

local function getMaxPlayerBag()
  local maxBag = NUM_BAG_SLOTS or 4
  if type(Enum) == "table" and type(Enum.BagIndex) == "table" and type(Enum.BagIndex.ReagentBag) == "number" then
    if Enum.BagIndex.ReagentBag > maxBag then
      maxBag = Enum.BagIndex.ReagentBag
    end
  end
  return maxBag
end

local function getBagNumSlots(bag)
  if type(C_Container) == "table" and type(C_Container.GetContainerNumSlots) == "function" then
    return tonumber(C_Container.GetContainerNumSlots(bag)) or 0
  end
  if type(GetContainerNumSlots) == "function" then
    return tonumber(GetContainerNumSlots(bag)) or 0
  end
  return 0
end

-- Normalized raw container item reader (immune to PadBag/PadMail/PadBank Compat return differences).
local function readRawBagSlot(bag, slot)
  if type(C_Container) == "table" and type(C_Container.GetContainerItemInfo) == "function" then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if type(info) == "table" and info.itemID then
      return info.itemID, info.hyperlink, tonumber(info.stackCount) or 1, info.isLocked == true, info.isBound, tonumber(info.quality) or 1
    end
    return nil
  end
  if type(GetContainerItemInfo) == "function" then
    local _, count, locked, quality, _, _, link, _, _, itemID, isBound = GetContainerItemInfo(bag, slot)
    if itemID or link then
      if not itemID and type(link) == "string" then
        itemID = tonumber(link:match("item:(%d+)"))
      end
      return itemID, link, tonumber(count) or 1, locked == true, isBound, tonumber(quality) or 1
    end
  end
  return nil
end

local function isBagSlotSoulbound(addonNs, bag, slot, isBound, bindType, link)
  if bindType == 4 then return true end
  if isBound == true and (bindType == 7 or bindType == 8 or bindType == 9) then
    if bindType == 7 or bindType == 8 then return false end
  end
  -- Check tooltip scan whenever bindType is unknown (cold login) or item is bound
  if (isBound ~= false or bindType == nil) then
    if addonNs and addonNs.Compat and type(addonNs.Compat.GetBagItemBindState) == "function" then
      local st = addonNs.Compat.GetBagItemBindState(bag, slot, isBound, bindType, link)
      return st == "soulbound"
    end
    if addonNs and addonNs.Send and type(addonNs.Send.IsBagItemBound) == "function" then
      return addonNs.Send:IsBagItemBound(bag, slot, isBound, bindType, link) == true
    end
  end
  if isBound == false then return false end
  if isBound == true then return bindType ~= 7 and bindType ~= 8 and bindType ~= 9 end
  return bindType == 1
end

-- Canonical item matching key:
--  * Retail caged battle pets (|Hbattlepet:<speciesID> or itemID 82800) key by species/name, never bare 82800.
--  * Classic/Forever random-enchant suffix gear (non-zero randProp in item link, or suffix name != base name)
--    keys by "<itemID>:<lowerName>" so "of the Owl" and "of the Whale" never collide.
--  * Regular items key by "<itemID>" (or "n:<lowerName>" if no numeric ID).
local function extractLinkName(link)
  if type(link) ~= "string" then return nil end
  return link:match("%[(.-)%]")
end

local function linkHasRandomSuffix(link)
  if type(link) ~= "string" then return false end
  local randProp = link:match("|Hitem:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:|]*)")
  if type(randProp) == "string" and randProp ~= "" then
    local n = tonumber(randProp)
    if n and n ~= 0 then return true end
  end
  return false
end

local function canonicalItemKey(addonNs, itemID, itemName, link)
  if type(link) == "string" then
    local speciesID = link:match("|Hbattlepet:(%d+)")
    if speciesID then
      return "pet:" .. speciesID
    end
  end
  local id = tonumber(itemID)
  if (not id or id <= 0) and type(link) == "string" then
    id = tonumber(link:match("|Hitem:(%d+)"))
  end
  local linkName = trimStr(extractLinkName(link) or "")
  local cleanName = (linkName ~= "" and linkName) or trimStr(itemName or "")
  local lowName = lowerUTF8(addonNs, cleanName)
  if id == PET_CAGE_ID then
    if lowName ~= "" then return "petn:" .. lowName end
    return "82800"
  end
  if id and id > 0 then
    if lowName ~= "" then
      if linkHasRandomSuffix(link) then
        return tostring(id) .. ":" .. lowName
      end
      -- Also differentiate when cached base name differs from display name (random suffix without randProp)
      local baseName = nil
      if addonNs and addonNs.Compat and type(addonNs.Compat.GetItemInfo) == "function" then
        baseName = addonNs.Compat.GetItemInfo(id)
      elseif type(GetItemInfo) == "function" then
        baseName = GetItemInfo(id)
      end
      if type(baseName) == "string" and baseName ~= "" and lowerUTF8(addonNs, trimStr(baseName)) ~= lowName then
        return tostring(id) .. ":" .. lowName
      end
    end
    return tostring(id)
  end
  if lowName ~= "" then
    return "n:" .. lowName
  end
  return ""
end

local function requestItemKey(addonNs, req)
  if type(req) ~= "table" then return "" end
  if type(req.itemKey) == "string" and req.itemKey ~= "" then
    return req.itemKey
  end
  return canonicalItemKey(addonNs, req.itemID, req.name, req.link)
end

local function makeReqKey(addonNs, requester, itemID, itemName, link)
  local reqLow = normalizeSameRealmName(addonNs, requester)
  local ik = canonicalItemKey(addonNs, itemID, itemName, link)
  return reqLow .. ":" .. ik, ik
end

local function itemMatchesRequest(addonNs, req, itemID, itemName, link)
  if type(req) ~= "table" then return false end
  local rk = requestItemKey(addonNs, req)
  local ik = canonicalItemKey(addonNs, itemID, itemName, link)
  if rk ~= "" and ik ~= "" then
    if rk == ik then return true end
    -- If either side is suffix-qualified ("id:name") or pet-qualified ("pet:..."), NEVER fall back to bare ID!
    if rk:find(":", 1, true) or ik:find(":", 1, true) then
      -- Match petn:<name> vs pet:<species> by lowercase name only when both are caged pets
      if (rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
          and (ik:sub(1, 4) == "pet:" or ik:sub(1, 5) == "petn:") then
        local rn = lowerUTF8(addonNs, trimStr(req.name or ""))
        local iname = lowerUTF8(addonNs, trimStr(itemName or extractLinkName(link) or ""))
        return rn ~= "" and rn == iname
      end
      -- Match legacy bare-ID request against name-only lookup if names match
      if rk:sub(1, 2) == "n:" or ik:sub(1, 2) == "n:" then
        local rn = lowerUTF8(addonNs, trimStr(req.name or ""))
        local iname = lowerUTF8(addonNs, trimStr(itemName or extractLinkName(link) or ""))
        return rn ~= "" and rn == iname
      end
      return false
    end
  end
  local id = tonumber(itemID)
  local reqId = tonumber(req.itemID)
  if id and id > 0 and reqId and reqId > 0 and id ~= PET_CAGE_ID then
    return id == reqId
  end
  local rn = lowerUTF8(addonNs, trimStr(req.name or ""))
  local iname = lowerUTF8(addonNs, trimStr(itemName or extractLinkName(link) or ""))
  return rn ~= "" and rn == iname
end

------------------------------------------------------------------------
-- Global Singleton Hub (_G.PadSuiteRequests) — In-Place Safe Upgrade
------------------------------------------------------------------------

if type(_G.PadSuiteRequests) ~= "table" then
  _G.PadSuiteRequests = {}
end
local hub = _G.PadSuiteRequests
if type(hub.store) ~= "table" then
  hub.store = { rev = 0, updatedAt = 0, realms = {} }
end
if type(hub.stores) ~= "table" then
  hub.stores = {}
end
if hub._loginNotified == nil then hub._loginNotified = false end
if hub._loginScheduled == nil then hub._loginScheduled = false end

local shouldInstallHub = ((tonumber(hub.VERSION) or 0) < VERSION) or (type(hub.RegisterStore) ~= "function")

local EMPTY_SUMMARY = { myReq = nil, others = {}, all = {}, myQty = 0, othersQty = 0, totalQty = 0 }

if shouldInstallHub then
  hub.VERSION = VERSION
  hub._summaryIdx = nil
  hub._fulCache = nil

  local function ensureStoreShape(t)
    if type(t) ~= "table" then
      return { rev = 0, updatedAt = 0, realms = {} }
    end
    t.rev = tonumber(t.rev) or 0
    t.updatedAt = tonumber(t.updatedAt) or 0
    if type(t.realms) ~= "table" then t.realms = {} end
    return t
  end

  -- Shared event listener to auto-invalidate _fulCache on bag/bank/lock/mail changes
  if not hub._cacheEvFrame and type(CreateFrame) == "function" then
    local ef = CreateFrame("Frame")
    local evs = {
      "BAG_UPDATE_DELAYED",
      "PLAYERBANKSLOTS_CHANGED",
      "PLAYERREAGENTBANKSLOTS_CHANGED",
      "BANK_TABS_CHANGED",
      "ITEM_LOCK_CHANGED",
      "MAIL_SEND_INFO_UPDATE",
    }
    for _, ev in ipairs(evs) do
      pcall(ef.RegisterEvent, ef, ev)
    end
    ef:SetScript("OnEvent", function()
      hub._fulCache = nil
    end)
    hub._cacheEvFrame = ef
  end

  function hub:InvalidateFulfillmentCache()
    self._fulCache = nil
  end

  function hub:CanonicalItemKey(addonNs, itemID, itemName, link)
    return canonicalItemKey(addonNs, itemID, itemName, link)
  end

  function hub:NamesMatchOnCurrentRealm(addonNs, a, b)
    return namesMatchOnCurrentRealm(addonNs, a, b)
  end

  function hub:RegisterStore(addonName, dbTable, onChanged)
    if type(addonName) ~= "string" or type(dbTable) ~= "table" then return self.store end
    local incoming = ensureStoreShape(dbTable.itemRequests)
    local cur = ensureStoreShape(self.store)
    local adopted = false
    if incoming.rev > cur.rev or (incoming.rev == cur.rev and incoming.updatedAt > cur.updatedAt) then
      cur = incoming
      adopted = true
    end
    self.store = cur
    self.stores[addonName] = { db = dbTable, onChanged = onChanged }
    for _, entry in pairs(self.stores) do
      if type(entry.db) == "table" then
        entry.db.itemRequests = self.store
      end
    end
    if adopted then
      self._fulCache = nil
      self._summaryIdx = nil
    end
    return self.store
  end

  function hub:NotifyChanged()
    self.store = ensureStoreShape(self.store)
    self.store.rev = (self.store.rev or 0) + 1
    self.store.updatedAt = type(time) == "function" and time() or (self.store.updatedAt + 1)
    self._fulCache = nil
    self._summaryIdx = nil
    for _, entry in pairs(self.stores) do
      if type(entry.db) == "table" then
        entry.db.itemRequests = self.store
      end
    end
    for _, entry in pairs(self.stores) do
      if type(entry.onChanged) == "function" then
        pcall(entry.onChanged)
      end
    end
  end

  function hub:GetRev()
    return (self.store and tonumber(self.store.rev)) or 0
  end

  function hub:GetRealmBucket(realmKey, create)
    self.store = ensureStoreShape(self.store)
    local b = self.store.realms[realmKey]
    if type(b) ~= "table" then
      if not create then return nil end
      b = {}
      self.store.realms[realmKey] = b
    end
    return b
  end

  function hub:SetRequest(addonNs, itemData, qty, requesterOverride, classOverride)
    if type(itemData) ~= "table" then return nil end
    local fullName, _, pClass = getPlayerInfo(addonNs)
    local requester = trimStr(requesterOverride or fullName)
    if requester == "" then return nil end
    local reqClass = classOverride or pClass or "PRIEST"
    local link = itemData.link
    local itemID = tonumber(itemData.itemID or itemData.id)
    local name = trimStr(itemData.name or extractLinkName(link) or "")
    if (not itemID or itemID <= 0) and name == "" then return nil end
    if name == "" and itemID then name = "Item #" .. tostring(itemID) end

    local n = math.floor(tonumber(qty) or 0)
    local realmKey = getRealmKey(addonNs)
    if n <= 0 then
      self:RemoveRequest(addonNs, requester, itemID, name, link)
      return nil
    end
    n = math.max(1, math.min(MAX_REQ_QTY, n))

    local bucket = self:GetRealmBucket(realmKey, true)
    local key, ik = makeReqKey(addonNs, requester, itemID, name, link)
    local existing = bucket[key]
    -- Backfill cached name if existing record had placeholder "Item #<id>"
    if existing and existing.name and existing.name:match("^Item #%d+$") and name ~= "" and not name:match("^Item #%d+$") then
      existing.name = name
    end
    local now = type(time) == "function" and time() or 0
    local rec = {
      key = key,
      itemKey = ik,
      requester = requester,
      requesterClass = reqClass,
      itemID = (itemID and itemID > 0) and itemID or nil,
      name = name,
      icon = itemData.icon or (existing and existing.icon) or "Interface\\Icons\\INV_Misc_QuestionMark",
      link = link or (existing and existing.link),
      quality = tonumber(itemData.quality) or (existing and tonumber(existing.quality)) or 1,
      qty = n,
      createdAt = (existing and tonumber(existing.createdAt)) or now,
      updatedAt = now,
    }
    bucket[key] = rec
    self:NotifyChanged()
    return rec
  end

  function hub:RemoveRequest(addonNs, requester, itemID, itemName, link)
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    if not bucket then return false end
    local key = makeReqKey(addonNs, requester, itemID, itemName, link)
    if bucket[key] then
      bucket[key] = nil
      self:NotifyChanged()
      return true
    end
    for k, r in pairs(bucket) do
      if type(r) == "table" and namesMatchOnCurrentRealm(addonNs, r.requester, requester)
          and itemMatchesRequest(addonNs, r, itemID, itemName, link) then
        bucket[k] = nil
        self:NotifyChanged()
        return true
      end
    end
    return false
  end

  function hub:RemoveByKey(addonNs, key)
    if type(key) ~= "string" or key == "" then return false end
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    if not bucket or not bucket[key] then return false end
    bucket[key] = nil
    self:NotifyChanged()
    return true
  end

  function hub:ClearRequester(addonNs, requester)
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    if not bucket then return 0 end
    local cleanReq = trimStr(requester or "")
    local removed = 0
    for k, r in pairs(bucket) do
      if type(r) == "table" and ((cleanReq == "" and isSelfName(addonNs, r.requester))
          or (cleanReq ~= "" and namesMatchOnCurrentRealm(addonNs, r.requester, cleanReq))) then
        bucket[k] = nil
        removed = removed + 1
      end
    end
    if removed > 0 then self:NotifyChanged() end
    return removed
  end

  -- Decrements or removes requests fulfilled by a confirmed SendMail (MAIL_SEND_SUCCESS).
  function hub:ConsumeSent(addonNs, recipient, attachments)
    if type(recipient) ~= "string" or recipient == "" or type(attachments) ~= "table" or #attachments == 0 then
      return 0, 0
    end
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    if not bucket then return 0, 0 end

    local sentByKey = {}
    local sentByName = {}
    for _, att in ipairs(attachments) do
      if type(att) == "table" then
        local cnt = math.max(1, math.floor(tonumber(att.count) or 1))
        local id = tonumber(att.id or att.itemID)
        local ik = canonicalItemKey(addonNs, id, att.name, att.link)
        if ik ~= "" then
          sentByKey[ik] = (sentByKey[ik] or 0) + cnt
        end
        local nm = trimStr(att.name or extractLinkName(att.link) or "")
        if nm ~= "" then
          local nl = lowerUTF8(addonNs, nm)
          sentByName[nl] = (sentByName[nl] or 0) + cnt
        end
      end
    end

    local changed = 0
    local totalFulfilled = 0
    for k, r in pairs(bucket) do
      if type(r) == "table" and (tonumber(r.qty) or 0) > 0 then
        if namesMatchOnCurrentRealm(addonNs, r.requester, recipient) then
          local rk = requestItemKey(addonNs, r)
          local nl = lowerUTF8(addonNs, trimStr(r.name or ""))
          local sent = 0
          if rk ~= "" and (sentByKey[rk] or 0) > 0 then
            sent = sentByKey[rk]
            local used = math.min(r.qty, sent)
            sentByKey[rk] = math.max(0, sentByKey[rk] - used)
            if nl ~= "" and sentByName[nl] then
              sentByName[nl] = math.max(0, sentByName[nl] - used)
            end
          elseif (rk == "" or rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
              and nl ~= "" and (sentByName[nl] or 0) > 0 then
            sent = sentByName[nl]
            local used = math.min(r.qty, sent)
            sentByName[nl] = math.max(0, sentByName[nl] - used)
          end
          if sent > 0 then
            local used = math.min(r.qty, sent)
            r.qty = r.qty - used
            totalFulfilled = totalFulfilled + used
            changed = changed + 1
            if r.qty <= 0 then
              bucket[k] = nil
            else
              r.updatedAt = type(time) == "function" and time() or (r.updatedAt or 0)
            end
          end
        end
      end
    end

    if changed > 0 then
      self:NotifyChanged()
    end
    return changed, totalFulfilled
  end

  function hub:GetAllRequests(addonNs)
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    local out = {}
    if not bucket then return out end
    for k, r in pairs(bucket) do
      if type(r) == "table" and (tonumber(r.qty) or 0) > 0 then
        r.key = k
        -- Opportunistic name backfill once cached
        if r.itemID and type(r.name) == "string" and r.name:match("^Item #%d+$") then
          local resolved = (addonNs and addonNs.Compat and type(addonNs.Compat.GetItemInfo) == "function" and addonNs.Compat.GetItemInfo(r.link or r.itemID))
            or (type(GetItemInfo) == "function" and GetItemInfo(r.link or r.itemID))
          if type(resolved) == "string" and resolved ~= "" then
            r.name = resolved
          end
        end
        out[#out + 1] = r
      end
    end
    table.sort(out, function(a, b)
      local ca, cb = tonumber(a.createdAt) or 0, tonumber(b.createdAt) or 0
      if ca ~= cb then return ca < cb end
      local ra, rb = lowerUTF8(addonNs, a.requester or ""), lowerUTF8(addonNs, b.requester or "")
      if ra ~= rb then return ra < rb end
      return lowerUTF8(addonNs, a.name or "") < lowerUTF8(addonNs, b.name or "")
    end)
    return out
  end

  function hub:GetTotalCount(addonNs)
    local realmKey = getRealmKey(addonNs)
    local bucket = self:GetRealmBucket(realmKey, false)
    if not bucket then return 0 end
    local n = 0
    for _, r in pairs(bucket) do
      if type(r) == "table" and (tonumber(r.qty) or 0) > 0 then n = n + 1 end
    end
    return n
  end

  -- O(1) rev-cached summary index so UpdateBadge allocates 0 tables across 200+ slots!
  function hub:EnsureSummaryIndex(addonNs)
    local rev = self:GetRev()
    local realmKey = getRealmKey(addonNs)
    local curName = getPlayerInfo(addonNs)
    local idx = self._summaryIdx
    if idx and idx.rev == rev and idx.realm == realmKey and idx.player == curName then
      return idx
    end
    idx = { rev = rev, realm = realmKey, player = curName, byKey = {}, byNameOnly = {}, empty = true }
    local bucket = self:GetRealmBucket(realmKey, false)
    if bucket then
      local function addTo(map, key, r)
        local s = map[key]
        if not s then
          s = { myReq = nil, others = {}, all = {}, myQty = 0, othersQty = 0, totalQty = 0 }
          map[key] = s
        end
        s.all[#s.all + 1] = r
        s.totalQty = s.totalQty + r.qty
        if isSelfName(addonNs, r.requester) then
          s.myReq = r
          s.myQty = s.myQty + r.qty
        else
          s.others[#s.others + 1] = r
          s.othersQty = s.othersQty + r.qty
        end
      end
      for k, r in pairs(bucket) do
        if type(r) == "table" and (tonumber(r.qty) or 0) > 0 then
          idx.empty = false
          r.key = k
          local rk = requestItemKey(addonNs, r)
          if rk ~= "" then addTo(idx.byKey, rk, r) end
          if rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:" then
            local nl = lowerUTF8(addonNs, trimStr(r.name or ""))
            if nl ~= "" then addTo(idx.byNameOnly, nl, r) end
          end
        end
      end
      local function sortMap(map)
        for _, res in pairs(map) do
          if #res.all > 1 then
            table.sort(res.all, function(a, b)
              local aSelf = isSelfName(addonNs, a.requester)
              local bSelf = isSelfName(addonNs, b.requester)
              if aSelf ~= bSelf then return aSelf end
              local ca, cb = tonumber(a.createdAt) or 0, tonumber(b.createdAt) or 0
              if ca ~= cb then return ca < cb end
              return lowerUTF8(addonNs, a.requester or "") < lowerUTF8(addonNs, b.requester or "")
            end)
          end
          if #res.others > 1 then
            table.sort(res.others, function(a, b)
              local ca, cb = tonumber(a.createdAt) or 0, tonumber(b.createdAt) or 0
              if ca ~= cb then return ca < cb end
              return lowerUTF8(addonNs, a.requester or "") < lowerUTF8(addonNs, b.requester or "")
            end)
          end
        end
      end
      sortMap(idx.byKey)
      sortMap(idx.byNameOnly)
    end
    self._summaryIdx = idx
    return idx
  end

  function hub:GetItemSummary(addonNs, itemID, itemName, link)
    local idx = self:EnsureSummaryIndex(addonNs)
    if idx.empty then return EMPTY_SUMMARY end
    local ik = canonicalItemKey(addonNs, itemID, itemName, link)
    if ik ~= "" and idx.byKey[ik] then
      return idx.byKey[ik]
    end
    if next(idx.byNameOnly) ~= nil then
      local nl = lowerUTF8(addonNs, trimStr(itemName or extractLinkName(link) or ""))
      if nl ~= "" and idx.byNameOnly[nl] then
        return idx.byNameOnly[nl]
      end
    end
    return EMPTY_SUMMARY
  end

  function hub:IsItemRequestedByAny(addonNs, itemID, itemName, link)
    local sum = self:GetItemSummary(addonNs, itemID, itemName, link)
    return sum.totalQty > 0
  end

  -- Collects all cross-source cached items across PadBag / PadBank / PadMail without redundant copying.
  local function collectCachedSources(addonNs, charFilter)
    local sources = {}
    local function add(items, defaultSrc)
      if type(items) == "table" and #items > 0 then
        sources[#sources + 1] = { list = items, def = defaultSrc }
      end
    end
    if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.GetCachedItems) == "function" then
      local ok, list = pcall(_G.PadBagAPI.GetCachedItems, charFilter)
      if ok then add(list, "bag") end
    elseif addonNs and type(addonNs.GetCachedBagItems) == "function" then
      add(addonNs.GetCachedBagItems(charFilter), "bag")
    end

    if type(_G.PadBankAPI) == "table" and type(_G.PadBankAPI.GetCachedItems) == "function" then
      local ok, list = pcall(_G.PadBankAPI.GetCachedItems, charFilter)
      if ok then add(list, "bank") end
    elseif addonNs and type(addonNs.GetCachedBankItems) == "function" then
      add(addonNs.GetCachedBankItems(charFilter), "bank")
    end

    if type(_G.PadMailAPI) == "table" and type(_G.PadMailAPI.GetCachedItems) == "function" then
      local ok, list = pcall(_G.PadMailAPI.GetCachedItems, charFilter)
      if ok then add(list, "mail") end
    elseif addonNs and type(addonNs.GetCachedMailItems) == "function" then
      add(addonNs.GetCachedMailItems(charFilter), "mail")
    end
    return sources
  end

  -- Returns how many copies of an item other alts currently hold (unbound vs soulbound vs warband).
  function hub:GetAltHoldersSummary(addonNs, itemID, itemName, link, preloadedSources)
    local targetKey = canonicalItemKey(addonNs, itemID, itemName, link)
    local targetLow = lowerUTF8(addonNs, trimStr(itemName or extractLinkName(link) or ""))
    local sources = preloadedSources or collectCachedSources(addonNs, nil)
    local byOwner = {}
    local holders = {}
    local totalAvail, bagAvail, bankAvail, mailAvail = 0, 0, 0, 0
    local totalSelf, warbandAvail = 0, 0
    local sawOtherAny = false
    local sawOtherUnbound = false

    for sIdx = 1, #sources do
      local srcPack = sources[sIdx]
      local list = srcPack.list
      local defSrc = srcPack.def
      for i = 1, #list do
        local it = list[i]
        if type(it) == "table" and (it.id or it.name) then
          local ik = canonicalItemKey(addonNs, it.id, it.name, it.link)
          local match = (targetKey ~= "" and ik == targetKey)
            or ((targetKey == "" or targetKey:sub(1, 2) == "n:") and targetLow ~= "" and lowerUTF8(addonNs, trimStr(it.name or "")) == targetLow)
          if match then
            local cnt = tonumber(it.count) or 1
            local itemSrc = it.source or defSrc
            if it.isWarband == true then
              warbandAvail = warbandAvail + cnt
            elseif isSelfName(addonNs, it.owner) then
              totalSelf = totalSelf + cnt
            else
              sawOtherAny = true
              if it.isBound ~= true then
                sawOtherUnbound = true
                totalAvail = totalAvail + cnt
                if itemSrc == "bag" then bagAvail = bagAvail + cnt
                elseif itemSrc == "bank" then bankAvail = bankAvail + cnt
                elseif itemSrc == "mail" then mailAvail = mailAvail + cnt end
                local h = byOwner[it.owner]
                if not h then
                  h = { owner = it.owner, class = it.class, bag = 0, bank = 0, mail = 0, total = 0 }
                  byOwner[it.owner] = h
                  holders[#holders + 1] = h
                end
                h[itemSrc] = (h[itemSrc] or 0) + cnt
                h.total = h.total + cnt
              end
            end
          end
        end
      end
    end

    table.sort(holders, function(a, b)
      if a.total ~= b.total then return a.total > b.total end
      return lowerUTF8(addonNs, a.owner or "") < lowerUTF8(addonNs, b.owner or "")
    end)

    return {
      totalAvail = totalAvail,
      bagAvail = bagAvail,
      bankAvail = bankAvail,
      mailAvail = mailAvail,
      totalSelf = totalSelf,
      warbandAvail = warbandAvail,
      anySoulboundOnly = sawOtherAny and (not sawOtherUnbound),
      holders = holders,
    }
  end

  -- Counts how many of THIS character's own requested items a given alt holds (for Alts list badge).
  function hub:CountMyRequestedOnChar(addonNs, charName)
    if type(charName) ~= "string" or charName == "" or isSelfName(addonNs, charName) then return 0 end
    local idx = self:EnsureSummaryIndex(addonNs)
    if idx.empty then return 0 end
    local myKeys, myNames = {}, {}
    local hasMy = false
    for k, sum in pairs(idx.byKey) do
      if sum.myQty > 0 then
        hasMy = true
        myKeys[k] = true
      end
    end
    for nl, sum in pairs(idx.byNameOnly) do
      if sum.myQty > 0 then
        hasMy = true
        myNames[nl] = true
      end
    end
    if not hasMy then return 0 end

    local sources = collectCachedSources(addonNs, charName)
    local matched = {}
    local count = 0
    for sIdx = 1, #sources do
      local list = sources[sIdx].list
      for i = 1, #list do
        local it = list[i]
        if type(it) == "table" and not it.isWarband and it.isBound ~= true then
          local ik = canonicalItemKey(addonNs, it.id, it.name, it.link)
          local key = nil
          if ik ~= "" and myKeys[ik] then
            key = ik
          elseif next(myNames) ~= nil and it.name then
            local nl = lowerUTF8(addonNs, trimStr(it.name))
            if myNames[nl] then key = "n:" .. nl end
          end
          if key and not matched[key] then
            matched[key] = true
            count = count + 1
          end
        end
      end
    end
    return count
  end

  -- Scans what the CURRENT logged-in character holds (live mailable unlocked bags + live/cached personal bank)
  -- that fulfills OTHER alts' active requests. Auto-invalidated on bag/bank/lock/mail events.
  function hub:GetCurrentCharFulfillment(addonNs, forceRefresh)
    local now = type(GetTime) == "function" and GetTime() or 0
    local curName = getPlayerInfo(addonNs)
    local c = self._fulCache
    if not forceRefresh and c and c.rev == self:GetRev() and c.player == curName and (now - (c.at or 0)) < 0.45 then
      return c.val
    end

    local allReqs = self:GetAllRequests(addonNs)
    local others = {}
    local neededByKey = {}
    local neededByID = {}
    local neededByName = {}
    local hasNeededByName = false
    for _, r in ipairs(allReqs) do
      if not isSelfName(addonNs, r.requester) then
        others[#others + 1] = r
        local rk = requestItemKey(addonNs, r)
        if rk ~= "" then
          neededByKey[rk] = (neededByKey[rk] or 0) + r.qty
        end
        if r.itemID and r.itemID > 0 then
          neededByID[r.itemID] = (neededByID[r.itemID] or 0) + r.qty
        end
        if rk == "" or rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:" then
          local nl = lowerUTF8(addonNs, trimStr(r.name or ""))
          if nl ~= "" then
            neededByName[nl] = (neededByName[nl] or 0) + r.qty
            hasNeededByName = true
          end
        end
      end
    end

    local result = {
      byRequester = {},
      neededFromBankByKey = {},
      neededFromBankByID = {},
      neededFromBankByName = {},
      bagCountsByKey = {},
      bankCountsByKey = {},
      bagCountsByID = {},
      bankCountsByID = {},
      bagCountsByName = {},
      bankCountsByName = {},
      totalBagTypes = 0,
      totalBankTypes = 0,
      totalBagUnits = 0,
      totalBankUnits = 0,
    }
    if #others == 0 then
      self._fulCache = { rev = self:GetRev(), player = curName, at = now, val = result }
      return result
    end

    -- 1. Live scan of current character's bags (unlocked, non-soulbound items only)
    local bagByKey, bagByID, bagByName = {}, {}, {}
    local maxBag = getMaxPlayerBag()
    for bag = 0, maxBag do
      local numSlots = getBagNumSlots(bag)
      for slot = 1, numSlots do
        local itemID, link, count, isLocked, isBound = readRawBagSlot(bag, slot)
        if itemID and not isLocked then
          if neededByID[itemID] or hasNeededByName or itemID == PET_CAGE_ID then
            local infoName, _, _, _, _, _, _, _, _, _, _, _, _, bindType = nil
            if addonNs and addonNs.Compat and type(addonNs.Compat.GetItemInfo) == "function" then
              infoName, _, _, _, _, _, _, _, _, _, _, _, _, bindType = addonNs.Compat.GetItemInfo(link or itemID)
            elseif type(GetItemInfo) == "function" then
              infoName, _, _, _, _, _, _, _, _, _, _, _, _, bindType = GetItemInfo(link or itemID)
            end
            local name = (type(infoName) == "string" and infoName ~= "" and infoName)
              or extractLinkName(link) or ""
            local ik = canonicalItemKey(addonNs, itemID, name, link)
            local nl = lowerUTF8(addonNs, trimStr(name))
            if (ik ~= "" and neededByKey[ik]) or (nl ~= "" and neededByName[nl]) then
              if not isBagSlotSoulbound(addonNs, bag, slot, isBound, bindType, link) then
                if ik ~= "" then bagByKey[ik] = (bagByKey[ik] or 0) + count end
                bagByID[itemID] = (bagByID[itemID] or 0) + count
                if nl ~= "" then bagByName[nl] = (bagByName[nl] or 0) + count end
              end
            end
          end
        end
      end
    end
    result.bagCountsByKey = bagByKey
    result.bagCountsByID = bagByID
    result.bagCountsByName = bagByName

    -- 2. Personal Bank items for current character (live if bank open via PadBankAPI, else cached)
    local bankByKey, bankByID, bankByName = {}, {}, {}
    local playerName = getPlayerInfo(addonNs)
    local bankItems = nil
    if type(_G.PadBankAPI) == "table" and type(_G.PadBankAPI.GetCachedItems) == "function" and playerName ~= "" then
      local ok, list = pcall(_G.PadBankAPI.GetCachedItems, playerName)
      if ok and type(list) == "table" then bankItems = list end
    elseif addonNs and type(addonNs.GetCachedBankItems) == "function" and playerName ~= "" then
      bankItems = addonNs.GetCachedBankItems(playerName)
    end
    if type(bankItems) == "table" then
      for _, it in ipairs(bankItems) do
        if type(it) == "table" and not it.isWarband and it.isBound ~= true then
          local id = tonumber(it.id)
          local ik = canonicalItemKey(addonNs, id, it.name, it.link)
          local nl = lowerUTF8(addonNs, trimStr(it.name or extractLinkName(it.link) or ""))
          local cnt = tonumber(it.count) or 1
          if (ik ~= "" and neededByKey[ik]) or (nl ~= "" and neededByName[nl]) then
            if ik ~= "" then bankByKey[ik] = (bankByKey[ik] or 0) + cnt end
            if id and id > 0 then bankByID[id] = (bankByID[id] or 0) + cnt end
            if nl ~= "" then bankByName[nl] = (bankByName[nl] or 0) + cnt end
          end
        end
      end
    end
    result.bankCountsByKey = bankByKey
    result.bankCountsByID = bankByID
    result.bankCountsByName = bankByName

    -- 3. Net needed from bank per canonical key, bare ID (non-suffix), and name-only
    for rk, totNeed in pairs(neededByKey) do
      local haveBag = bagByKey[rk] or 0
      local haveBank = bankByKey[rk] or 0
      local needBank = math.min(haveBank, math.max(0, totNeed - haveBag))
      if needBank > 0 then
        result.neededFromBankByKey[rk] = needBank
        local pureID = tonumber(rk)
        if pureID and pureID > 0 and pureID ~= PET_CAGE_ID then
          result.neededFromBankByID[pureID] = (result.neededFromBankByID[pureID] or 0) + needBank
        end
      end
    end
    for nl, totNeed in pairs(neededByName) do
      local haveBag = bagByName[nl] or 0
      local haveBank = bankByName[nl] or 0
      local needBank = math.min(haveBank, math.max(0, totNeed - haveBag))
      if needBank > 0 then
        result.neededFromBankByName[nl] = needBank
      end
    end

    -- 4. Allocate available bags then bank greedily across requesters (oldest request first)
    local remBagKey, remBagName = {}, {}
    for k, v in pairs(bagByKey) do remBagKey[k] = v end
    for k, v in pairs(bagByName) do remBagName[k] = v end
    local remBankKey, remBankName = {}, {}
    for k, v in pairs(bankByKey) do remBankKey[k] = v end
    for k, v in pairs(bankByName) do remBankName[k] = v end

    local reqMap = {}
    local bagSeen, bankSeen = {}, {}
    for _, r in ipairs(others) do
      local rk = requestItemKey(addonNs, r)
      local nl = lowerUTF8(addonNs, trimStr(r.name or ""))
      local takeBag, takeBank = 0, 0
      local remain = r.qty

      if rk ~= "" and (remBagKey[rk] or 0) > 0 then
        takeBag = math.min(remain, remBagKey[rk])
        remBagKey[rk] = remBagKey[rk] - takeBag
        if nl ~= "" and remBagName[nl] then remBagName[nl] = math.max(0, remBagName[nl] - takeBag) end
        remain = remain - takeBag
      elseif (rk == "" or rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
          and nl ~= "" and (remBagName[nl] or 0) > 0 then
        takeBag = math.min(remain, remBagName[nl])
        remBagName[nl] = remBagName[nl] - takeBag
        remain = remain - takeBag
      end

      if remain > 0 then
        if rk ~= "" and (remBankKey[rk] or 0) > 0 then
          takeBank = math.min(remain, remBankKey[rk])
          remBankKey[rk] = remBankKey[rk] - takeBank
          if nl ~= "" and remBankName[nl] then remBankName[nl] = math.max(0, remBankName[nl] - takeBank) end
          remain = remain - takeBank
        elseif (rk == "" or rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
            and nl ~= "" and (remBankName[nl] or 0) > 0 then
          takeBank = math.min(remain, remBankName[nl])
          remBankName[nl] = remBankName[nl] - takeBank
          remain = remain - takeBank
        end
      end

      if takeBag > 0 or takeBank > 0 then
        local rLow = normalizeSameRealmName(addonNs, r.requester or "")
        local grp = reqMap[rLow]
        if not grp then
          grp = {
            requester = r.requester,
            class = r.requesterClass or "PRIEST",
            bagMatches = {},
            bankMatches = {},
            totalBagUnits = 0,
            totalBankUnits = 0,
          }
          reqMap[rLow] = grp
          result.byRequester[#result.byRequester + 1] = grp
        end
        local itemKey = (rk ~= "" and rk) or ("n:" .. nl)
        if takeBag > 0 then
          grp.bagMatches[#grp.bagMatches + 1] = { req = r, count = takeBag, need = r.qty }
          grp.totalBagUnits = grp.totalBagUnits + takeBag
          result.totalBagUnits = result.totalBagUnits + takeBag
          if not bagSeen[itemKey] then
            bagSeen[itemKey] = true
            result.totalBagTypes = result.totalBagTypes + 1
          end
        end
        if takeBank > 0 then
          grp.bankMatches[#grp.bankMatches + 1] = { req = r, count = takeBank, need = r.qty }
          grp.totalBankUnits = grp.totalBankUnits + takeBank
          result.totalBankUnits = result.totalBankUnits + takeBank
          if not bankSeen[itemKey] then
            bankSeen[itemKey] = true
            result.totalBankTypes = result.totalBankTypes + 1
          end
        end
      end
    end

    self._fulCache = { rev = self:GetRev(), player = curName, at = now, val = result }
    return result
  end

  -- Prints a single deduplicated chat reminder after PLAYER_ENTERING_WORLD when holding requested items.
  function hub:ScheduleLoginNotice(addonNs)
    if self._loginNotified or self._loginScheduled then return end
    self._loginScheduled = true
    local tries = 0
    local function runCheck()
      if hub._loginNotified then return end
      tries = tries + 1
      local playerName = getPlayerInfo(addonNs)
      local hasBags = getBagNumSlots(0) > 0
      if (playerName == "" or not hasBags) and tries < 5 and type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(1.5, runCheck)
        return
      end
      if playerName == "" then
        hub._loginScheduled = false
        return
      end
      hub._loginNotified = true
      local ful = hub:GetCurrentCharFulfillment(addonNs, true)
      if (ful.totalBagTypes or 0) <= 0 and (ful.totalBankTypes or 0) <= 0 then return end

      local L = addonNs.L
      local printFn = addonNs.Print
      if type(printFn) ~= "function" or type(L) ~= "function" then return end

      local classHex = (addonNs.Compat and addonNs.Compat.ClassColorHex) or function() return "f4ead5" end
      printFn(L("reqLoginHeader", ful.totalBagTypes, ful.totalBankTypes))
      local maxGroups = math.min(#ful.byRequester, 5)
      for i = 1, maxGroups do
        local g = ful.byRequester[i]
        local hex = classHex(g.class)
        local parts = {}
        local ordered, byKey = {}, {}
        for _, m in ipairs(g.bagMatches) do
          local k = m.req.key or m.req.name
          if not byKey[k] then
            byKey[k] = { name = m.req.name, bag = m.count, bank = 0 }
            ordered[#ordered + 1] = byKey[k]
          else
            byKey[k].bag = byKey[k].bag + m.count
          end
        end
        for _, m in ipairs(g.bankMatches) do
          local k = m.req.key or m.req.name
          if not byKey[k] then
            byKey[k] = { name = m.req.name, bag = 0, bank = m.count }
            ordered[#ordered + 1] = byKey[k]
          else
            byKey[k].bank = byKey[k].bank + m.count
          end
        end
        for idx = 1, math.min(#ordered, 4) do
          local info = ordered[idx]
          local locParts = {}
          if info.bag > 0 then locParts[#locParts + 1] = tostring(info.bag) .. " " .. L("srcBag") end
          if info.bank > 0 then locParts[#locParts + 1] = tostring(info.bank) .. " " .. L("srcBank") end
          parts[#parts + 1] = info.name .. " (" .. table.concat(locParts, ", ") .. ")"
        end
        if #ordered > 4 then
          parts[#parts + 1] = "+" .. tostring(#ordered - 4)
        end
        if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
          DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cff5ce1ff•|r |cff%s%s|r: %s", hex, g.requester, table.concat(parts, ", ")))
        end
      end
      if #ful.byRequester > maxGroups and type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cffb5aa94+%d ...|r", #ful.byRequester - maxGroups))
      end
    end

    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
      C_Timer.After(1.8, runCheck)
    else
      runCheck()
    end
  end
end -- if shouldInstallHub

------------------------------------------------------------------------
-- Per-Addon Wrapper (ns.Requests)
------------------------------------------------------------------------

local Requests = {}
ns.Requests = Requests

function Requests:Register(dbTable, onChanged)
  return hub:RegisterStore(ADDON, dbTable, onChanged)
end

function Requests:GetRev() return hub:GetRev() end
function Requests:InvalidateCache() hub:InvalidateFulfillmentCache() end
function Requests:CanonicalItemKey(itemID, itemName, link) return hub:CanonicalItemKey(ns, itemID, itemName, link) end
function Requests:NamesMatch(a, b) return hub:NamesMatchOnCurrentRealm(ns, a, b) end
function Requests:SetRequest(itemData, qty, requester, classToken) return hub:SetRequest(ns, itemData, qty, requester, classToken) end
function Requests:RemoveRequest(requester, itemID, itemName, link) return hub:RemoveRequest(ns, requester, itemID, itemName, link) end
function Requests:RemoveByKey(key) return hub:RemoveByKey(ns, key) end
function Requests:ClearMine() return hub:ClearRequester(ns, "") end
function Requests:ConsumeSent(recipient, attachments) return hub:ConsumeSent(ns, recipient, attachments) end
function Requests:GetAll() return hub:GetAllRequests(ns) end
function Requests:GetTotalCount() return hub:GetTotalCount(ns) end
function Requests:GetItemSummary(itemID, itemName, link) return hub:GetItemSummary(ns, itemID, itemName, link) end
function Requests:IsItemRequestedByAny(itemID, itemName, link) return hub:IsItemRequestedByAny(ns, itemID, itemName, link) end
function Requests:GetAltHoldersSummary(itemID, itemName, link, pre) return hub:GetAltHoldersSummary(ns, itemID, itemName, link, pre) end
function Requests:CountMyRequestedOnChar(charName) return hub:CountMyRequestedOnChar(ns, charName) end
function Requests:GetCurrentCharFulfillment(forceRefresh) return hub:GetCurrentCharFulfillment(ns, forceRefresh) end
function Requests:ScheduleLoginNotice() return hub:ScheduleLoginNotice(ns) end

------------------------------------------------------------------------
-- Visual Badges & Tooltips (Live Slots + Realm Search Slots)
------------------------------------------------------------------------

local function formatCompactCount(n)
  n = tonumber(n) or 0
  if n >= 10000 then return string.format("%dk", math.floor(n / 1000)) end
  if n >= 1000 then return string.format("%.1fk", n / 1000) end
  return tostring(n)
end

local function badgeHostOf(slot)
  return slot.pbOverlayHost or slot.pbkOverlayHost or slot.pmOverlayHost or slot.pbSkin or slot
end

local function layoutBadgeStyle(b, host, style)
  b:ClearAllPoints()
  if style == "live" then
    b:SetSize(16, 16)
    b:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 1, 1)
    if b.ico then
      b.ico:ClearAllPoints()
      b.ico:SetSize(12, 12)
      b.ico:SetPoint("CENTER", 0, 0)
    end
    if b.txt then b.txt:Hide() end
  elseif style == "mini" then
    b:SetSize(13, 13)
    -- Anchor BOTTOMRIGHT so it never obscures BOTTOMLEFT srcBadgeMail on Search rows
    b:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -1, 1)
    if b.ico then
      b.ico:ClearAllPoints()
      b.ico:SetSize(9, 9)
      b.ico:SetPoint("CENTER", 0, 0)
    end
    if b.txt then b.txt:Hide() end
  else
    b:SetHeight(15)
    b:SetPoint("TOP", host, "TOP", 0, -1)
    if b.ico then
      b.ico:ClearAllPoints()
      b.ico:SetSize(11, 11)
      b.ico:SetPoint("LEFT", b, "LEFT", 2, 0)
    end
    if b.txt then
      b.txt:ClearAllPoints()
      b.txt:SetPoint("LEFT", b.ico, "RIGHT", 1, 0)
      b.txt:SetPoint("RIGHT", b, "RIGHT", -2, 0)
      b.txt:Show()
    end
  end
  b._style = style
end

function Requests:AttachBadge(slot, style)
  if type(slot) ~= "table" or slot._padReqBadge then return slot end
  if inCombat() then return slot end
  local host = badgeHostOf(slot)
  local baseLvl = (type(host.GetFrameLevel) == "function" and host:GetFrameLevel()) or 5
  local isOverlayHost = (host == slot.pbOverlayHost or host == slot.pbkOverlayHost or host == slot.pmOverlayHost)

  -- Crisp inset inner highlight ring: sits at overlayHost base level so external overlays (ov+1) stay on top!
  local glow = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  glow:EnableMouse(false)
  glow:SetPoint("TOPLEFT", host, "TOPLEFT", 2, -2)
  glow:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -2, 2)
  if type(glow.SetFrameLevel) == "function" then
    glow:SetFrameLevel(isOverlayHost and baseLvl or (baseLvl + 1))
  end
  if type(glow.SetBackdrop) == "function" then
    glow:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
    glow:SetBackdropBorderColor(0.36, 0.88, 1.00, 0.95)
  end
  if ns.Anim and ns.Anim.AttachPulseLoop then
    ns.Anim:AttachPulseLoop(glow, 0.48, 1.0, 0.85, "subtle")
  end
  glow:Hide()
  slot._padReqGlow = glow

  local b = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:EnableMouse(false)
  if type(b.SetFrameLevel) == "function" then
    b:SetFrameLevel(baseLvl + 5)
  end
  if type(b.SetBackdrop) == "function" then
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end

  b.ico = b:CreateTexture(nil, "ARTWORK")
  b.ico:SetTexture(REQ_ICON)
  b.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if style ~= "live" and style ~= "mini" then
    b.txt = ns.Fonts and ns.Fonts.String and ns.Fonts:String(b, "OVERLAY", "HighlightSmall")
      or b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.txt:SetJustifyH("CENTER")
    b.txt:SetShadowOffset(1, -1)
    b.txt:SetShadowColor(0, 0, 0, 1)
  end
  layoutBadgeStyle(b, host, style or "realm")
  if ns.Anim and ns.Anim.AttachStarGlint then
    ns.Anim:AttachStarGlint(b, 12)
  end

  b:Hide()
  slot._padReqBadge = b
  return slot
end

local function hideSlotBadges(slot)
  if slot._padReqBadge then
    slot._padReqBadge:Hide()
    if ns.Anim and ns.Anim.SyncStarGlint then ns.Anim:SyncStarGlint(slot._padReqBadge, false) end
  end
  if slot._padReqGlow then
    slot._padReqGlow:Hide()
    if ns.Anim and ns.Anim.SyncPulse then ns.Anim:SyncPulse(slot._padReqGlow, false) end
  end
  slot._padReqActive = false
end

function Requests:UpdateBadge(slot, itemID, itemName, mode, isSoulbound, link)
  if type(slot) ~= "table" then return end
  if not itemID and (not itemName or itemName == "") then
    hideSlotBadges(slot)
    return
  end
  if mode == "live" and isSoulbound == true then
    hideSlotBadges(slot)
    return
  end

  local sum = self:GetItemSummary(itemID, itemName, link)
  local show = (mode == "live") and (sum.othersQty > 0) or (sum.totalQty > 0)
  if not show then
    hideSlotBadges(slot)
    return
  end

  local slotW = (type(slot.GetWidth) == "function" and tonumber(slot:GetWidth())) or 40
  local style = (mode == "live") and "live" or ((mode == "mini" or slotW < 34) and "mini" or "realm")
  if not slot._padReqBadge then
    if inCombat() then return end -- never lazy-create child frames on live slots in combat
    self:AttachBadge(slot, style)
  end
  local b = slot._padReqBadge
  if not b then return end

  local host = badgeHostOf(slot)
  local baseLvl = (type(host.GetFrameLevel) == "function" and host:GetFrameLevel()) or 5
  local isOverlayHost = (host == slot.pbOverlayHost or host == slot.pbkOverlayHost or host == slot.pmOverlayHost)
  local glow = slot._padReqGlow

  if b._style ~= style then
    if style == "realm" and not b.txt and not inCombat() then
      b.txt = ns.Fonts and ns.Fonts.String and ns.Fonts:String(b, "OVERLAY", "HighlightSmall")
        or b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      b.txt:SetJustifyH("CENTER")
      b.txt:SetShadowOffset(1, -1)
      b.txt:SetShadowColor(0, 0, 0, 1)
    end
    layoutBadgeStyle(b, host, style)
  end

  if type(b.SetFrameLevel) == "function" then
    b:SetFrameLevel(baseLvl + 5)
  end
  if glow and type(glow.SetFrameLevel) == "function" then
    glow:SetFrameLevel(isOverlayHost and baseLvl or (baseLvl + 1))
  end

  local isMineOnly = (sum.myQty > 0 and sum.othersQty == 0)
  local isOthers = (sum.othersQty > 0)
  slot._padReqActive = true

  if type(b.SetBackdropColor) == "function" then
    if isOthers and mode == "live" then
      b:SetBackdropColor(0.05, 0.24, 0.10, 0.96)
      b:SetBackdropBorderColor(0.42, 0.98, 0.52, 1.0)
    elseif isMineOnly then
      b:SetBackdropColor(0.03, 0.17, 0.27, 0.96)
      b:SetBackdropBorderColor(0.38, 0.92, 1.00, 1.0)
    else
      b:SetBackdropColor(0.09, 0.24, 0.08, 0.96)
      b:SetBackdropBorderColor(0.98, 0.84, 0.30, 1.0)
    end
  end

  if glow then
    if style == "mini" then
      glow:Hide()
      if ns.Anim and ns.Anim.SyncPulse then ns.Anim:SyncPulse(glow, false) end
    else
      if type(glow.SetBackdropBorderColor) == "function" then
        if isOthers and mode == "live" then
          glow:SetBackdropBorderColor(0.38, 0.96, 0.48, 0.95)
        elseif isMineOnly then
          glow:SetBackdropBorderColor(0.34, 0.90, 1.00, 0.95)
        else
          glow:SetBackdropBorderColor(0.98, 0.84, 0.30, 0.95)
        end
      end
      glow:Show()
      if ns.Anim and ns.Anim.SyncPulse then ns.Anim:SyncPulse(glow, true) end
    end
  end

  if b._style == "realm" and b.txt then
    local shownQty = (sum.myQty > 0) and sum.myQty or sum.othersQty
    local label = formatCompactCount(shownQty)
    b.txt:SetText(label)
    if isMineOnly then
      b.txt:SetTextColor(0.55, 0.96, 1.00)
    else
      b.txt:SetTextColor(0.62, 1.00, 0.64)
    end
    local fScale = (ns.Fonts and tonumber(ns.Fonts.fontUserScale)) or 1
    b:SetHeight(math.max(15, math.min(20, math.ceil(15 * math.min(1.3, fScale)))))
    local tw = (type(b.txt.GetStringWidth) == "function" and tonumber(b.txt:GetStringWidth())) or 0
    local estW = math.max(tw, #label * 7)
    -- Clamp inside top-corner source triangles when slot is wide enough
    local maxW = (slotW >= 42) and (slotW - 16) or math.max(22, slotW - 6)
    b:SetWidth(math.min(maxW, math.max(22, math.ceil(estW) + 17)))
  end

  -- Hide live BOTTOMLEFT badge temporarily while PadBag's pbActionBadge is shown on hover/pad-select
  local hideForAction = (style == "live" and type(slot.pbActionBadge) == "table" and slot.pbActionBadge:IsShown())
  b:SetShown(not hideForAction)
  if ns.Anim and ns.Anim.SyncStarGlint then
    ns.Anim:SyncStarGlint(b, (not hideForAction) and style ~= "mini")
  end
end

function Requests:AddTooltipLines(tooltip, itemID, itemName, isSoulbound, link)
  if type(tooltip) ~= "table" or isSoulbound == true then return end
  if not itemID and (not itemName or itemName == "") then return end
  local sum = self:GetItemSummary(itemID, itemName, link)
  if sum.totalQty <= 0 then return end
  local classHex = (ns.Compat and ns.Compat.ClassColorHex) or function() return "f4ead5" end
  tooltip:AddLine(" ")
  for i = 1, math.min(#sum.all, 6) do
    local r = sum.all[i]
    local isMe = isSelfName(ns, r.requester)
    local hex = classHex(r.requesterClass)
    local who = "|cff" .. hex .. tostring(r.requester) .. "|r" .. (isMe and (" |cff5ce1ff(" .. ns.L("lblCurrent") .. ")|r") or "")
    local left = "|T" .. REQ_ICON .. ":12:12:0:0|t " .. ns.L("reqTooltipBy", who)
    tooltip:AddDoubleLine(left, "x" .. tostring(r.qty), 0.45, 0.92, 1.0, 1.0, 0.88, 0.35)
  end
end

------------------------------------------------------------------------
-- Shared Themed Popup UI Controller (Menu + Quantity Picker + Manager)
------------------------------------------------------------------------

local function setShadow(fs)
  if fs and type(fs.SetShadowOffset) == "function" then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
  return fs
end

local function fontScaleVal()
  local s = ns.Fonts and tonumber(ns.Fonts.fontUserScale) or 1
  if s < 0.75 then s = 0.75 elseif s > 1.5 then s = 1.5 end
  return s
end

local function LSafe(key, fallback, ...)
  if ns.L then
    local val = ns.L(key, ...)
    if type(val) == "string" and val ~= key then return val end
  end
  if select("#", ...) > 0 and type(fallback) == "string" then
    local ok, s = pcall(string.format, fallback, ...)
    if ok then return s end
  end
  return fallback or key
end

function Requests:CreatePopupController(opts)
  local host = opts.host
  local pfx = opts.prefix or "pb"
  local COLOR = opts.color or {}
  local onChanged = opts.onChanged

  local POPUP_KEY = pfx .. "Popup"
  local SKIP_KEY = pfx .. "SkipPad"
  local FOCUS_KEY = pfx .. "PadFocus"
  local ARROW_KEY = pfx .. "ShowArrow"
  local DIM_KEY = pfx .. "Dimmed"

  local POP_W = 316
  local MGR_W = 356
  local MGR_PER_PAGE = 6

  local ctrl = {
    mode = nil, -- "menu" | "qty" | "manager"
    entry = nil,
    availInfo = nil,
    qty = 1,
    mgrTab = "mine", -- "mine" | "others"
    mgrPage = 1,
    clearArmedUntil = 0,
    anchorNode = nil,
  }

  local catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("HIGH")
  catcher:SetFrameLevel(15)
  catcher:EnableMouse(true)
  if type(catcher.RegisterForClicks) == "function" then catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  catcher:Hide()
  catcher:SetScript("OnClick", function() ctrl:Close() end)

  -- HIGH:25 sits strictly above MEDIUM:10 main panels & HIGH:15 catcher,
  -- and strictly BELOW DIALOG:1 ClassicConsoleGamepadUIKeyboard so OSK is never obscured!
  local popName = ADDON .. "RequestPopup"
  local okP, pop = pcall(CreateFrame, "Frame", popName, UIParent, "BackdropTemplate")
  if not okP or type(pop) ~= "table" then pop = CreateFrame("Frame", popName, UIParent) end
  pop:SetFrameStrata("HIGH")
  pop:SetFrameLevel(25)
  if type(pop.SetFixedFrameStrata) == "function" then pcall(pop.SetFixedFrameStrata, pop, true) end
  if type(pop.SetToplevel) == "function" then pcall(pop.SetToplevel, pop, true) end
  pop:SetSize(POP_W, 240)
  pop:SetClampedToScreen(true)
  pop:EnableMouse(true)
  if type(pop.SetBackdrop) == "function" then
    pop:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    pop:SetBackdropColor(unpackFn(COLOR.popBg or { 0.09, 0.07, 0.05, 0.98 }))
    pop:SetBackdropBorderColor(unpackFn(COLOR.popBd or { 0.86, 0.68, 0.28, 1.0 }))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(pop, "popBg", "popBd")
    end
  end
  if ns.Anim and ns.Anim.AttachPopupAnim then
    ns.Anim:AttachPopupAnim(pop, 0, -8)
  end
  if ns.Gamepad and type(ns.Gamepad.RegisterConsolePort) == "function" then
    pcall(ns.Gamepad.RegisterConsolePort, ns.Gamepad, pop)
  end
  pop:Hide()
  ctrl.frame = pop
  ctrl.catcher = catcher

  -- ESC closes ONLY the Request popup (never the whole main Bag/Bank/Mail window!)
  pop:SetScript("OnKeyDown", function(selfPop, key)
    if key == "ESCAPE" then
      if not inCombat() and type(selfPop.SetPropagateKeyboardInput) == "function" then
        pcall(selfPop.SetPropagateKeyboardInput, selfPop, false)
      end
      ctrl:Close()
      if ns.Compat and ns.Compat.PlaySound then ns.Compat.PlaySound("click") end
    elseif not inCombat() and type(selfPop.SetPropagateKeyboardInput) == "function" then
      pcall(selfPop.SetPropagateKeyboardInput, selfPop, true)
    end
  end)

  if host and type(host.HookScript) == "function" then
    host:HookScript("OnHide", function()
      if ctrl:IsShown() then ctrl:Close(true) end
    end)
  end

  pop:SetScript("OnHide", function(selfPop)
    catcher:Hide()
    if type(selfPop.EnableKeyboard) == "function" and not inCombat() then
      pcall(selfPop.EnableKeyboard, selfPop, false)
    end
    if ctrl.qtyBox and ctrl.qtyBox.edit and ctrl.qtyBox.edit.HasFocus and ctrl.qtyBox.edit:HasFocus() then
      pcall(ctrl.qtyBox.edit.ClearFocus, ctrl.qtyBox.edit)
    end
    ctrl.clearArmedUntil = 0
    ctrl._anchorLeft = nil
    ctrl._anchorTop = nil
    ctrl.mode = nil
    if hub._activePopup == ctrl then hub._activePopup = nil end
    if host and host[POPUP_KEY] == pop then
      host[POPUP_KEY] = nil
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then
      ns.Gamepad:SyncBridge()
    end
  end)

  local closeBtn = ns.Compat.CreateCloseButton(pop, 22, function() ctrl:Close() end)
  closeBtn:SetPoint("TOPRIGHT", -3, -3)
  if type(closeBtn.SetFrameLevel) == "function" then closeBtn:SetFrameLevel(31) end
  closeBtn[SKIP_KEY] = true
  closeBtn[FOCUS_KEY] = false

  local function makePopupBtn(parent, height, isSmall)
    local okB, b = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
    if not okB or type(b) ~= "table" then b = CreateFrame("Button", nil, parent) end
    b:SetHeight(height or 25)
    b:EnableMouse(true)
    if type(b.RegisterForClicks) == "function" then b:RegisterForClicks("LeftButtonUp") end
    if type(b.SetFrameLevel) == "function" then
      b:SetFrameLevel(((type(parent.GetFrameLevel) == "function" and parent:GetFrameLevel()) or 27) + 2)
    end
    b._baseBg = COLOR.rowBg or { 0.19, 0.14, 0.09, 0.96 }
    b._baseBd = COLOR.rowBd or { 0.42, 0.32, 0.18, 1.0 }
    if type(b.SetBackdrop) == "function" then
      b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      b:SetBackdropColor(unpackFn(b._baseBg))
      b:SetBackdropBorderColor(unpackFn(b._baseBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(b, "rowBg", "rowBd", { bgField = "_baseBg", bdField = "_baseBd" })
      end
    end
    b.label = setShadow(ns.Fonts:String(b, "OVERLAY", isSmall and "DisableSmall" or "HighlightSmall"))
    b.label:SetPoint("LEFT", 4, 0)
    b.label:SetPoint("RIGHT", -4, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetMaxLines(1)
    b.label:SetWordWrap(false)
    b.label:SetTextColor(unpackFn(COLOR.cream or { 0.96, 0.92, 0.84, 1 }))
    b:SetScript("OnEnter", function(selfBtn)
      if selfBtn[DIM_KEY] then return end
      if type(selfBtn.SetBackdropColor) == "function" then
        selfBtn:SetBackdropColor(unpackFn(COLOR.rowHov or { 0.31, 0.23, 0.10, 0.98 }))
        selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
      end
    end)
    b:SetScript("OnLeave", function(selfBtn)
      if type(selfBtn.SetBackdropColor) == "function" then
        selfBtn:SetBackdropColor(unpackFn(selfBtn._baseBg))
        selfBtn:SetBackdropBorderColor(unpackFn(selfBtn._baseBd))
      end
    end)
    b:SetScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    b:SetScript("OnClick", function(selfBtn)
      if selfBtn[DIM_KEY] then return end
      if type(selfBtn._run) == "function" then selfBtn._run() end
    end)
    return b
  end

  local function paintBtn(b, bg, bd, txtColor, disabled)
    b._baseBg = bg or COLOR.rowBg or { 0.19, 0.14, 0.09, 0.96 }
    b._baseBd = bd or COLOR.rowBd or { 0.42, 0.32, 0.18, 1.0 }
    b[DIM_KEY] = disabled == true
    b:SetAlpha(disabled and 0.42 or 1.0)
    if type(b.SetBackdropColor) == "function" then
      b:SetBackdropColor(unpackFn(b._baseBg))
      b:SetBackdropBorderColor(unpackFn(b._baseBd))
    end
    if b.label and txtColor then
      b.label:SetTextColor(unpackFn(txtColor))
    end
  end

  ----------------------------------------------------------------------
  -- View 1: Header shared by Menu & Quantity Picker
  ----------------------------------------------------------------------
  local itemHead = CreateFrame("Frame", nil, pop)
  itemHead:SetPoint("TOPLEFT", 10, -10)
  itemHead:SetPoint("TOPRIGHT", -28, -10)
  itemHead:SetHeight(42)

  local okI, icoBox = pcall(CreateFrame, "Frame", nil, itemHead, "BackdropTemplate")
  if not okI or type(icoBox) ~= "table" then icoBox = CreateFrame("Frame", nil, itemHead) end
  icoBox:SetSize(34, 34)
  icoBox:SetPoint("TOPLEFT", 0, 0)
  if type(icoBox.SetBackdrop) == "function" then
    icoBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    icoBox:SetBackdropColor(unpackFn(COLOR.slotBg or { 0.09, 0.07, 0.04, 0.96 }))
    icoBox:SetBackdropBorderColor(unpackFn(COLOR.slotBd or { 0.52, 0.41, 0.24, 1.0 }))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(icoBox, "slotBg", "slotBd", { onlyBg = true })
    end
  end
  icoBox.icon = icoBox:CreateTexture(nil, "ARTWORK")
  icoBox.icon:SetPoint("TOPLEFT", 2, -2)
  icoBox.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  icoBox.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  itemHead.icoBox = icoBox

  itemHead.title = setShadow(ns.Fonts:String(itemHead, "OVERLAY", "NormalSmall"))
  itemHead.title:SetPoint("TOPLEFT", icoBox, "TOPRIGHT", 8, 0)
  itemHead.title:SetPoint("RIGHT", itemHead, "RIGHT", 0, 0)
  itemHead.title:SetJustifyH("LEFT")
  itemHead.title:SetMaxLines(1)
  itemHead.title:SetWordWrap(false)

  itemHead.meta = setShadow(ns.Fonts:String(itemHead, "OVERLAY", "DisableSmall"))
  itemHead.meta:SetPoint("BOTTOMLEFT", icoBox, "BOTTOMRIGHT", 8, 0)
  itemHead.meta:SetPoint("RIGHT", itemHead, "RIGHT", 0, 0)
  itemHead.meta:SetJustifyH("LEFT")
  itemHead.meta:SetMaxLines(1)
  itemHead.meta:SetWordWrap(false)
  itemHead.meta:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))

  itemHead.rule = itemHead:CreateTexture(nil, "ARTWORK")
  itemHead.rule:SetHeight(1)
  itemHead.rule:SetPoint("TOPLEFT", 0, -40)
  itemHead.rule:SetPoint("TOPRIGHT", 18, -40)
  itemHead.rule:SetColorTexture(unpackFn(COLOR.barBd or { 0.36, 0.28, 0.18, 0.95 }))
  if ns.Compat and ns.Compat.RegisterThemedRule then
    ns.Compat.RegisterThemedRule(itemHead.rule, "barBd")
  end
  ctrl.itemHead = itemHead

  -- Menu container
  local menuBox = CreateFrame("Frame", nil, pop)
  menuBox:SetPoint("TOPLEFT", 10, -56)
  menuBox:SetPoint("BOTTOMRIGHT", -10, 8)
  if type(menuBox.SetFrameLevel) == "function" then menuBox:SetFrameLevel(27) end
  menuBox.btns = {}
  for i = 1, 7 do
    local b = makePopupBtn(menuBox, 26, false)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 30)
    b:SetPoint("TOPRIGHT", 0, -(i - 1) * 30)
    b.label:SetJustifyH("LEFT")
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -10, 0)
    b[ARROW_KEY] = true
    menuBox.btns[i] = b
  end
  ctrl.menuBox = menuBox

  ----------------------------------------------------------------------
  -- View 2: Quantity Picker container (Gamepad + MKB)
  ----------------------------------------------------------------------
  local qtyBox = CreateFrame("Frame", nil, pop)
  qtyBox:SetPoint("TOPLEFT", 10, -56)
  qtyBox:SetPoint("BOTTOMRIGHT", -10, 24)
  if type(qtyBox.SetFrameLevel) == "function" then qtyBox:SetFrameLevel(27) end
  qtyBox:Hide()

  qtyBox.holdersLine = setShadow(ns.Fonts:String(qtyBox, "OVERLAY", "DisableSmall"))
  qtyBox.holdersLine:SetPoint("TOPLEFT", 2, 0)
  qtyBox.holdersLine:SetPoint("TOPRIGHT", -2, 0)
  qtyBox.holdersLine:SetJustifyH("LEFT")
  qtyBox.holdersLine:SetMaxLines(2)
  qtyBox.holdersLine:SetWordWrap(true)
  qtyBox.holdersLine:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))

  -- Stepper Row: [-10] [-1] [EditBox] [+1] [+10]
  local stepRow = CreateFrame("Frame", nil, qtyBox)
  stepRow:SetHeight(28)
  stepRow:SetPoint("TOPLEFT", 0, -30)
  stepRow:SetPoint("TOPRIGHT", 0, -30)
  qtyBox.stepRow = stepRow

  local function setQtyValue(v, fromEdit)
    local n = math.floor(tonumber(v) or 1)
    n = math.max(1, math.min(MAX_REQ_QTY, n))
    ctrl.qty = n
    if not fromEdit and qtyBox.edit then
      ctrl._settingEdit = true
      qtyBox.edit:SetText(tostring(n))
      ctrl._settingEdit = false
    end
    if qtyBox.confirmBtn then
      qtyBox.confirmBtn.label:SetText(ns.L("reqConfirmQty", n))
    end
  end
  ctrl.SetQtyValue = setQtyValue

  local stepDefs = {
    { lbl = "-10", delta = -10, w = 42 },
    { lbl = "-1",  delta = -1,  w = 36 },
    { lbl = "+1",  delta = 1,   w = 36 },
    { lbl = "+10", delta = 10,  w = 42 },
  }
  qtyBox.stepBtns = {}
  for idx, sd in ipairs(stepDefs) do
    local b = makePopupBtn(stepRow, 26, false)
    b:SetWidth(sd.w)
    b.label:SetText(sd.lbl)
    b._run = function()
      setQtyValue((ctrl.qty or 1) + sd.delta, false)
      ns.Compat.PlaySound("click")
    end
    qtyBox.stepBtns[idx] = b
  end
  qtyBox.stepBtns[1]:SetPoint("LEFT", stepRow, "LEFT", 0, 0)
  qtyBox.stepBtns[2]:SetPoint("LEFT", qtyBox.stepBtns[1], "RIGHT", 4, 0)
  qtyBox.stepBtns[4]:SetPoint("RIGHT", stepRow, "RIGHT", 0, 0)
  qtyBox.stepBtns[3]:SetPoint("RIGHT", qtyBox.stepBtns[4], "LEFT", -4, 0)

  local okEB, editWrap = pcall(CreateFrame, "Frame", nil, stepRow, "BackdropTemplate")
  if not okEB or type(editWrap) ~= "table" then editWrap = CreateFrame("Frame", nil, stepRow) end
  editWrap:SetHeight(26)
  editWrap:SetPoint("LEFT", qtyBox.stepBtns[2], "RIGHT", 5, 0)
  editWrap:SetPoint("RIGHT", qtyBox.stepBtns[3], "LEFT", -5, 0)
  if type(editWrap.SetBackdrop) == "function" then
    editWrap:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    editWrap:SetBackdropColor(unpackFn(COLOR.insetBg or { 0.11, 0.08, 0.05, 0.95 }))
    editWrap:SetBackdropBorderColor(unpackFn(COLOR.gold or { 1, 0.85, 0.30, 1 }))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(editWrap, "insetBg", "gold", { onlyBg = true })
    end
  end

  local edit = CreateFrame("EditBox", nil, editWrap)
  edit:SetPoint("TOPLEFT", 4, -2)
  edit:SetPoint("BOTTOMRIGHT", -4, 2)
  edit:SetAutoFocus(false)
  edit:SetNumeric(true)
  edit:SetMaxLetters(5)
  edit:SetJustifyH("CENTER")
  local fontObj = (ns.Fonts and ns.Fonts.object and (ns.Fonts.object.NormalSmall or ns.Fonts.object.HighlightSmall))
    or GameFontHighlight
  if fontObj and type(edit.SetFontObject) == "function" then
    edit:SetFontObject(fontObj)
  end
  edit:SetTextColor(1, 0.95, 0.80)
  edit:EnableMouseWheel(true)
  edit:SetScript("OnMouseWheel", function(_, delta)
    local mult = (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) and 10 or 1
    setQtyValue((ctrl.qty or 1) + ((delta or 0) > 0 and mult or -mult), false)
  end)
  edit:SetScript("OnTextChanged", function(selfEdit)
    if ctrl._settingEdit then return end
    local digits = (selfEdit:GetText() or ""):gsub("[^%d]", "")
    local n = tonumber(digits)
    if n and n > 0 then
      ctrl.qty = math.max(1, math.min(MAX_REQ_QTY, math.floor(n)))
      if qtyBox.confirmBtn then
        qtyBox.confirmBtn.label:SetText(ns.L("reqConfirmQty", ctrl.qty))
      end
    end
  end)
  edit:SetScript("OnEnterPressed", function(selfEdit)
    selfEdit:ClearFocus()
    if ctrl.CommitQty then ctrl:CommitQty() end
  end)
  edit:SetScript("OnEscapePressed", function(selfEdit)
    selfEdit:ClearFocus()
    ctrl:Close()
  end)
  edit:SetScript("OnEditFocusGained", function()
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnEditFocusLost", function()
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  qtyBox.edit = edit

  -- Preset Row: [1] [5] [10] [20] [Half] [All] — proportional widths so non-EN "Połowa"/"Wszystko"/"Половина" never clip!
  local presetRow = CreateFrame("Frame", nil, qtyBox)
  presetRow:SetHeight(24)
  presetRow:SetPoint("TOPLEFT", stepRow, "BOTTOMLEFT", 0, -8)
  presetRow:SetPoint("TOPRIGHT", stepRow, "BOTTOMRIGHT", 0, -8)
  qtyBox.presets = {}
  local presetWidths = { 34, 34, 36, 36, 66, 70 } -- sum 276 + 5*4 = 296 = POP_W - 20
  local px = 0
  for i = 1, 6 do
    local w = presetWidths[i]
    local b = makePopupBtn(presetRow, 23, true)
    b:SetWidth(w)
    b:SetPoint("LEFT", presetRow, "LEFT", px, 0)
    px = px + w + 4
    qtyBox.presets[i] = b
  end

  -- Bottom Action Row: [Confirm xN] [Remove / Cancel]
  local actRow = CreateFrame("Frame", nil, qtyBox)
  actRow:SetHeight(28)
  actRow:SetPoint("TOPLEFT", presetRow, "BOTTOMLEFT", 0, -10)
  actRow:SetPoint("TOPRIGHT", presetRow, "BOTTOMRIGHT", 0, -10)

  local confirmBtn = makePopupBtn(actRow, 27, false)
  confirmBtn:SetPoint("LEFT", actRow, "LEFT", 0, 0)
  confirmBtn:SetWidth(math.floor((POP_W - 26) * 0.58))
  paintBtn(confirmBtn, { 0.11, 0.27, 0.13, 0.96 }, { 0.36, 0.92, 0.42, 1.0 }, { 0.95, 1.0, 0.92, 1.0 }, false)
  confirmBtn._run = function()
    if ctrl.CommitQty then ctrl:CommitQty() end
  end
  qtyBox.confirmBtn = confirmBtn

  local cancelBtn = makePopupBtn(actRow, 27, false)
  cancelBtn:SetPoint("LEFT", confirmBtn, "RIGHT", 6, 0)
  cancelBtn:SetPoint("RIGHT", actRow, "RIGHT", 0, 0)
  qtyBox.cancelBtn = cancelBtn

  ctrl.qtyBox = qtyBox

  ----------------------------------------------------------------------
  -- View 3: Requests Manager (My Requests | For Alts)
  ----------------------------------------------------------------------
  local mgrBox = CreateFrame("Frame", nil, pop)
  mgrBox:SetPoint("TOPLEFT", 10, -10)
  mgrBox:SetPoint("BOTTOMRIGHT", -10, 24)
  if type(mgrBox.SetFrameLevel) == "function" then mgrBox:SetFrameLevel(27) end
  mgrBox:Hide()

  mgrBox.title = setShadow(ns.Fonts:String(mgrBox, "OVERLAY", "NormalSmall"))
  mgrBox.title:SetPoint("TOPLEFT", 2, -2)
  mgrBox.title:SetPoint("TOPRIGHT", -24, -2)
  mgrBox.title:SetJustifyH("LEFT")
  mgrBox.title:SetMaxLines(1)
  mgrBox.title:SetWordWrap(false)
  mgrBox.title:SetTextColor(unpackFn(COLOR.gold or { 1, 0.85, 0.30, 1 }))

  local tabBar = CreateFrame("Frame", nil, mgrBox)
  tabBar:SetHeight(24)
  tabBar:SetPoint("TOPLEFT", 0, -24)
  tabBar:SetPoint("TOPRIGHT", 0, -24)

  local tabMine = makePopupBtn(tabBar, 23, true)
  tabMine:SetPoint("LEFT", 0, 0)
  tabMine:SetWidth(math.floor((MGR_W - 26) / 2))
  tabMine._run = function()
    ctrl.mgrTab = "mine"
    ctrl.mgrPage = 1
    ctrl.clearArmedUntil = 0
    ns.Compat.PlaySound("click")
    ctrl:RefreshManager()
  end
  mgrBox.tabMine = tabMine

  local tabOthers = makePopupBtn(tabBar, 23, true)
  tabOthers:SetPoint("LEFT", tabMine, "RIGHT", 6, 0)
  tabOthers:SetPoint("RIGHT", tabBar, "RIGHT", 0, 0)
  tabOthers._run = function()
    ctrl.mgrTab = "others"
    ctrl.mgrPage = 1
    ctrl.clearArmedUntil = 0
    ns.Compat.PlaySound("click")
    ctrl:RefreshManager()
  end
  mgrBox.tabOthers = tabOthers

  mgrBox.rows = {}
  for i = 1, MGR_PER_PAGE do
    local okR, r = pcall(CreateFrame, "Button", nil, mgrBox, "BackdropTemplate")
    if not okR or type(r) ~= "table" then r = CreateFrame("Button", nil, mgrBox) end
    r:SetHeight(38)
    r:EnableMouse(true)
    if type(r.RegisterForClicks) == "function" then r:RegisterForClicks("LeftButtonUp") end
    if type(r.SetFrameLevel) == "function" then r:SetFrameLevel(29) end
    r:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -(6 + (i - 1) * 42))
    r:SetPoint("TOPRIGHT", tabBar, "BOTTOMRIGHT", 0, -(6 + (i - 1) * 42))
    if type(r.SetBackdrop) == "function" then
      r:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      r:SetBackdropColor(unpackFn(COLOR.rowBg or { 0.19, 0.14, 0.09, 0.96 }))
      r:SetBackdropBorderColor(unpackFn(COLOR.rowBd or { 0.42, 0.32, 0.18, 1.0 }))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(r, "rowBg", "rowBd")
      end
    end
    r.ico = r:CreateTexture(nil, "ARTWORK")
    r.ico:SetSize(26, 26)
    r.ico:SetPoint("LEFT", 5, 0)
    r.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local del = makePopupBtn(r, 22, true)
    del:SetWidth(22)
    del:SetPoint("RIGHT", -5, 0)
    del.label:SetText("×")
    paintBtn(del, { 0.28, 0.09, 0.09, 0.92 }, { 0.72, 0.26, 0.24, 1.0 }, { 1.0, 0.72, 0.70, 1.0 }, false)
    del[SKIP_KEY] = true
    del[FOCUS_KEY] = false
    r.delBtn = del

    r.qtyText = setShadow(ns.Fonts:String(r, "OVERLAY", "HighlightSmall"))
    r.qtyText:SetPoint("RIGHT", del, "LEFT", -6, 0)
    r.qtyText:SetTextColor(unpackFn(COLOR.gold or { 1, 0.85, 0.30, 1 }))

    r.nameText = setShadow(ns.Fonts:String(r, "OVERLAY", "HighlightSmall"))
    r.nameText:SetPoint("TOPLEFT", r.ico, "TOPRIGHT", 7, -2)
    r.nameText:SetPoint("RIGHT", r.qtyText, "LEFT", -6, 0)
    r.nameText:SetJustifyH("LEFT")
    r.nameText:SetMaxLines(1)
    r.nameText:SetWordWrap(false)

    r.subText = setShadow(ns.Fonts:String(r, "OVERLAY", "DisableSmall"))
    r.subText:SetPoint("BOTTOMLEFT", r.ico, "BOTTOMRIGHT", 7, 2)
    r.subText:SetPoint("RIGHT", r.qtyText, "LEFT", -6, 0)
    r.subText:SetJustifyH("LEFT")
    r.subText:SetMaxLines(1)
    r.subText:SetWordWrap(false)
    r.subText:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))

    r[ARROW_KEY] = true
    r:SetScript("OnEnter", function(selfRow)
      if type(selfRow.SetBackdropColor) == "function" then
        selfRow:SetBackdropColor(unpackFn(COLOR.rowHov or { 0.31, 0.23, 0.10, 0.98 }))
        selfRow:SetBackdropBorderColor(1, 0.85, 0.30, 1)
      end
      if GameTooltip and selfRow._req then
        local lnk = selfRow._req.link
        if type(lnk) == "string" and lnk:find("|Hbattlepet:", 1, true) and type(BattlePetToolTip_ShowLink) == "function" then
          pcall(BattlePetToolTip_ShowLink, lnk)
        else
          GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
          if lnk then
            pcall(GameTooltip.SetHyperlink, GameTooltip, lnk)
          else
            GameTooltip:SetText(selfRow._req.name or "", 1, 1, 1)
          end
          Requests:AddTooltipLines(GameTooltip, selfRow._req.itemID, selfRow._req.name, false, lnk)
          GameTooltip:Show()
        end
      end
    end)
    r:SetScript("OnLeave", function(selfRow)
      if type(selfRow.SetBackdropColor) == "function" then
        selfRow:SetBackdropColor(unpackFn(COLOR.rowBg or { 0.19, 0.14, 0.09, 0.96 }))
        selfRow:SetBackdropBorderColor(unpackFn(COLOR.rowBd or { 0.42, 0.32, 0.18, 1.0 }))
      end
      if GameTooltip then GameTooltip:Hide() end
      if BattlePetTooltip and type(BattlePetTooltip.Hide) == "function" then pcall(BattlePetTooltip.Hide, BattlePetTooltip) end
    end)
    r:SetScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    r:SetScript("OnClick", function(selfRow)
      if selfRow._req and ctrl.mgrTab == "mine" then
        local req = selfRow._req
        local avail = Requests:GetAltHoldersSummary(req.itemID, req.name, req.link)
        ctrl:OpenQuantityPicker({
          id = req.itemID,
          itemID = req.itemID,
          name = req.name,
          icon = req.icon,
          link = req.link,
          quality = req.quality,
        }, avail, req.qty, ctrl.anchorNode)
      end
    end)
    r:Hide()
    mgrBox.rows[i] = r
  end

  mgrBox.emptyText = setShadow(ns.Fonts:String(mgrBox, "OVERLAY", "HighlightSmall"))
  mgrBox.emptyText:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 6, -18)
  mgrBox.emptyText:SetPoint("TOPRIGHT", tabBar, "BOTTOMRIGHT", -6, -18)
  mgrBox.emptyText:SetWordWrap(true)
  mgrBox.emptyText:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))
  mgrBox.emptyText:Hide()

  local mgrFoot = CreateFrame("Frame", nil, mgrBox)
  mgrFoot:SetHeight(25)
  mgrFoot:SetPoint("BOTTOMLEFT", 0, 0)
  mgrFoot:SetPoint("BOTTOMRIGHT", 0, 0)

  mgrFoot.prevBtn = makePopupBtn(mgrFoot, 23, true)
  mgrFoot.prevBtn:SetWidth(54)
  mgrFoot.prevBtn:SetPoint("LEFT", 0, 0)
  mgrFoot.prevBtn._run = function()
    ctrl.mgrPage = math.max(1, (ctrl.mgrPage or 1) - 1)
    ns.Compat.PlaySound("click")
    ctrl:RefreshManager()
  end

  mgrFoot.pageLbl = setShadow(ns.Fonts:String(mgrFoot, "OVERLAY", "DisableSmall"))
  mgrFoot.pageLbl:SetPoint("LEFT", mgrFoot.prevBtn, "RIGHT", 6, 0)
  mgrFoot.pageLbl:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))

  mgrFoot.nextBtn = makePopupBtn(mgrFoot, 23, true)
  mgrFoot.nextBtn:SetWidth(54)
  mgrFoot.nextBtn:SetPoint("LEFT", mgrFoot.pageLbl, "RIGHT", 6, 0)
  mgrFoot.nextBtn._run = function()
    ctrl.mgrPage = (ctrl.mgrPage or 1) + 1
    ns.Compat.PlaySound("click")
    ctrl:RefreshManager()
  end

  mgrFoot.clearBtn = makePopupBtn(mgrFoot, 23, true)
  mgrFoot.clearBtn:SetWidth(136)
  mgrFoot.clearBtn:SetPoint("RIGHT", 0, 0)
  mgrFoot.clearBtn._run = function()
    local now = GetTime()
    if now < (ctrl.clearArmedUntil or 0) then
      ctrl.clearArmedUntil = 0
      Requests:ClearMine()
      ns.Compat.PlaySound("done")
      -- NotifyChanged already calls OnExternalChange -> RefreshManager & Panel:RequestRefresh
    else
      ctrl.clearArmedUntil = now + 4.0
      ns.Compat.PlaySound("warn")
      ctrl:RefreshManager()
      if ns.ScheduleOnce then
        ns.ScheduleOnce(ADDON .. "_req_clear_disarm", 4.1, function()
          if ctrl.clearArmedUntil > 0 and GetTime() >= ctrl.clearArmedUntil then
            ctrl.clearArmedUntil = 0
            if ctrl:IsShown() and ctrl.mode == "manager" then ctrl:RefreshManager() end
          end
        end)
      end
    end
  end
  mgrBox.foot = mgrFoot
  ctrl.mgrBox = mgrBox

  pop.hint = setShadow(ns.Fonts:String(pop, "OVERLAY", "DisableSmall"))
  pop.hint:SetPoint("BOTTOMLEFT", 10, 7)
  pop.hint:SetPoint("BOTTOMRIGHT", -10, 7)
  pop.hint:SetJustifyH("CENTER")
  pop.hint:SetMaxLines(1)
  pop.hint:SetWordWrap(false)
  pop.hint:SetTextColor(unpackFn(COLOR.muted or { 0.85, 0.80, 0.70, 1 }))

  ----------------------------------------------------------------------
  -- Positioning, Show, Close & Gamepad Focus
  ----------------------------------------------------------------------
  local function placePopup(width, height, preservePos)
    -- Close any other addon's open Request popup so only one catcher/popup exists across PadSuite!
    if hub._activePopup and hub._activePopup ~= ctrl and hub._activePopup:IsShown() then
      hub._activePopup:Close(true)
    end
    hub._activePopup = ctrl

    local hostScale = (host and type(host.GetScale) == "function" and host:GetScale()) or 1
    if not hostScale or hostScale <= 0 then hostScale = 1 end
    if type(pop.SetScale) == "function" then pop:SetScale(hostScale) end
    pop:SetSize(width, height)
    pop:ClearAllPoints()
    if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
      pcall(GameTooltip.Hide, GameTooltip)
    end

    local uiScale = (type(UIParent) == "table" and type(UIParent.GetEffectiveScale) == "function" and UIParent:GetEffectiveScale()) or 1
    if not uiScale or uiScale <= 0 then uiScale = 1 end
    local popScale = (type(pop.GetEffectiveScale) == "function" and pop:GetEffectiveScale()) or (uiScale * hostScale)
    if not popScale or popScale <= 0 then popScale = uiScale * hostScale end

    local rawW = (type(UIParent) == "table" and type(UIParent.GetWidth) == "function" and UIParent:GetWidth()) or 1366
    local rawH = (type(UIParent) == "table" and type(UIParent.GetHeight) == "function" and UIParent:GetHeight()) or 768
    if not rawW or rawW <= 0 then rawW = 1366 end
    if not rawH or rawH <= 0 then rawH = 768 end
    local screenW = (rawW * uiScale) / popScale
    local screenH = (rawH * uiScale) / popScale
    local pad = 8

    local leftX, topY
    if preservePos and ctrl._anchorLeft and ctrl._anchorTop then
      leftX = ctrl._anchorLeft
      topY = ctrl._anchorTop
    else
      local isPad = ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode()
      if (not isPad) and type(GetCursorPosition) == "function" then
        local cx, cy = GetCursorPosition()
        if type(cx) == "number" and type(cy) == "number" then
          local ux = cx / popScale
          local uy = cy / popScale
          if (ux - 12 + width) <= (screenW - pad) then
            leftX = ux - 12
          else
            leftX = ux - width + 12
          end
          if (uy + 6 - height) >= pad then
            topY = uy + 6
          elseif (uy + height - 6) <= (screenH - pad) then
            topY = uy + height - 6
          else
            topY = uy + 6
          end
        end
      end

      if not leftX and ctrl.anchorNode and type(ctrl.anchorNode.IsVisible) == "function" and ctrl.anchorNode:IsVisible() then
        local node = ctrl.anchorNode
        local nScale = (type(node.GetEffectiveScale) == "function" and node:GetEffectiveScale()) or uiScale
        if not nScale or nScale <= 0 then nScale = uiScale end
        local ar = type(node.GetRight) == "function" and node:GetRight() or nil
        local al = type(node.GetLeft) == "function" and node:GetLeft() or nil
        local at = type(node.GetTop) == "function" and node:GetTop() or nil
        if ar and at then
          local pxR = (ar * nScale) / popScale
          local pxL = al and ((al * nScale) / popScale) or pxR
          local pxT = (at * nScale) / popScale
          if (pxR + 8 + width) <= (screenW - pad) then
            leftX = pxR + 8
          else
            leftX = pxL - width - 8
          end
          topY = pxT + 4
        end
      end
    end

    if leftX and topY then
      leftX = math.max(pad, math.min(screenW - width - pad, leftX))
      topY = math.max(height + pad, math.min(screenH - pad, topY))
      ctrl._anchorLeft = leftX
      ctrl._anchorTop = topY
      pop:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", leftX, topY)
    elseif host then
      pop:SetPoint("CENTER", host, "CENTER", 0, 0)
    else
      pop:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    catcher:SetFrameStrata("HIGH")
    catcher:SetFrameLevel(15)
    catcher:Show()
    pop:SetFrameStrata("HIGH")
    pop:SetFrameLevel(25)
    if type(pop.EnableKeyboard) == "function" and not inCombat() then
      pcall(pop.EnableKeyboard, pop, true)
    end
    pop:Show()
    if type(pop.Raise) == "function" then pcall(pop.Raise, pop) end
    if (not preservePos) and type(pop._animOpen) == "function" then
      pop:_animOpen()
    else
      pop:SetAlpha(1)
      pop:EnableMouse(true)
    end
    if host then host[POPUP_KEY] = pop end
    if ns.Gamepad and ns.Gamepad.SyncSelectedSecureItem then
      ns.Gamepad:SyncSelectedSecureItem(nil)
    end
    if ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode() and not (ns.Compat.ConsolePortActive and ns.Compat.ConsolePortActive()) then
      local nodes = ns.Gamepad and ns.Gamepad:CollectNodes(host) or {}
      if nodes[1] then
        ns.Gamepad:SelectNode(host, nodes[1])
      elseif ns.Gamepad and ns.Gamepad.ClearSelection then
        ns.Gamepad:ClearSelection()
      end
    end
  end

  local function populateItemHeader(entry, availInfo)
    local qr, qg, qb = ns.Compat.GetItemQualityColor(entry.quality or 1)
    icoBox.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if type(icoBox.SetBackdropBorderColor) == "function" then
      icoBox:SetBackdropBorderColor(qr or 0.6, qg or 0.5, qb or 0.3, 1)
    end
    itemHead.title:SetText(tostring(entry.name or ""))
    itemHead.title:SetTextColor(qr or 1, qg or 1, qb or 1)

    local sum = Requests:GetItemSummary(entry.id or entry.itemID, entry.name, entry.link)
    local metaParts = {}
    if availInfo and availInfo.totalAvail > 0 then
      metaParts[#metaParts + 1] = ns.L("reqAvailAlts", availInfo.totalAvail)
    elseif availInfo and (availInfo.warbandAvail or 0) > 0 then
      metaParts[#metaParts + 1] = "|cff6bc8ff" .. LSafe("reqWarbandOnly", "In Warband Bank (%d)", availInfo.warbandAvail) .. "|r"
    elseif availInfo and availInfo.anySoulboundOnly then
      metaParts[#metaParts + 1] = "|cffff7766" .. ns.L("reqSoulboundAlts") .. "|r"
    else
      metaParts[#metaParts + 1] = ns.L("reqOnlyOnSelf")
    end
    if sum.myQty > 0 then
      metaParts[#metaParts + 1] = "|cff5ce1ff" .. ns.L("reqAlreadyMine", sum.myQty) .. "|r"
    elseif sum.othersQty > 0 then
      metaParts[#metaParts + 1] = "|cff6ef282" .. ns.L("reqOthersCount", sum.othersQty) .. "|r"
    end
    itemHead.meta:SetText(table.concat(metaParts, " · "))
  end

  function ctrl:IsShown()
    return pop and pop:IsShown() == true and (not pop._paClosing)
  end

  function ctrl:SyncScale()
    if not pop or not host then return end
    local hostScale = (type(host.GetScale) == "function" and host:GetScale()) or 1
    if hostScale > 0 and type(pop.SetScale) == "function" then
      pop:SetScale(hostScale)
    end
  end

  function ctrl:Relocalize()
    if not self:IsShown() then return end
    if self.mode == "manager" then
      self:RefreshManager()
    elseif self.mode == "qty" and self.entry then
      local sum = Requests:GetItemSummary(self.entry.id or self.entry.itemID, self.entry.name, self.entry.link)
      self:OpenQuantityPicker(self.entry, self.availInfo, sum.myReq and sum.myReq.qty or nil, self.anchorNode)
    elseif self.mode == "menu" and self.entry then
      self:OpenRealmItemMenu(self.entry, self.anchorNode)
    end
  end

  function ctrl:Close(instant)
    if qtyBox.edit and qtyBox.edit.HasFocus and qtyBox.edit:HasFocus() then
      pcall(qtyBox.edit.ClearFocus, qtyBox.edit)
    end
    if type(pop.EnableKeyboard) == "function" and not inCombat() then
      pcall(pop.EnableKeyboard, pop, false)
    end
    catcher:Hide()
    if host and host[POPUP_KEY] == pop then
      host[POPUP_KEY] = nil
    end
    if hub._activePopup == ctrl then hub._activePopup = nil end
    self.mode = nil
    if pop and pop:IsShown() then
      if (not instant) and type(pop._animClose) == "function" then
        pop:_animClose(false)
      else
        if type(pop._animSnapHide) == "function" then pop:_animSnapHide() else pop:Hide() end
      end
    end
    if (not instant) and host and host:IsShown() and host[pfx .. "PadActive"] ~= false and ns.Compat and not inCombat() and ns.Compat.IsGamepadMode() and not (ns.Compat.ConsolePortActive and ns.Compat.ConsolePortActive()) then
      local target = (self.anchorNode and self.anchorNode:IsVisible()) and self.anchorNode or nil
      if not target and ns.Gamepad then
        local nodes = ns.Gamepad:CollectNodes(host)
        target = nodes[1]
      end
      if target and ns.Gamepad then ns.Gamepad:SelectNode(host, target) end
      if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
    end
  end

  function ctrl:CommitQty()
    if not self.entry then self:Close(); return end
    if qtyBox and qtyBox.edit and qtyBox:IsShown() then
      local digits = (qtyBox.edit:GetText() or ""):gsub("[^%d]", "")
      local parsed = tonumber(digits)
      if parsed and parsed > 0 then self.qty = parsed end
    end
    local qty = math.max(1, math.min(MAX_REQ_QTY, math.floor(tonumber(self.qty) or 1)))
    Requests:SetRequest(self.entry, qty)
    ns.Compat.PlaySound("done")
    if ns.Print then
      ns.Print(ns.L("reqSavedChat", self.entry.name or "", qty))
    end
    self:Close()
  end

  function ctrl:OpenQuantityPicker(entry, availInfo, existingQty, anchorNode)
    if inCombat() or type(entry) ~= "table" then return end
    local wasShown = self:IsShown()
    self.mode = "qty"
    self.entry = entry
    self.availInfo = availInfo or Requests:GetAltHoldersSummary(entry.id or entry.itemID, entry.name, entry.link)
    if anchorNode then self.anchorNode = anchorNode end

    itemHead:Show()
    menuBox:Hide()
    mgrBox:Hide()
    qtyBox:Show()

    populateItemHeader(entry, self.availInfo)

    -- Repaint step buttons to current theme
    for _, sb in ipairs(qtyBox.stepBtns) do
      paintBtn(sb, COLOR.rowBg, COLOR.rowBd, COLOR.cream, false)
    end
    local fs = fontScaleVal()
    local stepY = (fs > 1.2) and -36 or -30
    qtyBox.stepRow:ClearAllPoints()
    qtyBox.stepRow:SetPoint("TOPLEFT", 0, stepY)
    qtyBox.stepRow:SetPoint("TOPRIGHT", 0, stepY)

    local hParts = {}
    local classHex = (ns.Compat and ns.Compat.ClassColorHex) or function() return "f4ead5" end
    for i = 1, math.min(#(self.availInfo.holders or {}), 4) do
      local h = self.availInfo.holders[i]
      hParts[#hParts + 1] = "|cff" .. classHex(h.class) .. h.owner .. "|r x" .. tostring(h.total)
    end
    if #(self.availInfo.holders or {}) > 4 then
      hParts[#hParts + 1] = "+" .. tostring(#self.availInfo.holders - 4)
    end
    qtyBox.holdersLine:SetText(#hParts > 0 and table.concat(hParts, " · ") or ns.L("reqAvailAlts", self.availInfo.totalAvail or 0))

    local avail = math.max(1, tonumber(self.availInfo.totalAvail) or 1)
    local initQty = (tonumber(existingQty) and tonumber(existingQty) > 0) and math.floor(tonumber(existingQty)) or avail
    setQtyValue(initQty, false)

    local half = math.max(1, math.floor(avail / 2))
    local pSpecs = {
      { lbl = "1",   val = 1 },
      { lbl = "5",   val = 5 },
      { lbl = "10",  val = 10 },
      { lbl = "20",  val = 20 },
      { lbl = ns.L("reqPresetHalf"), val = half },
      { lbl = ns.L("reqPresetAll"),  val = avail },
    }
    for i, b in ipairs(qtyBox.presets) do
      local sp = pSpecs[i]
      b.label:SetText(sp.lbl)
      paintBtn(b, COLOR.rowBg, COLOR.rowBd, COLOR.cream, false)
      b._run = function()
        setQtyValue(sp.val, false)
        ns.Compat.PlaySound("click")
      end
      b:Show()
    end

    if tonumber(existingQty) and tonumber(existingQty) > 0 then
      cancelBtn.label:SetText(ns.L("reqRemoveBtn"))
      paintBtn(cancelBtn, { 0.30, 0.10, 0.09, 0.96 }, { 0.88, 0.32, 0.30, 1.0 }, { 1.0, 0.84, 0.82, 1.0 }, false)
      cancelBtn._run = function()
        local fullName = getPlayerInfo(ns)
        Requests:RemoveRequest(fullName, entry.id or entry.itemID, entry.name, entry.link)
        ns.Compat.PlaySound("click")
        ctrl:Close()
      end
    else
      cancelBtn.label:SetText(ns.L("reqCancelBtn"))
      paintBtn(cancelBtn, COLOR.rowBg, COLOR.rowBd, COLOR.cream, false)
      cancelBtn._run = function()
        ns.Compat.PlaySound("click")
        ctrl:Close()
      end
    end

    if ns.Compat and ns.Compat.ShouldShowGamepadHints and ns.Compat.ShouldShowGamepadHints() then
      local G = ns.Compat.KeyGlyph
      pop.hint:SetText(ns.L("reqHintQtyPad", G("PAD1", 15), G("PAD2", 15)))
      pop.hint:Show()
    else
      pop.hint:SetText(ns.L("reqHintQtyMKB"))
      pop.hint:Show()
    end

    placePopup(POP_W, (fs > 1.2) and 210 or 202, wasShown)
    if not (ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode()) and qtyBox.edit then
      qtyBox.edit:SetFocus()
      qtyBox.edit:HighlightText()
    elseif ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode() and not (ns.Compat.ConsolePortActive and ns.Compat.ConsolePortActive()) then
      if ns.Gamepad then ns.Gamepad:SelectNode(host, qtyBox.confirmBtn) end
    end
  end

  function ctrl:OpenRealmItemMenu(entry, anchorNode)
    if inCombat() or type(entry) ~= "table" then return end
    self.mode = "menu"
    self.entry = entry
    self.anchorNode = anchorNode
    local itemID = tonumber(entry.id or entry.itemID)
    local availInfo = Requests:GetAltHoldersSummary(itemID, entry.name, entry.link)
    self.availInfo = availInfo

    itemHead:Show()
    qtyBox:Hide()
    mgrBox:Hide()
    menuBox:Show()

    populateItemHeader(entry, availInfo)

    local sum = Requests:GetItemSummary(itemID, entry.name, entry.link)
    local fullName = getPlayerInfo(ns)
    local maxStack = 1
    if (entry.link or itemID) and ns.Compat and type(ns.Compat.GetItemInfo) == "function" then
      local _, _, _, _, _, _, _, ms = ns.Compat.GetItemInfo(entry.link or itemID)
      maxStack = tonumber(ms) or 1
    end

    local actions = {}
    if availInfo.totalAvail > 0 then
      if sum.myReq then
        actions[#actions + 1] = {
          text = "|cff5ce1ff" .. ns.L("reqMenuEdit", sum.myReq.qty) .. "|r",
          bg = { 0.08, 0.20, 0.28, 0.96 },
          bd = { 0.36, 0.88, 1.00, 1.0 },
          run = function()
            ns.Compat.PlaySound("click")
            ctrl:OpenQuantityPicker(entry, availInfo, sum.myReq.qty, anchorNode)
          end,
        }
        actions[#actions + 1] = {
          text = "|cffff8877" .. ns.L("reqMenuCancel") .. "|r",
          run = function()
            Requests:RemoveRequest(fullName, itemID, entry.name, entry.link)
            ns.Compat.PlaySound("click")
            ctrl:Close()
          end,
        }
      elseif availInfo.totalAvail == 1 and maxStack <= 1 then
        actions[#actions + 1] = {
          text = "|cff6ef282" .. ns.L("reqMenuRequestOne", fullName) .. "|r",
          bg = { 0.10, 0.24, 0.12, 0.96 },
          bd = { 0.36, 0.92, 0.42, 1.0 },
          run = function()
            Requests:SetRequest(entry, 1)
            ns.Compat.PlaySound("done")
            if ns.Print then ns.Print(ns.L("reqSavedChat", entry.name or "", 1)) end
            ctrl:Close()
          end,
        }
      else
        actions[#actions + 1] = {
          text = "|cff5ce1ff" .. ns.L("reqMenuRequestAmount", fullName) .. "|r",
          bg = { 0.08, 0.20, 0.28, 0.96 },
          bd = { 0.36, 0.88, 1.00, 1.0 },
          run = function()
            ns.Compat.PlaySound("click")
            ctrl:OpenQuantityPicker(entry, availInfo, nil, anchorNode)
          end,
        }
        actions[#actions + 1] = {
          text = "|cff6ef282" .. ns.L("reqMenuRequestAll", availInfo.totalAvail) .. "|r",
          bg = { 0.10, 0.24, 0.12, 0.96 },
          bd = { 0.36, 0.92, 0.42, 1.0 },
          run = function()
            Requests:SetRequest(entry, availInfo.totalAvail)
            ns.Compat.PlaySound("done")
            if ns.Print then ns.Print(ns.L("reqSavedChat", entry.name or "", availInfo.totalAvail)) end
            ctrl:Close()
          end,
        }
      end
    else
      local why
      if (availInfo.warbandAvail or 0) > 0 then
        why = LSafe("reqWarbandOnly", "In Warband Bank (%d)", availInfo.warbandAvail)
      elseif availInfo.anySoulboundOnly then
        why = ns.L("reqSoulboundAlts")
      else
        why = ns.L("reqOnlyOnSelf")
      end
      actions[#actions + 1] = {
        text = "|cff9e9484" .. why .. "|r",
        disabled = true,
      }
      if sum.myReq then
        actions[#actions + 1] = {
          text = "|cffff8877" .. ns.L("reqMenuCancel") .. "|r",
          run = function()
            Requests:RemoveRequest(fullName, itemID, entry.name, entry.link)
            ns.Compat.PlaySound("click")
            ctrl:Close()
          end,
        }
      end
    end

    if entry.link and (not (ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode())
        or (type(ChatEdit_GetActiveWindow) == "function" and ChatEdit_GetActiveWindow() ~= nil)) then
      actions[#actions + 1] = {
        text = ns.L("menuLinkChat"),
        run = function()
          local box = type(ChatEdit_GetActiveWindow) == "function" and ChatEdit_GetActiveWindow() or nil
          if box and type(box.Insert) == "function" then
            pcall(box.Insert, box, entry.link)
          elseif not (ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode()) and type(ChatEdit_InsertLink) == "function" then
            pcall(ChatEdit_InsertLink, entry.link)
          end
          ns.Compat.PlaySound("click")
          ctrl:Close()
        end,
      }
    end

    if not (ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode())
        and entry.link and type(DressUpItemLink) == "function" then
      local cid = nil
      if ns.Compat and type(ns.Compat.GetItemInfoInstant) == "function" then
        cid = select(6, ns.Compat.GetItemInfoInstant(entry.link))
      end
      if cid == 2 or cid == 4 then
        actions[#actions + 1] = {
          text = ns.L("menuDressUp"),
          run = function()
            pcall(DressUpItemLink, entry.link)
            ns.Compat.PlaySound("click")
            ctrl:Close()
          end,
        }
      end
    end

    local totalReqs = Requests:GetTotalCount()
    if totalReqs > 0 then
      actions[#actions + 1] = {
        text = "|cffffd200" .. ns.L("reqMenuManageAll", totalReqs) .. "|r",
        run = function()
          ns.Compat.PlaySound("click")
          ctrl:OpenManager(anchorNode)
        end,
      }
    end

    for i, b in ipairs(menuBox.btns) do
      local a = actions[i]
      if a then
        b.label:SetText(a.text)
        b._run = a.run
        paintBtn(b, a.bg or COLOR.rowBg, a.bd or COLOR.rowBd, COLOR.cream, a.disabled == true)
        b:Show()
      else
        b._run = nil
        b:Hide()
      end
    end

    local showPad = ns.Compat and ns.Compat.ShouldShowGamepadHints and ns.Compat.ShouldShowGamepadHints()
    if showPad then
      local G = ns.Compat.KeyGlyph
      pop.hint:SetText(ns.L("hintMenu", G("PAD1", 15), G("PAD2", 15)))
      pop.hint:Show()
    else
      pop.hint:Hide()
    end

    placePopup(POP_W, 60 + #actions * 30 + (showPad and 24 or 8), false)
  end

  function ctrl:RefreshManager()
    if GameTooltip and GameTooltip:IsShown() then GameTooltip:Hide() end
    local all = Requests:GetAll()
    local mine, others = {}, {}
    for _, r in ipairs(all) do
      if isSelfName(ns, r.requester) then
        mine[#mine + 1] = r
      else
        others[#others + 1] = r
      end
    end

    mgrBox.title:SetText(ns.L("reqMgrTitle"))
    mgrBox.tabMine.label:SetText(ns.L("reqMgrTabMine", #mine))
    mgrBox.tabOthers.label:SetText(ns.L("reqMgrTabOthers", #others))

    local isMine = (self.mgrTab == "mine")
    paintBtn(mgrBox.tabMine,
      isMine and (COLOR.hotBg or { 0.31, 0.18, 0.07, 0.96 }) or COLOR.rowBg,
      isMine and (COLOR.hotBd or { 0.90, 0.56, 0.14, 1.0 }) or COLOR.rowBd,
      isMine and COLOR.gold or COLOR.cream, false)
    paintBtn(mgrBox.tabOthers,
      (not isMine) and (COLOR.hotBg or { 0.31, 0.18, 0.07, 0.96 }) or COLOR.rowBg,
      (not isMine) and (COLOR.hotBd or { 0.90, 0.56, 0.14, 1.0 }) or COLOR.rowBd,
      (not isMine) and COLOR.gold or COLOR.cream, false)

    local list = isMine and mine or others
    local ful = (not isMine) and Requests:GetCurrentCharFulfillment() or nil
    -- Preload cached sources once per Manager render (instead of 6x per render!)
    local preSources = (isMine and #list > 0) and collectCachedSources(ns, nil) or nil
    local maxP = math.max(1, math.ceil(#list / MGR_PER_PAGE))
    self.mgrPage = math.max(1, math.min(maxP, self.mgrPage or 1))
    local startIdx = (self.mgrPage - 1) * MGR_PER_PAGE
    local classHex = (ns.Compat and ns.Compat.ClassColorHex) or function() return "f4ead5" end

    for i = 1, MGR_PER_PAGE do
      local row = mgrBox.rows[i]
      local req = list[startIdx + i]
      if req then
        row._req = req
        if type(row.SetBackdropColor) == "function" then
          row:SetBackdropColor(unpackFn(COLOR.rowBg or { 0.19, 0.14, 0.09, 0.96 }))
          row:SetBackdropBorderColor(unpackFn(COLOR.rowBd or { 0.42, 0.32, 0.18, 1.0 }))
        end
        row.ico:SetTexture(req.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local qr, qg, qb = ns.Compat.GetItemQualityColor(req.quality or 1)
        row.nameText:SetText(req.name or "")
        row.nameText:SetTextColor(qr or 1, qg or 1, qb or 1)
        row.qtyText:SetText("x" .. tostring(req.qty))

        if isMine then
          local av = Requests:GetAltHoldersSummary(req.itemID, req.name, req.link, preSources)
          local parts = {}
          for hi = 1, math.min(#av.holders, 3) do
            local h = av.holders[hi]
            parts[#parts + 1] = "|cff" .. classHex(h.class) .. h.owner .. "|r (" .. tostring(h.total) .. ")"
          end
          row.subText:SetText(#parts > 0 and table.concat(parts, ", ") or ns.L("reqMgrNoAltStock"))
        else
          local hex = classHex(req.requesterClass)
          local rk = requestItemKey(ns, req)
          local allowBareID = (rk == "" or not rk:find(":", 1, true)) and (req.itemID and req.itemID ~= PET_CAGE_ID)
          local allowName = (rk == "" or rk:sub(1, 2) == "n:" or rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
          local nl = allowName and lowerUTF8(ns, trimStr(req.name or "")) or ""
          local bagHave = (ful and rk ~= "" and ful.bagCountsByKey and ful.bagCountsByKey[rk])
            or (ful and allowBareID and ful.bagCountsByID and ful.bagCountsByID[req.itemID])
            or (ful and nl ~= "" and ful.bagCountsByName and ful.bagCountsByName[nl]) or 0
          local bankHave = (ful and rk ~= "" and ful.bankCountsByKey and ful.bankCountsByKey[rk])
            or (ful and allowBareID and ful.bankCountsByID and ful.bankCountsByID[req.itemID])
            or (ful and nl ~= "" and ful.bankCountsByName and ful.bankCountsByName[nl]) or 0
          local haveParts = {}
          if bagHave > 0 then haveParts[#haveParts + 1] = "|cff5ceb6b" .. tostring(bagHave) .. " " .. ns.L("srcBag") .. "|r" end
          if bankHave > 0 then haveParts[#haveParts + 1] = "|cff6bc8ff" .. tostring(bankHave) .. " " .. ns.L("srcBank") .. "|r" end
          local haveStr = #haveParts > 0 and (" · " .. table.concat(haveParts, ", ")) or ""
          row.subText:SetText(ns.L("reqMgrFor", "|cff" .. hex .. req.requester .. "|r") .. haveStr)
        end

        row.delBtn._run = function()
          Requests:RemoveByKey(req.key)
          ns.Compat.PlaySound("click")
          -- NotifyChanged already calls OnExternalChange -> RefreshManager & Panel:RequestRefresh
        end
        row:Show()
      else
        row._req = nil
        row:Hide()
      end
    end

    mgrBox.emptyText:SetText(isMine and ns.L("reqMgrEmptyMine") or ns.L("reqMgrEmptyOthers"))
    mgrBox.emptyText:SetShown(#list == 0)

    mgrFoot.prevBtn.label:SetText(ns.L("btnPrev"))
    mgrFoot.nextBtn.label:SetText(ns.L("btnNext"))
    paintBtn(mgrFoot.prevBtn, COLOR.rowBg, COLOR.rowBd, COLOR.cream, self.mgrPage <= 1)
    paintBtn(mgrFoot.nextBtn, COLOR.rowBg, COLOR.rowBd, COLOR.cream, self.mgrPage >= maxP)
    mgrFoot.prevBtn:SetShown(maxP > 1)
    mgrFoot.nextBtn:SetShown(maxP > 1)
    mgrFoot.pageLbl:SetText(string.format("%d/%d", self.mgrPage, maxP))
    mgrFoot.pageLbl:SetShown(maxP > 1)

    local armed = (self.clearArmedUntil or 0) > GetTime()
    mgrFoot.clearBtn:SetShown(isMine and #mine > 0)
    mgrFoot.clearBtn.label:SetText(armed and ns.L("reqMgrClearConfirm") or ns.L("reqMgrClearMine"))
    paintBtn(mgrFoot.clearBtn,
      armed and { 0.34, 0.10, 0.09, 0.98 } or COLOR.rowBg,
      armed and { 0.94, 0.32, 0.28, 1.0 } or COLOR.rowBd,
      armed and { 1.0, 0.85, 0.85, 1.0 } or COLOR.cream, false)

    local showPad = ns.Compat and ns.Compat.ShouldShowGamepadHints and ns.Compat.ShouldShowGamepadHints()
    if showPad then
      local G = ns.Compat.KeyGlyph
      if isMine then
        pop.hint:SetText(ns.L("reqMgrHintPad", G("PAD1", 15), G("PAD4", 15), G("PAD2", 15)))
      else
        pop.hint:SetText(LSafe("reqMgrHintOthersPad", "%s Remove   %s Close", G("PAD4", 15), G("PAD2", 15)))
      end
    else
      pop.hint:SetText(isMine and ns.L("reqMgrHintMineMKB") or ns.L("reqMgrHintOthersMKB"))
    end
    pop.hint:Show()

    -- Keep Gamepad focus locked cleanly inside the Manager popup when rows hide or tabs change!
    if self:IsShown() and ns.Compat and ns.Compat.IsGamepadMode and ns.Compat.IsGamepadMode()
        and not (ns.Compat.ConsolePortActive and ns.Compat.ConsolePortActive()) and ns.Gamepad then
      local okSync = type(ns.Gamepad.SyncSelection) == "function" and ns.Gamepad:SyncSelection()
      if not okSync then
        local nodes = ns.Gamepad:CollectNodes(host)
        if nodes[1] then ns.Gamepad:SelectNode(host, nodes[1]) end
      end
    end
  end

  function ctrl:OpenManager(anchorNode, preferTab)
    if inCombat() then return end
    local wasShown = self:IsShown()
    self.mode = "manager"
    self.anchorNode = anchorNode
    self.mgrPage = 1
    self.clearArmedUntil = 0

    if preferTab == "mine" or preferTab == "others" then
      self.mgrTab = preferTab
    else
      local ful = Requests:GetCurrentCharFulfillment()
      local all = Requests:GetAll()
      local myCount = 0
      for _, r in ipairs(all) do
        if isSelfName(ns, r.requester) then myCount = myCount + 1 end
      end
      if (ful.totalBagTypes > 0 or ful.totalBankTypes > 0) and myCount == 0 then
        self.mgrTab = "others"
      elseif myCount > 0 then
        self.mgrTab = "mine"
      else
        self.mgrTab = "others"
      end
    end

    itemHead:Hide()
    menuBox:Hide()
    qtyBox:Hide()
    mgrBox:Show()

    self:RefreshManager()
    placePopup(MGR_W, 358, wasShown)
  end

  -- Handle gamepad [Y] (PAD4) to quick-delete a selected request row in Requests Manager.
  function ctrl:HandlePadButton(key)
    if not self:IsShown() then return false end
    if key == "PAD2" then
      self:Close()
      ns.Compat.PlaySound("click")
      return true
    elseif key == "PAD4" and self.mode == "manager" then
      local sel = ns.Gamepad and ns.Gamepad.selectedNode
      if sel and sel._req and sel._req.key then
        Requests:RemoveByKey(sel._req.key)
        ns.Compat.PlaySound("click")
        return true
      end
    elseif key == "PADLSHOULDER" or key == "PADRSHOULDER" then
      if self.mode == "manager" then
        self.mgrTab = (self.mgrTab == "mine") and "others" or "mine"
        self.mgrPage = 1
        ns.Compat.PlaySound("click")
        self:RefreshManager()
        return true
      end
    end
    return false
  end

  function ctrl:OnExternalChange()
    if self:IsShown() and self.mode == "manager" then
      self:RefreshManager()
    end
  end

  return ctrl
end
