-- PadMail: Send Mail engine — direct WoW C Mail APIs for recipient, 12 live attachments,
-- gold/C.O.D. mode, batch category attach (non-bound only), and taint-free SendMail hook.
local _, ns = ...

local Send = {
  codMode = false, -- false = Send Money, true = C.O.D.
  moneyCopper = 0,
  pendingRecipient = nil,
  pendingSentAt = 0,
  _lastStagedAttachments = nil,
  _lastStagedClearedAt = 0,
  lastProfKey = nil,
  lastSource = nil,
  lastSourceRecipient = nil,
  _matchCache = nil,
  confirmSendUntil = 0,
  confirmSendKey = nil,
}
ns.Send = Send

local ATTACH_MAX = ATTACHMENTS_MAX_SEND or 12
local PENDING_SEND_TTL = 6.0

-- Hidden scanner tooltip for Classic/Forever soulbound vs Warbound/BoA/conjured detection (never touches GameTooltip).
local scanTip
local function ensureScanTip()
  if scanTip then return scanTip end
  scanTip = CreateFrame("GameTooltip", "PadMailScanTooltip", nil, "GameTooltipTemplate")
  scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
  return scanTip
end

local SOULBOUND_STRINGS = {}
local UNSENDABLE_STRINGS = {}
local WARBOUND_STRINGS = {}
local boundStringsReady = false
local function initBoundStrings()
  if boundStringsReady then return end
  boundStringsReady = true
  for _, g in ipairs({
    "ITEM_SOULBOUND",
    "ITEM_BIND_ON_PICKUP",
    "ITEM_BIND_QUEST",
    "ITEM_CONJURED",
  }) do
    local s = _G[g]
    if type(s) == "string" and s ~= "" then
      SOULBOUND_STRINGS[s] = true
    end
  end
  for _, g in ipairs({
    "ITEM_BIND_QUEST",
    "ITEM_CONJURED",
  }) do
    local s = _G[g]
    if type(s) == "string" and s ~= "" then
      UNSENDABLE_STRINGS[s] = true
    end
  end
  for _, g in ipairs({
    "ITEM_ACCOUNTBOUND",
    "ITEM_BNETACCOUNTBOUND",
    "ITEM_BIND_TO_ACCOUNT",
    "ITEM_BIND_TO_BNETACCOUNT",
    "ITEM_ACCOUNTBOUND_UNTIL_EQUIP",
    "ITEM_BIND_TO_ACCOUNT_UNTIL_EQUIP",
  }) do
    local s = _G[g]
    if type(s) == "string" and s ~= "" then
      WARBOUND_STRINGS[s] = true
    end
  end
end

local function isBagItemDamaged(bag, slot)
  local cur, mx
  if type(C_Container) == "table" and type(C_Container.GetContainerItemDurability) == "function" then
    cur, mx = C_Container.GetContainerItemDurability(bag, slot)
  elseif type(GetContainerItemDurability) == "function" then
    cur, mx = GetContainerItemDurability(bag, slot)
  end
  if not (ns.Compat.IsReadable(cur) and ns.Compat.IsReadable(mx)) then return false end
  return type(mx) == "number" and mx > 0 and type(cur) == "number" and cur < mx
end

local boundCache = {}
local boundCacheDirty = false

function Send:InvalidateBoundCache()
  boundCacheDirty = true
end

local function computeBagItemBound(bag, slot, isBoundFlag, bindType)
  if bindType == 4 then return true end
  if isBagItemDamaged(bag, slot) then return true end

  initBoundStrings()
  local tip = ensureScanTip()
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:ClearLines()
  local okTip = pcall(tip.SetBagItem, tip, bag, slot)
  local tipWarbound, tipSoulbound = false, false
  if okTip then
    local lines = tip:NumLines() or 0
    for i = 2, math.min(lines, 8) do
      local left = _G["PadMailScanTooltipTextLeft" .. i]
      local text = left and left:GetText()
      if ns.Compat.IsReadable(text) and type(text) == "string" then
        if UNSENDABLE_STRINGS[text] then return true end
        if WARBOUND_STRINGS[text] then tipWarbound = true end
        if SOULBOUND_STRINGS[text] then tipSoulbound = true end
      end
    end
  end

  if isBoundFlag == false then return false end
  if isBoundFlag == true and (bindType == 7 or bindType == 8) then return false end

  local loc = nil
  local hasWuE = type(C_Item) == "table" and type(C_Item.IsBoundToAccountUntilEquip) == "function"
  local needIsBound = (isBoundFlag == nil) and type(C_Item) == "table" and type(C_Item.IsBound) == "function"
  if (hasWuE or needIsBound) and type(ItemLocation) == "table" and type(ItemLocation.CreateFromBagAndSlot) == "function" then
    local okLoc, l = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if okLoc and l then loc = l end
  end
  -- Warbound-until-Equipped items are explicitly mailable to alts.
  if loc and hasWuE then
    local okW, isWuE = pcall(C_Item.IsBoundToAccountUntilEquip, loc)
    if okW and isWuE == true then return false end
  end

  if isBoundFlag == nil then
    if loc and needIsBound then
      local okB, bound = pcall(C_Item.IsBound, loc)
      if okB and bound == false then return false end
    elseif bindType == 0 then
      return false
    end
  end

  if tipWarbound then return false end
  if tipSoulbound then return true end

  if isBoundFlag == true then return true end
  if loc and needIsBound then
    local okB, bound = pcall(C_Item.IsBound, loc)
    if okB and bound == true then return true end
  end
  return false
end

local function isBagItemBound(bag, slot, isBoundFlag, bindType, itemLink)
  if bindType == 4 then return true end
  if isBagItemDamaged(bag, slot) then return true end

  if boundCacheDirty then
    for k in pairs(boundCache) do boundCache[k] = nil end
    boundCacheDirty = false
  end
  local key = (tonumber(bag) or 0) * 256 + (tonumber(slot) or 0)
  local cached = boundCache[key]
  if cached and cached.link == itemLink and cached.isBound == isBoundFlag and cached.bindType == bindType then
    return cached.bound
  end
  local res = computeBagItemBound(bag, slot, isBoundFlag, bindType)
  if itemLink ~= nil then
    if cached then
      cached.link = itemLink
      cached.isBound = isBoundFlag
      cached.bindType = bindType
      cached.bound = res
    else
      boundCache[key] = { link = itemLink, isBound = isBoundFlag, bindType = bindType, bound = res }
    end
  end
  return res
end

function Send:IsBagItemBound(bag, slot, isBoundFlag, bindType, itemLink)
  return isBagItemBound(bag, slot, isBoundFlag, bindType, itemLink)
end

function Send:GetAttachment(slot)
  if type(GetSendMailItem) ~= "function" then return nil end
  local name, itemID, texture, count, quality = GetSendMailItem(slot)
  local hasName = type(name) == "string" and name ~= ""
  local hasID = type(itemID) == "number" and itemID > 0
  local hasTex = (type(texture) == "number" and texture > 0) or (type(texture) == "string" and texture ~= "")
  if not (hasName or hasID or hasTex) then return nil end
  return {
    slot = slot,
    name = name or "",
    itemID = itemID,
    texture = texture,
    count = tonumber(count) or 1,
    quality = tonumber(quality) or 1,
  }
end

function Send:CountAttachments()
  local used = 0
  for i = 1, ATTACH_MAX do
    if self:GetAttachment(i) then used = used + 1 end
  end
  return used
end

function Send:FirstAttachmentName()
  for i = 1, ATTACH_MAX do
    local a = self:GetAttachment(i)
    if a and a.name ~= "" then
      return a.count > 1 and (a.name .. " (" .. a.count .. ")") or a.name
    end
  end
  return nil
end

function Send:GetPostage()
  local base = math.max(1, self:CountAttachments()) * 30
  if type(GetSendMailPrice) == "function" then
    local p = tonumber(GetSendMailPrice())
    if p and p > 0 then
      local staged = (type(GetSendMailMoney) == "function" and tonumber(GetSendMailMoney())) or 0
      if staged > 0 and p >= staged + base then
        p = p - staged
      end
      return p
    end
  end
  return base
end

local BLIZZ_SEND_EDITS = {
  "SendMailNameEditBox",
  "SendMailSubjectEditBox",
  "SendMailBodyEditBox",
  "SendMailMoneyGold",
  "SendMailMoneySilver",
  "SendMailMoneyCopper",
}

