-- PadMail: SavedVariables, defaults, alt/contact persistence, events, and slash commands.
local ADDON, ns = ...

ns.ADDON = ADDON
ns.VERSION = "0.3.0"

local DEFAULTS = {
  enabled = true,
  replaceBlizzard = true,   -- single unified PadMail window replacing Blizzard's MailFrame (taint-free)
  language = "auto",        -- "auto" | "enUS" | "plPL" | ...
  autoOpen = true,          -- show mailbox window on MAIL_SHOW
  autoOpenBags = true,      -- automatically open bags when opening mailbox
  dockSide = "auto",        -- kept for backwards compatibility / free drag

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
  autoFocus = true,         -- auto-focus PadMail on MAIL_SHOW in Gamepad Mode
  quickFocusKey = "PADRSTICK", -- "PADRSTICK" | "PADLSTICK" | "NONE"
  alwaysShowHints = false,  -- show gamepad button hints in MKB mode too

  -- Appearance
  panelScale = 100,         -- 75..135 (%)
  panelAlpha = 94,          -- 50..100 (%)
  compactMode = false,      -- tighter spacing for smaller screens / Steam Deck

  -- Persistent state (preserved on ResetDefaults)
  window = nil,             -- settings window saved position
  panelPos = nil,           -- free dock saved position
  alts = {},                -- [realmKey][charName] = { class, lastSeen, profs = { [profKey] = rank } }
  recent = {},              -- [realmKey] = { name1, name2, ... }
  favorites = {},           -- [realmKey] = { [name] = true }
  profOverrides = {},       -- [realmKey] = { [profKey] = "Recipient Name" }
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
  if type(PadMailDB) ~= "table" then PadMailDB = {} end
  for k, v in pairs(DEFAULTS) do
    if PadMailDB[k] == nil then
      PadMailDB[k] = type(v) == "table" and copyTable(v) or v
    end
  end
  if type(PadMailDB.alts) ~= "table" then PadMailDB.alts = {} end
  if type(PadMailDB.recent) ~= "table" then PadMailDB.recent = {} end
  if type(PadMailDB.favorites) ~= "table" then PadMailDB.favorites = {} end
  if type(PadMailDB.profOverrides) ~= "table" then PadMailDB.profOverrides = {} end
  PadMailDB._padDiag = nil
  ns.db = PadMailDB
end

function ns.Print(msg)
  if type(DEFAULT_CHAT_FRAME) == "table" and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
    DEFAULT_CHAT_FRAME:AddMessage(ns.L("chatPrefix") .. tostring(msg))
  end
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
      for _, n in ipairs(ns.db.recent[key]) do existing[n:lower()] = true end
      for _, n in ipairs(oldRecent) do
        if isValidMigratedName(n) and not existing[n:lower()] then
          existing[n:lower()] = true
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
      local firstLow = firstName:lower()
      for i = #rec, 1, -1 do
        if type(rec[i]) == "string" and rec[i]:lower() == firstLow then
          table.remove(rec, i)
        end
      end
    end
  end
end

function ns.RecordCurrentCharacter()
  if not ns.db then return end
  local name, firstName = ns.Compat.GetPlayerName()
  if type(name) ~= "string" or name == "" then return end
  local classToken
  if type(UnitClass) == "function" then
    local _, token = UnitClass("player")
    if ns.Compat.IsReadable(token) and type(token) == "string" and token ~= "" then
      classToken = token
    end
  end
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
    lastSeen = type(time) == "function" and time() or 0,
    profs = profs,
  }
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
-- Returns { recipient, class, rank, isOverride, selfRank }.
function ns.ResolveProfessionRecipient(profKey)
  local result = { recipient = nil, class = nil, rank = nil, isOverride = false, selfRank = nil }
  if not ns.db or type(profKey) ~= "string" then return result end
  local key = ns.RealmKey()
  local alts = ns.db.alts[key] or {}
  local player, playerFirst = ns.Compat.GetPlayerName()
  local playerLow = (player or ""):lower()
  local playerFirstLow = (player and playerFirst and player ~= playerFirst) and playerFirst:lower() or nil

  if player and type(alts[player]) == "table" and type(alts[player].profs) == "table" then
    result.selfRank = tonumber(alts[player].profs[profKey])
  end

  if ns.db.overrideProfessionMails then
    local ovr = ns.GetProfessionOverride(profKey)
    if ovr then
      result.recipient = ovr
      result.isOverride = true
      local ovrLow = ovr:lower()
      for altName, info in pairs(alts) do
        if altName:lower() == ovrLow and type(info) == "table" then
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
    local low = altName:lower()
    local isSelf = (low == playerLow) or (playerFirstLow ~= nil and low == playerFirstLow)
    if not isSelf and type(info) == "table" and type(info.profs) == "table" then
      local r = tonumber(info.profs[profKey]) or 0
      if r > 0 then
        local seen = tonumber(info.lastSeen) or 0
        if r > bestRank or (r == bestRank and (seen > bestSeen or (seen == bestSeen and altName:lower() < (bestName or ""):lower()))) then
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
  if name == "" then return end
  local key = ns.RealmKey()
  local list = ns.db.recent[key]
  if type(list) ~= "table" then
    list = {}
    ns.db.recent[key] = list
  end
  for i = #list, 1, -1 do
    if list[i]:lower() == name:lower() then
      table.remove(list, i)
    end
  end
  table.insert(list, 1, name)
  while #list > 15 do table.remove(list) end
