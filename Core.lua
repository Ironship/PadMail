-- PadMail: SavedVariables, defaults, alt/contact persistence, events, and slash commands.
local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = (type(C_AddOns) == "table" and type(C_AddOns.GetAddOnMetadata) == "function" and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
  or (type(GetAddOnMetadata) == "function" and GetAddOnMetadata(ADDON, "Version"))
  or "0.6.19"

local DEFAULTS = {
  enabled = true,
  replaceBlizzard = true,   -- single unified PadMail window replacing Blizzard's MailFrame (taint-free)
  language = "auto",        -- "auto" | "enUS" | "plPL" | ...
  autoOpen = true,          -- show mailbox window on MAIL_SHOW
  autoOpenBags = true,      -- automatically open bags when opening mailbox

  -- Collection & safety
  expiringDays = 3,         -- 1..29 days threshold for Take Expiring & warning badge
  warnExpiring = true,      -- highlight + chat warning when opening mailbox with expiring mail
  keepFreeSlots = 0,        -- 0..16 bag slots reserved when looting items
  moneyWhenFull = true,     -- still loot gold even when bag reserve is reached
  autoCollectMoney = false, -- auto-run Take Only Money on MAIL_SHOW
  autoRefresh = true,       -- auto-call CheckInbox when totalItems > numItems
  skipUnreadClean = true,   -- Clean Empty Mail protects unread letters
  lootInterval = 0.25,      -- 0.15..0.60 seconds between mail actions
  printSummary = true,      -- print collection summary to chat
  playSound = true,         -- play audio cue on finish / bag limit
  overrideProfessionMails = false, -- when true, use custom per-profession recipients instead of highest-skill alt

  -- Gamepad
  alwaysShowHints = false,  -- show gamepad button hints in MKB mode too

  -- Appearance
  panelScale = 100,         -- 75..135 (%)
  fontScale = 100,          -- 75..150 (%) text-only size, independent of panelScale
  theme = "classic",        -- "classic" | "modern" | "transparent" | "midnight"
  panelAlpha = 95,          -- 15..100 (%)
  uiAnimations = "subtle",  -- "off" | "subtle" | "full"

  -- Persistent state (preserved on ResetDefaults)
  window = nil,             -- standalone settings window saved position
  panelPos = nil,           -- free dock saved position
  alts = {},                -- [realmKey][charName] = { class, level, lastSeen, profs = { [profKey] = rank } }
  recent = {},              -- [realmKey] = { name1, name2, ... }
  favorites = {},           -- [realmKey] = { [name] = true }
  contacts = {},            -- [realmKey] = { [name] = { manual = true/nil, note = "...", class, level } }
  met = {},                 -- [realmKey][charName] = { class, level, lastSeen, where = "party"|"raid" }
  profOverrides = {},       -- [realmKey] = { [profKey] = "Recipient Name" }
  inboxCache = {},          -- [realmKey][charName] = { class, lastSeen, items = { ... } }
  sendRules = {},           -- [realmKey] = { lockboxes = { route, subject }, custom = { ... }, nextId }
  itemRequests = { rev = 0, updatedAt = 0, realms = {} },
}

ns.DEFAULTS = DEFAULTS

local function copyTable(src)
  local out = {}
  for k, v in pairs(src) do
    out[k] = type(v) == "table" and copyTable(v) or v
  end
  return out
end

local function ensureDB()
  if ns.db and ns.db == PadMailDB then return end
  if type(PadMailDB) ~= "table" then PadMailDB = {} end
  for k, v in pairs(DEFAULTS) do
    if PadMailDB[k] == nil then
      PadMailDB[k] = type(v) == "table" and copyTable(v) or v
    end
  end
  if type(PadMailDB.alts) ~= "table" then PadMailDB.alts = {} end
  if type(PadMailDB.recent) ~= "table" then PadMailDB.recent = {} end
  if type(PadMailDB.favorites) ~= "table" then PadMailDB.favorites = {} end
  if type(PadMailDB.contacts) ~= "table" then PadMailDB.contacts = {} end
  if type(PadMailDB.met) ~= "table" then PadMailDB.met = {} end
  if type(PadMailDB.profOverrides) ~= "table" then PadMailDB.profOverrides = {} end
  if type(PadMailDB.inboxCache) ~= "table" then PadMailDB.inboxCache = {} end
  if type(PadMailDB.sendRules) ~= "table" then PadMailDB.sendRules = {} end
  PadMailDB._padDiag = nil
  ns.db = PadMailDB
  if ns.Requests and ns.Requests.Register then
    ns.Requests:Register(PadMailDB, function()
      if ns.Panel then
        if ns.Panel.reqUI and ns.Panel.reqUI.OnExternalChange then ns.Panel.reqUI:OnExternalChange() end
        if ns.Panel.frame and ns.Panel.frame:IsShown() then ns.Panel:RequestRefresh() end
      end
    end)
  end
end

function ns.Print(msg)
  if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    DEFAULT_CHAT_FRAME:AddMessage(ns.L("chatPrefix") .. tostring(msg))
  end
end

-- Shared debounced one-shot timer (used for auto-disarming double-confirm buttons cleanly).
local scheduleGen = {}
function ns.ScheduleOnce(tag, delay, fn)
  local gen = (scheduleGen[tag] or 0) + 1
  scheduleGen[tag] = gen
  if type(fn) ~= "function" then return end
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    C_Timer.After(delay, function()
      if scheduleGen[tag] == gen then fn() end
    end)
  end
end

function ns.IsSelfName(name)
  if type(name) ~= "string" or name == "" then return false end
  local low = ns.Compat.LowerUTF8(name:match("^%s*(.-)%s*$") or name)
  if low == "" then return false end
  local player, playerFirst = ns.Compat.GetPlayerName()
  if not player then return false end
  local playerLow = ns.Compat.LowerUTF8(player)
  if low == playerLow then return true end
  if playerFirst and player ~= playerFirst and low == ns.Compat.LowerUTF8(playerFirst) then return true end
  local dashPos = low:find("-", 1, true)
  if dashPos and not ns.Compat.HasRegionalUniqueNames() then
    local base = low:sub(1, dashPos - 1)
    local suffix = low:sub(dashPos + 1)
    if base == playerLow then
      local realm = type(GetRealmName) == "function" and GetRealmName() or nil
      local normRealm = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
      if (realm and suffix == ns.Compat.LowerUTF8(realm))
        or (normRealm and suffix == ns.Compat.LowerUTF8(normRealm)) then
        return true
      end
    end
  end
  return false
end

function ns.RealmKey()
  local realm = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
  if type(realm) ~= "string" or realm == "" then
    realm = type(GetRealmName) == "function" and GetRealmName() or nil
  end
  if type(realm) ~= "string" or realm == "" then
    if ns.Compat and ns.Compat.HasRegionalUniqueNames and ns.Compat.HasRegionalUniqueNames() then
      local region = type(GetCurrentRegionName) == "function" and GetCurrentRegionName() or ""
      local ruleset = ns.Compat.GetRegionalRuleset()
      realm = (type(region) == "string" and region ~= "") and (region .. "-" .. ruleset) or ruleset
    else
      realm = "Default"
    end
  end
  local faction = (type(UnitFactionGroup) == "function" and UnitFactionGroup("player")) or "Neutral"
  return tostring(realm) .. ":" .. tostring(faction)
end

local function migrateLegacyContacts(key, fullName, firstName)
  if not ns.db then return end
  local faction = (type(UnitFactionGroup) == "function" and UnitFactionGroup("player")) or "Neutral"
  local legacyKey = ":" .. tostring(faction)
  local regional = ns.Compat and ns.Compat.HasRegionalUniqueNames and ns.Compat.HasRegionalUniqueNames() or false
  local sep = ns.Compat and ns.Compat.NameSurnameSeparator and ns.Compat.NameSurnameSeparator() or " "

  local function isValidMigratedName(n)
    if type(n) ~= "string" or n == "" then return false end
    -- On Forever (two-word names), drop old truncated single-word entries from the legacy empty-realm bucket.
    if regional and not n:find(sep, 1, true) then return false end
    return true
  end

  if legacyKey ~= key then
    local oldAlts = ns.db.alts[legacyKey]
    if type(oldAlts) == "table" then
      ns.db.alts[key] = ns.db.alts[key] or {}
      for altName, info in pairs(oldAlts) do
        if isValidMigratedName(altName) and not ns.db.alts[key][altName] then
          ns.db.alts[key][altName] = info
        end
      end
      ns.db.alts[legacyKey] = nil
    end
    local oldRecent = ns.db.recent[legacyKey]
    if type(oldRecent) == "table" then
      ns.db.recent[key] = ns.db.recent[key] or {}
      local existing = {}
      for _, n in ipairs(ns.db.recent[key]) do existing[ns.Compat.LowerUTF8(n)] = true end
      for _, n in ipairs(oldRecent) do
        local nLow = ns.Compat.LowerUTF8(n)
        if isValidMigratedName(n) and not existing[nLow] then
          existing[nLow] = true
          ns.db.recent[key][#ns.db.recent[key] + 1] = n
        end
      end
      ns.db.recent[legacyKey] = nil
    end
    local oldFavs = ns.db.favorites[legacyKey]
    if type(oldFavs) == "table" then
      ns.db.favorites[key] = ns.db.favorites[key] or {}
      for favName, val in pairs(oldFavs) do
        if val and isValidMigratedName(favName) then
          ns.db.favorites[key][favName] = true
        end
      end
      ns.db.favorites[legacyKey] = nil
    end
  end

  -- Clean up any truncated single-word stub matching this character's first name.
  if fullName and firstName and fullName ~= firstName then
    if type(ns.db.alts[key]) == "table" and ns.db.alts[key][firstName] then
      ns.db.alts[key][firstName] = nil
    end
    if type(ns.db.favorites[key]) == "table" and ns.db.favorites[key][firstName] then
      ns.db.favorites[key][firstName] = nil
      ns.db.favorites[key][fullName] = true
    end
    local rec = ns.db.recent[key]
    if type(rec) == "table" then
      local firstLow = ns.Compat.LowerUTF8(firstName)
      for i = #rec, 1, -1 do
        if type(rec[i]) == "string" and ns.Compat.LowerUTF8(rec[i]) == firstLow then
          table.remove(rec, i)
        end
      end
    end
  end
end

function ns.RecordCurrentCharacter(overrideLevel)
  if not ns.db then return end
  local name, firstName = ns.Compat.GetPlayerName()
  if type(name) ~= "string" or name == "" then return end
  local classToken, level = ns.Compat.GetUnitClassAndLevel("player")
  local ovrLvl = tonumber(overrideLevel)
  if ovrLvl and ovrLvl > 0 then level = math.floor(ovrLvl) end
  local key = ns.RealmKey()
  if not ns._legacyMigrated then
    ns._legacyMigrated = true
    migrateLegacyContacts(key, name, firstName)
  end
  ns.db.alts[key] = ns.db.alts[key] or {}
  local existing = ns.db.alts[key][name]
  local profs = ns.Compat.GetPlayerProfessions and ns.Compat.GetPlayerProfessions() or {}
  -- Keep previously recorded professions if skill lines haven't loaded yet on early login tick.
  if next(profs) == nil and type(existing) == "table" and type(existing.profs) == "table" and next(existing.profs) ~= nil then
    profs = existing.profs
  end
  ns.db.alts[key][name] = {
    class = classToken or (type(existing) == "table" and existing.class) or "PRIEST",
    level = level or (type(existing) == "table" and tonumber(existing.level)) or nil,
    lastSeen = type(time) == "function" and time() or 0,
    profs = profs,
  }
  if ns.InvalidateContactsCache then ns.InvalidateContactsCache() end
end

function ns.GetProfessionOverride(profKey)
  if not ns.db or type(profKey) ~= "string" then return nil end
  local map = ns.db.profOverrides and ns.db.profOverrides[ns.RealmKey()]
  local val = type(map) == "table" and map[profKey] or nil
  if type(val) == "string" then
    val = val:match("^%s*(.-)%s*$"):gsub("%s+", " ")
    if val ~= "" then return val end
  end
  return nil
end

function ns.SetProfessionOverride(profKey, recipient)
  if not ns.db or type(profKey) ~= "string" then return end
  local key = ns.RealmKey()
  ns.db.profOverrides[key] = ns.db.profOverrides[key] or {}
  local clean = type(recipient) == "string" and recipient:match("^%s*(.-)%s*$"):gsub("%s+", " ") or ""
  if clean == "" then
    ns.db.profOverrides[key][profKey] = nil
  else
    ns.db.profOverrides[key][profKey] = clean
  end
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
end

-- Resolves who should receive mail for a given profession key.
-- Returns { recipient, class, rank, isOverride, isSelfOverride, overrideName, selfRank }.
function ns.ResolveProfessionRecipient(profKey)
  local result = { recipient = nil, class = nil, rank = nil, isOverride = false, isSelfOverride = false, overrideName = nil, selfRank = nil }
  if not ns.db or type(profKey) ~= "string" then return result end
  local key = ns.RealmKey()
  local alts = ns.db.alts[key] or {}
  local player = ns.Compat.GetPlayerName()

  if player and type(alts[player]) == "table" and type(alts[player].profs) == "table" then
    result.selfRank = tonumber(alts[player].profs[profKey])
  end

  if ns.db.overrideProfessionMails then
    local ovr = ns.GetProfessionOverride(profKey)
    if ovr then
      result.isOverride = true
      result.overrideName = ovr
      if ns.IsSelfName(ovr) then
        result.isSelfOverride = true
        return result
      end
      result.recipient = ovr
      local ovrLow = ns.Compat.LowerUTF8(ovr)
      for altName, info in pairs(alts) do
        if ns.Compat.LowerUTF8(altName) == ovrLow and type(info) == "table" then
          result.class = info.class
          result.rank = type(info.profs) == "table" and tonumber(info.profs[profKey]) or nil
          break
        end
      end
      return result
    end
  end

  local bestName, bestRank, bestClass, bestSeen = nil, -1, nil, -1
  for altName, info in pairs(alts) do
    if not ns.IsSelfName(altName) and type(info) == "table" and type(info.profs) == "table" then
      local r = tonumber(info.profs[profKey]) or 0
      if r > 0 then
        local seen = tonumber(info.lastSeen) or 0
        if r > bestRank or (r == bestRank and (seen > bestSeen or (seen == bestSeen and ns.Compat.LowerUTF8(altName) < ns.Compat.LowerUTF8(bestName or "")))) then
          bestName, bestRank, bestClass, bestSeen = altName, r, info.class, seen
        end
      end
    end
  end

  if bestName then
    result.recipient = bestName
    result.rank = bestRank
    result.class = bestClass
  end
  return result
end

------------------------------------------------------------------------
-- Quick Attach Rules (built-in Lockboxes + custom sending rules)
------------------------------------------------------------------------
ns.MAX_CUSTOM_SEND_RULES = 5
ns.MAX_SEND_RULE_KEYWORDS = 6

ns.SEND_RULE_ICONS = {
  "Interface\\Icons\\INV_Misc_OrnateBox",
  "Interface\\Icons\\INV_Misc_Herb_13",
  "Interface\\Icons\\INV_Scroll_03",
  "Interface\\Icons\\INV_Potion_54",
  "Interface\\Icons\\INV_Chest_Chain_05",
  "Interface\\Icons\\INV_Misc_Gem_Ruby_01",
  "Interface\\Icons\\INV_Fabric_Mageweave_01",
  "Interface\\Icons\\INV_Misc_Fish_06",
  "Interface\\Icons\\INV_Ore_Iron_01",
  "Interface\\Icons\\Trade_Engraving",
  "Interface\\Icons\\INV_Misc_Food_15",
  "Interface\\Icons\\INV_Misc_QuestionMark",
}

local function trimRuleText(s)
  s = type(s) == "string" and s or ""
  s = s:match("^%s*(.-)%s*$") or ""
  s = s:gsub("%s+", " ")
  return s
end
ns.TrimSendRuleText = trimRuleText

function ns.DefaultLockboxesRule()
  return { route = { mode = "auto", auto = "rogue" } }
end

function ns.GetSendRules()
  if not ns.db then
    return { lockboxes = ns.DefaultLockboxesRule(), custom = {}, nextId = 1 }
  end
  if type(ns.db.sendRules) ~= "table" then ns.db.sendRules = {} end
  local key = ns.RealmKey()
  local rules = ns.db.sendRules[key]
  if type(rules) ~= "table" then
    rules = { lockboxes = ns.DefaultLockboxesRule(), custom = {}, nextId = 1 }
    ns.db.sendRules[key] = rules
  end
  if type(rules.lockboxes) ~= "table" then rules.lockboxes = ns.DefaultLockboxesRule() end
  if type(rules.lockboxes.route) ~= "table" then rules.lockboxes.route = { mode = "auto", auto = "rogue" } end
  if type(rules.lockboxes.subject) ~= "string" then rules.lockboxes.subject = nil end
  if type(rules.custom) ~= "table" then rules.custom = {} end
  rules.nextId = tonumber(rules.nextId) or 1
  return rules
end

function ns.SanitizeSendRoute(route)
  if type(route) ~= "table" then return { mode = "none" } end
  local mode = route.mode
  if mode == "auto" then
    local auto = route.auto
    if auto ~= "rogue" and not (ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[auto]) then
      auto = "rogue"
    end
    return { mode = "auto", auto = auto }
  elseif mode == "specific" then
    local name = trimRuleText(route.specific)
    if name == "" then return { mode = "none" } end
    return { mode = "specific", specific = name }
  end
  return { mode = "none" }
end

function ns.CopySendRoute(route)
  local r = ns.SanitizeSendRoute(route)
  if r.mode == "auto" then return { mode = "auto", auto = r.auto } end
  if r.mode == "specific" then return { mode = "specific", specific = r.specific } end
  return { mode = "none" }
end

function ns.ParseSendRuleKeywords(text)
  local out, seen = {}, {}
  if type(text) ~= "string" then return out end
  for part in text:gmatch("[^,]+") do
    local clean = trimRuleText(part)
    if clean ~= "" then
      local low = ns.Compat.LowerUTF8(clean)
      if not seen[low] then
        seen[low] = true
        out[#out + 1] = low
      end
    end
  end
  return out
end

-- Picks the most recently seen Rogue alt on the current realm/faction.
function ns.ResolveRogueRecipient()
  if not ns.db then return nil end
  local key = ns.RealmKey()
  local alts = ns.db.alts and ns.db.alts[key]
  if type(alts) ~= "table" then return nil end
  local bestName, bestSeen
  for altName, info in pairs(alts) do
    if type(info) == "table" and info.class == "ROGUE" and not ns.IsSelfName(altName) then
      local seen = tonumber(info.lastSeen) or 0
      if not bestName or seen > bestSeen
        or (seen == bestSeen and ns.Compat.LowerUTF8(altName) < ns.Compat.LowerUTF8(bestName)) then
        bestName, bestSeen = altName, seen
      end
    end
  end
  if bestName then return { recipient = bestName, class = "ROGUE" } end
  return nil
end

-- Resolves a send-rule route into a recipient description used by UI and Send engine.
function ns.ResolveSendRuleRecipient(route)
  route = ns.CopySendRoute(route)
  local out = {
    ok = false, mode = route.mode, recipient = nil, class = nil, rank = nil,
    sourceLabel = "", detail = "", rankText = "", unresolved = nil, noAltName = "",
  }
  if route.mode == "none" then
    out.ok = true
    return out
  end
  if route.mode == "specific" then
    local name = route.specific
    local altWord = ns.L("qaAltWord")
    out.sourceLabel = altWord
    out.detail = altWord
    out.rankText = altWord
    out.noAltName = altWord
    if ns.IsSelfName(name) then
      out.unresolved = ns.L("sendSelfError")
      return out
    end
    out.ok = true
    out.recipient = name
    local alts = ns.db and ns.db.alts and ns.db.alts[ns.RealmKey()] or {}
    local low = ns.Compat.LowerUTF8(name)
    for altName, info in pairs(alts) do
      if ns.Compat.LowerUTF8(altName) == low and type(info) == "table" then
        out.class = info.class
        break
      end
    end
    return out
  end
  local target = route.auto or "rogue"
  if target == "rogue" then
    out.sourceLabel = ns.L("qaRogueShort")
    local rogueName = ns.L("qaRogueName")
    out.noAltName = rogueName
    local r = ns.ResolveRogueRecipient()
    if r then
      out.ok = true
      out.recipient = r.recipient
      out.class = r.class
      out.detail = ns.L("qaRogueShort")
      out.rankText = ns.L("qaRogueShort")
    else
      out.unresolved = ns.L("qaNoAltDetected", rogueName)
    end
    return out
  end
  local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[target]
  local pName = prof and ns.L(prof.labelKey) or tostring(target)
  out.sourceLabel = pName
  out.noAltName = pName
  local r = ns.ResolveProfessionRecipient(target)
  if r.recipient then
    out.ok = true
    out.recipient = r.recipient
    out.class = r.class
    out.rank = r.rank
    out.rankText = pName .. (r.rank and (" " .. tostring(r.rank)) or "")
    out.detail = out.rankText
  elseif r.isSelfOverride then
    out.unresolved = ns.L("profBannerSelfOvr", r.overrideName or "")
  else
    out.unresolved = ns.L("qaNoAltDetected", pName)
  end
  return out
end

-- Ordered descriptors for Quick Attach buttons (built-ins first, then custom rules).
function ns.GetSendRuleList()
  local rules = ns.GetSendRules()
  local lr = rules.lockboxes
  local lockboxSubject = lr.subject ~= nil and lr.subject or ns.L("qaBuiltinLockboxes")
  local list = {
    { id = "lockboxes", kind = "lockbox", builtin = true, editable = true, label = ns.L("qaBuiltinLockboxes"), icon = "Interface\\Icons\\INV_Misc_OrnateBox", route = ns.CopySendRoute(lr.route), subject = lockboxSubject, raw = lr },
    { id = "trade", kind = "trade", builtin = true, editable = false, fixed = true, label = ns.L("sendAttachTrade"), icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", route = { mode = "none" }, subject = "" },
    { id = "boe", kind = "boe", builtin = true, editable = false, fixed = true, label = ns.L("sendAttachBoE"), icon = "Interface\\Icons\\INV_Chest_Chain_05", route = { mode = "none" }, subject = "" },
    { id = "consumable", kind = "consumable", builtin = true, editable = false, fixed = true, label = ns.L("sendAttachConsum"), icon = "Interface\\Icons\\INV_Potion_54", route = { mode = "none" }, subject = "" },
  }
  for _, r in ipairs(rules.custom) do
    if type(r) == "table" and type(r.id) == "string" then
      list[#list + 1] = {
        id = r.id, kind = "custom", builtin = false, editable = true,
        label = type(r.label) == "string" and r.label or "",
        icon = type(r.icon) == "string" and r.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        route = ns.CopySendRoute(r.route),
        subject = type(r.subject) == "string" and r.subject or "",
        keywords = type(r.keywords) == "table" and r.keywords or {},
        classes = type(r.classes) == "table" and r.classes or {},
        minQuality = tonumber(r.minQuality) or 0,
        raw = r,
      }
    end
  end
  return list
end

function ns.FindSendRule(id)
  if type(id) ~= "string" then return nil end
  for _, r in ipairs(ns.GetSendRuleList()) do
    if r.id == id then return r end
  end
  return nil
end

function ns.NotifySendRulesChanged()
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
end

function ns.SetLockboxesRule(route, subject)
  local rules = ns.GetSendRules()
  rules.lockboxes.route = ns.CopySendRoute(route)
  local s = trimRuleText(subject)
  if s == "" then
    rules.lockboxes.subject = ""
  elseif s == ns.L("qaBuiltinLockboxes") then
    rules.lockboxes.subject = nil
  else
    rules.lockboxes.subject = s
  end
  ns.NotifySendRulesChanged()
end

function ns.ResetLockboxesRule()
  local rules = ns.GetSendRules()
  rules.lockboxes = ns.DefaultLockboxesRule()
  ns.NotifySendRulesChanged()
end

function ns.ValidateCustomSendRule(input, isNew)
  if type(input) ~= "table" then return "qaErrCriteria" end
  local label = trimRuleText(input.label)
  if label == "" then return "qaErrLabel" end
  local kws = type(input.keywords) == "table" and input.keywords or {}
  local classes = type(input.classes) == "table" and input.classes or {}
  if #kws > ns.MAX_SEND_RULE_KEYWORDS then return "qaErrMaxKw" end
  if #kws == 0 and #classes == 0 then return "qaErrCriteria" end
  if isNew and #ns.GetSendRules().custom >= ns.MAX_CUSTOM_SEND_RULES then return "qaErrMaxRules" end
  local route = type(input.route) == "table" and input.route or { mode = "none" }
  if route.mode == "specific" then
    local name = trimRuleText(route.specific)
    if name == "" then return "qaErrNoSpecific" end
    if ns.IsSelfName(name) then return "sendSelfError" end
  end
  return nil
end

function ns.SaveCustomSendRule(input)
  if type(input) ~= "table" then return nil end
  local rules = ns.GetSendRules()
  local kws, seenKw = {}, {}
  if type(input.keywords) == "table" then
    for _, k in ipairs(input.keywords) do
      local clean = trimRuleText(k)
      if clean ~= "" then
        local low = ns.Compat.LowerUTF8(clean)
        if not seenKw[low] and #kws < ns.MAX_SEND_RULE_KEYWORDS then
          seenKw[low] = true
          kws[#kws + 1] = low
        end
      end
    end
  end
  local classes, seenC = {}, {}
  if type(input.classes) == "table" then
    for _, c in ipairs(input.classes) do
      local n = tonumber(c)
      if n and n >= 0 and n <= 20 and not seenC[n] then
        seenC[n] = true
        classes[#classes + 1] = n
      end
    end
  end
  table.sort(classes)
  local clean = {
    label = trimRuleText(input.label),
    icon = type(input.icon) == "string" and input.icon ~= "" and input.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
    keywords = kws,
    classes = classes,
    minQuality = math.max(0, math.min(4, tonumber(input.minQuality) or 0)),
    route = ns.CopySendRoute(input.route),
    subject = trimRuleText(input.subject),
  }
  local existingIdx = nil
  if type(input.id) == "string" and input.id ~= "" then
    for i, r in ipairs(rules.custom) do
      if r.id == input.id then existingIdx = i; break end
    end
  end
  if existingIdx then
    clean.id = input.id
    rules.custom[existingIdx] = clean
  else
    if #rules.custom >= ns.MAX_CUSTOM_SEND_RULES then return nil end
    clean.id = "r" .. tostring(rules.nextId or 1)
    rules.nextId = (tonumber(rules.nextId) or 1) + 1
    rules.custom[#rules.custom + 1] = clean
  end
  ns.NotifySendRulesChanged()
  return clean
end

function ns.DeleteCustomSendRule(id)
  if type(id) ~= "string" then return false end
  local rules = ns.GetSendRules()
  for i, r in ipairs(rules.custom) do
    if r.id == id then
      table.remove(rules.custom, i)
      ns.NotifySendRulesChanged()
      return true
    end
  end
  return false
end

function ns.FormatAltProfSummary(profs)
  if type(profs) ~= "table" then return "" end
  local parts = {}
  for _, p in ipairs(ns.PROFESSIONS or {}) do
    local r = tonumber(profs[p.key])
    if r and r > 0 then
      parts[#parts + 1] = ns.L(p.shortKey) .. " " .. tostring(r)
    end
  end
  return table.concat(parts, ", ")
end

function ns.RecordRecentRecipient(name)
  if not ns.db or type(name) ~= "string" then return end
  name = name:match("^%s*(.-)%s*$"):gsub("%s+", " ")
  if name == "" or ns.IsSelfName(name) then return end
  local key = ns.RealmKey()
  local list = ns.db.recent[key]
  if type(list) ~= "table" then
    list = {}
    ns.db.recent[key] = list
  end
  local low = ns.Compat.LowerUTF8(name)
  for i = #list, 1, -1 do
    if ns.Compat.LowerUTF8(list[i]) == low then
      table.remove(list, i)
    end
  end
  table.insert(list, 1, name)
  while #list > 15 do table.remove(list) end
  if ns.InvalidateContactsCache then ns.InvalidateContactsCache() end
end

ns.MAX_CONTACT_NOTE_LEN = 60
ns.MAX_MET_CONTACTS = 100

local function trimContactName(name)
  if type(name) ~= "string" then return "" end
  return (name:match("^%s*(.-)%s*$") or ""):gsub("%s+", " ")
end

local function trimContactNote(note)
  if type(note) ~= "string" then return "" end
  local clean = note:gsub("[\r\n\t]", " ")
  return (clean:match("^%s*(.-)%s*$") or ""):gsub("%s+", " ")
end

local function findKeyInsensitive(tbl, low)
  if type(tbl) ~= "table" or low == "" then return nil end
  for k in pairs(tbl) do
    if type(k) == "string" and ns.Compat.LowerUTF8(k) == low then
      return k
    end
  end
  return nil
end

local function findArrayValueInsensitive(arr, low)
  if type(arr) ~= "table" or low == "" then return nil end
  for _, v in ipairs(arr) do
    if type(v) == "string" and ns.Compat.LowerUTF8(v) == low then
      return v
    end
  end
  return nil
end

ns._contactsRev = 0
local contactsCache = { rev = -1, realm = nil, list = nil }
local metContactsCache = { rev = -1, realm = nil, list = nil }

function ns.InvalidateContactsCache()
  ns._contactsRev = (ns._contactsRev or 0) + 1
  contactsCache.list = nil
  metContactsCache.list = nil
end

function ns.NotifyContactsChanged()
  ns.InvalidateContactsCache()
  if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.Refresh then
    ns.Panel:Refresh()
  end
end

local function notifyMetChanged()
  ns.InvalidateContactsCache()
  local p = ns.Panel
  if not (p and p.frame and p.frame:IsShown()) then return end
  local toShown = p.sendUI and p.sendUI.toMenu and p.sendUI.toMenu:IsShown()
  if p.activeTab == "contacts" or toShown then
    if p.Refresh then p:Refresh() end
  end
end

function ns.FormatContactClassLevel(c)
  if type(c) ~= "table" then return "" end
  local parts = {}
  local lvl = tonumber(c.level)
  if lvl and lvl > 0 then
    parts[#parts + 1] = ns.L("contactsLvlShort", math.floor(lvl))
  end
  local cls = ns.Compat.LocalizedClassName(c.class)
  if cls ~= "" then
    parts[#parts + 1] = cls
  end
  return table.concat(parts, " ")
end

function ns.FormatRelativeTime(ts)
  local t = tonumber(ts)
  if not t or t <= 0 or type(time) ~= "function" then return "" end
  local diff = math.max(0, time() - t)
  if diff < 60 then return ns.L("contactsTimeNow") end
  if diff < 3600 then return ns.L("contactsTimeMin", math.floor(diff / 60)) end
  if diff < 86400 then return ns.L("contactsTimeHour", math.floor(diff / 3600)) end
  return ns.L("contactsTimeDay", math.floor(diff / 86400))
end

local function pruneMetBucket(bucket)
  local keys = {}
  for k, info in pairs(bucket) do
    keys[#keys + 1] = { k = k, t = (type(info) == "table" and tonumber(info.lastSeen)) or 0 }
  end
  if #keys <= ns.MAX_MET_CONTACTS then return end
  table.sort(keys, function(a, b)
    if a.t ~= b.t then return a.t > b.t end
    return ns.Compat.LowerUTF8(a.k) < ns.Compat.LowerUTF8(b.k)
  end)
  for i = ns.MAX_MET_CONTACTS + 1, #keys do
    bucket[keys[i].k] = nil
  end
end

local function recordMetMember(name, classToken, level, where, suppressNotify)
  if not ns.db then return false end
  local clean = trimContactName(name)
  if clean == "" or ns.IsSelfName(clean) then return false end
  local key = ns.RealmKey()
  local low = ns.Compat.LowerUTF8(clean)
  if findKeyInsensitive(ns.db.alts[key], low) then return false end

  ns.db.met = type(ns.db.met) == "table" and ns.db.met or {}
  ns.db.met[key] = type(ns.db.met[key]) == "table" and ns.db.met[key] or {}
  local bucket = ns.db.met[key]
  local existingKey = findKeyInsensitive(bucket, low)
  local existing = existingKey and type(bucket[existingKey]) == "table" and bucket[existingKey] or nil
  local canonical = existingKey or clean
  local lvl = tonumber(level)
  lvl = (lvl and lvl > 0) and math.floor(lvl) or nil
  local cls = (type(classToken) == "string" and classToken ~= "") and classToken or nil
  local src = (where == "raid" or where == "party") and where or (existing and existing.where) or "party"
  local now = type(time) == "function" and time() or 0

  local newCls = cls or (existing and existing.class) or nil
  local newLvl = lvl or (existing and tonumber(existing.level)) or nil
  local changed = (not existing)
    or existing.class ~= newCls
    or tonumber(existing.level) ~= newLvl
    or existing.where ~= src

  bucket[canonical] = {
    class = newCls,
    level = newLvl,
    lastSeen = now,
    where = src,
  }

  -- Also keep saved contacts enriched permanently even if they later age out of the met cap.
  local savedBucket = ns.db.contacts and ns.db.contacts[key]
  local savedKey = findKeyInsensitive(savedBucket, low)
  if savedKey and type(savedBucket[savedKey]) == "table" then
    local sc = savedBucket[savedKey]
    if newCls and sc.class ~= newCls then sc.class = newCls; changed = true end
    if newLvl and tonumber(sc.level) ~= newLvl then sc.level = newLvl; changed = true end
  end

  pruneMetBucket(bucket)
  ns.InvalidateContactsCache()
  if changed and not suppressNotify then notifyMetChanged() end
  return changed
end

function ns.RecordMetMember(name, classToken, level, where)
  return recordMetMember(name, classToken, level, where, false)
end

-- Event-driven party/raid scan only (never scans mouseover/target/nameplates for zero idle overhead).
function ns.ScanGroupMembers()
  if not ns.db then return 0 end
  local inRaid = type(IsInRaid) == "function" and IsInRaid() == true
  local inGroup = type(IsInGroup) == "function" and IsInGroup() == true
  if not inRaid and not inGroup then return 0 end
  if ns.Compat.InCombat() then
    ns._groupScanPending = true
    return 0
  end
  ns._groupScanPending = false
  local count = type(GetNumGroupMembers) == "function" and (tonumber(GetNumGroupMembers()) or 0) or 0
  local limit = inRaid and count or math.min(4, count)
  local prefix = inRaid and "raid" or "party"
  local where = inRaid and "raid" or "party"
  local scanned, changedAny = 0, false
  for i = 1, limit do
    local unit = prefix .. i
    if (type(UnitExists) ~= "function" or UnitExists(unit))
        and (type(UnitIsPlayer) ~= "function" or UnitIsPlayer(unit))
        and not (type(UnitIsUnit) == "function" and UnitIsUnit(unit, "player")) then
      local fullName = ns.Compat.GetUnitFullName(unit)
      if fullName and not ns.IsSelfName(fullName) then
        local cls, lvl = ns.Compat.GetUnitClassAndLevel(unit)
        scanned = scanned + 1
        if recordMetMember(fullName, cls, lvl, where, true) then
          changedAny = true
        end
      end
    end
  end
  if changedAny then notifyMetChanged() end
  return scanned
end

local function scheduleGroupScan()
  local inRaid = type(IsInRaid) == "function" and IsInRaid() == true
  local inGroup = type(IsInGroup) == "function" and IsInGroup() == true
  if not inRaid and not inGroup then return end
  if ns.Compat.InCombat() then
    ns._groupScanPending = true
    return
  end
  ns.ScheduleOnce("pm_group_scan", 1.0, function()
    ns.ScanGroupMembers()
  end)
end

function ns.RemoveMetContact(name)
  if not ns.db or type(name) ~= "string" or name == "" then return false end
  local key = ns.RealmKey()
  local bucket = ns.db.met and ns.db.met[key]
  if type(bucket) ~= "table" then return false end
  local low = ns.Compat.LowerUTF8(trimContactName(name))
  if low == "" then return false end
  local removed = false
  for mName in pairs(bucket) do
    if type(mName) == "string" and ns.Compat.LowerUTF8(mName) == low then
      bucket[mName] = nil
      removed = true
    end
  end
  if removed then ns.NotifyContactsChanged() end
  return removed
end

local function applyMetInfo(entry, metInfo)
  if type(entry) ~= "table" or type(metInfo) ~= "table" then return end
  if type(metInfo.class) == "string" and metInfo.class ~= "" then
    entry.class = metInfo.class
  end
  local lvl = tonumber(metInfo.level)
  if lvl and lvl > 0 then
    entry.level = math.floor(lvl)
  end
end

function ns.AddContact(name, note)
  if not ns.db then return false, nil, "contactsErrEmpty" end
  local clean = trimContactName(name)
  if clean == "" then return false, nil, "contactsErrEmpty" end
  if ns.IsSelfName(clean) then return false, nil, "sendSelfError" end
  local cleanNote = trimContactNote(note)
  local key = ns.RealmKey()
  local low = ns.Compat.LowerUTF8(clean)

  ns.db.contacts = type(ns.db.contacts) == "table" and ns.db.contacts or {}
  ns.db.contacts[key] = type(ns.db.contacts[key]) == "table" and ns.db.contacts[key] or {}
  local bucket = ns.db.contacts[key]

  local altKey = findKeyInsensitive(ns.db.alts[key], low)
  if altKey then
    if cleanNote ~= "" then
      local entry = type(bucket[altKey]) == "table" and bucket[altKey] or {}
      entry.note = cleanNote
      bucket[altKey] = entry
    end
    ns.NotifyContactsChanged()
    return true, altKey, "updated"
  end

  local metBucket = ns.db.met and ns.db.met[key]
  local metKey = findKeyInsensitive(metBucket, low)
  local metInfo = metKey and type(metBucket[metKey]) == "table" and metBucket[metKey] or nil

  local existingKey = findKeyInsensitive(bucket, low)
  if existingKey and type(bucket[existingKey]) == "table" and bucket[existingKey].manual == true then
    local entry = bucket[existingKey]
    if cleanNote ~= "" then
      entry.note = cleanNote
    end
    applyMetInfo(entry, metInfo)
    ns.NotifyContactsChanged()
    return true, existingKey, "exists"
  end

  local canonical = existingKey
    or findArrayValueInsensitive(ns.db.recent[key], low)
    or findKeyInsensitive(ns.db.favorites[key], low)
    or metKey
    or clean
  local entry = (existingKey and type(bucket[existingKey]) == "table") and bucket[existingKey] or {}
  if existingKey and existingKey ~= canonical then
    bucket[existingKey] = nil
  end
  entry.manual = true
  if cleanNote ~= "" then
    entry.note = cleanNote
  elseif entry.note == "" then
    entry.note = nil
  end
  applyMetInfo(entry, metInfo)
  bucket[canonical] = entry
  ns.NotifyContactsChanged()
  return true, canonical, "added"
end

function ns.SetContactNote(name, note)
  if not ns.db then return false end
  local clean = trimContactName(name)
  if clean == "" then return false end
  local cleanNote = trimContactNote(note)
  local key = ns.RealmKey()
  local low = ns.Compat.LowerUTF8(clean)

  ns.db.contacts = type(ns.db.contacts) == "table" and ns.db.contacts or {}
  ns.db.contacts[key] = type(ns.db.contacts[key]) == "table" and ns.db.contacts[key] or {}
  local bucket = ns.db.contacts[key]

  local metBucket = ns.db.met and ns.db.met[key]
  local metKey = findKeyInsensitive(metBucket, low)
  local metInfo = metKey and type(metBucket[metKey]) == "table" and metBucket[metKey] or nil

  local existingKey = findKeyInsensitive(bucket, low)
  local canonical = existingKey
    or findKeyInsensitive(ns.db.alts[key], low)
    or findArrayValueInsensitive(ns.db.recent[key], low)
    or findKeyInsensitive(ns.db.favorites[key], low)
    or metKey
    or clean
  local entry = (existingKey and type(bucket[existingKey]) == "table") and bucket[existingKey] or {}
  if existingKey and existingKey ~= canonical then
    bucket[existingKey] = nil
  end
  if not findKeyInsensitive(ns.db.alts[key], low) then
    applyMetInfo(entry, metInfo)
  end

  if cleanNote == "" then
    entry.note = nil
    if entry.manual or entry.class or entry.level then
      bucket[canonical] = entry
    else
      bucket[canonical] = nil
    end
  else
    entry.note = cleanNote
    bucket[canonical] = entry
  end
  ns.NotifyContactsChanged()
  return true
end

function ns.RemoveContact(name)
  if not ns.db or type(name) ~= "string" or name == "" then return false end
  local key = ns.RealmKey()
  local low = ns.Compat.LowerUTF8(trimContactName(name))
  if low == "" then return false end
  if findKeyInsensitive(ns.db.alts[key], low) then return false end

  local removed = false
  local list = ns.db.recent[key]
  if type(list) == "table" then
    for i = #list, 1, -1 do
      if type(list[i]) == "string" and ns.Compat.LowerUTF8(list[i]) == low then
        table.remove(list, i)
        removed = true
      end
    end
  end
  local favs = ns.db.favorites[key]
  if type(favs) == "table" then
    for favName in pairs(favs) do
      if ns.Compat.LowerUTF8(favName) == low then
        favs[favName] = nil
        removed = true
      end
    end
  end
  local bucket = ns.db.contacts and ns.db.contacts[key]
  if type(bucket) == "table" then
    for cName in pairs(bucket) do
      if type(cName) == "string" and ns.Compat.LowerUTF8(cName) == low then
        bucket[cName] = nil
        removed = true
      end
    end
  end
  if removed then ns.NotifyContactsChanged() end
  return removed
end

function ns.RemoveRecentRecipient(name)
  return ns.RemoveContact(name)
end

function ns.IsFavoriteRecipient(name)
  if not ns.db or type(name) ~= "string" then return false end
  local favs = ns.db.favorites[ns.RealmKey()]
  if type(favs) ~= "table" then return false end
  if favs[name] == true then return true end
  local k = findKeyInsensitive(favs, ns.Compat.LowerUTF8(trimContactName(name)))
  return k ~= nil and favs[k] == true
end

function ns.ToggleFavoriteRecipient(name)
  if not ns.db or type(name) ~= "string" or name == "" then return end
  local clean = trimContactName(name)
  if clean == "" then return end
  local key = ns.RealmKey()
  ns.db.favorites[key] = ns.db.favorites[key] or {}
  local favs = ns.db.favorites[key]
  local low = ns.Compat.LowerUTF8(clean)
  local existingKey = findKeyInsensitive(favs, low)
  if existingKey and favs[existingKey] then
    favs[existingKey] = nil
  else
    if existingKey then favs[existingKey] = nil end
    favs[clean] = true
  end
  ns.NotifyContactsChanged()
end

-- Returns sorted list of { name, class, level, profs, isAlt, isManual, isFavorite, note, lastSeen, metWhere } excluding current character.
function ns.GetContacts()
  if not ns.db then return {} end
  local key = ns.RealmKey()
  local rev = ns._contactsRev or 0
  if contactsCache.list and contactsCache.rev == rev and contactsCache.realm == key then
    return contactsCache.list
  end
  local seen = {}
  local out = {}

  local favs = ns.db.favorites[key] or {}
  local alts = ns.db.alts[key] or {}
  local recent = ns.db.recent[key] or {}
  local saved = (ns.db.contacts and ns.db.contacts[key]) or {}
  local met = (ns.db.met and ns.db.met[key]) or {}

  local favLow = {}
  for favName, val in pairs(favs) do
    if val and type(favName) == "string" then
      favLow[ns.Compat.LowerUTF8(favName)] = favName
    end
  end
  local noteLow, savedLow = {}, {}
  for cName, info in pairs(saved) do
    if type(cName) == "string" and type(info) == "table" then
      local low = ns.Compat.LowerUTF8(cName)
      savedLow[low] = info
      if type(info.note) == "string" and info.note ~= "" then
        noteLow[low] = info.note
      end
    end
  end
  local metLow = {}
  for mName, info in pairs(met) do
    if type(mName) == "string" and type(info) == "table" then
      metLow[ns.Compat.LowerUTF8(mName)] = info
    end
  end

  local function enrichFromMet(low)
    local m = metLow[low]
    local s = savedLow[low]
    local cls = (m and m.class) or (s and s.class) or nil
    local lvl = (m and tonumber(m.level)) or (s and tonumber(s.level)) or nil
    if lvl and lvl <= 0 then lvl = nil end
    return cls, lvl, m and m.lastSeen or nil, m and m.where or nil
  end

  for altName, info in pairs(alts) do
    local low = ns.Compat.LowerUTF8(altName)
    if not ns.IsSelfName(altName) then
      seen[low] = true
      local lvl = type(info) == "table" and tonumber(info.level) or nil
      if lvl and lvl <= 0 then lvl = nil end
      out[#out + 1] = {
        name = altName,
        class = type(info) == "table" and info.class or nil,
        level = lvl,
        profs = type(info) == "table" and info.profs or nil,
        isAlt = true,
        isManual = false,
        isFavorite = favLow[low] ~= nil,
        note = noteLow[low],
        lastSeen = type(info) == "table" and info.lastSeen or nil,
      }
    end
  end

  for cName, info in pairs(saved) do
    if type(cName) == "string" and type(info) == "table" and info.manual == true then
      local low = ns.Compat.LowerUTF8(cName)
      if not ns.IsSelfName(cName) and not seen[low] then
        seen[low] = true
        local cls, lvl, lastSeen, metWhere = enrichFromMet(low)
        out[#out + 1] = {
          name = cName,
          class = cls,
          level = lvl,
          isAlt = false,
          isManual = true,
          isFavorite = favLow[low] ~= nil,
          note = noteLow[low],
          lastSeen = lastSeen,
          metWhere = metWhere,
        }
      end
    end
  end

  for _, recName in ipairs(recent) do
    local low = ns.Compat.LowerUTF8(recName)
    if not ns.IsSelfName(recName) and not seen[low] then
      seen[low] = true
      local cls, lvl, lastSeen, metWhere = enrichFromMet(low)
      out[#out + 1] = {
        name = recName,
        class = cls,
        level = lvl,
        isAlt = false,
        isManual = false,
        isFavorite = favLow[low] ~= nil,
        note = noteLow[low],
        lastSeen = lastSeen,
        metWhere = metWhere,
      }
    end
  end

  for favName, val in pairs(favs) do
    if val and type(favName) == "string" then
      local low = ns.Compat.LowerUTF8(favName)
      if not ns.IsSelfName(favName) and not seen[low] then
        seen[low] = true
        local cls, lvl, lastSeen, metWhere = enrichFromMet(low)
        out[#out + 1] = {
          name = favName,
          class = cls,
          level = lvl,
          isAlt = false,
          isManual = false,
          isFavorite = true,
          note = noteLow[low],
          lastSeen = lastSeen,
          metWhere = metWhere,
        }
      end
    end
  end

  table.sort(out, function(a, b)
    if a.isFavorite ~= b.isFavorite then return a.isFavorite end
    if a.isAlt ~= b.isAlt then return a.isAlt end
    if a.isManual ~= b.isManual then return a.isManual end
    return ns.Compat.LowerUTF8(a.name) < ns.Compat.LowerUTF8(b.name)
  end)
  contactsCache.rev = rev
  contactsCache.realm = key
  contactsCache.list = out
  return out
end

-- Returns recently met party/raid players sorted newest-first, enriched with saved/favorite/note state.
function ns.GetMetContacts()
  if not ns.db then return {} end
  local key = ns.RealmKey()
  local rev = ns._contactsRev or 0
  if metContactsCache.list and metContactsCache.rev == rev and metContactsCache.realm == key then
    return metContactsCache.list
  end
  local met = (ns.db.met and ns.db.met[key]) or {}
  local alts = ns.db.alts[key] or {}
  local favs = ns.db.favorites[key] or {}
  local saved = (ns.db.contacts and ns.db.contacts[key]) or {}

  local altLow, favLow, savedLow = {}, {}, {}
  for aName in pairs(alts) do
    if type(aName) == "string" then altLow[ns.Compat.LowerUTF8(aName)] = true end
  end
  for fName, val in pairs(favs) do
    if val and type(fName) == "string" then favLow[ns.Compat.LowerUTF8(fName)] = true end
  end
  for sName, info in pairs(saved) do
    if type(sName) == "string" and type(info) == "table" then savedLow[ns.Compat.LowerUTF8(sName)] = info end
  end

  local out = {}
  for mName, info in pairs(met) do
    if type(mName) == "string" and type(info) == "table" then
      local low = ns.Compat.LowerUTF8(mName)
      if not ns.IsSelfName(mName) and not altLow[low] then
        local s = savedLow[low]
        local lvl = tonumber(info.level) or (s and tonumber(s.level)) or nil
        if lvl and lvl <= 0 then lvl = nil end
        out[#out + 1] = {
          name = mName,
          class = info.class or (s and s.class) or nil,
          level = lvl,
          lastSeen = tonumber(info.lastSeen) or 0,
          metWhere = (info.where == "raid" or info.where == "party") and info.where or "party",
          isAlt = false,
          isManual = (s and s.manual == true) or false,
          isFavorite = favLow[low] == true,
          isMet = true,
          note = (s and type(s.note) == "string" and s.note ~= "") and s.note or nil,
        }
      end
    end
  end

  table.sort(out, function(a, b)
    if a.lastSeen ~= b.lastSeen then return a.lastSeen > b.lastSeen end
    return ns.Compat.LowerUTF8(a.name) < ns.Compat.LowerUTF8(b.name)
  end)
  metContactsCache.rev = rev
  metContactsCache.realm = key
  metContactsCache.list = out
  return out
end

------------------------------------------------------------------------
-- Settings mutation & reset
------------------------------------------------------------------------

function ns.UpdateInputHints()
  if ns.Panel and ns.Panel.UpdateInputHints then
    ns.Panel:UpdateInputHints()
  end
  if ns.Settings and ns.Settings.UpdateInputHints then
    ns.Settings:UpdateInputHints()
  end
end

function ns.Set(key, value)
  if not ns.db then return end
  if key == "uiAnimations" then
    if value ~= "off" and value ~= "subtle" and value ~= "full" then
      value = "subtle"
    end
  end
  ns.db[key] = value
  if key == "language" then
    ns.UpdateLanguage()
    if ns.Settings and ns.Settings.Relocalize then ns.Settings:Relocalize() end
    if ns.Panel and ns.Panel.Relocalize then ns.Panel:Relocalize() end
  elseif key == "uiAnimations" then
    if ns.Anim then
      ns.Anim:StopAll()
      ns.Anim:SyncLoops()
    end
  elseif key == "alwaysShowHints" then
    ns.UpdateInputHints()
  elseif key == "fontScale" then
    if ns.Fonts and ns.Fonts.Update then ns.Fonts:Update() end
  elseif key == "theme" or key == "panelAlpha" then
    if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end
  elseif key == "expiringDays" or key == "skipUnreadClean" then
    if ns.mailOpen and ns.Engine and ns.Engine.Scan then ns.Engine:Scan() end
  elseif key == "autoOpenBags" then
    if not ns._syncingCompanionAutoOpen and type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.SetAutoOpen) == "function" then
      ns._syncingCompanionAutoOpen = true
      pcall(_G.PadBagAPI.SetAutoOpen, "mail", value == true)
      ns._syncingCompanionAutoOpen = nil
    end
  elseif key == "enabled" then
    if not value then
      if ns.Engine and ns.Engine.Stop then ns.Engine:Stop(false) end
      if ns.Panel and ns.Panel.Hide then ns.Panel:Hide() end
    elseif ns.mailOpen and ns.db.autoOpen and ns.Panel and ns.Panel.ShowForMailbox then
      ns.Panel:ShowForMailbox()
    end
  end
  if ns.Panel and ns.Panel.ApplySettings then ns.Panel:ApplySettings() end
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
end

function ns.ResetDefaults()
  if not ns.db then return end
  local keepAlts = ns.db.alts
  local keepRecent = ns.db.recent
  local keepFavs = ns.db.favorites
  local keepContacts = ns.db.contacts
  local keepMet = ns.db.met
  local keepOvr = ns.db.profOverrides
  local keepInbox = ns.db.inboxCache
  local keepRules = ns.db.sendRules
  local keepRequests = ns.db.itemRequests
  for k, v in pairs(DEFAULTS) do
    if k ~= "alts" and k ~= "recent" and k ~= "favorites" and k ~= "contacts" and k ~= "met"
      and k ~= "profOverrides" and k ~= "inboxCache" and k ~= "sendRules" and k ~= "itemRequests" then
      ns.db[k] = type(v) == "table" and copyTable(v) or v
    end
  end
  ns.db.alts = keepAlts
  ns.db.recent = keepRecent
  ns.db.favorites = keepFavs
  ns.db.contacts = type(keepContacts) == "table" and keepContacts or {}
  ns.db.met = type(keepMet) == "table" and keepMet or {}
  ns.db.profOverrides = keepOvr
  ns.db.inboxCache = keepInbox
  ns.db.sendRules = type(keepRules) == "table" and keepRules or {}
  ns.db.itemRequests = keepRequests
  -- Keep custom send rules across Reset Defaults, but restore built-in Lockboxes routing to defaults.
  for _, r in pairs(ns.db.sendRules) do
    if type(r) == "table" then
      r.lockboxes = { route = { mode = "auto", auto = "rogue" } }
    end
  end
  if ns.mailOpen and ns.Engine and ns.Engine.Scan then ns.Engine:Scan() end
  ns.UpdateLanguage()
  if ns.Fonts and ns.Fonts.Update then ns.Fonts:Update() end
  if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end
  if ns.Anim then ns.Anim:StopAll(); ns.Anim:SyncLoops() end
  if ns.Settings and ns.Settings.Relocalize then ns.Settings:Relocalize() end
  if ns.Panel and ns.Panel.Relocalize then ns.Panel:Relocalize() end
  if ns.Panel and ns.Panel.ApplySettings then ns.Panel:ApplySettings() end
  if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.ApplyPosition then
    ns.Panel:ApplyPosition()
  end
  if ns.Settings and ns.Settings.window and ns.Settings.window:IsShown() then
    ns.Settings.window:ClearAllPoints()
    ns.Settings.window:SetPoint("CENTER")
  end
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
  ns.UpdateInputHints()
end

function ns.SaveInboxItemSnapshot()
  ensureDB()
  if not ns.mailOpen or type(GetInboxNumItems) ~= "function" then return end
  local rawNum = GetInboxNumItems()
  local numItems = tonumber(rawNum) or 0
  -- Never overwrite cached incoming mail before server inbox data has arrived (MAIL_INBOX_UPDATE)
  if numItems == 0 and not ns.inboxLoaded then return end
  local name = ns.Compat.GetPlayerName()
  if type(name) ~= "string" or name == "" then return end

  local classToken = "PRIEST"
  if type(UnitClass) == "function" then
    local _, tok = UnitClass("player")
    if ns.Compat.IsReadable(tok) and type(tok) == "string" and tok ~= "" then classToken = tok end
  end

  local attachMax = ATTACHMENTS_MAX_RECEIVE or 16
  local items = {}
  for mailIdx = 1, numItems do
    local sender, daysLeft, hasItem
    if type(GetInboxHeaderInfo) == "function" then
      local _, _, s, _, _, _, d, h = GetInboxHeaderInfo(mailIdx)
      sender, daysLeft, hasItem = s, d, h
    end
    if (tonumber(hasItem) or 0) > 0 and type(GetInboxItem) == "function" then
      for aSlot = 1, attachMax do
        local iName, iID, iTex, iCount, iQual = GetInboxItem(mailIdx, aSlot)
        local iLink = type(GetInboxItemLink) == "function" and GetInboxItemLink(mailIdx, aSlot) or nil
        if (type(iName) == "string" and iName ~= "") or (type(iID) == "number" and iID > 0) or iLink then
          if type(iID) ~= "number" then
            iQual = iCount
            iCount = iTex
            iTex = iID
            iID = type(iLink) == "string" and tonumber(iLink:match("item:(%d+)")) or nil
          end
          if not iID and type(iLink) == "string" then
            iID = tonumber(iLink:match("item:(%d+)"))
          end
          local infoName, _, infoQual, _, _, _, _, _, _, infoTex = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
          if (iLink or iID) and ns.Compat.GetItemInfo then
            infoName, _, infoQual, _, _, _, _, _, _, infoTex = ns.Compat.GetItemInfo(iLink or iID)
          end
          items[#items + 1] = {
            id = iID,
            name = (type(iName) == "string" and iName ~= "" and iName) or (type(infoName) == "string" and infoName) or (type(iLink) == "string" and iLink:match("%[(.-)%]")) or ("Item #" .. tostring(iID or 0)),
            icon = iTex or infoTex or "Interface\\Icons\\INV_Misc_QuestionMark",
            link = iLink,
            quality = tonumber(iQual) or tonumber(infoQual) or 1,
            count = math.max(1, tonumber(iCount) or 1),
            sender = type(sender) == "string" and sender or nil,
            daysLeft = tonumber(daysLeft),
          }
        end
      end
    end
  end

  local key = ns.RealmKey()
  ns.db.inboxCache[key] = ns.db.inboxCache[key] or {}
  ns._inboxDirty = false
  ns._inboxSnapQueued = false
  ns._cacheRev = (ns._cacheRev or 0) + 1
  ns.db.inboxCache[key][name] = {
    class = classToken,
    lastSeen = type(time) == "function" and time() or 0,
    items = items,
  }
end

-- Records mailed attachments into an own alt's inboxCache immediately upon MAIL_SEND_SUCCESS,
-- preventing items from appearing "missing in transit" before that alt logs in and visits a mailbox.
-- Replaced automatically by authoritative server data on that alt's next MAIL_INBOX_UPDATE.
function ns.RecordOptimisticAltMail(recipient, attachments)
  ensureDB()
  if type(recipient) ~= "string" or recipient == "" or type(attachments) ~= "table" or #attachments == 0 then return end
  local key = ns.RealmKey()
  local cleanTarget = recipient:match("^%s*(.-)%s*$") or ""
  local targetLow = ns.Compat.LowerUTF8(cleanTarget)
  if targetLow == "" then return end

  local function altMatches(altName)
    if ns.Requests and ns.Requests.NamesMatch then
      return ns.Requests:NamesMatch(altName, cleanTarget)
    end
    return ns.Compat.LowerUTF8(altName) == targetLow
  end

  local matchedName, matchedClass = nil, nil
  local altsBucket = ns.db.alts and ns.db.alts[key]
  if type(altsBucket) == "table" then
    for altName, info in pairs(altsBucket) do
      if altMatches(altName) then
        matchedName = altName
        matchedClass = type(info) == "table" and info.class or nil
        break
      end
    end
  end
  if not matchedName and type(_G.PadBagDB) == "table" and type(_G.PadBagDB.chars) == "table" and type(_G.PadBagDB.chars[key]) == "table" then
    for altName, info in pairs(_G.PadBagDB.chars[key]) do
      if altMatches(altName) then
        matchedName = altName
        matchedClass = type(info) == "table" and info.class or nil
        break
      end
    end
  end
  if not matchedName and type(_G.PadBankDB) == "table" and type(_G.PadBankDB.banks) == "table" and type(_G.PadBankDB.banks[key]) == "table" then
    for altName, info in pairs(_G.PadBankDB.banks[key]) do
      if altMatches(altName) then
        matchedName = altName
        matchedClass = type(info) == "table" and info.class or nil
        break
      end
    end
  end
  if not matchedName then return end

  ns.db.inboxCache[key] = ns.db.inboxCache[key] or {}
  local entry = ns.db.inboxCache[key][matchedName]
  if type(entry) ~= "table" then
    entry = { class = matchedClass or "PRIEST", lastSeen = type(time) == "function" and time() or 0, items = {} }
    ns.db.inboxCache[key][matchedName] = entry
  elseif type(entry.items) ~= "table" then
    entry.items = {}
  end
  if matchedClass and not entry.class then entry.class = matchedClass end
  local senderName = ns.Compat.GetPlayerName()
  for _, att in ipairs(attachments) do
    if type(att) == "table" and (att.id or att.name) then
      entry.items[#entry.items + 1] = {
        id = att.id,
        name = att.name,
        icon = att.icon,
        link = att.link,
        quality = tonumber(att.quality) or 1,
        count = math.max(1, tonumber(att.count) or 1),
        sender = senderName,
        daysLeft = 30,
        optimistic = true,
      }
    end
  end
  local MAX_OPTIMISTIC_ITEMS = 50
  local optCount = 0
  for i = 1, #entry.items do
    if entry.items[i] and entry.items[i].optimistic then
      optCount = optCount + 1
    end
  end
  while optCount > MAX_OPTIMISTIC_ITEMS do
    local removed = false
    for i = 1, #entry.items do
      if entry.items[i] and entry.items[i].optimistic then
        table.remove(entry.items, i)
        optCount = optCount - 1
        removed = true
        break
      end
    end
    if not removed then break end
  end
  ns._cacheRev = (ns._cacheRev or 0) + 1
end

function ns.GetCacheRev()
  if ns.mailOpen and ns.inboxLoaded and (ns._inboxDirty or ns._inboxSnapQueued) then
    ns.SaveInboxItemSnapshot()
  end
  local b = ns.db and ns.db.inboxCache and ns.db.inboxCache[ns.RealmKey()]
  return tostring(ns._cacheRev or 0) .. ":" .. tostring(b)
end

function ns.GetCachedMailItems(charName)
  ensureDB()
  -- Atomic flush: never serve stale inbox data while mailbox is open and loaded!
  if ns.mailOpen and ns.inboxLoaded and (ns._inboxDirty or ns._inboxSnapQueued) then
    ns.SaveInboxItemSnapshot()
  end
  local out = {}
  local bucket = ns.db and ns.db.inboxCache and ns.db.inboxCache[ns.RealmKey()] or {}
  local targetLow = type(charName) == "string" and charName ~= "" and ns.Compat.LowerUTF8(charName) or nil
  for name, data in pairs(bucket) do
    if type(data) == "table" and (not targetLow or ns.Compat.LowerUTF8(name) == targetLow) then
      for _, it in ipairs(data.items or {}) do
        if type(it) == "table" and (it.id or it.name) then
          out[#out + 1] = {
            owner = name,
            class = data.class or "PRIEST",
            source = "mail",
            id = it.id,
            name = it.name,
            icon = it.icon,
            link = it.link,
            quality = tonumber(it.quality) or 1,
            count = tonumber(it.count) or 1,
            sender = it.sender,
            daysLeft = it.daysLeft,
          }
        end
      end
    end
  end
  return out
end

local function queueInboxSnapshot()
  if not ns.mailOpen or not ns.inboxLoaded then return end
  ns._inboxDirty = true
  if ns._inboxSnapQueued then return end
  ns._inboxSnapQueued = true
  ns.ScheduleOnce("pm_inbox_snap", 0.20, function()
    ns._inboxSnapQueued = false
    if ns.mailOpen and ns.inboxLoaded then ns.SaveInboxItemSnapshot() end
  end)
end

------------------------------------------------------------------------
-- Event hub
------------------------------------------------------------------------

local events = CreateFrame("Frame")
local registeredEvents = {
  "ADDON_LOADED",
  "PLAYER_LOGIN",
  "PLAYER_ENTERING_WORLD",
  "PLAYER_LOGOUT",
  "PLAYER_LEVEL_UP",
  "GROUP_ROSTER_UPDATE",
  "SKILL_LINES_CHANGED",
  "TRADE_SKILL_SHOW",
  "MAIL_SHOW",
  "MAIL_CLOSED",
  "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
  "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
  "MAIL_INBOX_UPDATE",
  "MAIL_SUCCESS",
  "MAIL_FAILED",
  "MAIL_SEND_SUCCESS",
  "MAIL_SEND_INFO_UPDATE",
  "PLAYER_MONEY",
  "BAG_UPDATE_DELAYED",
  "UI_ERROR_MESSAGE",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
  "INPUT_DEVICE_INTERFACE_TRANSITION",
  "GAME_PAD_ACTIVE_CHANGED",
}

for _, ev in ipairs(registeredEvents) do
  pcall(events.RegisterEvent, events, ev)
end

events:SetScript("OnEvent", function(_, event, arg1, arg2)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    events:UnregisterEvent("ADDON_LOADED")
    ensureDB()
    ns.UpdateLanguage()
    if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end
    if ns.Settings and ns.Settings.RegisterOptionsLauncher then
      ns.Settings:RegisterOptionsLauncher()
    end
    if ns.Send and ns.Send.InstallHooks then
      ns.Send:InstallHooks()
    end
    return
  end

  if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    ensureDB()
    if ns.Compat and ns.Compat.livePadActive == nil and ns.Compat.InitInputMode then
      ns.Compat.InitInputMode()
    end
    if event == "PLAYER_LOGIN" or not ns._loginInitialized then
      ns._loginInitialized = true
      ns.UpdateLanguage()
      if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end
      ns.RecordCurrentCharacter()
    end
    if event == "PLAYER_ENTERING_WORLD" then
      if ns.Requests and ns.Requests.ScheduleLoginNotice then
        ns.Requests:ScheduleLoginNotice()
      end
      scheduleGroupScan()
    end
    return
  end

  if event == "PLAYER_LEVEL_UP" then
    ns.RecordCurrentCharacter(arg1)
    return
  end

  if event == "GROUP_ROSTER_UPDATE" then
    scheduleGroupScan()
    return
  end

  if event == "SKILL_LINES_CHANGED" or event == "TRADE_SKILL_SHOW" then
    if ns.Compat.InCombat() then return end
    if ns._skillDebounce then return end
    ns._skillDebounce = true
    local function flushSkills()
      ns._skillDebounce = nil
      ns.RecordCurrentCharacter()
      if ns.mailOpen and ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
      if ns.Settings and ns.Settings.window and ns.Settings.window:IsShown() then ns.Settings:Refresh() end
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
      C_Timer.After(1.0, flushSkills)
    else
      flushSkills()
    end
    return
  end

  local function isMailInteraction(interType)
    local mailType = (type(Enum) == "table" and type(Enum.PlayerInteractionType) == "table"
      and Enum.PlayerInteractionType.MailInfo) or 17
    return interType == mailType
  end

  if event == "PLAYER_LOGOUT" then
    if ns.mailOpen and ns.inboxLoaded and (ns._inboxDirty or ns._inboxSnapQueued) then
      local rawNum = type(GetInboxNumItems) == "function" and GetInboxNumItems() or 0
      if (tonumber(rawNum) or 0) > 0 then
        ns.SaveInboxItemSnapshot()
      end
    end
    return
  end

  if event == "MAIL_SHOW" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and isMailInteraction(arg1)) then
    local alreadyShown = ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown()
    ns.mailOpen = true
    ns.inboxLoaded = false
    ns._inboxDirty = false
    if ns.Send and ns.Send.InvalidateBagSnapshot then ns.Send:InvalidateBagSnapshot() end
    if ns.Send and ns.Send.InvalidateBoundCache then ns.Send:InvalidateBoundCache() end
    if ns.Requests and ns.Requests.InvalidateCache then ns.Requests:InvalidateCache() end
    local rawNum = type(GetInboxNumItems) == "function" and GetInboxNumItems() or 0
    if (tonumber(rawNum) or 0) > 0 then
      ns.inboxLoaded = true
      ns.SaveInboxItemSnapshot()
    end
    if alreadyShown then
      if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
      return
    end
    ns.warnedThisOpen = false
    if ns.Engine and ns.Engine.OnMailShow then ns.Engine:OnMailShow() end
    if ns.db and ns.db.enabled and ns.db.autoOpen and ns.Panel and ns.Panel.ShowForMailbox then
      ns.Panel:ShowForMailbox()
    end
    if ns.db and ns.db.enabled and ns.db.autoCollectMoney and ns.Engine then
      if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(0.35, function()
          if ns.mailOpen and ns.db and ns.db.enabled and ns.db.autoCollectMoney and not ns.Engine:IsRunning() then
            ns.Engine:Start("money")
          end
        end)
      end
    end
    return
  end

  if event == "MAIL_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and isMailInteraction(arg1)) then
    -- Do NOT blindly re-read GetInboxNumItems() during MAIL_CLOSED (Blizzard often clears the inbox
    -- buffer before MAIL_CLOSED, which would wipe unlooted mail cache). MAIL_INBOX_UPDATE already
    -- saved the authoritative live state on every open/loot/delete!
    if ns.mailOpen and ns.inboxLoaded and (ns._inboxDirty or ns._inboxSnapQueued) then
      local rawNum = type(GetInboxNumItems) == "function" and GetInboxNumItems() or 0
      if (tonumber(rawNum) or 0) > 0 then
        ns.SaveInboxItemSnapshot()
      end
    end
    ns.mailOpen = false
    ns.inboxLoaded = false
    ns._inboxDirty = false
    ns._inboxSnapQueued = false
    ns.warnedThisOpen = false
    if ns.Engine and ns.Engine.OnMailClosed then ns.Engine:OnMailClosed() end
    if ns.Send and ns.Send.OnMailClosed then ns.Send:OnMailClosed() end
    if ns.Panel and ns.Panel.OnMailClosed then ns.Panel:OnMailClosed() end
    return
  end

  if event == "MAIL_INBOX_UPDATE" then
    if ns.mailOpen then
      ns.inboxLoaded = true
      queueInboxSnapshot()
    end
    if ns.Engine and ns.Engine.OnInboxUpdate then ns.Engine:OnInboxUpdate() end
    if ns.mailOpen and ns.db and ns.db.enabled and ns.db.warnExpiring and not ns.warnedThisOpen then
      local stats = ns.Engine and ns.Engine.stats
      if stats and stats.expiring > 0 then
        ns.warnedThisOpen = true
        ns.Print(ns.L("chatExpiringWarn", stats.expiring, ns.db.expiringDays or 3))
      end
    end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "MAIL_SUCCESS" or event == "MAIL_FAILED" then
    if event == "MAIL_SUCCESS" and ns.mailOpen then queueInboxSnapshot() end
    if event == "MAIL_FAILED" and ns.Send and ns.Send.OnSendFailed then ns.Send:OnSendFailed() end
    if ns.Engine and ns.Engine.OnMailResult then ns.Engine:OnMailResult(event == "MAIL_SUCCESS") end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "MAIL_SEND_SUCCESS" then
    if ns._handlingSendSuccess then return end
    ns._handlingSendSuccess = true
    if ns.Send and ns.Send.OnSendSuccess then ns.Send:OnSendSuccess()
    elseif ns.Send and ns.Send.ResetState then ns.Send:ResetState() end
    if ns.Panel and ns.Panel.OnSendSuccess then ns.Panel:OnSendSuccess() end
    ns._handlingSendSuccess = false
    return
  end

  if event == "MAIL_SEND_INFO_UPDATE" then
    if ns.Send and ns.Send.OnSendInfoUpdate then ns.Send:OnSendInfoUpdate() end
    if ns.Send and ns.Send.InvalidateBagSnapshot then ns.Send:InvalidateBagSnapshot() end
    if ns.Requests and ns.Requests.InvalidateCache then ns.Requests:InvalidateCache() end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "PLAYER_MONEY" then
    if ns.mailOpen and ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "BAG_UPDATE_DELAYED" then
    if ns.Send and ns.Send.InvalidateBagSnapshot then ns.Send:InvalidateBagSnapshot() end
    if ns.Send and ns.Send.InvalidateBoundCache then ns.Send:InvalidateBoundCache() end
    if ns.Requests and ns.Requests.InvalidateCache then ns.Requests:InvalidateCache() end
    if ns.mailOpen then
      if ns.Engine and ns.Engine.RefreshBagSlots then ns.Engine:RefreshBagSlots() end
      if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    end
    return
  end

  if event == "UI_ERROR_MESSAGE" then
    local errMsg = type(arg2) == "string" and arg2 or (type(arg1) == "string" and arg1 or nil)
    if ns.Engine and ns.Engine.OnUIError then ns.Engine:OnUIError(arg1, errMsg) end
    if ns.Send and ns.Send.OnUIError then ns.Send:OnUIError(arg1, errMsg) end
    return
  end

  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    local inCombat = (event == "PLAYER_REGEN_DISABLED")
    if ns.Gamepad and ns.Gamepad.OnCombatChanged then
      ns.Gamepad:OnCombatChanged(inCombat)
    end
    if ns.Panel and ns.Panel.OnCombatChanged then
      ns.Panel:OnCombatChanged(inCombat)
    end
    if ns.Settings and ns.Settings.OnCombatChanged then
      ns.Settings:OnCombatChanged(inCombat)
    end
    if not inCombat and ns._groupScanPending then
      scheduleGroupScan()
    end
    return
  end

  if event == "INPUT_DEVICE_INTERFACE_TRANSITION" or event == "GAME_PAD_ACTIVE_CHANGED" then
    if event == "GAME_PAD_ACTIVE_CHANGED" and ns.Compat.SetLiveGamepadActive then
      ns.Compat.SetLiveGamepadActive(arg1 == true)
    elseif ns.Compat and ns.Compat.IsGamepadMode then
      ns.Compat.IsGamepadMode()
    end
    if ns.Panel and ns.Panel.OnInputModeChanged then
      ns.Panel:OnInputModeChanged()
    elseif ns.Panel and ns.Panel.Refresh then
      ns.Panel:Refresh()
    end
    ns.UpdateInputHints()
    if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
    return
  end
end)

------------------------------------------------------------------------
-- Slash commands & Addon Compartment
------------------------------------------------------------------------

SLASH_PADMAIL1 = "/pm"
SLASH_PADMAIL2 = "/padmail"

SlashCmdList.PADMAIL = function(msg)
  ensureDB()
  local cmd = (tostring(msg or ""):match("^%s*(%S+)") or ""):lower()
  if cmd == "" or cmd == "config" or cmd == "settings" or cmd == "opt" then
    if ns.Settings and ns.Settings.Toggle then ns.Settings:Toggle() end
  elseif cmd == "show" or cmd == "toggle" then
    if ns.mailOpen then
      if ns.Panel and ns.Panel.Toggle then ns.Panel:Toggle() end
    else
      ns.Print(ns.L("chatNeedMailbox"))
    end
  elseif cmd == "blizzard" or cmd == "classic" then
    if ns.mailOpen and ns.Panel and ns.Panel.SwitchToBlizzardUI then
      ns.Panel:SwitchToBlizzardUI()
    else
      ns.Print(ns.L("chatNeedMailbox"))
    end
  elseif cmd == "take" or cmd == "all" then
    if not ns.mailOpen then ns.Print(ns.L("chatNeedMailbox")); return end
    ns.Engine:Start("all")
  elseif cmd == "money" or cmd == "gold" then
    if not ns.mailOpen then ns.Print(ns.L("chatNeedMailbox")); return end
    ns.Engine:Start("money")
  elseif cmd == "expiring" or cmd == "exp" then
    if not ns.mailOpen then ns.Print(ns.L("chatNeedMailbox")); return end
    ns.Engine:Start("expiring")
  elseif cmd == "ah" or cmd == "auction" then
    if not ns.mailOpen then ns.Print(ns.L("chatNeedMailbox")); return end
    ns.Engine:Start("ah")
  elseif cmd == "clean" or cmd == "empty" then
    if not ns.mailOpen then ns.Print(ns.L("chatNeedMailbox")); return end
    ns.Engine:Start("clean")
  elseif cmd == "stop" then
    ns.Engine:Stop(true)
    if ns.Send and ns.Send.CancelRequestedJob then ns.Send:CancelRequestedJob() end
    if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then ns.Panel:Refresh() end
  elseif cmd == "pad" then
    if ns.Gamepad and ns.Gamepad.DebugPrint then ns.Gamepad:DebugPrint() end
  elseif cmd == "dbgdrop" then
    local ui = ns.Panel and ns.Panel.sendUI
    local m = ui and ui.toMenu
    local r1 = m and m.rows and m.rows[1]
    local foci = {}
    if type(GetMouseFoci) == "function" then
      local ok, list = pcall(GetMouseFoci)
      if ok and type(list) == "table" then
        for i = 1, math.min(#list, 5) do
          local f = list[i]
          foci[#foci + 1] = string.format("%s(%s/%s)", tostring(f and f.GetName and f:GetName() or "anon"), tostring(f and f.GetFrameStrata and f:GetFrameStrata() or "?"), tostring(f and f.GetFrameLevel and f:GetFrameLevel() or "?"))
        end
      end
    elseif type(GetMouseFocus) == "function" then
      local f = GetMouseFocus()
      foci[1] = string.format("%s(%s/%s)", tostring(f and f.GetName and f:GetName() or "anon"), tostring(f and f.GetFrameStrata and f:GetFrameStrata() or "?"), tostring(f and f.GetFrameLevel and f:GetFrameLevel() or "?"))
    end
    ns.Print(string.format("menu=%s(%s/%s,over=%s) r1=%s(%s/%s,name=%s,over=%s) mouse=[%s]",
      tostring(m and m:IsShown() or false),
      tostring(m and m:GetFrameStrata() or "?"),
      tostring(m and m:GetFrameLevel() or "?"),
      tostring(m and m:IsMouseOver() or false),
      tostring(r1 and r1:IsShown() or false),
      tostring(r1 and r1:GetFrameStrata() or "?"),
      tostring(r1 and r1:GetFrameLevel() or "?"),
      tostring(r1 and r1.pmContactName or "nil"),
      tostring(r1 and r1:IsMouseOver() or false),
      table.concat(foci, ", ")))
  else
    ns.Print(ns.L("chatHelp"))
  end
end

function PadMail_OnAddonCompartmentClick()
  ensureDB()
  if ns.Settings and ns.Settings.Toggle then ns.Settings:Toggle() end
end

------------------------------------------------------------------------
-- Public Cross-Addon API (for PadBag / PadBank integration)
------------------------------------------------------------------------

_G.PadMailAPI = {
  Open = function()
    ensureDB()
    if ns.mailOpen and ns.Panel and ns.Panel.ShowForMailbox then
      ns.Panel:ShowForMailbox()
    elseif ns.Settings and ns.Settings.Open then
      ns.Settings:Open()
    end
  end,
  Close = function()
    if ns.Panel and ns.Panel.Hide then ns.Panel:Hide() end
  end,
  Toggle = function()
    ensureDB()
    if ns.mailOpen and ns.Panel and ns.Panel.frame then
      if ns.Panel.frame:IsShown() then ns.Panel:Hide() else ns.Panel:ShowForMailbox() end
    elseif ns.Settings and ns.Settings.Toggle then
      ns.Settings:Toggle()
    end
  end,
  IsShown = function()
    return ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() == true or false
  end,
  GetCachedItems = function(charName)
    return ns.GetCachedMailItems(charName)
  end,
  GetCacheRev = function()
    return ns.GetCacheRev()
  end,
  IsEnabled = function()
    ensureDB()
    return ns.db and ns.db.enabled == true and ns.db.autoOpen ~= false
  end,
  GetAutoOpenBags = function()
    ensureDB()
    return ns.db and ns.db.autoOpenBags ~= false
  end,
  SetAutoOpenBags = function(on)
    ensureDB()
    if ns._syncingCompanionAutoOpen then return end
    ns._syncingCompanionAutoOpen = true
    ns.Set("autoOpenBags", on == true)
    ns._syncingCompanionAutoOpen = nil
  end,
  IsLiveOpen = function()
    return ns.mailOpen == true
  end,
  IsSendTabOpen = function()
    return ns.mailOpen == true and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() == true and ns.Panel.activeTab == "send" or false
  end,
  SyncSendFrame = function()
    if ns.mailOpen and ns.Send and ns.Send.SyncHiddenSendFrame then
      ns.Send:SyncHiddenSendFrame(ns.Panel and ns.Panel.activeTab == "send")
    end
  end,
  AttachBagSlot = function(bag, slot)
    if not ns.mailOpen or not ns.Send or not ns.Send.AttachBagSlot then return false end
    return ns.Send:AttachBagSlot(bag, slot)
  end,
  SetPadActive = function(on)
    if not (ns.Panel and ns.Panel.frame) then return end
    if ns.Panel.SetBagFocus then
      ns.Panel:SetBagFocus(not (on == true), true)
    end
  end,
  Focus = function()
    if ns.Panel and ns.Panel.FocusSelf then ns.Panel:FocusSelf() end
  end,
  SyncDock = function()
    if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.ApplyPosition then
      ns.Panel:ApplyPosition()
    end
  end,
}