local function clearHiddenBlizzMailFocus()
  for _, name in ipairs(BLIZZ_SEND_EDITS) do
    local eb = _G[name]
    if type(eb) == "table" and type(eb.HasFocus) == "function" and eb:HasFocus() then
      pcall(eb.ClearFocus, eb)
    end
  end
end

function Send:HookHiddenBlizzEdits()
  self.hookedBlizzEdits = self.hookedBlizzEdits or {}
  for _, name in ipairs(BLIZZ_SEND_EDITS) do
    local eb = _G[name]
    if type(eb) == "table" and type(eb.HookScript) == "function" and not self.hookedBlizzEdits[name] then
      self.hookedBlizzEdits[name] = true
      eb:HookScript("OnEditFocusGained", function(selfEdit)
        if ns.Panel and ns.Panel.blizzardSuppressed and type(selfEdit.ClearFocus) == "function" then
          pcall(selfEdit.ClearFocus, selfEdit)
        end
      end)
    end
  end
end

function Send:FindEmptySlot()
  for i = 1, ATTACH_MAX do
    if not self:GetAttachment(i) then return i end
  end
  return nil
end

-- Ensures Blizzard's hidden SendMailFrame is shown (and MailFrame tab 2 is selected)
-- when on our Send tab so right-clicking items in bags attaches them instead of using them.
function Send:SyncHiddenSendFrame(active)
  if not active and type(SetSendMailShowing) == "function" then
    pcall(SetSendMailShowing, false)
  end
  if not (_G.MailFrame and _G.MailFrame:IsShown()) then return end
  self:HookHiddenBlizzEdits()
  if active then
    if _G.InboxFrame and _G.InboxFrame:IsShown() then _G.InboxFrame:Hide() end
    if _G.OpenMailFrame and _G.OpenMailFrame:IsShown() then _G.OpenMailFrame:Hide() end
    _G.MailFrame.selectedTab = 2
    if type(PanelTemplates_SetTab) == "function" then
      pcall(PanelTemplates_SetTab, _G.MailFrame, 2)
    end
    if _G.SendMailFrame and not _G.SendMailFrame:IsShown() then _G.SendMailFrame:Show() end
    if type(SetSendMailShowing) == "function" then
      pcall(SetSendMailShowing, true)
    end
    if ns.Panel and ns.Panel.blizzardSuppressed and ns.Panel.SuppressFrameMouse and _G.SendMailFrame then
      ns.Panel:SuppressFrameMouse(_G.SendMailFrame)
    end
    -- Clear Blizzard's hidden SendMail editboxes immediately so they never steal keyboard/pad focus!
    clearHiddenBlizzMailFocus()
  else
    _G.MailFrame.selectedTab = 1
    if type(PanelTemplates_SetTab) == "function" then
      pcall(PanelTemplates_SetTab, _G.MailFrame, 1)
    end
    if _G.SendMailFrame and _G.SendMailFrame:IsShown() then _G.SendMailFrame:Hide() end
    if _G.InboxFrame and not _G.InboxFrame:IsShown() then _G.InboxFrame:Show() end
  end
end

function Send:ClearAPIMoney()
  if type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, 0) end
  if type(SetSendMailCOD) == "function" then pcall(SetSendMailCOD, 0) end
end

function Send:ApplyMoneyToAPI()
  local amt = math.max(0, math.floor(tonumber(self.moneyCopper) or 0))
  self.moneyCopper = amt
  if self.codMode then
    if type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, 0) end
    if type(SetSendMailCOD) == "function" then pcall(SetSendMailCOD, amt) end
  else
    if type(SetSendMailCOD) == "function" then pcall(SetSendMailCOD, 0) end
    if type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, amt) end
  end
end

function Send:DisarmConfirm()
  self.confirmSendUntil = 0
  self.confirmSendKey = nil
end

function Send:IsConfirmArmed()
  return (self.confirmSendUntil or 0) > GetTime() and (self.moneyCopper or 0) > 0
end

function Send:ToggleCODMode()
  self.codMode = not self.codMode
  self:DisarmConfirm()
  ns.Compat.PlaySound("click")
end

-- Keeps moneyCopper purely in Lua state while editing (just like Blizzard's MailFrame,
-- SetSendMailMoney/SetSendMailCOD are applied right before SendMail in Submit).
-- Manual typing never clamps to current bag gold so switching to C.O.D. or editing across
-- Gold/Silver/Copper fields never rewrites the player's typed digits.
function Send:SetMoneyCopper(copper, silent, clampToBalance)
  local target = math.max(0, math.floor(tonumber(copper) or 0))
  if clampToBalance and not self.codMode then
    local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local maxSend = math.max(0, playerMoney - self:GetPostage())
    target = math.min(maxSend, target)
  end
  target = math.max(0, target)
  if target ~= self.moneyCopper then
    self:DisarmConfirm()
  end
  self.moneyCopper = target
  if not silent then ns.Compat.PlaySound("click") end
  return self.moneyCopper
end

function Send:AddGold(goldDelta)
  if goldDelta == 0 then
    self:SetMoneyCopper(0)
    return
  end
  local deltaCopper = goldDelta * 10000
  local nextAmt = math.max(0, (self.moneyCopper or 0) + deltaCopper)
  self:SetMoneyCopper(nextAmt, false, goldDelta > 0)
end

function Send:ClickSlot(slot)
  if type(ClickSendMailItemButton) ~= "function" then return end
  self:CancelRequestedJob()
  self:DisarmConfirm()
  local hasItem = self:GetAttachment(slot) ~= nil
  if hasItem and not (type(CursorHasItem) == "function" and CursorHasItem()) then
    pcall(ClickSendMailItemButton, slot, true)
  else
    pcall(ClickSendMailItemButton, slot)
  end
  if self:CountAttachments() == 0 then
    self._lastStagedAttachments = nil
    self._lastStagedClearedAt = 0
  end
  self:InvalidateBagSnapshot()
  ns.Compat.PlaySound("click")
end

function Send:InvalidateBagSnapshot()
  self._bagSnapshot = nil
  self._matchCache = nil
end

function Send:ResetSourceTracking()
  self.lastProfKey = nil
  self.lastSource = nil
  self.lastSourceRecipient = nil
  self._matchCache = nil
end

function Send:ClearAttachments()
  local cleared = 0
  self:CancelRequestedJob()
  self:DisarmConfirm()
  self:ResetSourceTracking()
  if type(ClickSendMailItemButton) == "function" then
    for i = 1, ATTACH_MAX do
      if self:GetAttachment(i) then
        pcall(ClickSendMailItemButton, i, true)
        cleared = cleared + 1
      end
    end
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  self._lastStagedAttachments = nil
  self._lastStagedClearedAt = 0
  self:InvalidateBagSnapshot()
  ns.Compat.PlaySound("click")
  return cleared
end

local function itemMatchesProfession(prof, classID, subClassID)
  if type(prof) ~= "table" then return false end
  if classID == 7 and type(prof.tradeSub) == "table" and prof.tradeSub[subClassID] then
    return true
  end
  if classID == 9 and prof.recipeSub and subClassID == prof.recipeSub then
    return true
  end
  if type(prof.itemClasses) == "table" and prof.itemClasses[classID] then
    return true
  end
  return false
end

------------------------------------------------------------------------
-- Built-in Lockboxes smart matcher + custom sending rule predicates
------------------------------------------------------------------------
-- Explicit item ID allowlist (all eras; explicit IDs instead of numeric ranges).
local LOCKBOX_IDS = {
  -- Lockboxes (Classic -> Retail)
  [4632] = true, [4633] = true, [4634] = true, [4636] = true, [4637] = true, [4638] = true,
  [5758] = true, [5759] = true, [5760] = true, [31952] = true, [43622] = true, [43624] = true,
  [45986] = true, [68729] = true, [88567] = true, [116920] = true, [121331] = true, [169475] = true,
  [179311] = true, [180522] = true, [180532] = true, [180533] = true,
  [186160] = true, -- Locked Artifact Case
  [186161] = true, [190954] = true, [191296] = true, [204307] = true, [220376] = true,
  [262432] = true, [264475] = true,
  -- Junkboxes
  [16882] = true, [16883] = true, [16884] = true, [16885] = true, [29569] = true,
  [43575] = true, [63349] = true, [88165] = true, [106895] = true,
}