end

function ns.IsFavoriteRecipient(name)
  if not ns.db or type(name) ~= "string" then return false end
  local favs = ns.db.favorites[ns.RealmKey()]
  return type(favs) == "table" and favs[name] == true
end

function ns.ToggleFavoriteRecipient(name)
  if not ns.db or type(name) ~= "string" or name == "" then return end
  local key = ns.RealmKey()
  ns.db.favorites[key] = ns.db.favorites[key] or {}
  if ns.db.favorites[key][name] then
    ns.db.favorites[key][name] = nil
  else
    ns.db.favorites[key][name] = true
  end
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
end

-- Returns sorted list of { name, class, isAlt, isFavorite } excluding the currently logged-in character.
function ns.GetContacts()
  if not ns.db then return {} end
  local key = ns.RealmKey()
  local player, playerFirst = ns.Compat.GetPlayerName()
  local playerLow = (player or ""):lower()
  local playerFirstLow = (player and playerFirst and player ~= playerFirst) and playerFirst:lower() or nil
  local function isSelfName(low)
    return low == playerLow or (playerFirstLow ~= nil and low == playerFirstLow)
  end
  local seen = {}
  local out = {}

  local favs = ns.db.favorites[key] or {}
  local alts = ns.db.alts[key] or {}
  local recent = ns.db.recent[key] or {}

  for altName, info in pairs(alts) do
    local low = altName:lower()
    if not isSelfName(low) then
      seen[low] = true
      out[#out + 1] = {
        name = altName,
        class = type(info) == "table" and info.class or nil,
        profs = type(info) == "table" and info.profs or nil,
        isAlt = true,
        isFavorite = favs[altName] == true,
      }
    end
  end

  for _, recName in ipairs(recent) do
    local low = recName:lower()
    if not isSelfName(low) and not seen[low] then
      seen[low] = true
      out[#out + 1] = {
        name = recName,
        class = nil,
        isAlt = false,
        isFavorite = favs[recName] == true,
      }
    end
  end

  for favName in pairs(favs) do
    local low = favName:lower()
    if not isSelfName(low) and not seen[low] then
      seen[low] = true
      out[#out + 1] = {
        name = favName,
        class = nil,
        isAlt = false,
        isFavorite = true,
      }
    end
  end

  table.sort(out, function(a, b)
    if a.isFavorite ~= b.isFavorite then return a.isFavorite end
    if a.isAlt ~= b.isAlt then return a.isAlt end
    return a.name:lower() < b.name:lower()
  end)
  return out
end

------------------------------------------------------------------------
-- Settings mutation & reset
------------------------------------------------------------------------

function ns.Set(key, value)
  if not ns.db then return end
  ns.db[key] = value
  if key == "language" then
    ns.UpdateLanguage()
    if ns.Settings and ns.Settings.Relocalize then ns.Settings:Relocalize() end
    if ns.Panel and ns.Panel.Relocalize then ns.Panel:Relocalize() end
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
  local keepOvr = ns.db.profOverrides
  for k, v in pairs(DEFAULTS) do
    if k ~= "alts" and k ~= "recent" and k ~= "favorites" and k ~= "profOverrides" then
      ns.db[k] = type(v) == "table" and copyTable(v) or v
    end
  end
  ns.db.alts = keepAlts
  ns.db.recent = keepRecent
  ns.db.favorites = keepFavs
  ns.db.profOverrides = keepOvr
  ns.UpdateLanguage()
  if ns.Settings and ns.Settings.Relocalize then ns.Settings:Relocalize() end
  if ns.Panel and ns.Panel.Relocalize then ns.Panel:Relocalize() end
  if ns.Panel and ns.Panel.ApplySettings then ns.Panel:ApplySettings() end
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  if ns.Settings and ns.Settings.Refresh then ns.Settings:Refresh() end
end

------------------------------------------------------------------------
-- Event hub
------------------------------------------------------------------------

local events = CreateFrame("Frame")
local registeredEvents = {
  "ADDON_LOADED",
  "PLAYER_LOGIN",
  "PLAYER_ENTERING_WORLD",
  "SKILL_LINES_CHANGED",
  "TRADE_SKILL_SHOW",
  "MAIL_SHOW",
  "MAIL_CLOSED",
  "MAIL_INBOX_UPDATE",
  "MAIL_SUCCESS",
  "MAIL_FAILED",
  "MAIL_SEND_SUCCESS",
  "MAIL_SEND_INFO_UPDATE",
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
    ensureDB()
    ns.UpdateLanguage()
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
    ns.UpdateLanguage()
    ns.RecordCurrentCharacter()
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

  if event == "MAIL_SHOW" then
    ns.mailOpen = true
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

  if event == "MAIL_CLOSED" then
    ns.mailOpen = false
    ns.warnedThisOpen = false
    if ns.Engine and ns.Engine.OnMailClosed then ns.Engine:OnMailClosed() end
    if ns.Panel and ns.Panel.OnMailClosed then ns.Panel:OnMailClosed() end
    return
  end

  if event == "MAIL_INBOX_UPDATE" then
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
    if ns.Engine and ns.Engine.OnMailResult then ns.Engine:OnMailResult(event == "MAIL_SUCCESS") end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "MAIL_SEND_SUCCESS" then
    if ns._handlingSendSuccess then return end
    ns._handlingSendSuccess = true
    if ns.Send and ns.Send.ResetState then ns.Send:ResetState() end
    if ns.Panel and ns.Panel.OnSendSuccess then ns.Panel:OnSendSuccess() end
    ns._handlingSendSuccess = false
    return
  end

  if event == "MAIL_SEND_INFO_UPDATE" then
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    return
  end

  if event == "BAG_UPDATE_DELAYED" then
    if ns.mailOpen then
      if ns.Engine and ns.Engine.RefreshBagSlots then ns.Engine:RefreshBagSlots() end
      if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    end
    return
  end

  if event == "UI_ERROR_MESSAGE" then
    if ns.Engine and ns.Engine.OnUIError then ns.Engine:OnUIError(arg1, arg2) end
    return
  end

  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    if ns.Gamepad and ns.Gamepad.OnCombatChanged then
      ns.Gamepad:OnCombatChanged(event == "PLAYER_REGEN_DISABLED")
    end
    return
  end

  if event == "INPUT_DEVICE_INTERFACE_TRANSITION" or event == "GAME_PAD_ACTIVE_CHANGED" then
    if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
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
  elseif cmd == "pad" then
    if ns.Gamepad and ns.Gamepad.DebugPrint then ns.Gamepad:DebugPrint() end
  else
    ns.Print(ns.L("chatHelp"))
  end
end

function PadMail_OnAddonCompartmentClick()
  ensureDB()
  if ns.Settings and ns.Settings.Toggle then ns.Settings:Toggle() end
end