-- Conservative localized name-stem fallback (only for classID 15 miscellaneous items not in the ID list).
local LOCKBOX_NAME_STEMS = {
  "lockbox", "junkbox", "strongbox",
  "skrzynk", -- plPL (skrzynka; avoids "skrzynia" chests)
  "schließkiste", "schliesskiste", "plunderkiste", -- deDE
  "coffre-fort", "coffre fort", "boîte de butin", "boite de butin", -- frFR
  "caja de seguridad", "caja fuerte", "caja de chatarra", -- esES
  "caixa de tralha", -- ptBR
  "scrigno", "cassaforte", "cassa di bottino", "cassa di sicurezza", -- itIT
  "сейф", "воровской ящик", -- ruRU
  "잠금 상자", "잡동사니 상자", "금고", -- koKR
  "锁箱", "垃圾箱", "上锁的箱子", -- zhCN
  "鎖箱", "垃圾箱", "上鎖的箱子", -- zhTW
}

local lockboxNameCache = {}
local function isLockboxItem(itemID, lowName, classID)
  if itemID and LOCKBOX_IDS[itemID] then return true end
  if classID ~= 15 then return false end
  local hasName = type(lowName) == "string" and lowName ~= ""
  local cached = (itemID and hasName) and lockboxNameCache[itemID] or nil
  if cached ~= nil then return cached end
  local hit = false
  if hasName then
    for i = 1, #LOCKBOX_NAME_STEMS do
      if lowName:find(LOCKBOX_NAME_STEMS[i], 1, true) then hit = true; break end
    end
  end
  if itemID and hasName then lockboxNameCache[itemID] = hit end
  return hit
end

function Send:IsLockboxItem(itemID, name, classID)
  return isLockboxItem(tonumber(itemID), type(name) == "string" and ns.Compat.LowerUTF8(name) or "", tonumber(classID) or 15)
end

local function buildItemContext(itemID, link, stackCount, bagQuality)
  local isBattlePet = (type(link) == "string" and link:find("|Hbattlepet:", 1, true) ~= nil) or (itemID == 82800)
  local infoName, _, infoQuality, _, _, _, _, _, _, infoIcon, _, classID, subClassID, bindType = ns.Compat.GetItemInfo(isBattlePet and itemID or (link or itemID))
  if classID == nil then
    local _, _, _, _, instIcon, instClassID, instSubClassID = ns.Compat.GetItemInfoInstant(link or itemID)
    if instClassID == nil and itemID then
      _, _, _, _, instIcon, instClassID, instSubClassID = ns.Compat.GetItemInfoInstant(itemID)
    end
    classID, subClassID = instClassID, instSubClassID
    if not infoIcon then infoIcon = instIcon end
  end
  local linkName = type(link) == "string" and link:match("%[(.-)%]") or nil
  local name = (isBattlePet and linkName and linkName ~= "" and linkName)
    or ((type(infoName) == "string" and infoName ~= "") and infoName)
    or linkName or ""
  if type(name) ~= "string" then name = "" end
  return {
    itemID = itemID,
    link = link,
    name = name,
    lowName = ns.Compat.LowerUTF8(name),
    stackCount = tonumber(stackCount) or 1,
    quality = infoQuality or bagQuality or 1,
    icon = (type(infoIcon) == "string" and infoIcon ~= "" and infoIcon) or (type(infoIcon) == "number" and infoIcon) or "Interface\\Icons\\INV_Misc_QuestionMark",
    classID = classID,
    subClassID = subClassID or 0,
    bindType = bindType,
  }
end

local function rulePredicate(rule)
  local kind = type(rule) == "table" and (rule.kind or rule.id) or nil
  if kind == "lockbox" or kind == "lockboxes" then
    return function(ctx) return isLockboxItem(ctx.itemID, ctx.lowName, ctx.classID) end
  elseif kind == "trade" then
    return function(ctx) return ctx.classID == 7 end
  elseif kind == "boe" then
    return function(ctx)
      return (ctx.classID == 2 or ctx.classID == 4) and (tonumber(ctx.quality) or 0) >= 2 and ctx.bindType == 2
    end
  elseif kind == "consumable" then
    return function(ctx) return ctx.classID == 0 end
  end
  local kws = type(rule) == "table" and rule.keywords or {}
  local classSet, hasClass = {}, false
  if type(rule) == "table" and type(rule.classes) == "table" then
    for _, c in ipairs(rule.classes) do
      local n = tonumber(c)
      if n then classSet[n] = true; hasClass = true end
    end
  end
  local minQ = type(rule) == "table" and (tonumber(rule.minQuality) or 0) or 0
  if #kws == 0 and not hasClass then return function() return false end end
  return function(ctx)
    if minQ > 0 and (tonumber(ctx.quality) or 0) < minQ then return false end
    if hasClass and not classSet[ctx.classID] then return false end
    if #kws > 0 then
      local low = ctx.lowName or ""
      local hit = false
      for i = 1, #kws do
        local kw = kws[i]
        if type(kw) == "string" and kw ~= "" and low:find(kw, 1, true) then hit = true; break end
      end
      if not hit then return false end
    end
    return true
  end
end

-- Builds or returns a cached snapshot of all sendable (non-locked, non-soulbound) bag items.
-- Invalidated on BAG_UPDATE_DELAYED, MAIL_SEND_INFO_UPDATE, and attachment changes.
function Send:GetBagSnapshot()
  if self._bagSnapshot then return self._bagSnapshot end
  local snap = {}
  local incomplete = false
  local maxBag = ns.Compat.GetMaxSendBagIndex()
  for bag = 0, maxBag do
    local numSlots = ns.Compat.GetBagNumSlots(bag)
    for slot = 1, numSlots do
      local itemID, link, count, locked, isBound, bagQuality = ns.Compat.GetBagItemInfo(bag, slot)
      if itemID and not locked then
        local ctx = buildItemContext(itemID, link, count, bagQuality)
        if ctx.classID == nil then
          incomplete = true
        elseif not isBagItemBound(bag, slot, isBound, ctx.bindType, link) then
          ctx.bag = bag
          ctx.slot = slot
          snap[#snap + 1] = ctx
        end
      end
    end
  end
  self._bagSnapshot = snap
  if incomplete and type(C_Timer) == "table" and type(C_Timer.After) == "function" and not self._incompleteRetryQueued then
    self._incompleteRetryQueued = true
    C_Timer.After(0.20, function()
      Send._incompleteRetryQueued = false
      Send:InvalidateBagSnapshot()
      if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.activeTab == "send" then
        ns.Panel:RequestRefresh()
      end
    end)
  end
  return snap
end

-- Scans cached sendable bag items. onMatch(bag, slot, ctx) returns true to stop early.
local function scanBagItems(predicate, onMatch)
  local snap = Send:GetBagSnapshot()
  for i = 1, #snap do
    local ctx = snap[i]
    if predicate(ctx) then
      if onMatch(ctx.bag, ctx.slot, ctx) then return true end
    end
  end
  return false
end

-- Returns matching mailable items (up to limit) and whether at least one more match exists.
function Send:GetRuleMatches(rule, limit)
  if type(rule) ~= "table" then return {}, false end
  limit = tonumber(limit) or ATTACH_MAX
  local pred = rulePredicate(rule)
  local matches = {}
  local capped = false
  scanBagItems(pred, function(_, _, ctx)
    if #matches >= limit then capped = true; return true end
    matches[#matches + 1] = ctx
    return false
  end)
  return matches, capped
end

function Send:HasRuleMatch(rule)
  if type(rule) ~= "table" then return false end
  local pred = rulePredicate(rule)
  return scanBagItems(pred, function() return true end)
end

-- True when some already-attached mail item matches the rule (for "already attached" feedback).
function Send:HasAttachedMatching(rule)
  if type(rule) ~= "table" then return false end
  local pred = rulePredicate(rule)
  for i = 1, ATTACH_MAX do
    local att = self:GetAttachment(i)
    if att and att.itemID then
      local ctx = buildItemContext(att.itemID, nil, att.count, att.quality)
      if (type(ctx.name) ~= "string" or ctx.name == "") and type(att.name) == "string" and att.name ~= "" then
        ctx.name = att.name
        ctx.lowName = ns.Compat.LowerUTF8(att.name)
      end
      if ctx.classID ~= nil and pred(ctx) then return true end
    end
  end
  return false
end

-- Short-lived cache for tooltips + editor previews (invalidated on any attach/clear).
function Send:GetRuleMatchSummary(rule, limit)
  if type(rule) ~= "table" then return {}, false end
  limit = tonumber(limit) or ATTACH_MAX
  local key = table.concat({
    tostring(rule.id or ""), tostring(rule.kind or ""),
    table.concat(rule.keywords or {}, ","), table.concat(rule.classes or {}, ","),
    tostring(rule.minQuality or 0), tostring(limit),
  }, "|")
  local hasClock = type(GetTime) == "function"
  local now = hasClock and GetTime() or 0
  self._matchCache = self._matchCache or {}
  local c = self._matchCache[key]
  if hasClock and c and (now - c.t) < 0.75 then return c.matches, c.capped end
  local matches, capped = self:GetRuleMatches(rule, limit)
  if hasClock then self._matchCache[key] = { t = now, matches = matches, capped = capped } end
  return matches, capped
end

-- Shared DRY helper to pick up (bag, slot) and click into freeSlot (or first empty send slot).
local function tryAttachBagSlot(self, bag, slot, freeSlot)
  if type(ClickSendMailItemButton) ~= "function" then return false end
  ns.Compat.PickupBagItem(bag, slot)
  local attached = false
  if type(CursorHasItem) ~= "function" or CursorHasItem() then
    if freeSlot then
      pcall(ClickSendMailItemButton, freeSlot)
      attached = (self:GetAttachment(freeSlot) ~= nil)
    else
      local before = self:CountAttachments()
      pcall(ClickSendMailItemButton)
      attached = (self:CountAttachments() > before)
    end
  end
  if type(ClearCursor) == "function" and type(CursorHasItem) == "function" and CursorHasItem() then
    pcall(ClearCursor)
  end
  return attached
end

local function clearIfSwitchingSource(self, source, nextRecipient, attachmentsBefore)
  if not (self.lastSource and self.lastSource ~= source and attachmentsBefore > 0) then
    return false
  end
  local prev = ns.Compat.LowerUTF8(self.lastSourceRecipient or "")
  local nextR = ns.Compat.LowerUTF8(nextRecipient or "")
  if prev ~= nextR then
    self:ClearAttachments()
    if ns.Panel and ns.Panel.subjAuto then ns.Panel:SetSendSubject("", false) end
    return true
  end
  return false
end

local function applyAutoSubject(self, preferredText, attachmentsBefore)
  if not (ns.Panel and ns.Panel.sendUI and ns.Panel.sendUI.subjEdit) then return end
  local curSubj = ns.Panel.sendUI.subjEdit:GetText() or ""
  if curSubj == "" or (ns.Panel.subjAuto and attachmentsBefore == 0) then
    local s = ns.TrimSendRuleText and ns.TrimSendRuleText(preferredText or "") or ""
    if s == "" then s = self:FirstAttachmentName() or "" end
    if s ~= "" and ns.Panel.SetSendSubject then ns.Panel:SetSendSubject(s, true) end
  end
end

-- Shared DRY bag scanner for Quick Attach rules and Profession Auto-Mail.
local function attachMatching(self, predicate, emptyMsg)
  if not ns.mailOpen then return 0, ns.L("chatNeedMailbox") end
  local used = self:CountAttachments()
  if used >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return 0, ns.L("sendSlotsFull")
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  local added = 0
  local nextSlot = 1
  local function findNextFreeSlot()
    while nextSlot <= ATTACH_MAX do
      local s = nextSlot
      nextSlot = nextSlot + 1
      if not self:GetAttachment(s) then return s end
    end
    return nil
  end

  scanBagItems(predicate, function(bag, slot)
    if used >= ATTACH_MAX then return true end
    local itemID, _, _, locked = ns.Compat.GetBagItemInfo(bag, slot)
    if not itemID or locked then return false end
    local freeSlot = findNextFreeSlot()
    if tryAttachBagSlot(self, bag, slot, freeSlot) then
      added = added + 1
      used = used + 1
    elseif not freeSlot then
      local after = self:CountAttachments()
      if after > used then
        added = added + (after - used)
        used = after
      end
    end
    return used >= ATTACH_MAX
  end)
  if added > 0 then
    self:InvalidateBagSnapshot()
    ns.Compat.PlaySound("click")
    return added, ns.L("sendAttachedMsg", added)
  end
  return 0, emptyMsg or ns.L("sendNothingAttach")
end

-- Runs a Quick Attach rule (built-in Lockboxes / categories or custom sending rule).
-- Handles recipient routing, safe source switching, attachments and Subject fill.
-- Returns added, feedbackMessage, isWarn.
function Send:RunSendRule(ruleOrId)
  if not ns.mailOpen then return 0, ns.L("chatNeedMailbox"), true end
  self:CancelRequestedJob()
  local rule = type(ruleOrId) == "table" and ruleOrId or ns.FindSendRule(ruleOrId)
  if type(rule) ~= "table" then return 0, ns.L("sendNothingAttach"), true end
  local label = rule.label or ""
  local route = ns.CopySendRoute(rule.route)
  local wantsRecipient = route.mode ~= "none"

  if self:CountAttachments() >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return 0, ns.L("sendSlotsFull"), true
  end
  if not self:HasRuleMatch(rule) then
    ns.Compat.PlaySound("warn")
    if self:HasAttachedMatching(rule) then
      return 0, ns.L("qaFbAlreadyAttached"), true
    end
    local emptyMsg = (rule.kind == "lockbox" or rule.id == "lockboxes") and ns.L("qaFbNoLockboxes") or ns.L("sendNothingAttach")
    return 0, emptyMsg, true
  end

  local routeRes = ns.ResolveSendRuleRecipient(route)
  local setsRecipient = wantsRecipient and routeRes.ok
  local source = "rule:" .. tostring(rule.id or "")
  local attachmentsBefore = self:CountAttachments()
  local cleared = wantsRecipient and clearIfSwitchingSource(self, source, routeRes.ok and routeRes.recipient or "", attachmentsBefore) or false

  local added, attachMsg = attachMatching(self, rulePredicate(rule), nil)
  if added <= 0 then
    self._matchCache = nil
    return 0, attachMsg or ns.L("sendNothingAttach"), true
  end

  if ns.Panel and ns.Panel.sendUI then
    if setsRecipient and ns.Panel.SetSendTo then
      ns.Panel:SetSendTo(routeRes.recipient, true)
    elseif wantsRecipient and not routeRes.ok and ns.Panel.toAuto and ns.Panel.SetSendTo then
      ns.Panel:SetSendTo("", false)
    end
    applyAutoSubject(self, rule.subject, attachmentsBefore)
  end

  self.lastSource = source
  self.lastSourceRecipient = setsRecipient and routeRes.recipient or nil
  self.lastProfKey = nil
  self._matchCache = nil

  local prefix = cleared and ns.L("qaFbClearedPrefix") or ""
  if route.mode == "none" then
    return added, prefix .. ns.L("qaFbAttachedOnly", added, label), false
  elseif not routeRes.ok then
    return added, prefix .. ns.L("qaFbUnresolvedAttached", routeRes.unresolved, added, label), true
  end
  return added, prefix .. ns.L("qaFbAttachedTo", added, label, routeRes.recipient), false
end

-- Profession tile click: auto-addresses + attaches profession materials, with safe source switching.
function Send:HasProfessionMatch(profKey)
  local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[profKey]
  if not prof then return false end
  return scanBagItems(function(ctx) return itemMatchesProfession(prof, ctx.classID, ctx.subClassID) end, function() return true end)
end

-- Returns added, feedbackMessage, isWarn.
function Send:RunProfessionTile(profKey)
  if not ns.mailOpen then return 0, ns.L("chatNeedMailbox"), true end
  self:CancelRequestedJob()
  local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[profKey]
  if not prof then return 0, ns.L("sendNothingAttach"), true end
  local pn = ns.L(prof.labelKey)
  local route = ns.ResolveProfessionRecipient(profKey)
  if not route.recipient then
    ns.Compat.PlaySound("warn")
    if route.isSelfOverride then
      return 0, ns.L("profBannerSelfOvr", route.overrideName or ""), true
    end
    return 0, ns.L("profNoAltMsg", pn), true
  end

  if self:CountAttachments() >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return 0, ns.L("sendSlotsFull"), true
  end
  local pred = function(ctx) return itemMatchesProfession(prof, ctx.classID, ctx.subClassID) end
  if not scanBagItems(pred, function() return true end) then
    ns.Compat.PlaySound("warn")
    return 0, ns.L("qaFbNoProfItems", pn, route.recipient), true
  end

  local source = "prof:" .. profKey
  local attachmentsBefore = self:CountAttachments()
  local cleared = clearIfSwitchingSource(self, source, route.recipient, attachmentsBefore)

  local added = attachMatching(self, pred, ns.L("profNoItemsMsg", pn))
  if added <= 0 then
    self._matchCache = nil
    return 0, ns.L("profNoItemsMsg", pn), true
  end

  if ns.Panel and ns.Panel.sendUI then
    if ns.Panel.SetSendTo then ns.Panel:SetSendTo(route.recipient, true) end
    applyAutoSubject(self, nil, attachmentsBefore)
  end

  self.lastSource = source
  self.lastSourceRecipient = route.recipient
  self.lastProfKey = profKey
  self._matchCache = nil
  local prefix = cleared and ns.L("qaFbClearedPrefix") or ""
  return added, prefix .. ns.L("profAttachedMsg", added, pn, route.recipient), false
end

function Send:AttachCategory(category)
  local labelKey = category == "trade" and "sendAttachTrade"
    or (category == "boe" and "sendAttachBoE" or "sendAttachConsum")
  return self:RunSendRule({
    id = category, kind = category, label = ns.L(labelKey), route = { mode = "none" }, subject = "",
  })
end

function Send:AttachBagSlot(bag, slot)
  if not ns.mailOpen or ns.Compat.InCombat() then return false end
  self:CancelRequestedJob()
  if self:CountAttachments() >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return false
  end
  local itemID, link, _, locked, isBound = ns.Compat.GetBagItemInfo(bag, slot)
  if not itemID or locked then
    return false
  end
  local bindType = nil
  if (link or itemID) and ns.Compat.GetItemInfo then
    bindType = select(14, ns.Compat.GetItemInfo(link or itemID))
  end
  if isBagItemBound(bag, slot, isBound, bindType, link) then
    ns.Compat.PlaySound("warn")
    if _G.UIErrorsFrame and type(_G.UIErrorsFrame.AddMessage) == "function" and type(_G.ERR_MAIL_BOUND_ITEM) == "string" then
      pcall(_G.UIErrorsFrame.AddMessage, _G.UIErrorsFrame, _G.ERR_MAIL_BOUND_ITEM, 1.0, 0.1, 0.1)
    end
    return false
  end
  if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.activeTab ~= "send" then
    ns.Panel:SelectTab("send")
  else
    self:SyncHiddenSendFrame(true)
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  local attached = tryAttachBagSlot(self, bag, slot, self:FindEmptySlot())
  if attached then
    self:InvalidateBagSnapshot()
    self:ResetSourceTracking()
    if ns.Panel and ns.Panel.sendUI and ns.Panel.sendUI.subjEdit and ns.Panel.sendUI.subjEdit:GetText() == "" then
      local first = self:FirstAttachmentName()
      if first then
        if ns.Panel.SetSendSubject then ns.Panel:SetSendSubject(first, true)
        else ns.Panel.sendUI.subjEdit:SetText(first) end
      end
    end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh()
    elseif ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
    ns.Compat.PlaySound("click")
  end
  return attached
end

function Send:CapturePendingAttachments()
  local list = {}
  for i = 1, ATTACH_MAX do
    local att = self:GetAttachment(i)
    if att then
      local link = type(GetSendMailItemLink) == "function" and GetSendMailItemLink(i) or nil
      local id = att.itemID or (type(link) == "string" and tonumber(link:match("item:(%d+)"))) or nil
      local infoName, _, infoQual, _, _, _, _, _, _, infoTex = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
      if (link or id) and ns.Compat and ns.Compat.GetItemInfo then
        infoName, _, infoQual, _, _, _, _, _, _, infoTex = ns.Compat.GetItemInfo(link or id)
      end
      list[#list + 1] = {
        id = id,
        itemID = id,
        name = (type(att.name) == "string" and att.name ~= "" and att.name) or infoName or (type(link) == "string" and link:match("%[(.-)%]")) or ("Item #" .. tostring(id or 0)),
        icon = att.texture or infoTex or "Interface\\Icons\\INV_Misc_QuestionMark",
        link = link,
        quality = tonumber(att.quality) or tonumber(infoQual) or 1,
        count = math.max(1, tonumber(att.count) or 1),
      }
    end
  end
  return list
end

function Send:IsPendingSendActive()
  if not self.pendingRecipient then return false end
  local sentAt = tonumber(self.pendingSentAt) or 0
  if sentAt > 0 and (GetTime() - sentAt) > PENDING_SEND_TTL then
    self.pendingRecipient = nil
    self.pendingAttachments = nil
    self.pendingSentAt = 0
    return false
  end
  return true
end

function Send:OnSendInfoUpdate()
  local cap = self:CapturePendingAttachments()
  if #cap > 0 then
    self._lastStagedAttachments = cap
    self._lastStagedClearedAt = 0
  elseif self._lastStagedAttachments and (self._lastStagedClearedAt or 0) == 0 then
    self._lastStagedClearedAt = GetTime()
  end
end

local mailErrorExact = nil
local mailErrorPatterns = nil

local function ensureMailErrorMatchers()
  if mailErrorExact then return end
  mailErrorExact = {}
  mailErrorPatterns = {}

  local function addErr(s)
    if type(s) ~= "string" or s == "" then return end
    if s:find("%", 1, true) then
      local pat = s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
      pat = pat:gsub("%%%%[0-9]*%%?%$?s", ".+"):gsub("%%%%[0-9]*%%?%$?d", "%%d+")
      mailErrorPatterns[#mailErrorPatterns + 1] = "^" .. pat .. "$"
    else
      mailErrorExact[s] = true
    end
  end

  for k, v in pairs(_G) do
    if type(k) == "string" and type(v) == "string" and k ~= "ERR_MAIL_SENT" and k:sub(1, 9) == "ERR_MAIL_" then
      addErr(v)
    end
  end
  for _, g in ipairs({
    "ERR_NOT_ENOUGH_MONEY",
    "ERR_PLAYER_NOT_FOUND",
    "ERR_INTERNAL_BAG_ERROR",
    "ERR_ITEM_NOT_FOUND",
    "ERR_ITEM_LOCKED",
    "ERR_CANT_SEND_WRAPPED_COD",
    "ERR_TOO_MUCH_GOLD",
    "ERR_RESTRICTED_ACCOUNT_TRIAL",
    "ERR_CHAT_PLAYER_NOT_FOUND_S",
  }) do
    addErr(_G[g])
  end
end

local function isMailSendError(msg)
  if not ns.Compat.IsReadable(msg) or type(msg) ~= "string" or msg == "" then return false end
  ensureMailErrorMatchers()
  if mailErrorExact[msg] then return true end
  for i = 1, #mailErrorPatterns do
    if msg:match(mailErrorPatterns[i]) then return true end
  end
  return false
end

function Send:Submit(recipient, subject, body)
  self:CancelRequestedJob()
  recipient = tostring(recipient or ""):match("^%s*(.-)%s*$"):gsub("%s+", " ")
  subject = tostring(subject or ""):match("^%s*(.-)%s*$")
  body = tostring(body or "")

  if recipient == "" then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendNeedRecipient")
  end

  if ns.IsSelfName(recipient) then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendSelfError")
  end

  local attCount = self:CountAttachments()
  if subject == "" then
    local goldFallback = self.moneyCopper > 0 and string.format("%dg %ds %dc",
      math.floor(self.moneyCopper / 10000), math.floor((self.moneyCopper % 10000) / 100), self.moneyCopper % 100) or nil
    subject = self:FirstAttachmentName() or goldFallback or "Mail"
  end

  if self.codMode and attCount == 0 then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendCodNeedItem")
  end

  if not self.codMode and (self.moneyCopper or 0) > 0 then
    local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    if (self.moneyCopper + self:GetPostage()) > playerMoney then
      self:DisarmConfirm()
      ns.Compat.PlaySound("warn")
      local err = (type(_G.ERR_NOT_ENOUGH_MONEY) == "string" and _G.ERR_NOT_ENOUGH_MONEY ~= "")
        and _G.ERR_NOT_ENOUGH_MONEY or "Not enough money."
      return false, err
    end
  end

  -- Double-press confirmation guard whenever sending money or setting C.O.D.
  if (self.moneyCopper or 0) > 0 then
    local now = GetTime()
    local key = ns.Compat.LowerUTF8(recipient) .. "|" .. tostring(self.moneyCopper) .. "|" .. tostring(self.codMode)
    if self.confirmSendKey ~= key or now >= (self.confirmSendUntil or 0) then
      self.confirmSendKey = key
      self.confirmSendUntil = now + 4.0
      ns.Compat.PlaySound("warn")
      ns.ScheduleOnce("send_confirm", 4.1, function()
        if Send.confirmSendUntil and GetTime() >= Send.confirmSendUntil then
          Send:DisarmConfirm()
          if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
        end
      end)
      return false, ns.L("sendConfirmSub", ns.Compat.FormatMoney(self.moneyCopper))
    end
  end
  self:DisarmConfirm()

  if type(SendMail) ~= "function" then return false, "SendMail API unavailable" end
  self:ApplyMoneyToAPI()
  self.pendingRecipient = recipient
  self.pendingSentAt = GetTime()
  self.pendingAttachments = self:CapturePendingAttachments()
  self._padMailSending = true
  local okCall, errCall = pcall(SendMail, recipient, subject, body)
  self._padMailSending = false
  if not okCall then
    self:OnSendFailed()
    ns.Compat.PlaySound("warn")
    return false, tostring(errCall or "SendMail failed")
  end
  ns.Compat.PlaySound("click")
  return true, ns.L("sendSending", recipient)
end

-- Note: never call ClearSendMail() from MAIL_SEND_SUCCESS! In WoW, ClearSendMail() fires
-- MAIL_SEND_SUCCESS synchronously and would recurse infinitely into a C stack overflow.
function Send:ResetState()
  self.moneyCopper = 0
  self.codMode = false
  self.pendingRecipient = nil
  self.pendingAttachments = nil
  self.pendingSentAt = 0
  self._lastStagedAttachments = nil
  self._lastStagedClearedAt = 0
  self:ClearAPIMoney()
  self:ResetSourceTracking()
  self:InvalidateBagSnapshot()
  self:DisarmConfirm()
end

function Send:OnSendSuccess()
  self:CancelRequestedJob()
  if self.pendingRecipient then
    ns.RecordRecentRecipient(self.pendingRecipient)
    if self.pendingAttachments and #self.pendingAttachments > 0 then
      if ns.RecordOptimisticAltMail then
        ns.RecordOptimisticAltMail(self.pendingRecipient, self.pendingAttachments)
      end
      if ns.Requests and ns.Requests.ConsumeSent then
        ns.Requests:ConsumeSent(self.pendingRecipient, self.pendingAttachments)
      end
    end
  end
  self:ResetState()
  clearHiddenBlizzMailFocus()
end

function Send:OnMailClosed()
  self:CancelRequestedJob()
  if type(SetSendMailShowing) == "function" then
    pcall(SetSendMailShowing, false)
  end
  self:InvalidateBoundCache()
  self:ResetState()
end

function Send:OnSendFailed()
  if not self.pendingRecipient then return end
  self.pendingRecipient = nil
  self.pendingAttachments = nil
  self.pendingSentAt = 0
  self._lastStagedAttachments = nil
  self._lastStagedClearedAt = 0
  self:ClearAPIMoney()
end

function Send:OnUIError(_, errMsg)
  if not self:IsPendingSendActive() then return end
  if not isMailSendError(errMsg) then return end
  self.pendingRecipient = nil
  self.pendingAttachments = nil
  self.pendingSentAt = 0
  self._lastStagedAttachments = nil
  self._lastStagedClearedAt = 0
  self:ClearAPIMoney()
  ns.Compat.PlaySound("warn")
  if ns.Panel then
    if ns.Panel.SetSendFeedback then ns.Panel:SetSendFeedback(ns.L("sendError", errMsg), true)
    else ns.Panel.sendFeedback = ns.L("sendError", errMsg) end
    if ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
  end
end

function Send:InstallHooks()
  if self.hooked then return end
  self.hooked = true
  if type(hooksecurefunc) == "function" and type(SendMail) == "function" then
    hooksecurefunc("SendMail", function(target)
      if not Send._padMailSending and type(target) == "string" and target ~= "" then
        Send.pendingRecipient = target
        Send.pendingSentAt = GetTime()
        local cap = Send:CapturePendingAttachments()
        if #cap == 0 and type(Send._lastStagedAttachments) == "table" and #Send._lastStagedAttachments > 0 then
          local clearedAt = tonumber(Send._lastStagedClearedAt) or 0
          if clearedAt == 0 or (GetTime() - clearedAt) <= 0.25 then
            cap = Send._lastStagedAttachments
          end
        end
        Send.pendingAttachments = cap
      end
    end)
  end
end

------------------------------------------------------------------------
-- Cross-Alt Requested Items Auto-Attach, Stack Split & Auto-Send
------------------------------------------------------------------------

local reqTicker = CreateFrame("Frame")
reqTicker:Hide()

function Send:IsSendingRequested()
  return self._reqJob ~= nil
end

function Send:CancelRequestedJob()
  self._reqJob = nil
  reqTicker:Hide()
end

local function canonicalKeyOf(itemID, name, link)
  if ns.Requests and ns.Requests.CanonicalItemKey then
    return ns.Requests:CanonicalItemKey(itemID, name, link)
  end
  local id = tonumber(itemID)
  if id and id > 0 then return tostring(id) end
  local low = ns.Compat.LowerUTF8(name or "")
  return low ~= "" and ("n:" .. low) or ""
end

local function requestKeyOf(r)
  if type(r) ~= "table" then return "" end
  if type(r.itemKey) == "string" and r.itemKey ~= "" then return r.itemKey end
  return canonicalKeyOf(r.itemID, r.name, r.link)
end

local function bagCtxMatchesRequest(ctx, r, rk, reqNameLow)
  local ck = ctx.canonicalKey
  if ck == nil then
    ck = canonicalKeyOf(ctx.itemID, ctx.name, ctx.link)
    ctx.canonicalKey = ck
  end
  if rk ~= "" and ck ~= "" then
    if rk == ck then return true end
    if rk:find(":", 1, true) or ck:find(":", 1, true) then
      if (rk:sub(1, 4) == "pet:" or rk:sub(1, 5) == "petn:")
          and (ck:sub(1, 4) == "pet:" or ck:sub(1, 5) == "petn:") then
        return reqNameLow ~= "" and ctx.lowName == reqNameLow
      end
      if rk:sub(1, 2) == "n:" or ck:sub(1, 2) == "n:" then
        return reqNameLow ~= "" and ctx.lowName == reqNameLow
      end
      return false
    end
  end
  local rid = tonumber(r.itemID)
  if rid and rid > 0 and rid ~= 82800 and ctx.itemID == rid then
    return true
  end
  return reqNameLow ~= "" and ctx.lowName == reqNameLow
end

local function slotMatchesExpectedKey(itemID, link, expectedID, expectedKey)
  if itemID ~= expectedID then return false end
  if type(expectedKey) ~= "string" or expectedKey == "" or type(link) ~= "string" then return true end
  local ck = canonicalKeyOf(itemID, nil, link)
  return ck == "" or ck == expectedKey
end

local function findEmptySlotInBag(bag, excludeMap)
  local free = ns.Compat.GetBagFreeSlots(bag)
  if (tonumber(free) or 0) <= 0 then return nil, nil end
  local n = ns.Compat.GetBagNumSlots(bag)
  for slot = 1, n do
    local key = bag .. ":" .. slot
    if not (excludeMap and excludeMap[key]) then
      local id = ns.Compat.GetBagItemInfo(bag, slot)
      if not id then return bag, slot end
    end
  end
  return nil, nil
end

-- Checks srcBag first (critical for Reagent/Herb/Specialty bags), then general-purpose bags (bagType == 0).
local function findEmptySlotForSplit(srcBag, excludeMap)
  if type(srcBag) == "number" then
    local b, s = findEmptySlotInBag(srcBag, excludeMap)
    if b then return b, s end
  end
  local maxBag = NUM_BAG_SLOTS or 4
  for bag = 0, maxBag do
    if bag ~= srcBag then
      local free, bagType = ns.Compat.GetBagFreeSlots(bag)
      if (tonumber(free) or 0) > 0 and (bagType == nil or bagType == 0) then
        local n = ns.Compat.GetBagNumSlots(bag)
        for slot = 1, n do
          local key = bag .. ":" .. slot
          if not (excludeMap and excludeMap[key]) then
            local id = ns.Compat.GetBagItemInfo(bag, slot)
            if not id then return bag, slot end
          end
        end
      end
    end
  end
  return nil, nil
end

local function anyBagSlotLocked()
  local maxBag = ns.Compat.GetMaxSendBagIndex()
  for bag = 0, maxBag do
    local n = ns.Compat.GetBagNumSlots(bag)
    for slot = 1, n do
      local itemID, _, _, locked = ns.Compat.GetBagItemInfo(bag, slot)
      if itemID and locked then return true end
    end
  end
  return false
end

local function resetSendMoneyForRequested(self)
  local sr = ns.Panel and ns.Panel.sendRight
  if sr then
    for _, ed in ipairs({ sr.goldEdit, sr.silverEdit, sr.copperEdit }) do
      if ed and type(ed.HasFocus) == "function" and ed:HasFocus() and type(ed.ClearFocus) == "function" then
        pcall(ed.ClearFocus, ed)
      end
    end
  end
  self.codMode = false
  self:SetMoneyCopper(0, true, false)
  if ns.Panel and ns.Panel.SyncMoneyInputs then
    ns.Panel.SyncMoneyInputs(true)
  end
end

-- Computes the exact next outgoing mail plan for requested items held in bags.
-- Picks the first requester (oldest request first) that has mailable bag stock.
function Send:BuildRequestedPlan(targetRequester)
  if not (ns.Requests and ns.Requests.GetAll) then return nil end
  local allReqs = ns.Requests:GetAll()
  if #allReqs == 0 then return nil end

  local snap = self:GetBagSnapshot()
  if #snap == 0 then return nil end

  local targetLow = type(targetRequester) == "string" and targetRequester ~= "" and ns.Compat.LowerUTF8(targetRequester) or nil
  local order = {}
  local byReq = {}
  for _, r in ipairs(allReqs) do
    if not ns.IsSelfName(r.requester) then
      local rl = ns.Compat.LowerUTF8(r.requester or "")
      local matchTarget = (not targetLow)
        or (ns.Requests and ns.Requests.NamesMatch and ns.Requests:NamesMatch(r.requester, targetRequester))
        or (rl == targetLow)
      if matchTarget then
        local g = byReq[rl]
        if not g then
          g = { requester = r.requester, class = r.requesterClass or "PRIEST", reqs = {} }
          byReq[rl] = g
          order[#order + 1] = g
        end
        g.reqs[#g.reqs + 1] = r
      end
    end
  end

  local readyGroups = {}
  for _, g in ipairs(order) do
    local hasAny = false
    for _, r in ipairs(g.reqs) do
      local rk = requestKeyOf(r)
      local nl = ns.Compat.LowerUTF8(r.name or "")
      for i = 1, #snap do
        if bagCtxMatchesRequest(snap[i], r, rk, nl) then
          hasAny = true
          break
        end
      end
      if hasAny then break end
    end
    if hasAny then readyGroups[#readyGroups + 1] = g end
  end

  if #readyGroups == 0 then return nil end

  local chosen = readyGroups[1]
  local usedSlots = {}
  local wholeSlots = {}
  local splits = {}
  local itemsSummary = {}
  local totalUnits = 0
  local hasOverflow = false

  for _, r in ipairs(chosen.reqs) do
    local rid = tonumber(r.itemID)
    local rk = requestKeyOf(r)
    local nl = ns.Compat.LowerUTF8(r.name or "")
    local need = math.max(1, math.floor(tonumber(r.qty) or 1))
    local plannedForItem = 0

    local cands = {}
    for i = 1, #snap do
      local ctx = snap[i]
      local sk = ctx.bag .. ":" .. ctx.slot
      if not usedSlots[sk] and bagCtxMatchesRequest(ctx, r, rk, nl) then
        cands[#cands + 1] = ctx
      end
    end

    while need > 0 and #cands > 0 do
      if (#wholeSlots + #splits) >= ATTACH_MAX then
        hasOverflow = true
        break
      end
      -- 1. Exact stack match first (zero split)
      local pickIdx = nil
      for ci = 1, #cands do
        if cands[ci].stackCount == need then pickIdx = ci; break end
      end
      if pickIdx then
        local c = table.remove(cands, pickIdx)
        usedSlots[c.bag .. ":" .. c.slot] = true
        wholeSlots[#wholeSlots + 1] = {
          bag = c.bag, slot = c.slot, itemID = c.itemID,
          canonicalKey = c.canonicalKey, count = c.stackCount, name = c.name,
        }
        plannedForItem = plannedForItem + c.stackCount
        need = 0
      else
        -- 2. Largest stack <= need (minimizes slots & splits)
        local bestLeIdx, bestLeCnt = nil, -1
        for ci = 1, #cands do
          local sc = cands[ci].stackCount
          if sc <= need and sc > bestLeCnt then
            bestLeCnt = sc
            bestLeIdx = ci
          end
        end
        if bestLeIdx then
          local c = table.remove(cands, bestLeIdx)
          usedSlots[c.bag .. ":" .. c.slot] = true
          wholeSlots[#wholeSlots + 1] = {
            bag = c.bag, slot = c.slot, itemID = c.itemID,
            canonicalKey = c.canonicalKey, count = c.stackCount, name = c.name,
          }
          plannedForItem = plannedForItem + c.stackCount
          need = need - c.stackCount
        else
          -- 3. Smallest stack > need -> single split!
          local bestGtIdx, bestGtCnt = nil, math.huge
          for ci = 1, #cands do
            local sc = cands[ci].stackCount
            if sc > need and sc < bestGtCnt then
              bestGtCnt = sc
              bestGtIdx = ci
            end
          end
          if bestGtIdx then
            local c = table.remove(cands, bestGtIdx)
            usedSlots[c.bag .. ":" .. c.slot] = true
            splits[#splits + 1] = {
              srcBag = c.bag, srcSlot = c.slot, itemID = c.itemID,
              canonicalKey = c.canonicalKey,
              splitCount = need, origCount = c.stackCount, name = c.name,
            }
            plannedForItem = plannedForItem + need
            need = 0
          else
            break
          end
        end
      end
    end

    if plannedForItem > 0 then
      totalUnits = totalUnits + plannedForItem
      itemsSummary[#itemsSummary + 1] = { name = r.name or "", qty = plannedForItem, requested = r.qty, itemID = rid }
    end
  end

  if #wholeSlots == 0 and #splits == 0 then return nil end

  return {
    requester = chosen.requester,
    class = chosen.class,
    wholeSlots = wholeSlots,
    splits = splits,
    itemsSummary = itemsSummary,
    totalUnits = totalUnits,
    slotCount = #wholeSlots + #splits,
    moreRequesters = math.max(0, #readyGroups - 1),
    hasOverflow = hasOverflow,
  }
end

local function abortRequestedJobWithFeedback(msg)
  Send:CancelRequestedJob()
  Send:InvalidateBagSnapshot()
  ns.Compat.PlaySound("warn")
  if ns.Panel then
    ns.Panel:SetSendFeedback(msg, true)
    ns.Panel:Refresh()
  end
end

local function finishRequestedJob(job)
  Send._reqJob = nil
  reqTicker:Hide()
  Send:InvalidateBagSnapshot()
  local count = Send:CountAttachments()
  if count <= 0 then
    if ns.Panel then
      ns.Panel:SetSendFeedback(ns.L("reqSendNone"), true)
      ns.Panel:Refresh()
    end
    return
  end
  if job.expectedSlots and count < job.expectedSlots then
    ns.Compat.PlaySound("warn")
    if ns.Panel then
      ns.Panel:SetSendFeedback(ns.L("reqSendStaged", job.requester), true)
      ns.Panel:Refresh()
    end
    return
  end
  resetSendMoneyForRequested(Send)
  local ok, msg = Send:Submit(job.requester, job.subject, "")
  if ns.Panel then
    ns.Panel:SetSendFeedback(msg or (ok and ns.L("sendSending", job.requester) or ns.L("reqSendStaged", job.requester)), not ok)
    ns.Panel:Refresh()
  end
end

function Send:ExecuteRequestedPlan(targetRequester)
  self:InvalidateBagSnapshot()
  local plan = self:BuildRequestedPlan(targetRequester)
  if not plan then
    local ful = ns.Requests and ns.Requests.GetCurrentCharFulfillment and ns.Requests:GetCurrentCharFulfillment(true) or nil
    if ful and (ful.totalBankTypes or 0) > 0 then
      ns.Compat.PlaySound("warn")
      return false, ns.L("reqSendInBankOnly", ful.totalBankTypes), true
    end
    ns.Compat.PlaySound("warn")
    return false, ns.L("reqSendNone"), true
  end

  local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
  if playerMoney < (math.max(1, plan.slotCount) * 30) then
    ns.Compat.PlaySound("warn")
    local err = (type(_G.ERR_NOT_ENOUGH_MONEY) == "string" and _G.ERR_NOT_ENOUGH_MONEY ~= "")
      and _G.ERR_NOT_ENOUGH_MONEY or "Not enough money."
    return false, err, true
  end

  -- Pre-check N distinct free slots for N splits (attaching a split keeps its temp slot locked until SendMail).
  if #plan.splits > 0 then
    local simulated = {}
    for _, sp in ipairs(plan.splits) do
      local eb, es = findEmptySlotForSplit(sp.srcBag, simulated)
      if not eb then
        ns.Compat.PlaySound("warn")
        return false, ns.L("reqSplitNeedFreeSlot", #plan.splits), true
      end
      simulated[eb .. ":" .. es] = true
    end
  end

  if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.activeTab ~= "send" then
    ns.Panel:SelectTab("send")
  else
    self:SyncHiddenSendFrame(true)
  end

  resetSendMoneyForRequested(self)

  local subject = (#plan.itemsSummary == 1 and plan.itemsSummary[1].name ~= "")
    and plan.itemsSummary[1].name or ns.L("reqMailSubject")

  if ns.Panel then
    if ns.Panel.SetSendTo then ns.Panel:SetSendTo(plan.requester, true) end
    if ns.Panel.SetSendSubject then ns.Panel:SetSendSubject(subject, true) end
    if ns.Panel.sendUI and ns.Panel.sendUI.bodyEdit then ns.Panel.sendUI.bodyEdit:SetText("") end
  end

  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  local attached = 0
  for _, ws in ipairs(plan.wholeSlots) do
    local freeSlot = self:FindEmptySlot()
    if not (freeSlot and tryAttachBagSlot(self, ws.bag, ws.slot, freeSlot)) then
      self:InvalidateBagSnapshot()
      ns.Compat.PlaySound("warn")
      local msg = attached > 0 and ns.L("reqSendStaged", plan.requester) or ns.L("reqSendNone")
      return false, msg, true
    end
    attached = attached + 1
  end
  self:InvalidateBagSnapshot()

  if #plan.splits == 0 then
    if attached <= 0 or attached < plan.slotCount then
      ns.Compat.PlaySound("warn")
      return false, attached > 0 and ns.L("reqSendStaged", plan.requester) or ns.L("reqSendNone"), true
    end
    local ok, msg = self:Submit(plan.requester, subject, "")
    return ok, msg, not ok
  end

  -- Async split & attach runner (deferred first tick so synchronous UI feedback isn't clobbered), then auto-send!
  self._reqJob = {
    phase = "split",
    requester = plan.requester,
    subject = subject,
    splits = plan.splits,
    splitIdx = 1,
    attached = attached,
    expectedSlots = plan.slotCount,
    reservedSlots = {},
    waitingSplit = nil,
    lockWaitSince = nil,
    nextAt = GetTime() + 0.02,
  }
  reqTicker:Show()
  return true, ns.L("reqSendSplitting", plan.requester), false
end

local function stepRequestedJob()
  local job = Send._reqJob
  if not job then reqTicker:Hide(); return end
  if not ns.mailOpen or ns.Compat.InCombat() then
    local wasCombat = ns.Compat.InCombat()
    Send:CancelRequestedJob()
    if wasCombat and ns.Panel then
      ns.Panel:SetSendFeedback(ns.L("chatCombatBlocked"), true)
      ns.Panel:Refresh()
    end
    return
  end
  local now = GetTime()
  if now < (job.nextAt or 0) then return end

  if job.phase == "clear_wait" then
    local elapsed = now - (job.startedAt or now)
    if Send:CountAttachments() > 0 then
      if elapsed > 1.8 then
        abortRequestedJobWithFeedback(ns.L("reqSendSplitTimeout"))
        return
      end
      job.nextAt = now + 0.08
      return
    end
    if anyBagSlotLocked() and elapsed < 0.8 then
      job.nextAt = now + 0.06
      return
    end
    Send._reqJob = nil
    reqTicker:Hide()
    local ok, msg, warn = Send:ExecuteRequestedPlan(job.targetRequester)
    if ns.Panel then
      ns.Panel:SetSendFeedback(msg, warn or (not ok))
      ns.Panel:Refresh()
    end
    return
  end

  if job.waitingSplit then
    local w = job.waitingSplit
    local id, link, cnt, locked = ns.Compat.GetBagItemInfo(w.bag, w.slot)
    if slotMatchesExpectedKey(id, link, w.itemID, w.canonicalKey) and cnt == w.count and not locked then
      job.waitingSplit = nil
      local attached = tryAttachBagSlot(Send, w.bag, w.slot, Send:FindEmptySlot())
      if not attached then
        abortRequestedJobWithFeedback(ns.L("reqSendStaged", job.requester))
        return
      end
      job.attached = (job.attached or 0) + 1
      job.nextAt = now + 0.08
      return
    elseif (now - w.at) > 1.8 then
      job.waitingSplit = nil
      abortRequestedJobWithFeedback(ns.L("reqSendSplitTimeout"))
      return
    end
    job.nextAt = now + 0.08
    return
  end

  if job.splitIdx <= #job.splits then
    local sp = job.splits[job.splitIdx]
    local id, link, cnt, locked = ns.Compat.GetBagItemInfo(sp.srcBag, sp.srcSlot)
    if locked then
      job.lockWaitSince = job.lockWaitSince or now
      if (now - job.lockWaitSince) > 1.8 then
        abortRequestedJobWithFeedback(ns.L("reqSendSplitTimeout"))
        return
      end
      job.nextAt = now + 0.08
      return
    end
    job.lockWaitSince = nil

    local keyOk = slotMatchesExpectedKey(id, link, sp.itemID, sp.canonicalKey)
    local curCnt = tonumber(cnt) or 0
    if not id or not keyOk or curCnt < sp.splitCount then
      abortRequestedJobWithFeedback(Send:CountAttachments() > 0 and ns.L("reqSendStaged", job.requester) or ns.L("reqSendNone"))
      return
    end
    if curCnt == sp.splitCount then
      if not tryAttachBagSlot(Send, sp.srcBag, sp.srcSlot, Send:FindEmptySlot()) then
        abortRequestedJobWithFeedback(ns.L("reqSendStaged", job.requester))
        return
      end
      job.attached = (job.attached or 0) + 1
      job.splitIdx = job.splitIdx + 1
      job.nextAt = now + 0.08
      return
    end

    local eBag, eSlot = findEmptySlotForSplit(sp.srcBag, job.reservedSlots)
    if not eBag then
      abortRequestedJobWithFeedback(ns.L("reqSplitNeedFreeSlot", #job.splits))
      return
    end
    job.reservedSlots[eBag .. ":" .. eSlot] = true
    if type(ClearCursor) == "function" then pcall(ClearCursor) end
    ns.Compat.SplitBagItem(sp.srcBag, sp.srcSlot, sp.splitCount)
    if type(CursorHasItem) == "function" and not CursorHasItem() then
      abortRequestedJobWithFeedback(ns.L("reqSendSplitTimeout"))
      return
    end
    ns.Compat.PickupBagItem(eBag, eSlot)
    if type(ClearCursor) == "function" then pcall(ClearCursor) end
    job.waitingSplit = {
      bag = eBag, slot = eSlot, itemID = sp.itemID,
      canonicalKey = sp.canonicalKey, count = sp.splitCount, at = now,
    }
    job.splitIdx = job.splitIdx + 1
    job.nextAt = now + 0.12
    return
  end

  finishRequestedJob(job)
end

reqTicker:SetScript("OnUpdate", function()
  if Send._reqJob then stepRequestedJob() else reqTicker:Hide() end
end)

function Send:RunSendRequested(targetRequester)
  if not ns.mailOpen then return false, ns.L("chatNeedMailbox"), true end
  if ns.Compat.InCombat() then return false, ns.L("chatCombatBlocked"), true end
  if self._reqJob or self:IsPendingSendActive() then return false, ns.L("reqSendBusy"), true end

  -- If items are already staged in Send slots, detach & wait for bag slots to unlock BEFORE building the plan!
  if self:CountAttachments() > 0 then
    if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.activeTab ~= "send" then
      ns.Panel:SelectTab("send")
    else
      self:SyncHiddenSendFrame(true)
    end
    resetSendMoneyForRequested(self)
    self:ClearAttachments()
    local now = GetTime()
    self._reqJob = {
      phase = "clear_wait",
      targetRequester = targetRequester,
      startedAt = now,
      nextAt = now + 0.08,
    }
    reqTicker:Show()
    return true, ns.L("reqSendBusy"), false
  end

  return self:ExecuteRequestedPlan(targetRequester)
end
