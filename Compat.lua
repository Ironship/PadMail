-- PadMail: cross-client compatibility helpers (WoW Forever 16001, Classic Era, TBC, Retail),
-- safe container APIs, gold formatting, gamepad mode detection, and native controller glyphs.
local ADDON, ns = ...

local Compat = {}
ns.Compat = Compat

local issecret = issecretvalue

function Compat.IsReadable(value)
  return not issecret or not issecret(value)
end

function Compat.InCombat()
  return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

function Compat.Barrier(...)
  local call = securecallfunction
  if type(call) ~= "function" then return pcall(...) end
  return pcall(call, ...)
end

-- Pure Lua 5.1 UTF-8 case-folding for ASCII, Cyrillic (А-Я, Ё), Latin-1 (À-Þ), and Polish (Ą Ć Ę Ł Ń Ó Ś Ź Ż).
local UTF8_LOWER_MAP = {
  ["\195\128"]="\195\160", ["\195\129"]="\195\161", ["\195\130"]="\195\162", ["\195\131"]="\195\163",
  ["\195\132"]="\195\164", ["\195\133"]="\195\165", ["\195\134"]="\195\166", ["\195\135"]="\195\167",
  ["\195\136"]="\195\168", ["\195\137"]="\195\169", ["\195\138"]="\195\170", ["\195\139"]="\195\171",
  ["\195\140"]="\195\172", ["\195\141"]="\195\173", ["\195\142"]="\195\174", ["\195\143"]="\195\175",
  ["\195\144"]="\195\176", ["\195\145"]="\195\177", ["\195\146"]="\195\178", ["\195\147"]="\195\179",
  ["\195\148"]="\195\180", ["\195\149"]="\195\181", ["\195\150"]="\195\182", ["\195\152"]="\195\184",
  ["\195\153"]="\195\185", ["\195\154"]="\195\186", ["\195\155"]="\195\187", ["\195\156"]="\195\188",
  ["\195\157"]="\195\189", ["\195\158"]="\195\190",
  -- Polish Latin Extended-A: Ą Ć Ę Ł Ń Ś Ź Ż
  ["\196\132"]="\196\133", ["\196\134"]="\196\135", ["\196\152"]="\196\153", ["\197\129"]="\197\130",
  ["\197\131"]="\197\132", ["\197\154"]="\197\155", ["\197\185"]="\197\186", ["\197\187"]="\197\188",
  -- Czech/Slovak/Hungarian/Turkish/French Latin Extended-A: Č Š Ž Ř Ě Ů Ő Ű Ğ Ş Œ Ÿ
  ["\196\140"]="\196\141", ["\197\160"]="\197\161", ["\197\189"]="\197\190", ["\197\152"]="\197\153",
  ["\196\154"]="\196\155", ["\197\174"]="\197\175", ["\197\144"]="\197\145", ["\197\176"]="\197\177",
  ["\196\158"]="\196\159", ["\197\158"]="\197\159", ["\197\146"]="\197\147", ["\197\184"]="\195\191",
  -- Cyrillic: Ё (D0 81 -> D1 91), А-П (D0 90..9F -> D0 B0..BF), Р-Я (D0 A0..AF -> D1 80..8F)
  ["\208\129"]="\209\145",
  ["\208\144"]="\208\176", ["\208\145"]="\208\177", ["\208\146"]="\208\178", ["\208\147"]="\208\179",
  ["\208\148"]="\208\180", ["\208\149"]="\208\181", ["\208\150"]="\208\182", ["\208\151"]="\208\183",
  ["\208\152"]="\208\184", ["\208\153"]="\208\185", ["\208\154"]="\208\186", ["\208\155"]="\208\187",
  ["\208\156"]="\208\188", ["\208\157"]="\208\189", ["\208\158"]="\208\190", ["\208\159"]="\208\191",
  ["\208\160"]="\209\128", ["\208\161"]="\209\129", ["\208\162"]="\209\130", ["\208\163"]="\209\131",
  ["\208\164"]="\209\132", ["\208\165"]="\209\133", ["\208\166"]="\209\134", ["\208\167"]="\209\135",
  ["\208\168"]="\209\136", ["\208\169"]="\209\137", ["\208\170"]="\209\138", ["\208\171"]="\209\139",
  ["\208\172"]="\209\140", ["\208\173"]="\209\141", ["\208\174"]="\209\142", ["\208\175"]="\209\143",
}

function Compat.LowerUTF8(str)
  if type(str) ~= "string" or str == "" then return "" end
  local low = str:lower()
  if not low:find("[\195\196\197\208]") then return low end
  return (low:gsub("[\195\196\197\208][\128-\191]", UTF8_LOWER_MAP))
end

------------------------------------------------------------------------
-- Gamepad Mode & Native Controller Glyphs
------------------------------------------------------------------------

Compat.livePadActive = nil
Compat.isGamepadMode = false

local function queryInterfaceStyleGamepad()
  if type(C_InputInterfaceStyle) == "table" and type(C_InputInterfaceStyle.GetCurrentStyle) == "function"
      and type(Enum) == "table" and type(Enum.InputDeviceInterfaceType) == "table" then
    local ok, style = pcall(C_InputInterfaceStyle.GetCurrentStyle)
    if ok and style ~= nil then
      return style == Enum.InputDeviceInterfaceType.Gamepad
    end
  end
  return nil
end

function Compat.SetLiveGamepadActive(active)
  if active == true or active == false then
    Compat.livePadActive = active
    Compat.isGamepadMode = active
  end
end

function Compat.InitInputMode()
  local stylePad = queryInterfaceStyleGamepad()
  if stylePad ~= nil then
    Compat.livePadActive = stylePad
    Compat.isGamepadMode = stylePad
    return stylePad
  end
  if ConsolePort and type(ConsolePort.IsCursorActive) == "function" then
    local ok, active = pcall(ConsolePort.IsCursorActive, ConsolePort)
    if ok and active then
      Compat.livePadActive = true
      Compat.isGamepadMode = true
      return true
    end
  end
  if type(C_GamePad) == "table" and type(C_GamePad.IsEnabled) == "function" then
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if ok and enabled then
      if type(IsGamePadFreelookEnabled) == "function" then
        local ok2, fl = pcall(IsGamePadFreelookEnabled)
        if ok2 and fl then
          Compat.livePadActive = true
          Compat.isGamepadMode = true
          return true
        end
      end
      if type(IsGamePadCursorControlEnabled) == "function" then
        local ok3, cur = pcall(IsGamePadCursorControlEnabled)
        if ok3 and cur then
          Compat.livePadActive = true
          Compat.isGamepadMode = true
          return true
        end
      end
    end
  end
  Compat.livePadActive = false
  Compat.isGamepadMode = false
  return false
end

function Compat.IsGamepadMode()
  local stylePad = queryInterfaceStyleGamepad()
  if stylePad ~= nil then
    Compat.isGamepadMode = stylePad
    return stylePad
  end
  if ConsolePort and type(ConsolePort.IsCursorActive) == "function" then
    local ok, active = pcall(ConsolePort.IsCursorActive, ConsolePort)
    if ok and active then
      Compat.isGamepadMode = true
      return true
    end
  end
  if Compat.livePadActive ~= nil then
    Compat.isGamepadMode = (Compat.livePadActive == true)
    return Compat.isGamepadMode
  end
  if type(InputUtil) == "table" and type(InputUtil.IsGamepadUIEnabled) == "function" then
    local ok, uiPad = pcall(InputUtil.IsGamepadUIEnabled)
    if ok and type(uiPad) == "boolean" then
      Compat.isGamepadMode = uiPad
      return uiPad
    end
  end
  if type(C_GamePad) == "table" and type(C_GamePad.IsEnabled) == "function" then
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if ok and enabled then
      if type(IsGamePadFreelookEnabled) == "function" then
        local ok2, fl = pcall(IsGamePadFreelookEnabled)
        if ok2 and fl then
          Compat.isGamepadMode = true
          return true
        end
      end
      if type(IsGamePadCursorControlEnabled) == "function" then
        local ok3, cur = pcall(IsGamePadCursorControlEnabled)
        if ok3 and cur then
          Compat.isGamepadMode = true
          return true
        end
      end
    end
  end
  Compat.isGamepadMode = false
  return false
end

function Compat.NotifyInputActivity(isPad)
  isPad = (isPad == true)
  local prev = Compat.IsGamepadMode()
  Compat.livePadActive = isPad
  local now = Compat.IsGamepadMode()
  if now ~= prev then
    if ns.Panel and ns.Panel.frame and ns.Panel.OnInputModeChanged then
      ns.Panel:OnInputModeChanged()
    elseif ns.Gamepad then
      if not now and ns.Gamepad.ClearSelection then ns.Gamepad:ClearSelection() end
      if ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
    end
    if type(ns.UpdateInputHints) == "function" then
      ns.UpdateInputHints()
    end
  end
end

function Compat.OnScreenKeyboardOpen()
  local kb = _G.ClassicConsoleGamepadUIKeyboard
  return type(kb) == "table" and type(kb.IsShown) == "function" and kb:IsShown() == true
end

function Compat.ConsolePortActive()
  return ConsolePort and type(ConsolePort.IsCursorActive) == "function" and ConsolePort:IsCursorActive() == true
end

local FALLBACK_GLYPHS = {
  PAD1 = "[A]",
  PAD2 = "[B]",
  PAD3 = "[X]",
  PAD4 = "[Y]",
  PADDUP = "[Up]",
  PADDDOWN = "[Dn]",
  PADDLEFT = "[Lt]",
  PADDRIGHT = "[Rt]",
  PADLSHOULDER = "[LB]",
  PADRSHOULDER = "[RB]",
  PADLTRIGGER = "[LT]",
  PADRTRIGGER = "[RT]",
  PADLSTICK = "[L3]",
  PADRSTICK = "[R3]",
}

-- Returns native controller atlas markup on Forever/Retail, ConsolePort glyph, or clean text fallback.
function Compat.KeyGlyph(key, size)
  size = size or 18
  if type(InputIconTextureSetUtility) == "table"
      and type(InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture) == "function"
      and type(CreateAtlasMarkup) == "function" then
    local ok, atlas = pcall(InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture, key)
    if ok and type(atlas) == "string" and atlas ~= "" then
      return CreateAtlasMarkup(atlas, size, size)
    end
  end
  if ConsolePort and type(ConsolePort.GetFormattedButtonCombination) == "function" then
    local ok, glyph = pcall(ConsolePort.GetFormattedButtonCombination, ConsolePort, key, "")
    if ok and type(glyph) == "string" and glyph ~= "" then return glyph end
  end
  return FALLBACK_GLYPHS[key] or (type(GetBindingText) == "function" and GetBindingText(key, 1)) or tostring(key)
end

function Compat.ShouldShowGamepadHints()
  if ns.db and ns.db.alwaysShowHints then return true end
  return Compat.IsGamepadMode()
end

function Compat.ShouldShowMouseHints()
  return not Compat.ShouldShowGamepadHints()
end

------------------------------------------------------------------------
-- Container / Bag APIs (Classic + Forever + Retail)
------------------------------------------------------------------------

function Compat.GetBagNumSlots(bag)
  if type(C_Container) == "table" and type(C_Container.GetContainerNumSlots) == "function" then
    return C_Container.GetContainerNumSlots(bag) or 0
  end
  if type(GetContainerNumSlots) == "function" then
    return GetContainerNumSlots(bag) or 0
  end
  return 0
end

function Compat.GetBagFreeSlots(bag)
  if type(C_Container) == "table" and type(C_Container.GetContainerNumFreeSlots) == "function" then
    return C_Container.GetContainerNumFreeSlots(bag)
  end
  if type(GetContainerNumFreeSlots) == "function" then
    return GetContainerNumFreeSlots(bag)
  end
  return 0, 0
end

-- Counts free slots in general-purpose bags (bagType == 0; excludes quivers, ammo, soul bags, reagent bags).
function Compat.CountFreeBagSlots()
  local total = 0
  local maxBag = NUM_BAG_SLOTS or 4
  for bag = 0, maxBag do
    local free, bagType = Compat.GetBagFreeSlots(bag)
    if type(free) == "number" and (bagType == nil or bagType == 0) then
      total = total + free
    end
  end
  return total
end

-- Highest bag index to scan when attaching items to outgoing mail (includes Retail Reagent Bag #5).
function Compat.GetMaxSendBagIndex()
  local maxBag = NUM_BAG_SLOTS or 4
  if type(Enum) == "table" and type(Enum.BagIndex) == "table" and type(Enum.BagIndex.ReagentBag) == "number" then
    if Enum.BagIndex.ReagentBag > maxBag then
      maxBag = Enum.BagIndex.ReagentBag
    end
  end
  return maxBag
end

function Compat.GetBagItemInfo(bag, slot)
  if type(C_Container) == "table" and type(C_Container.GetContainerItemInfo) == "function" then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if type(info) == "table" then
      return info.itemID, info.hyperlink, info.stackCount, info.isLocked, info.isBound, info.quality
    end
    return nil
  end
  if type(GetContainerItemInfo) == "function" then
    local _, count, locked, quality, _, _, link, _, _, itemID = GetContainerItemInfo(bag, slot)
    return itemID, link, count, locked, nil, quality
  end
  return nil
end

function Compat.PickupBagItem(bag, slot)
  if type(C_Container) == "table" and type(C_Container.PickupContainerItem) == "function" then
    return C_Container.PickupContainerItem(bag, slot)
  end
  if type(PickupContainerItem) == "function" then
    return PickupContainerItem(bag, slot)
  end
end

function Compat.SplitBagItem(bag, slot, count)
  if type(C_Container) == "table" and type(C_Container.SplitContainerItem) == "function" then
    return C_Container.SplitContainerItem(bag, slot, count)
  end
  if type(SplitContainerItem) == "function" then
    return SplitContainerItem(bag, slot, count)
  end
end

-- Universal bag open/close/toggle across Blizzard default bags, Baganator, Bagnon, ElvUI, etc.
local cachedAddonBagFrames
local function findAddonBagFrames()
  if cachedAddonBagFrames and #cachedAddonBagFrames > 0 then return cachedAddonBagFrames end
  local list = {}
  for _, name in ipairs({
    "ElvUI_ContainerFrame",
    "BagnonInventory1",
    "CombuctorFrameinventory",
    "BetterBagsBagBackpack",
  }) do
    if type(_G[name]) == "table" then
      list[#list + 1] = _G[name]
    end
  end
  if type(_G.Baganator) == "table" then
    for k, v in pairs(_G) do
      if type(k) == "string" and k:match("^Baganator_.*BackpackViewFrame") and type(v) == "table" then
        list[#list + 1] = v
      end
    end
  end
  if #list > 0 then cachedAddonBagFrames = list end
  return list
end

local function isFrameVisible(f)
  return type(f) == "table" and ((f.IsVisible and f:IsVisible()) or (not f.IsVisible and f.IsShown and f:IsShown())) == true
end

local function isPadBagActive()
  local api = _G.PadBagAPI
  if type(api) ~= "table" then return false end
  if type(api.IsReplacing) == "function" then
    local ok, active = pcall(api.IsReplacing)
    return ok and active == true
  end
  if type(api.IsEnabled) == "function" then
    local ok, enabled = pcall(api.IsEnabled)
    return ok and enabled == true
  end
  return type(api.Open) == "function"
end

function Compat.IsAnyBagOpen()
  if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown() then
    return true
  end
  -- PadBag and Baganator reparent Blizzard's ContainerFrameCombinedBags / ContainerFrame1..6
  -- into a hidden host frame, so Blizzard's MailFrame calling OpenAllBags marks IsBagOpen(0)
  -- and :IsShown() true even while the player's bags are actually closed.
  if isPadBagActive() then
    return false
  end
  if type(_G.Baganator) == "table" then
    for _, f in ipairs(findAddonBagFrames()) do
      if isFrameVisible(f) then return true end
    end
    return false
  end

  if isFrameVisible(_G.ContainerFrameCombinedBags) then
    return true
  end
  for i = 1, 6 do
    if isFrameVisible(_G["ContainerFrame" .. i]) then
      return true
    end
  end
  for _, f in ipairs(findAddonBagFrames()) do
    if isFrameVisible(f) then return true end
  end
  return false
end

function Compat.OpenBags()
  if Compat.InCombat() or Compat.IsAnyBagOpen() then return false end
  if isPadBagActive() and type(_G.PadBagAPI.Open) == "function" then
    pcall(_G.PadBagAPI.Open, true)
    return Compat.IsAnyBagOpen()
  end
  if Compat.IsGamepadMode() then return false end
  if type(_G.Baganator) == "table" and type(ToggleAllBags) == "function" then
    pcall(ToggleAllBags)
    return Compat.IsAnyBagOpen()
  end
  if type(OpenAllBags) == "function" then
    pcall(OpenAllBags)
    if Compat.IsAnyBagOpen() then return true end
  end
  if type(ToggleAllBags) == "function" then
    pcall(ToggleAllBags)
    return Compat.IsAnyBagOpen()
  end
  return false
end

function Compat.CloseBags()
  if Compat.InCombat() or not Compat.IsAnyBagOpen() then return end
  if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown()
      and type(_G.PadBagAPI.Close) == "function" then
    pcall(_G.PadBagAPI.Close)
    return
  end
  if Compat.IsGamepadMode() then return end
  if type(_G.Baganator) == "table" and type(ToggleAllBags) == "function" then
    pcall(ToggleAllBags)
    return
  end
  if type(CloseAllBags) == "function" then
    pcall(CloseAllBags)
    return
  end
  if type(ToggleAllBags) == "function" then
    pcall(ToggleAllBags)
  end
end

function Compat.ToggleBags()
  if Compat.InCombat() then return end
  if (type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown()
      and type(_G.PadBagAPI.Toggle) == "function")
      or (isPadBagActive() and type(_G.PadBagAPI.Toggle) == "function") then
    pcall(_G.PadBagAPI.Toggle)
    return
  end
  if Compat.IsGamepadMode() then return end
  if type(ToggleAllBags) == "function" then
    pcall(ToggleAllBags)
  elseif Compat.IsAnyBagOpen() then
    Compat.CloseBags()
  else
    Compat.OpenBags()
  end
end

function Compat.GetItemInfo(item)
  if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
    return C_Item.GetItemInfo(item)
  end
  if type(GetItemInfo) == "function" then
    return GetItemInfo(item)
  end
  return nil
end

function Compat.GetItemInfoInstant(item)
  if type(C_Item) == "table" and type(C_Item.GetItemInfoInstant) == "function" then
    return C_Item.GetItemInfoInstant(item)
  end
  if type(GetItemInfoInstant) == "function" then
    return GetItemInfoInstant(item)
  end
  return nil
end

function Compat.GetItemQualityColor(quality)
  if type(C_Item) == "table" and type(C_Item.GetItemQualityColor) == "function" then
    return C_Item.GetItemQualityColor(quality)
  end
  if type(GetItemQualityColor) == "function" then
    return GetItemQualityColor(quality)
  end
  local q = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[quality]
  if type(q) == "table" then return q.r, q.g, q.b end
  return 0.6, 0.5, 0.3
end

------------------------------------------------------------------------
-- Gold Formatting (native WoW coin icons everywhere) & Sounds
------------------------------------------------------------------------

local ICON_GOLD   = "|TInterface\\MoneyFrame\\UI-GoldIcon:13:13:0:0|t"
local ICON_SILVER = "|TInterface\\MoneyFrame\\UI-SilverIcon:13:13:0:0|t"
local ICON_COPPER = "|TInterface\\MoneyFrame\\UI-CopperIcon:13:13:0:0|t"

function Compat.FormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then
    return "|cffffffff0|r" .. ICON_COPPER
  end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if g > 0 then
    return string.format("|cffffffff%d|r%s |cffffffff%d|r%s |cffffffff%d|r%s", g, ICON_GOLD, s, ICON_SILVER, c, ICON_COPPER)
  elseif s > 0 then
    return string.format("|cffffffff%d|r%s |cffffffff%d|r%s", s, ICON_SILVER, c, ICON_COPPER)
  end
  return string.format("|cffffffff%d|r%s", c, ICON_COPPER)
end

function Compat.FormatMoneyCompact(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then
    return "|cffa89f8f0|r" .. ICON_COPPER
  end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  if g >= 100 then
    return string.format("|cffffffff%d|r%s", g, ICON_GOLD)
  elseif g > 0 then
    return string.format("|cffffffff%d|r%s |cffffffff%d|r%s", g, ICON_GOLD, s, ICON_SILVER)
  elseif s > 0 then
    return string.format("|cffffffff%d|r%s |cffffffff%d|r%s", s, ICON_SILVER, c, ICON_COPPER)
  end
  return string.format("|cffffffff%d|r%s", c, ICON_COPPER)
end

function Compat.PlaySound(kind)
  if not (ns.db and ns.db.playSound) then return end
  if type(PlaySound) ~= "function" then return end
  local kit = SOUNDKIT
  if kind == "done" then
    pcall(PlaySound, kit and kit.IG_QUEST_LIST_COMPLETE or 878)
  elseif kind == "warn" then
    pcall(PlaySound, kit and kit.IG_QUEST_LOG_ABANDON_QUEST or 847)
  elseif kind == "click" then
    pcall(PlaySound, kit and kit.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
  end
end

function Compat.ClassColorHex(classToken)
  local colors = RAID_CLASS_COLORS
  local c = colors and classToken and colors[classToken]
  if type(c) == "table" and c.r and c.g and c.b then
    return string.format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
  end
  return "ffffff"
end

function Compat.ClassColorRGB(classToken)
  local colors = RAID_CLASS_COLORS
  local c = colors and classToken and colors[classToken]
  if type(c) == "table" and c.r and c.g and c.b then
    return c.r, c.g, c.b
  end
  return 0.95, 0.90, 0.78
end

local CLASS_NAME_FALLBACK = {
  WARRIOR = "Warrior",
  PALADIN = "Paladin",
  HUNTER = "Hunter",
  ROGUE = "Rogue",
  PRIEST = "Priest",
  DEATHKNIGHT = "Death Knight",
  SHAMAN = "Shaman",
  MAGE = "Mage",
  WARLOCK = "Warlock",
  MONK = "Monk",
  DRUID = "Druid",
  DEMONHUNTER = "Demon Hunter",
  EVOKER = "Evoker",
}

function Compat.LocalizedClassName(classToken)
  if type(classToken) ~= "string" or classToken == "" then return "" end
  local upper = classToken:upper()
  local male = _G.LOCALIZED_CLASS_NAMES_MALE
  if type(male) == "table" and type(male[upper]) == "string" and male[upper] ~= "" then
    return male[upper]
  end
  local female = _G.LOCALIZED_CLASS_NAMES_FEMALE
  if type(female) == "table" and type(female[upper]) == "string" and female[upper] ~= "" then
    return female[upper]
  end
  return CLASS_NAME_FALLBACK[upper] or (upper:sub(1, 1) .. upper:sub(2):lower())
end

Compat.ACTION_ICONS = {
  take   = "Interface\\AddOns\\PadMail\\Media\\Actions\\take.tga",
  money  = "Interface\\AddOns\\PadMail\\Media\\Actions\\money.tga",
  read   = "Interface\\AddOns\\PadMail\\Media\\Actions\\read.tga",
  detach = "Interface\\AddOns\\PadMail\\Media\\Actions\\detach.tga",
}

function Compat.IconMarkup(path, size)
  size = size or 14
  local s = tostring(path)
  if s:find("Media\\Actions\\", 1, true) or s:find("Media/Actions/", 1, true) then
    return string.format("|T%s:%d:%d:0:0|t", s, size, size)
  end
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", s, size, size)
end

------------------------------------------------------------------------
-- Profession Registry & Cross-Client Detection (Forever, Classic, Retail)
------------------------------------------------------------------------

-- Single source of truth for profession icons, skillLineIDs, localized spell lookup, and item matching.
ns.PROFESSIONS = {
  {
    key = "alchemy",
    skillLineID = 171,
    spellID = 2259,
    english = "Alchemy",
    labelKey = "profAlchemy",
    shortKey = "profAlchemyShort",
    icon = "Interface\\Icons\\Trade_Alchemy",
    tradeSub = { [9] = true }, -- Herbs
    recipeSub = 6,
  },
  {
    key = "blacksmithing",
    skillLineID = 164,
    spellID = 2018,
    english = "Blacksmithing",
    labelKey = "profBlacksmithing",
    shortKey = "profBlacksmithingShort",
    icon = "Interface\\Icons\\Trade_BlackSmithing",
    tradeSub = { [7] = true }, -- Metal & Stone
    recipeSub = 4,
  },
  {
    key = "enchanting",
    skillLineID = 333,
    spellID = 7411,
    english = "Enchanting",
    labelKey = "profEnchanting",
    shortKey = "profEnchantingShort",
    icon = "Interface\\Icons\\Trade_Engraving",
    tradeSub = { [12] = true }, -- Enchanting mats
    recipeSub = 8,
  },
  {
    key = "engineering",
    skillLineID = 202,
    spellID = 4036,
    english = "Engineering",
    labelKey = "profEngineering",
    shortKey = "profEngineeringShort",
    icon = "Interface\\Icons\\Trade_Engineering",
    tradeSub = { [1] = true, [2] = true, [3] = true, [7] = true }, -- Parts, Explosives, Devices, Metal & Stone
    recipeSub = 3,
  },
  {
    key = "leatherworking",
    skillLineID = 165,
    spellID = 2108,
    english = "Leatherworking",
    labelKey = "profLeatherworking",
    shortKey = "profLeatherworkingShort",
    icon = "Interface\\Icons\\Trade_LeatherWorking",
    tradeSub = { [6] = true }, -- Leather
    recipeSub = 1,
  },
  {
    key = "tailoring",
    skillLineID = 197,
    spellID = 3908,
    english = "Tailoring",
    labelKey = "profTailoring",
    shortKey = "profTailoringShort",
    icon = "Interface\\Icons\\Trade_Tailoring",
    tradeSub = { [5] = true }, -- Cloth
    recipeSub = 2,
  },
  {
    key = "cooking",
    skillLineID = 185,
    spellID = 2550,
    english = "Cooking",
    labelKey = "profCooking",
    shortKey = "profCookingShort",
    icon = "Interface\\Icons\\INV_Misc_Food_15",
    tradeSub = { [8] = true }, -- Cooking / Meat
    recipeSub = 5,
  },
  {
    key = "jewelcrafting",
    skillLineID = 755,
    spellID = 25229,
    english = "Jewelcrafting",
    labelKey = "profJewelcrafting",
    shortKey = "profJewelcraftingShort",
    icon = "Interface\\Icons\\INV_Misc_Gem_01",
    tradeSub = { [4] = true }, -- Jewelcrafting mats
    itemClasses = { [3] = true }, -- Gems
    recipeSub = 10,
  },
  {
    key = "inscription",
    skillLineID = 773,
    spellID = 45357,
    english = "Inscription",
    labelKey = "profInscription",
    shortKey = "profInscriptionShort",
    icon = "Interface\\Icons\\INV_Inscription_Tradeskill01",
    tradeSub = { [16] = true }, -- Inscription mats (pigments, inks, vellum)
    recipeSub = 11,
  },
}

ns.PROFESSION_BY_KEY = {}
for _, p in ipairs(ns.PROFESSIONS) do
  ns.PROFESSION_BY_KEY[p.key] = p
end

local function localizedSpellName(spellID)
  if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
    local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
    if ok and type(info) == "table" and Compat.IsReadable(info.name) and type(info.name) == "string" and info.name ~= "" then
      return info.name
    end
  end
  if type(GetSpellInfo) == "function" then
    local ok, name = pcall(GetSpellInfo, spellID)
    if ok and Compat.IsReadable(name) and type(name) == "string" and name ~= "" then
      return name
    end
  end
  return nil
end

local profByID, profByName
local function ensureProfLookups()
  if profByID then return profByID, profByName end
  profByID, profByName = {}, {}
  for _, p in ipairs(ns.PROFESSIONS) do
    profByID[p.skillLineID] = p.key
    profByName[Compat.LowerUTF8(p.english)] = p.key
    local loc = localizedSpellName(p.spellID)
    if loc then profByName[Compat.LowerUTF8(loc)] = p.key end
  end
  return profByID, profByName
end

function Compat.GetPlayerProfessions()
  local found = {}
  local byID, byName = ensureProfLookups()

  local function record(key, rank)
    rank = tonumber(rank) or 0
    if key and rank > 0 and (not found[key] or rank > found[key]) then
      found[key] = rank
    end
  end

  -- 1. WoW Forever / modern Classic C_SkillInfo (fast O(8) direct lookup; falls through only if empty)
  if type(C_SkillInfo) == "table" and type(C_SkillInfo.GetSkillLineInfoByID) == "function" then
    for _, p in ipairs(ns.PROFESSIONS) do
      local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, p.skillLineID)
      if ok and type(info) == "table" and Compat.IsReadable(info.rank) and type(info.rank) == "number" and info.rank > 0 then
        record(p.key, info.rank)
      end
    end
    if next(found) ~= nil then return found end
  end

  -- 2. Retail / Cata / MoP GetProfessions + GetProfessionInfo
  if type(GetProfessions) == "function" and type(GetProfessionInfo) == "function" then
    local ok, p1, p2, p3, p4, p5 = pcall(GetProfessions)
    if ok then
      for _, idx in ipairs({ p1, p2, p3, p4, p5 }) do
        if type(idx) == "number" then
          local okI, name, _, skillLevel, _, _, _, skillLine = pcall(GetProfessionInfo, idx)
          if okI then
            local key = (Compat.IsReadable(skillLine) and byID[skillLine])
              or (Compat.IsReadable(name) and type(name) == "string" and byName[Compat.LowerUTF8(name)])
            if key and Compat.IsReadable(skillLevel) then
              record(key, skillLevel)
            end
          end
        end
      end
    end
    if next(found) ~= nil then return found end
  end

  -- 3. Classic Era / TBC global GetNumSkillLines + GetSkillLineInfo
  if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
    local okN, count = pcall(GetNumSkillLines)
    count = okN and tonumber(count) or 0
    for i = 1, count do
      local ok, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
      if ok and not isHeader and Compat.IsReadable(name) and type(name) == "string" then
        local key = byName[Compat.LowerUTF8(name)]
        if key and Compat.IsReadable(rank) then
          record(key, rank)
        end
      end
    end
  end

  return found
end

------------------------------------------------------------------------
-- Character Names & Realm / Ruleset Identity (WoW Forever two-word names)
------------------------------------------------------------------------

function Compat.HasRegionalUniqueNames()
  return type(RegionalUniqueNamesEnabled) == "function" and RegionalUniqueNamesEnabled() == true
end

function Compat.NameSurnameSeparator()
  local sep = type(Constants) == "table"
    and type(Constants.CharacterNameSeparatorConsts) == "table"
    and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
  return (type(sep) == "string" and sep ~= "") and sep or " "
end

function Compat.GetRegionalRuleset()
  if type(C_GameRules) == "table" and type(C_GameRules.IsGameRuleActive) == "function"
      and type(Enum) == "table" and type(Enum.GameRule) == "table" then
    local gr = Enum.GameRule
    if gr.PvPRuleset and C_GameRules.IsGameRuleActive(gr.PvPRuleset) then return "PvP" end
    if gr.RPRuleset and C_GameRules.IsGameRuleActive(gr.RPRuleset) then return "RP" end
    if gr.HardcoreRuleset and C_GameRules.IsGameRuleActive(gr.HardcoreRuleset) then return "HC" end
  end
  return "PvE"
end

-- Returns (fullName, firstName) for any unit token ("player", "party1", "raid1", ...).
-- On WoW Forever (RegionalUniqueNamesEnabled), UnitName returns (firstName, surname) -> "First Last".
-- On Classic/Retail, returns the single-word character name, or "Name-Realm" for cross-realm units.
function Compat.GetUnitFullName(unit)
  if type(unit) ~= "string" or unit == "" then return nil, nil end
  local isPlayer = (unit == "player")
  local first, second
  if type(UnitName) == "function" then
    first, second = UnitName(unit)
  end
  if (not Compat.IsReadable(first) or type(first) ~= "string" or first == "")
      and isPlayer and type(UnitFullName) == "function" then
    first, second = UnitFullName(unit)
  end
  if not Compat.IsReadable(first) or type(first) ~= "string" or first == "" then
    return nil, nil
  end

  local regional = Compat.HasRegionalUniqueNames()
  if (not Compat.IsReadable(second) or type(second) ~= "string" or second == "")
      and regional and type(UnitFullName) == "function" then
    local _, s2 = UnitFullName(unit)
    if Compat.IsReadable(s2) and type(s2) == "string" and s2 ~= "" then
      second = s2
    end
  end

  if Compat.IsReadable(second) and type(second) == "string" and second ~= "" then
    if regional then
      return first .. Compat.NameSurnameSeparator() .. second, first
    end
    local realm = type(GetRealmName) == "function" and GetRealmName() or nil
    local normRealm = type(GetNormalizedRealmName) == "function" and GetNormalizedRealmName() or nil
    if second ~= realm and second ~= normRealm then
      return first .. "-" .. second, first
    end
  elseif regional and not isPlayer then
    return nil, nil
  end

  return first, first
end

-- Returns (fullName, firstName) for the logged-in character.
function Compat.GetPlayerName()
  return Compat.GetUnitFullName("player")
end

-- Returns (classToken, level) safely guarded against secret values and unknown (-1/0) levels.
function Compat.GetUnitClassAndLevel(unit)
  if type(unit) ~= "string" or unit == "" then return nil, nil end
  local classToken, level
  if type(UnitClass) == "function" then
    local _, tok = UnitClass(unit)
    if Compat.IsReadable(tok) and type(tok) == "string" and tok ~= "" then
      classToken = tok
    end
  end
  if type(UnitLevel) == "function" then
    local lvl = UnitLevel(unit)
    if Compat.IsReadable(lvl) and type(lvl) == "number" and lvl > 0 then
      level = math.floor(lvl)
    end
  end
  return classToken, level
end

------------------------------------------------------------------------
-- Native Blizzard UI Widget Helpers (Cross-Client Retail / Forever / Classic)
------------------------------------------------------------------------

function Compat.HasAtlas(atlasName)
  if type(atlasName) ~= "string" or atlasName == "" then return false end
  if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
    local ok, info = pcall(C_Texture.GetAtlasInfo, atlasName)
    return ok and type(info) == "table"
  end
  return false
end

function Compat.ApplyGradient(tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
  if type(tex) ~= "table" then return end
  tex:SetColorTexture(1, 1, 1, 1)
  if type(CreateColor) == "function" and type(tex.SetGradient) == "function" then
    local ok = pcall(tex.SetGradient, tex, orientation,
      CreateColor(r1, g1, b1, a1),
      CreateColor(r2, g2, b2, a2))
    if ok then return end
  end
  if type(tex.SetGradientAlpha) == "function" then
    local ok = pcall(tex.SetGradientAlpha, tex, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if ok then return end
  end
  tex:SetColorTexture(r1, g1, b1, math.max(a1 or 0, a2 or 0) * 0.25)
end

function Compat.CreateCheckButton(parent, size)
  size = size or 24
  local ok, btn = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
  if not ok or type(btn) ~= "table" then
    btn = CreateFrame("CheckButton", nil, parent)
  end
  btn:SetSize(size, size)

  if not (type(btn.GetNormalTexture) == "function" and btn:GetNormalTexture()) then
    btn:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  end
  if not (type(btn.GetPushedTexture) == "function" and btn:GetPushedTexture()) then
    btn:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
  end
  if not (type(btn.GetHighlightTexture) == "function" and btn:GetHighlightTexture()) then
    btn:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  end
  if not (type(btn.GetCheckedTexture) == "function" and btn:GetCheckedTexture()) then
    btn:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  end
  if not (type(btn.GetDisabledCheckedTexture) == "function" and btn:GetDisabledCheckedTexture()) then
    btn:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
  end

  for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
    local t = type(btn[g]) == "function" and btn[g](btn) or nil
    if type(t) == "table" and type(t.SetAllPoints) == "function" then
      t:ClearAllPoints()
      t:SetAllPoints(btn)
    end
  end
  if type(btn.text) == "table" and type(btn.text.SetText) == "function" then
    btn.text:SetText("")
  elseif type(btn.Text) == "table" and type(btn.Text.SetText) == "function" then
    btn.Text:SetText("")
  end
  return btn
end

function Compat.CreateArrowButton(parent, direction, size, onClick)
  size = size or 20
  local isLeft = (direction == "left" or direction == "prev")
  local prefix = isLeft and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-"
    or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-"
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  btn:SetNormalTexture(prefix .. "Up")
  btn:SetPushedTexture(prefix .. "Down")
  btn:SetDisabledTexture(prefix .. "Disabled")
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  if type(btn.SetHitRectInsets) == "function" then
    btn:SetHitRectInsets(-2, -2, -2, -2)
  end
  if type(onClick) == "function" then
    btn:SetScript("OnClick", onClick)
  end
  return btn
end

function Compat.CreateDropdownButton(parent, size, onClick)
  size = size or 24
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  btn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  btn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
  btn:SetDisabledTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Disabled")
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  if type(onClick) == "function" then
    btn:SetScript("OnClick", onClick)
  end
  return btn
end

function Compat.CreateScrollButton(parent, direction, size, onClick)
  size = size or 20
  local isUp = (direction == "up")
  local prefix = isUp and "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-"
    or "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-"
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  btn:SetNormalTexture(prefix .. "Up")
  btn:SetPushedTexture(prefix .. "Down")
  btn:SetDisabledTexture(prefix .. "Disabled")
  btn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  if type(onClick) == "function" then
    btn:SetScript("OnClick", onClick)
  end
  return btn
end

function Compat.CreateDropdownArrowTexture(parent, size)
  size = size or 16
  local tex = parent:CreateTexture(nil, "ARTWORK")
  tex:SetSize(size, size)
  if type(tex.SetAtlas) == "function" and Compat.HasAtlas("common-dropdown-a-button-closed") then
    tex:SetAtlas("common-dropdown-a-button-closed")
  else
    tex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
  end
  return tex
end

function Compat.CreateCloseButton(parent, size, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelCloseButton")
  if not ok or type(btn) ~= "table" then
    btn = CreateFrame("Button", nil, parent)
    if Compat.HasAtlas("RedButton-Exit") then
      local nt = btn:CreateTexture(nil, "ARTWORK")
      nt:SetAllPoints()
      nt:SetAtlas("RedButton-Exit")
      btn:SetNormalTexture(nt)
      if Compat.HasAtlas("RedButton-Exit-Pressed") then
        local pt = btn:CreateTexture(nil, "ARTWORK")
        pt:SetAllPoints()
        pt:SetAtlas("RedButton-Exit-Pressed")
        btn:SetPushedTexture(pt)
      end
      if Compat.HasAtlas("RedButton-Highlight") then
        local ht = btn:CreateTexture(nil, "HIGHLIGHT")
        ht:SetAllPoints()
        ht:SetAtlas("RedButton-Highlight")
        ht:SetBlendMode("ADD")
        btn:SetHighlightTexture(ht)
      end
    else
      btn:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
      btn:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
      btn:SetDisabledTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Disabled")
      btn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
    end
  end
  if size then btn:SetSize(size, size) end
  if type(onClick) == "function" then
    btn:SetScript("OnClick", onClick)
  end
  return btn
end

function Compat.CreateClearButton(parent, size, onClick)
  size = size or 16
  local btn = CreateFrame("Button", nil, parent)
  btn:SetSize(size, size)
  local tex = btn:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  if type(tex.SetAtlas) == "function" and Compat.HasAtlas("common-search-clearbutton") then
    tex:SetAtlas("common-search-clearbutton")
    tex:SetVertexColor(0.92, 0.55, 0.50, 0.90)
  else
    tex:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
    tex:SetVertexColor(0.92, 0.55, 0.50, 0.90)
  end
  btn.tex = tex
  btn:SetScript("OnEnter", function() tex:SetVertexColor(1.0, 0.78, 0.72, 1.0) end)
  btn:SetScript("OnLeave", function() tex:SetVertexColor(0.92, 0.55, 0.50, 0.90) end)
  btn:SetScript("OnMouseDown", function() tex:ClearAllPoints(); tex:SetPoint("TOPLEFT", 1, -1); tex:SetPoint("BOTTOMRIGHT", 1, -1) end)
  btn:SetScript("OnMouseUp", function() tex:ClearAllPoints(); tex:SetAllPoints() end)
  if type(onClick) == "function" then
    btn:SetScript("OnClick", onClick)
  end
  return btn
end

------------------------------------------------------------------------
-- Visual themes (Settings > Theme): classic parchment, flat modern,
-- translucent and midnight. Palettes mutate the Panel/Settings COLOR
-- tables IN PLACE (same array identities), so widgets holding pbBaseBg
-- references repaint with the new values on the next Refresh. Panes are
-- registered so their flat/translucent backgrounds can be reapplied.
------------------------------------------------------------------------

Compat.THEME_ORDER = { "classic", "modern", "transparent", "midnight" }

local THEME_PALETTES = {
  classic = {
    window    = { 0.11, 0.09, 0.06, 0.96 },
    titleBg   = { 0.13, 0.09, 0.05, 0.96 },
    frameTint = nil,
    pane      = { 1.00, 0.96, 0.88 },
    paneAlpha = 1.00,
    paneBd    = nil,
    colors    = {},
  },
  modern = {
    window    = { 0.08, 0.09, 0.13, 0.96 },
    titleBg   = { 0.06, 0.08, 0.11, 0.98 },
    frameTint = { 0.62, 0.68, 0.78, 1.00 },
    pane      = { 0.10, 0.12, 0.16 },
    paneAlpha = 0.96,
    paneBd    = { 0.30, 0.37, 0.47, 0.95 },
    colors    = {
      rowBg   = { 0.13, 0.15, 0.20, 0.95 }, rowHov  = { 0.20, 0.24, 0.31, 0.98 }, rowBd   = { 0.35, 0.42, 0.52, 0.95 },
      hotBg   = { 0.16, 0.23, 0.30, 0.97 }, hotBd   = { 0.45, 0.75, 0.95, 1.00 },
      emptyBg = { 0.09, 0.11, 0.14, 0.52 }, emptyBd = { 0.30, 0.38, 0.48, 0.68 },
      slotBg  = { 0.07, 0.09, 0.12, 0.96 }, slotBd  = { 0.38, 0.48, 0.60, 0.95 },
      barBg   = { 0.07, 0.09, 0.12, 0.95 }, barBd   = { 0.32, 0.40, 0.50, 0.95 },
      insetBg = { 0.09, 0.11, 0.15, 0.96 }, insetBd = { 0.35, 0.42, 0.52, 0.95 },
      pillBg  = { 0.05, 0.07, 0.09, 0.96 }, pillBd  = { 0.40, 0.50, 0.63, 0.95 },
      paperBg = { 0.06, 0.08, 0.11, 0.88 }, paperBd = { 0.34, 0.42, 0.52, 0.85 },
      popBg   = { 0.07, 0.09, 0.13, 0.98 }, popBd   = { 0.45, 0.75, 0.95, 1.00 },
      inkRule = { 0.45, 0.55, 0.68, 0.55 },
    },
  },
  transparent = {
    window    = { 0.04, 0.05, 0.06, 0.34 },
    titleBg   = { 0.04, 0.05, 0.07, 0.68 },
    frameTint = { 0.74, 0.80, 0.90, 0.92 },
    pane      = { 0.05, 0.06, 0.08 },
    paneAlpha = 0.36,
    paneBd    = { 0.54, 0.62, 0.74, 0.72 },
    colors    = {
      rowBg   = { 0.07, 0.08, 0.11, 0.56 }, rowHov  = { 0.14, 0.17, 0.22, 0.72 }, rowBd   = { 0.48, 0.54, 0.64, 0.78 },
      hotBg   = { 0.11, 0.19, 0.26, 0.68 }, hotBd   = { 0.55, 0.80, 0.98, 0.95 },
      emptyBg = { 0.05, 0.07, 0.09, 0.28 }, emptyBd = { 0.42, 0.49, 0.59, 0.55 },
      slotBg  = { 0.05, 0.06, 0.08, 0.60 }, slotBd  = { 0.46, 0.55, 0.66, 0.82 },
      barBg   = { 0.05, 0.06, 0.08, 0.54 }, barBd   = { 0.41, 0.48, 0.58, 0.75 },
      insetBg = { 0.05, 0.07, 0.09, 0.60 }, insetBd = { 0.44, 0.51, 0.61, 0.80 },
      pillBg  = { 0.04, 0.05, 0.07, 0.72 }, pillBd  = { 0.50, 0.58, 0.70, 0.85 },
      paperBg = { 0.05, 0.06, 0.08, 0.66 }, paperBd = { 0.45, 0.53, 0.64, 0.78 },
      popBg   = { 0.06, 0.08, 0.11, 0.97 }, popBd   = { 0.55, 0.80, 0.98, 0.95 },
      inkRule = { 0.58, 0.67, 0.80, 0.52 },
    },
  },
  midnight = {
    window    = { 0.05, 0.05, 0.12, 0.96 },
    titleBg   = { 0.07, 0.05, 0.16, 0.98 },
    frameTint = { 0.62, 0.54, 0.84, 1.00 },
    pane      = { 0.07, 0.06, 0.15 },
    paneAlpha = 0.96,
    paneBd    = { 0.36, 0.30, 0.54, 0.95 },
    colors    = {
      rowBg   = { 0.11, 0.10, 0.20, 0.95 }, rowHov  = { 0.18, 0.16, 0.32, 0.98 }, rowBd   = { 0.42, 0.36, 0.62, 0.95 },
      hotBg   = { 0.20, 0.16, 0.34, 0.97 }, hotBd   = { 0.72, 0.58, 1.00, 1.00 },
      emptyBg = { 0.08, 0.07, 0.15, 0.52 }, emptyBd = { 0.34, 0.28, 0.54, 0.65 },
      slotBg  = { 0.06, 0.05, 0.12, 0.96 }, slotBd  = { 0.46, 0.38, 0.68, 0.95 },
      barBg   = { 0.06, 0.05, 0.13, 0.95 }, barBd   = { 0.38, 0.32, 0.58, 0.95 },
      insetBg = { 0.09, 0.08, 0.18, 0.96 }, insetBd = { 0.42, 0.36, 0.62, 0.95 },
      pillBg  = { 0.05, 0.04, 0.10, 0.96 }, pillBd  = { 0.49, 0.42, 0.73, 0.95 },
      paperBg = { 0.06, 0.05, 0.13, 0.88 }, paperBd = { 0.41, 0.35, 0.60, 0.85 },
      popBg   = { 0.07, 0.06, 0.16, 0.98 }, popBd   = { 0.72, 0.58, 1.00, 1.00 },
      inkRule = { 0.53, 0.45, 0.78, 0.58 },
    },
  },
}

local CLASSIC_COLOR_DEFAULTS = {
  rowBg   = { 0.19, 0.14, 0.09, 0.96 }, rowHov  = { 0.31, 0.23, 0.10, 0.98 }, rowBd   = { 0.42, 0.32, 0.18, 1.00 },
  hotBg   = { 0.31, 0.18, 0.07, 0.96 }, hotBd   = { 0.90, 0.56, 0.14, 1.00 },
  emptyBg = { 0.14, 0.10, 0.06, 0.55 }, emptyBd = { 0.30, 0.22, 0.12, 0.65 },
  slotBg  = { 0.09, 0.07, 0.04, 0.96 }, slotBd  = { 0.52, 0.41, 0.24, 1.00 },
  barBg   = { 0.07, 0.05, 0.04, 0.94 }, barBd   = { 0.36, 0.28, 0.18, 0.95 },
  insetBg = { 0.11, 0.08, 0.05, 0.95 }, insetBd = { 0.42, 0.32, 0.18, 1.00 },
  pillBg  = { 0.09, 0.07, 0.05, 0.98 }, pillBd  = { 0.55, 0.43, 0.24, 1.00 },
  paperBg = { 0.95, 0.89, 0.74, 0.55 }, paperBd = { 0.32, 0.21, 0.09, 0.72 },
  popBg   = { 0.09, 0.07, 0.05, 0.98 }, popBd   = { 0.86, 0.68, 0.28, 1.00 },
  inkRule = { 0.24, 0.15, 0.05, 0.60 },
}

local ALPHA_FLOORS = {
  rowBg   = 0.14,
  rowHov  = 0.28,
  hotBg   = 0.24,
  emptyBg = 0.08,
  slotBg  = 0.14,
  barBg   = 0.16,
  insetBg = 0.18,
  pillBg  = 0.45,
  paperBg = 0.35,
}

local NINESLICE_BORDER_KEYS = {
  "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
  "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

local LEGACY_BORDER_KEYS = {
  "TopLeftCorner", "TopRightCorner", "TopBorder",
  "BotLeftCorner", "BotRightCorner", "BottomBorder",
  "LeftBorder", "RightBorder",
  "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
}

local COLOR_SNAPSHOTS = {}
Compat._themePanes = Compat._themePanes or {}
Compat._themeWindows = Compat._themeWindows or {}
Compat._themeBackdrops = Compat._themeBackdrops or {}
Compat._themeRules = Compat._themeRules or {}
Compat._themeCallbacks = Compat._themeCallbacks or {}
Compat._themeCallbackSet = Compat._themeCallbackSet or {}

local function setSolidColor(tex, r, g, b, a)
  if type(tex) ~= "table" then return end
  if type(tex.SetColorTexture) == "function" then
    tex:SetColorTexture(r, g, b, a)
  elseif type(tex.SetTexture) == "function" then
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    if type(tex.SetVertexColor) == "function" then
      tex:SetVertexColor(r, g, b, a)
    end
  end
end

local function disablePixelSnap(tex)
  if type(tex) ~= "table" then return end
  if type(tex.SetSnapToPixelGrid) == "function" then pcall(tex.SetSnapToPixelGrid, tex, false) end
  if type(tex.SetTexelSnappingBias) == "function" then pcall(tex.SetTexelSnappingBias, tex, 0) end
end

local function isTextureObject(obj)
  return type(obj) == "table" and type(obj.IsObjectType) == "function" and obj:IsObjectType("Texture")
end

local function isOppositeCornerAnchored(tex)
  if type(tex) ~= "table" or type(tex.GetNumPoints) ~= "function" or type(tex.GetPoint) ~= "function" then
    return false
  end
  local hasTL, hasBR = false, false
  for i = 1, tex:GetNumPoints() or 0 do
    local p = tex:GetPoint(i)
    if p == "TOPLEFT" then hasTL = true
    elseif p == "BOTTOMRIGHT" then hasBR = true end
  end
  return hasTL and hasBR
end

local function ensureColorSnapshot(tbl)
  local orig = COLOR_SNAPSHOTS[tbl]
  if orig then return orig end
  orig = {}
  for k, def in pairs(CLASSIC_COLOR_DEFAULTS) do
    local cur = tbl[k]
    if type(cur) == "table" then
      orig[k] = { cur[1] or def[1], cur[2] or def[2], cur[3] or def[3], cur[4] ~= nil and cur[4] or def[4] }
    else
      local copy = { def[1], def[2], def[3], def[4] }
      tbl[k] = copy
      orig[k] = { def[1], def[2], def[3], def[4] }
    end
  end
  for k, v in pairs(tbl) do
    if not orig[k] and type(v) == "table" then
      orig[k] = { v[1], v[2], v[3], v[4] }
    end
  end
  COLOR_SNAPSHOTS[tbl] = orig
  return orig
end

function Compat.GetTheme()
  local t = ns.db and ns.db.theme
  for _, name in ipairs(Compat.THEME_ORDER) do
    if t == name then return t end
  end
  return "classic"
end

function Compat.IsDarkTheme(theme)
  return (theme or Compat.GetTheme()) ~= "classic"
end

function Compat.GetPanelAlpha()
  local raw = ns.db and ns.db.panelAlpha
  if raw == nil then return 0.94 end
  return math.max(0.15, math.min(1.0, (tonumber(raw) or 94) / 100))
end

local function computeThemeColor(key, theme, ua)
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local base = (theme == "classic") and CLASSIC_COLOR_DEFAULTS[key] or (pal.colors[key] or CLASSIC_COLOR_DEFAULTS[key])
  if type(base) ~= "table" then return nil end
  local a = base[4] ~= nil and base[4] or 1.0
  local floor = ALPHA_FLOORS[key]
  if floor ~= nil then
    a = math.max(floor, a * ua)
  end
  return { base[1], base[2], base[3], a }
end

function Compat.GetThemeColor(key, theme)
  local activeTheme = Compat.GetTheme()
  if not theme or theme == activeTheme then
    local pCol = ns.Panel and type(ns.Panel.COLOR) == "table" and ns.Panel.COLOR[key] or nil
    if type(pCol) == "table" then return pCol end
    local sCol = ns.Settings and type(ns.Settings.COLOR) == "table" and ns.Settings.COLOR[key] or nil
    if type(sCol) == "table" then return sCol end
  end
  return computeThemeColor(key, theme or activeTheme, Compat.GetPanelAlpha())
end

local function applyBackdropEntry(frame, entry)
  if type(frame) ~= "table" or type(entry) ~= "table" then return end
  local opts = entry.opts
  local onlyBg = opts and opts.onlyBg
  local onlyBd = opts and opts.onlyBd
  if not onlyBd and type(frame.SetBackdropColor) == "function" then
    local c = (opts and opts.bgField and type(frame[opts.bgField]) == "table" and frame[opts.bgField])
      or (entry.bg and Compat.GetThemeColor(entry.bg))
    if type(c) == "table" then
      local a = (c[4] ~= nil and c[4] or 1.0) * ((opts and opts.bgAlphaMult) or 1.0)
      frame:SetBackdropColor(c[1], c[2], c[3], a)
    end
  end
  if not onlyBg and type(frame.SetBackdropBorderColor) == "function" then
    local c = (opts and opts.bdField and type(frame[opts.bdField]) == "table" and frame[opts.bdField])
      or (entry.bd and Compat.GetThemeColor(entry.bd))
    if type(c) == "table" then
      local a = (c[4] ~= nil and c[4] or 1.0) * ((opts and opts.bdAlphaMult) or 1.0)
      frame:SetBackdropBorderColor(c[1], c[2], c[3], a)
    end
  end
end

function Compat.RegisterThemedBackdrop(frame, bgKey, bdKey, opts)
  if type(frame) ~= "table" then return end
  local entry = { bg = bgKey, bd = bdKey, opts = opts }
  Compat._themeBackdrops[frame] = entry
  applyBackdropEntry(frame, entry)
end

function Compat.RegisterThemedRule(tex, alphaMult)
  if type(tex) ~= "table" then return end
  local mult = tonumber(alphaMult) or 1.0
  Compat._themeRules[tex] = mult
  local c = Compat.GetThemeColor("inkRule")
  if type(c) == "table" then
    setSolidColor(tex, c[1], c[2], c[3], (c[4] or 0.5) * mult)
  end
end

function Compat.RegisterThemedCallback(fn)
  if type(fn) ~= "function" then return end
  if not Compat._themeCallbackSet[fn] then
    Compat._themeCallbackSet[fn] = true
    Compat._themeCallbacks[#Compat._themeCallbacks + 1] = fn
  end
  pcall(fn, Compat.GetTheme(), Compat.GetPanelAlpha())
end

function Compat.RegisterThemedWindow(frame)
  if type(frame) ~= "table" then return end
  Compat._themeWindows[frame] = true
  Compat.ApplyWindowTheme(frame)
end

local function ensurePaneBorder(pane)
  local bd = pane.themeBorder
  if type(bd) == "table" then return bd end
  local top = pane:CreateTexture(nil, "BORDER", nil, 1)
  top:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, 0)
  top:SetHeight(1)
  disablePixelSnap(top)

  local bot = pane:CreateTexture(nil, "BORDER", nil, 1)
  bot:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 0)
  bot:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
  bot:SetHeight(1)
  disablePixelSnap(bot)

  local left = pane:CreateTexture(nil, "BORDER", nil, 1)
  left:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -1)
  left:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 0, 1)
  left:SetWidth(1)
  disablePixelSnap(left)

  local right = pane:CreateTexture(nil, "BORDER", nil, 1)
  right:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -1)
  right:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 1)
  right:SetWidth(1)
  disablePixelSnap(right)

  bd = { top, bot, left, right }
  pane.themeBorder = bd
  return bd
end

function Compat.ApplyPaneTheme(pane, theme)
  if type(pane) ~= "table" or type(pane.parchment) ~= "table" then return end
  theme = theme or Compat.GetTheme()
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local ua = Compat.GetPanelAlpha()
  local vigs = { pane.vigTop, pane.vigBot, pane.vigLeft, pane.vigRight }
  local nsFrame = type(pane.NineSlice) == "table" and pane.NineSlice or nil

  -- Always keep InsetFrameTemplate's dark rock fill hidden.
  if type(pane.Bg) == "table" and type(pane.Bg.Hide) == "function" then pane.Bg:Hide() end
  if nsFrame and type(nsFrame.Center) == "table" and type(nsFrame.Center.Hide) == "function" then
    nsFrame.Center:Hide()
  end

  if theme == "classic" then
    if type(pane.themeBg) == "table" and type(pane.themeBg.Hide) == "function" then pane.themeBg:Hide() end
    if type(pane.themeBorder) == "table" then
      for _, edge in ipairs(pane.themeBorder) do
        if type(edge.Hide) == "function" then edge:Hide() end
      end
    end
    if nsFrame and type(nsFrame.Show) == "function" then
      nsFrame:Show()
      if type(nsFrame.Center) == "table" and type(nsFrame.Center.Hide) == "function" then
        nsFrame.Center:Hide()
      end
    end
    if type(pane._tplRegions) == "table" then
      for _, entry in ipairs(pane._tplRegions) do
        if entry.origShown and type(entry.tex.Show) == "function" then
          entry.tex:Show()
        elseif type(entry.tex.Hide) == "function" then
          entry.tex:Hide()
        end
      end
    end
    if pane._hasFallbackBackdrop and type(pane.SetBackdropBorderColor) == "function" then
      pane:SetBackdropBorderColor(0.55, 0.44, 0.28, 1.0)
    end
    pane.parchment:Show()
    pane.parchment:SetVertexColor(1.00, 0.96, 0.88, ua)
    if type(pane.parchment.SetAlpha) == "function" then pane.parchment:SetAlpha(ua) end
    if type(pane.grain) == "table" then
      if type(pane.grain.Show) == "function" then pane.grain:Show() end
      if type(pane.grain.SetVertexColor) == "function" then
        pane.grain:SetVertexColor(1.00, 0.94, 0.80, 0.14 * ua)
      end
    end
    for _, v in ipairs(vigs) do
      if type(v) == "table" then
        if type(v.Show) == "function" then v:Show() end
        if type(v.SetAlpha) == "function" then v:SetAlpha(ua) end
      end
    end
  else
    pane.parchment:Hide()
    if type(pane.grain) == "table" and type(pane.grain.Hide) == "function" then pane.grain:Hide() end
    for _, v in ipairs(vigs) do
      if type(v) == "table" and type(v.Hide) == "function" then v:Hide() end
    end
    if nsFrame and type(nsFrame.Hide) == "function" then nsFrame:Hide() end
    if type(pane._tplRegions) == "table" then
      for _, entry in ipairs(pane._tplRegions) do
        if type(entry.tex.Hide) == "function" then entry.tex:Hide() end
      end
    end
    if pane._hasFallbackBackdrop and type(pane.SetBackdropBorderColor) == "function" then
      pane:SetBackdropBorderColor(0, 0, 0, 0)
    end

    local bg = pane.themeBg
    if type(bg) ~= "table" then
      bg = pane:CreateTexture(nil, "BACKGROUND", nil, 1)
      bg:SetPoint("TOPLEFT", pane, "TOPLEFT", 1, -1)
      bg:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -1, 1)
      pane.themeBg = bg
    end
    setSolidColor(bg, pal.pane[1], pal.pane[2], pal.pane[3], (pal.paneAlpha or 0.96) * ua)
    bg:Show()

    local bd = ensurePaneBorder(pane)
    local bc = pal.paneBd or { 0.35, 0.42, 0.52, 0.9 }
    for _, edge in ipairs(bd) do
      setSolidColor(edge, bc[1], bc[2], bc[3], bc[4])
      edge:Show()
    end
  end
end

-- Snapshot ONLY the direct template chrome of a top-level ButtonFrameTemplate
-- window (never BFS into child frames, and never hide frame.NineSlice itself,
-- because ButtonFrameTemplate.NineSlice carries the 8 outer border/corner
-- slices without a Center texture on modern/Forever clients).
local function snapshotWindowChrome(frame)
  local chrome = frame._themeChrome
  if type(chrome) == "table" then return chrome end

  local fname = type(frame.GetName) == "function" and frame:GetName() or nil
  local function named(key)
    local v = frame[key]
    if type(v) == "table" then return v end
    if type(fname) == "string" and fname ~= "" and type(_G[fname .. key]) == "table" then
      return _G[fname .. key]
    end
    return nil
  end

  local seenBg, seenBorder = {}, {}
  local borders, centers = {}, {}

  local function isShown(obj)
    if type(obj) ~= "table" then return false end
    if type(obj.IsShown) ~= "function" then return true end
    return not not obj:IsShown()
  end

  local bg = named("Bg") or named("Background")
  local topTile = named("TopTileStreaks")
  local titleBg = named("TitleBg")
  if bg then seenBg[bg] = true end
  if topTile then seenBg[topTile] = true end
  if titleBg then seenBg[titleBg] = true end

  local nsFrame = type(frame.NineSlice) == "table" and frame.NineSlice or nil
  if nsFrame then
    for _, key in ipairs(NINESLICE_BORDER_KEYS) do
      local t = nsFrame[key]
      if type(t) == "table" and not seenBorder[t] then
        seenBorder[t] = true
        borders[#borders + 1] = t
      end
    end
    if type(nsFrame.Center) == "table" and not seenBg[nsFrame.Center] then
      seenBg[nsFrame.Center] = true
      centers[#centers + 1] = { tex = nsFrame.Center, origShown = isShown(nsFrame.Center) }
    end
    if type(nsFrame.Bg) == "table" and not seenBg[nsFrame.Bg] then
      seenBg[nsFrame.Bg] = true
      centers[#centers + 1] = { tex = nsFrame.Bg, origShown = isShown(nsFrame.Bg) }
    end
    if type(nsFrame.GetRegions) == "function" then
      for _, r in ipairs({ nsFrame:GetRegions() }) do
        if isTextureObject(r) and not seenBorder[r] and not seenBg[r] then
          local rn = type(r.GetName) == "function" and r:GetName() or ""
          local layer = type(r.GetDrawLayer) == "function" and select(1, r:GetDrawLayer()) or nil
          if type(rn) == "string" and rn:find("Center", 1, true) then
            seenBg[r] = true
            centers[#centers + 1] = { tex = r, origShown = isShown(r) }
          elseif layer == "BACKGROUND" and isOppositeCornerAnchored(r) then
            seenBg[r] = true
            centers[#centers + 1] = { tex = r, origShown = isShown(r) }
          elseif layer ~= "BACKGROUND" then
            seenBorder[r] = true
            borders[#borders + 1] = r
          end
        end
      end
    end
  end

  for _, key in ipairs(LEGACY_BORDER_KEYS) do
    local t = named(key)
    if type(t) == "table" and not seenBorder[t] and not seenBg[t] then
      seenBorder[t] = true
      borders[#borders + 1] = t
    end
  end

  if type(frame.GetRegions) == "function" then
    for _, r in ipairs({ frame:GetRegions() }) do
      if isTextureObject(r) and not seenBg[r] and not seenBorder[r]
          and r ~= frame.themeWindowBg and r ~= frame.themeTitleBg then
        local layer = type(r.GetDrawLayer) == "function" and select(1, r:GetDrawLayer()) or nil
        if layer == "BACKGROUND" then
          local rn = type(r.GetName) == "function" and r:GetName() or ""
          local skip = type(rn) == "string" and (
            rn:find("Portrait", 1, true) or rn:find("Close", 1, true)
            or rn:find("Border", 1, true) or rn:find("Corner", 1, true)
            or rn:find("Edge", 1, true) or rn:find("Icon", 1, true)
            or rn:find("Highlight", 1, true) or rn:find("Shadow", 1, true)
            or rn:find("Glow", 1, true)
          )
          if not skip then
            local bgMatch = type(rn) == "string" and (
              rn:find("Bg", 1, true) or rn:find("Background", 1, true)
              or rn:find("Center", 1, true) or rn:find("Tile", 1, true)
              or rn:find("Streak", 1, true)
            )
            if bgMatch or isOppositeCornerAnchored(r) then
              seenBg[r] = true
              centers[#centers + 1] = { tex = r, origShown = isShown(r) }
            end
          end
        end
      end
    end
  end

  chrome = {
    bg = bg,
    bgShown = isShown(bg),
    topTile = topTile,
    topTileShown = isShown(topTile),
    titleBg = titleBg,
    titleBgShown = isShown(titleBg),
    nsFrame = nsFrame,
    centers = centers,
    borders = borders,
    hasTemplateChrome = (bg ~= nil) or (topTile ~= nil) or (titleBg ~= nil) or (nsFrame ~= nil) or (#borders > 0),
  }
  frame._themeChrome = chrome
  return chrome
end

function Compat.ApplyWindowTheme(frame, theme)
  if type(frame) ~= "table" then return end
  theme = theme or Compat.GetTheme()
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local ua = Compat.GetPanelAlpha()
  local chrome = snapshotWindowChrome(frame)

  if not chrome.hasTemplateChrome and type(frame.SetBackdropColor) == "function" and type(frame.GetBackdrop) == "function" then
    local ok, bd = pcall(frame.GetBackdrop, frame)
    if ok and type(bd) == "table" then
      local w = pal.window or { 0.11, 0.09, 0.06, 0.96 }
      frame:SetBackdropColor(w[1], w[2], w[3], w[4] * ua)
      if type(frame.SetBackdropBorderColor) == "function" then
        if pal.frameTint then
          frame:SetBackdropBorderColor(pal.frameTint[1], pal.frameTint[2], pal.frameTint[3], pal.frameTint[4])
        else
          frame:SetBackdropBorderColor(0.60, 0.48, 0.28, 1.0)
        end
      end
      return
    end
  end

  if chrome.nsFrame and type(chrome.nsFrame.Show) == "function" then
    chrome.nsFrame:Show()
  end

  if theme == "classic" then
    if type(frame.themeWindowBg) == "table" and type(frame.themeWindowBg.Hide) == "function" then
      frame.themeWindowBg:Hide()
    end
    if type(frame.themeTitleBg) == "table" and type(frame.themeTitleBg.Hide) == "function" then
      frame.themeTitleBg:Hide()
    end
    if chrome.bg and chrome.bgShown then
      chrome.bg:Show()
      if type(chrome.bg.SetAlpha) == "function" then chrome.bg:SetAlpha(ua) end
    end
    if chrome.topTile and chrome.topTileShown then
      chrome.topTile:Show()
      if type(chrome.topTile.SetAlpha) == "function" then chrome.topTile:SetAlpha(ua) end
    end
    if chrome.titleBg and chrome.titleBgShown then
      chrome.titleBg:Show()
      if type(chrome.titleBg.SetAlpha) == "function" then chrome.titleBg:SetAlpha(math.max(0.55, ua)) end
    end
    for _, entry in ipairs(chrome.centers) do
      if entry.origShown and type(entry.tex.Show) == "function" then
        entry.tex:Show()
        if type(entry.tex.SetAlpha) == "function" then entry.tex:SetAlpha(ua) end
      elseif type(entry.tex.Hide) == "function" then
        entry.tex:Hide()
      end
    end
    for _, btex in ipairs(chrome.borders) do
      if type(btex.SetDesaturated) == "function" then pcall(btex.SetDesaturated, btex, false) end
      if type(btex.SetVertexColor) == "function" then btex:SetVertexColor(1, 1, 1, 1) end
    end
  else
    if chrome.bg and type(chrome.bg.Hide) == "function" then chrome.bg:Hide() end
    if chrome.topTile and type(chrome.topTile.Hide) == "function" then chrome.topTile:Hide() end
    if chrome.titleBg and type(chrome.titleBg.Hide) == "function" then chrome.titleBg:Hide() end
    for _, entry in ipairs(chrome.centers) do
      if type(entry.tex.Hide) == "function" then entry.tex:Hide() end
    end

    local wbg = frame.themeWindowBg
    if type(wbg) ~= "table" then
      wbg = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
      wbg:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -21)
      wbg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
      frame.themeWindowBg = wbg
    end
    local wc = pal.window or { 0.08, 0.09, 0.13, 0.96 }
    setSolidColor(wbg, wc[1], wc[2], wc[3], wc[4] * ua)
    wbg:Show()

    local tbg = frame.themeTitleBg
    if type(tbg) ~= "table" then
      tbg = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
      tbg:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
      tbg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
      tbg:SetHeight(20)
      frame.themeTitleBg = tbg
    end
    local tc = pal.titleBg or { 0.06, 0.08, 0.11, 0.98 }
    setSolidColor(tbg, tc[1], tc[2], tc[3], math.max(0.28, tc[4] * ua))
    tbg:Show()

    local tint = pal.frameTint
    for _, btex in ipairs(chrome.borders) do
      if type(btex.SetDesaturated) == "function" then pcall(btex.SetDesaturated, btex, true) end
      if tint and type(btex.SetVertexColor) == "function" then
        btex:SetVertexColor(tint[1], tint[2], tint[3], tint[4])
      end
    end
  end
end

function Compat.ApplyTheme(force)
  local theme = Compat.GetTheme()
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local ua = Compat.GetPanelAlpha()
  local themeKey = string.format("%s:%.3f:%s:%s", theme, ua,
    tostring(ns.Panel and ns.Panel.COLOR), tostring(ns.Settings and ns.Settings.COLOR))
  if not force and not Compat._themeDirty and Compat._lastThemeKey == themeKey then
    return
  end
  Compat._themeDirty = false
  Compat._lastThemeKey = themeKey

  local targets = {}
  if ns.Panel and type(ns.Panel.COLOR) == "table" then targets[#targets + 1] = ns.Panel.COLOR end
  if ns.Settings and type(ns.Settings.COLOR) == "table" then targets[#targets + 1] = ns.Settings.COLOR end
  for _, tbl in ipairs(targets) do
    local orig = ensureColorSnapshot(tbl)
    local src = (theme == "classic") and orig or pal.colors
    for k, vals in pairs(src) do
      local cur = tbl[k]
      if type(cur) ~= "table" and type(vals) == "table" then
        cur = {}
        tbl[k] = cur
      end
      if type(cur) == "table" and type(vals) == "table" then
        cur[1] = vals[1]
        cur[2] = vals[2]
        cur[3] = vals[3]
        local a = vals[4] ~= nil and vals[4] or 1.0
        local floor = ALPHA_FLOORS[k]
        if floor ~= nil then
          a = math.max(floor, a * ua)
        end
        cur[4] = a
      end
    end
  end

  if ns.Fonts and ns.Fonts.ApplyInkTheme then ns.Fonts:ApplyInkTheme() end

  for frame in pairs(Compat._themeWindows) do
    Compat.ApplyWindowTheme(frame, theme)
  end
  for pane in pairs(Compat._themePanes) do
    Compat.ApplyPaneTheme(pane, theme)
  end
  local ruleCol = Compat.GetThemeColor("inkRule")
  if type(ruleCol) == "table" then
    for tex, mult in pairs(Compat._themeRules) do
      setSolidColor(tex, ruleCol[1], ruleCol[2], ruleCol[3], (ruleCol[4] or 0.5) * mult)
    end
  end
  for frame, entry in pairs(Compat._themeBackdrops) do
    applyBackdropEntry(frame, entry)
  end
  for _, fn in ipairs(Compat._themeCallbacks) do
    pcall(fn, theme, ua)
  end
end

-- Native Blizzard Inset / NineSlice parchment panel with aspect-preserving stationery texture
-- (no torn borders or stretching) and soft inner edge shadow vignettes.
function Compat.CreateParchmentPane(parent)
  local pane = nil
  local hasInsetChrome = false

  local okInset, f = pcall(CreateFrame, "Frame", nil, parent, "InsetFrameTemplate")
  if okInset and type(f) == "table" then
    pane = f
    hasInsetChrome = true
  else
    pane = CreateFrame("Frame", nil, parent)
    if type(NineSliceUtil) == "table" and type(NineSliceUtil.ApplyLayoutByName) == "function" then
      local okNS = pcall(NineSliceUtil.ApplyLayoutByName, pane, "InsetFrameTemplate")
      if okNS then hasInsetChrome = true end
    end
  end

  if not hasInsetChrome then
    local okBd, fb = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
    if okBd and type(fb) == "table" then
      pane = fb
      if type(pane.SetBackdrop) == "function" then
        pane:SetBackdrop({
          edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
          edgeSize = 12,
          insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        pane:SetBackdropBorderColor(0.55, 0.44, 0.28, 1.0)
        pane._hasFallbackBackdrop = true
      end
    end
  end

  -- Hide InsetFrameTemplate's default dark rock fill so warm parchment shows cleanly.
  if type(pane.Bg) == "table" and type(pane.Bg.Hide) == "function" then
    pane.Bg:Hide()
  end

  -- Snapshot initial direct template textures before attaching parchment/vignettes
  -- so non-classic themes can cleanly hide legacy inset borders and Classic restores them.
  local tplRegions = {}
  if type(pane.GetRegions) == "function" then
    for _, r in ipairs({ pane:GetRegions() }) do
      if isTextureObject(r) and r ~= pane.Bg then
        local shown = (type(r.IsShown) ~= "function") and true or (not not r:IsShown())
        tplRegions[#tplRegions + 1] = { tex = r, origShown = shown }
      end
    end
  end
  pane._tplRegions = tplRegions

  local inset = 3
  local bg = pane:CreateTexture(nil, "BACKGROUND", nil, 1)
  bg:SetPoint("TOPLEFT", pane, "TOPLEFT", inset, -inset)
  bg:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -inset, inset)
  local atlasInfo = type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function"
    and C_Texture.GetAtlasInfo("QuestBG-Parchment") or nil
  if atlasInfo and type(bg.SetAtlas) == "function" and pcall(bg.SetAtlas, bg, "QuestBG-Parchment") then
    local l = tonumber(atlasInfo.leftTexCoord) or 0
    local r = tonumber(atlasInfo.rightTexCoord) or 1
    local t = tonumber(atlasInfo.topTexCoord) or 0
    local b = tonumber(atlasInfo.bottomTexCoord) or 1
    local du, dv = r - l, b - t
    if type(bg.SetHorizTile) == "function" then bg:SetHorizTile(false) end
    if type(bg.SetVertTile) == "function" then bg:SetVertTile(false) end
    bg:SetTexCoord(l + du * 0.10, r - du * 0.12, t + dv * 0.09, b - dv * 0.09)
  else
    bg:SetTexture("Interface\\QuestFrame\\QuestBG")
    bg:SetTexCoord(0.08, 0.56, 0.08, 0.66)
  end
  bg:SetVertexColor(1.00, 0.96, 0.88, 1.0)
  pane.parchment = bg

  -- 1:1 native-pixel tiled fine grain overlay
  local grain = pane:CreateTexture(nil, "BACKGROUND", nil, 2)
  grain:SetPoint("TOPLEFT", pane, "TOPLEFT", inset, -inset)
  grain:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -inset, inset)
  grain:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
  if type(grain.SetHorizTile) == "function" then grain:SetHorizTile(true) end
  if type(grain.SetVertTile) == "function" then grain:SetVertTile(true) end
  grain:SetVertexColor(1.00, 0.94, 0.80, 0.14)
  pane.grain = grain

  -- Soft inner shadow vignettes around parchment perimeter
  local vigTop = pane:CreateTexture(nil, "BACKGROUND", nil, 3)
  vigTop:SetPoint("TOPLEFT", pane, "TOPLEFT", inset, -inset)
  vigTop:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -inset, -inset)
  vigTop:SetHeight(10)
  Compat.ApplyGradient(vigTop, "VERTICAL", 0.11, 0.06, 0.02, 0.0, 0.11, 0.06, 0.02, 0.18)

  local vigBot = pane:CreateTexture(nil, "BACKGROUND", nil, 3)
  vigBot:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", inset, inset)
  vigBot:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -inset, inset)
  vigBot:SetHeight(10)
  Compat.ApplyGradient(vigBot, "VERTICAL", 0.11, 0.06, 0.02, 0.18, 0.11, 0.06, 0.02, 0.0)

  local vigLeft = pane:CreateTexture(nil, "BACKGROUND", nil, 3)
  vigLeft:SetPoint("TOPLEFT", pane, "TOPLEFT", inset, -inset)
  vigLeft:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", inset, inset)
  vigLeft:SetWidth(8)
  Compat.ApplyGradient(vigLeft, "HORIZONTAL", 0.11, 0.06, 0.02, 0.14, 0.11, 0.06, 0.02, 0.0)

  local vigRight = pane:CreateTexture(nil, "BACKGROUND", nil, 3)
  vigRight:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -inset, -inset)
  vigRight:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -inset, inset)
  vigRight:SetWidth(8)
  Compat.ApplyGradient(vigRight, "HORIZONTAL", 0.11, 0.06, 0.02, 0.0, 0.11, 0.06, 0.02, 0.14)

  pane.vigTop = vigTop
  pane.vigBot = vigBot
  pane.vigLeft = vigLeft
  pane.vigRight = vigRight

  Compat._themePanes[pane] = true
  Compat.ApplyPaneTheme(pane)

  return pane
end

function Compat.ClampFrameToViewport(f, leftMargin, rightMargin, topMargin, bottomMargin)
  if type(f) ~= "table" or type(f.GetLeft) ~= "function" then return end
  if type(UIParent) ~= "table" or type(UIParent.GetWidth) ~= "function" then return end
  local scale = (type(f.GetScale) == "function" and f:GetScale()) or 1
  if scale <= 0 then scale = 1 end
  local sw = (UIParent:GetWidth() or 1366) / scale
  local sh = (UIParent:GetHeight() or 768) / scale
  local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if not (l and r and t and b) then return end
  local dx, dy = 0, 0
  if l < leftMargin then
    dx = leftMargin - l
  elseif r > (sw - rightMargin) then
    dx = (sw - rightMargin) - r
  end
  if b < bottomMargin then
    dy = bottomMargin - b
  elseif t > (sh - topMargin) then
    dy = (sh - topMargin) - t
  end
  if dx ~= 0 or dy ~= 0 then
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", math.floor(l + dx), math.floor(b + dy))
  end
end


------------------------------------------------------------------------
-- Cross-Source Realm Search, Source Mini-Badges & Mini Checkboxes
------------------------------------------------------------------------

Compat.SOURCE_ICONS = {
  bag  = "Interface\\Icons\\INV_Misc_Bag_10_Blue",
  bank = "Interface\\Icons\\INV_Box_02",
  mail = "Interface\\Icons\\INV_Letter_15",
}

Compat.SOURCE_COLORS = {
  bag  = { 0.29, 0.87, 0.50, 1.00 }, -- green (top-left corner)
  bank = { 0.24, 0.72, 1.00, 1.00 }, -- blue (top-right corner)
  mail = { 0.98, 0.75, 0.14, 1.00 }, -- gold (bottom-left corner)
}

Compat.SOURCE_HEX = {
  bag  = "4ade80",
  bank = "3db8ff",
  mail = "fbbf24",
}

function Compat.CreateMiniCheck(parent, labelText, onToggle, swatchSrc)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetHeight(18)
  local cb = Compat.CreateCheckButton(btn, 18)
  cb:SetPoint("LEFT", btn, "LEFT", 0, 0)
  cb.pbSkipPad = true; cb.pbPadFocus = false
  cb.pmSkipPad = true; cb.pmPadFocus = false
  cb.pbkSkipPad = true; cb.pbkPadFocus = false
  btn.cb = cb

  local leftAnchor = cb
  local swatchExtra = 0
  if swatchSrc and Compat.SOURCE_COLORS[swatchSrc] then
    local okSw, sw = pcall(CreateFrame, "Frame", nil, btn, "BackdropTemplate")
    if not okSw or type(sw) ~= "table" then sw = CreateFrame("Frame", nil, btn) end
    sw:SetSize(9, 9)
    sw:SetPoint("LEFT", cb, "RIGHT", 1, 0)
    sw:EnableMouse(false)
    if type(sw.SetBackdrop) == "function" then
      sw:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      local c = Compat.SOURCE_COLORS[swatchSrc]
      sw:SetBackdropColor(c[1], c[2], c[3], 1)
      sw:SetBackdropBorderColor(0.12, 0.08, 0.04, 0.95)
    end
    btn.swatch = sw
    leftAnchor = sw
    swatchExtra = 12
  end

  local lbl = ns.Fonts:Ink(btn, "OVERLAY", "NormalSmall")
  lbl:SetPoint("LEFT", leftAnchor, "RIGHT", swatchExtra > 0 and 3 or 1, 0)
  lbl:SetText(labelText or "")
  btn.label = lbl

  local function syncW()
    local tw = (type(lbl.GetStringWidth) == "function" and lbl:GetStringWidth()) or (#tostring(lbl:GetText() or "") * 6)
    btn:SetWidth(math.max(46, math.ceil(19 + swatchExtra + tw + 4)))
  end
  syncW()

  local checked = false
  function btn:SetChecked(v)
    checked = (v == true)
    if type(cb.SetChecked) == "function" then cb:SetChecked(checked) end
  end
  function btn:GetChecked() return checked end
  function btn:SetLabel(txt)
    lbl:SetText(txt or "")
    syncW()
  end

  local function fireToggle()
    btn:SetChecked(not checked)
    Compat.PlaySound("click")
    if type(onToggle) == "function" then onToggle(checked) end
  end
  btn:SetScript("OnClick", fireToggle)
  cb:SetScript("OnClick", fireToggle)
  btn:HookScript("OnMouseDown", function() Compat.NotifyInputActivity(false) end)
  cb:HookScript("OnMouseDown", function() Compat.NotifyInputActivity(false) end)
  btn:HookScript("OnEnter", function() if type(cb.LockHighlight) == "function" then cb:LockHighlight() end end)
  btn:HookScript("OnLeave", function() if type(cb.UnlockHighlight) == "function" then cb:UnlockHighlight() end end)
  return btn
end

-- Shared on-demand GLOBAL_MOUSE_DOWN click-outside watcher for popups/dropdowns
-- (registers GLOBAL_MOUSE_DOWN only while the popup is visible, never permanently).
function Compat.AttachClickOutsideWatcher(popup, isInsideFn, onOutsideFn)
  if type(popup) ~= "table" or type(onOutsideFn) ~= "function" then return nil end
  local watcher = CreateFrame("Frame", nil, UIParent)
  watcher:SetScript("OnEvent", function()
    if not (type(popup.IsShown) == "function" and popup:IsShown()) then
      pcall(watcher.UnregisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
      return
    end
    if type(popup.IsMouseOver) == "function" and popup:IsMouseOver() then return end
    if type(isInsideFn) == "function" and isInsideFn() then return end
    onOutsideFn()
  end)
  local function syncWatcher()
    if type(popup.IsShown) == "function" and popup:IsShown() then
      pcall(watcher.RegisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
    else
      pcall(watcher.UnregisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
    end
  end
  if type(popup.HookScript) == "function" then
    popup:HookScript("OnShow", syncWatcher)
    popup:HookScript("OnHide", function()
      pcall(watcher.UnregisterEvent, watcher, "GLOBAL_MOUSE_DOWN")
    end)
  end
  syncWatcher()
  return watcher
end

local CORNER_TRI_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\CornerTri.tga"

local function cornerTexCoords(corner)
  if corner == "TOPRIGHT" then
    return 1, 0, 0, 1
  elseif corner == "BOTTOMLEFT" then
    return 0, 1, 1, 0
  elseif corner == "BOTTOMRIGHT" then
    return 1, 0, 1, 0
  end
  return 0, 1, 0, 1
end

local function makeCornerTriangle(slot, corner, color)
  local slotW = (type(slot.GetWidth) == "function" and tonumber(slot:GetWidth())) or 36
  local sz = (slotW > 0 and slotW <= 28) and 8 or 10
  local f = CreateFrame("Frame", nil, slot)
  f:SetSize(sz, sz)
  if corner == "TOPLEFT" then
    f:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
  elseif corner == "TOPRIGHT" then
    f:SetPoint("TOPRIGHT", slot, "TOPRIGHT", -2, -2)
  elseif corner == "BOTTOMRIGHT" then
    f:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
  else
    corner = "BOTTOMLEFT"
    f:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 2, 2)
  end
  f:SetFrameLevel((slot:GetFrameLevel() or 2) + 3)
  f:EnableMouse(false)

  local u0, u1, v0, v1 = cornerTexCoords(corner)

  local bg = f:CreateTexture(nil, "OVERLAY", nil, 2)
  bg:SetSize(sz, sz)
  bg:SetPoint("CENTER", f, "CENTER", 0, 0)
  bg:SetTexture(CORNER_TRI_TEX)
  bg:SetTexCoord(u0, u1, v0, v1)
  bg:SetVertexColor(0.04, 0.03, 0.02, 0.92)
  disablePixelSnap(bg)

  local fillSz = math.max(3, sz - 2)
  local dx = (corner == "TOPRIGHT" or corner == "BOTTOMRIGHT") and 1 or -1
  local dy = (corner == "BOTTOMLEFT" or corner == "BOTTOMRIGHT") and -1 or 1
  local fill = f:CreateTexture(nil, "OVERLAY", nil, 3)
  fill:SetSize(fillSz, fillSz)
  fill:SetPoint("CENTER", f, "CENTER", dx, dy)
  fill:SetTexture(CORNER_TRI_TEX)
  fill:SetTexCoord(u0, u1, v0, v1)
  fill:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
  disablePixelSnap(fill)

  f.bg = bg
  f.fill = fill
  f.corner = corner
  f.color = color
  f:Hide()
  return f
end

function Compat.AttachSourceBadges(slot)
  if type(slot) ~= "table" or slot.srcBadgeBag then return slot end
  slot.srcBadgeBag  = makeCornerTriangle(slot, "TOPLEFT",    Compat.SOURCE_COLORS.bag)
  slot.srcBadgeBank = makeCornerTriangle(slot, "TOPRIGHT",   Compat.SOURCE_COLORS.bank)
  slot.srcBadgeMail = makeCornerTriangle(slot, "BOTTOMLEFT", Compat.SOURCE_COLORS.mail)
  return slot
end

function Compat.ApplySourceBadges(slot, entry, showBagBadge)
  if type(slot) ~= "table" then return end
  if not slot.srcBadgeBag then Compat.AttachSourceBadges(slot) end
  if not entry then
    if slot.srcBadgeBag then slot.srcBadgeBag:Hide() end
    if slot.srcBadgeBank then slot.srcBadgeBank:Hide() end
    if slot.srcBadgeMail then slot.srcBadgeMail:Hide() end
    return
  end
  local hasBag, hasBank, hasMail = false, false, false
  if type(entry.sources) == "table" then
    hasBag  = (entry.sources.bag or 0) > 0
    hasBank = (entry.sources.bank or 0) > 0
    hasMail = (entry.sources.mail or 0) > 0
  elseif entry.source then
    hasBag  = (entry.source == "bag")
    hasBank = (entry.source == "bank")
    hasMail = (entry.source == "mail")
  end
  if slot.srcBadgeBag then slot.srcBadgeBag:SetShown(hasBag and (showBagBadge ~= false)) end
  if slot.srcBadgeBank then slot.srcBadgeBank:SetShown(hasBank) end
  if slot.srcBadgeMail then slot.srcBadgeMail:SetShown(hasMail) end
end

-- Compact Corner-Triangle Source Legend (Green TL = Bags, Blue TR = Bank, Gold BL = Mail).
function Compat.CreateSourceLegend(parent)
  local legend = CreateFrame("Frame", nil, parent)
  legend:SetHeight(18)
  legend:EnableMouse(false)

  local specs = {
    { key = "bag",  corner = "TOPLEFT",    labelKey = "srcBag" },
    { key = "bank", corner = "TOPRIGHT",   labelKey = "srcBank" },
    { key = "mail", corner = "BOTTOMLEFT", labelKey = "srcMail" },
  }
  local entries = {}
  for _, sp in ipairs(specs) do
    local okB, box = pcall(CreateFrame, "Frame", nil, legend, "BackdropTemplate")
    if not okB or type(box) ~= "table" then box = CreateFrame("Frame", nil, legend) end
    box:SetSize(12, 12)
    box:EnableMouse(false)
    if type(box.SetBackdrop) == "function" then
      box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      local sBg = Compat.GetThemeColor("slotBg") or { 0.09, 0.07, 0.04, 0.96 }
      local sBd = Compat.GetThemeColor("slotBd") or { 0.52, 0.41, 0.24, 1.00 }
      box:SetBackdropColor(sBg[1], sBg[2], sBg[3], sBg[4] or 1)
      box:SetBackdropBorderColor(sBd[1], sBd[2], sBd[3], sBd[4] or 1)
      Compat.RegisterThemedBackdrop(box, "slotBg", "slotBd")
    end
    local tri = makeCornerTriangle(box, sp.corner, Compat.SOURCE_COLORS[sp.key])
    tri:Show()
    local lbl = ns.Fonts:Ink(legend, "OVERLAY", "NormalSmall")
    lbl:SetWordWrap(false)
    if type(lbl.SetMaxLines) == "function" then lbl:SetMaxLines(1) end
    entries[#entries + 1] = { box = box, lbl = lbl, labelKey = sp.labelKey }
  end

  function legend:Refresh()
    local x = 0
    for i, e in ipairs(entries) do
      e.lbl:SetText(ns.L(e.labelKey))
      e.box:ClearAllPoints()
      e.box:SetPoint("LEFT", legend, "LEFT", x, 0)
      e.lbl:ClearAllPoints()
      e.lbl:SetPoint("LEFT", e.box, "RIGHT", 3, 0)
      local tw = (type(e.lbl.GetStringWidth) == "function" and e.lbl:GetStringWidth()) or (#tostring(e.lbl:GetText() or "") * 6)
      x = x + 12 + 3 + math.ceil(tw) + (i < #entries and 8 or 0)
    end
    legend:SetWidth(math.max(90, x))
  end

  legend:Refresh()
  return legend
end

local REALM_INDEX_CACHE_MAX = 4
local realmIndexCache = {}
local realmIndexCacheOrder = {}

local function touchRealmCache(key)
  for i = 1, #realmIndexCacheOrder do
    if realmIndexCacheOrder[i] == key then
      if i < #realmIndexCacheOrder then
        table.remove(realmIndexCacheOrder, i)
        realmIndexCacheOrder[#realmIndexCacheOrder + 1] = key
      end
      return
    end
  end
end

local function putRealmCache(key, list)
  if realmIndexCache[key] then
    realmIndexCache[key] = list
    touchRealmCache(key)
    return
  end
  if #realmIndexCacheOrder >= REALM_INDEX_CACHE_MAX then
    local evict = table.remove(realmIndexCacheOrder, 1)
    if evict then realmIndexCache[evict] = nil end
  end
  realmIndexCache[key] = list
  realmIndexCacheOrder[#realmIndexCacheOrder + 1] = key
end

local function getSourceRev(src, opts)
  if opts.localSource == src then
    if type(ns.GetCacheRev) == "function" then return tostring(ns.GetCacheRev()) end
    return "0"
  end
  local api = src == "bag" and _G.PadBagAPI or (src == "bank" and _G.PadBankAPI or _G.PadMailAPI)
  if type(api) == "table" and type(api.GetCacheRev) == "function" then
    local ok, r = pcall(api.GetCacheRev)
    if ok and r ~= nil then return tostring(r) end
  end
  return "none"
end

local function canonicalRealmItemKey(id, name, lowName, link)
  if ns.Requests and type(ns.Requests.CanonicalItemKey) == "function" then
    local ck = ns.Requests:CanonicalItemKey(id, name, link)
    if type(ck) == "string" and ck ~= "" then return ck end
  end
  if type(link) == "string" then
    local speciesID = link:match("|Hbattlepet:(%d+)")
    if speciesID then return "pet:" .. speciesID end
  end
  local numID = tonumber(id)
  if numID == 82800 then
    return (lowName ~= "" and ("petn:" .. lowName)) or "82800"
  end
  if numID and numID > 0 then
    if lowName ~= "" then
      if type(link) == "string" then
        local randProp = link:match("|Hitem:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:|]*)")
        local n = randProp and tonumber(randProp)
        if n and n ~= 0 then
          return tostring(numID) .. ":" .. lowName
        end
      end
      local baseName = Compat.GetItemInfo(numID)
      if type(baseName) == "string" and baseName ~= "" and Compat.LowerUTF8(baseName:match("^%s*(.-)%s*$") or "") ~= lowName then
        return tostring(numID) .. ":" .. lowName
      end
    end
    return tostring(numID)
  end
  return lowName
end

function Compat.CollectRealmItems(opts)
  opts = opts or {}
  local lowerUTF8 = Compat.LowerUTF8
  local strFind = string.find
  local q = lowerUTF8(tostring(opts.query or ""):match("^%s*(.-)%s*$") or "")
  local hasQ = (q ~= "")
  local unify = (opts.unifyChars == true)
  local charFilter = (not unify) and opts.charName or nil

  local revBag  = opts.includeBags  and getSourceRev("bag", opts)  or "-"
  local revBank = opts.includeBanks and getSourceRev("bank", opts) or "-"
  local revMail = opts.includeMail  and getSourceRev("mail", opts) or "-"
  local cacheKey = string.format("%s|%s|%s|%s|%s|%s",
    revBag, revBank, revMail, unify and "1" or "0", tostring(charFilter or ""),
    tostring(ns.RealmKey and ns.RealmKey() or ""))

  local baseList = realmIndexCache[cacheKey]
  if baseList then
    touchRealmCache(cacheKey)
  else
    local out = {}
    local byItem = {}

    local function appendFrom(src, fn)
      if type(fn) ~= "function" then return end
      local ok, items = pcall(fn, charFilter)
      if not ok or type(items) ~= "table" then return end
      for i = 1, #items do
        local it = items[i]
        if type(it) == "table" and (it.id or it.name) then
          local name = it.name or ("Item #" .. tostring(it.id or 0))
          local lowName = lowerUTF8(name)
          local owner = it.owner or "?"
          local itemSrc = it.source or src
          local cnt = tonumber(it.count) or 1
          local qual = tonumber(it.quality) or 1
          if unify then
            local k = canonicalRealmItemKey(it.id, name, lowName, it.link)
            local agg = byItem[k]
            if not agg then
              agg = {
                id = it.id,
                name = name,
                _low = lowName,
                icon = it.icon,
                link = it.link,
                quality = qual,
                count = 0,
                unified = true,
                sources = { bag = 0, bank = 0, mail = 0 },
                holders = {},
                _hMap = {},
              }
              byItem[k] = agg
              out[#out + 1] = agg
            end
            agg.count = agg.count + cnt
            agg.sources[itemSrc] = (agg.sources[itemSrc] or 0) + cnt
            local oMap = agg._hMap[owner]
            if not oMap then
              oMap = {}
              agg._hMap[owner] = oMap
            end
            local h = oMap[itemSrc]
            if not h then
              h = {
                owner = owner,
                _lowOwner = lowerUTF8(owner),
                class = it.class,
                isWarband = it.isWarband == true,
                source = itemSrc,
                count = 0,
                sender = it.sender,
                daysLeft = it.daysLeft,
              }
              oMap[itemSrc] = h
              agg.holders[#agg.holders + 1] = h
            end
            h.count = h.count + cnt
          else
            local oBucket = byItem[owner]
            if not oBucket then
              oBucket = {}
              byItem[owner] = oBucket
            end
            local sBucket = oBucket[itemSrc]
            if not sBucket then
              sBucket = {}
              oBucket[itemSrc] = sBucket
            end
            local k = canonicalRealmItemKey(it.id, name, lowName, it.link)
            local agg = sBucket[k]
            if not agg then
              agg = {
                owner = owner,
                class = it.class,
                isWarband = it.isWarband == true,
                source = itemSrc,
                sources = { [itemSrc] = 0 },
                id = it.id,
                name = name,
                _low = lowName,
                icon = it.icon,
                link = it.link,
                quality = qual,
                count = 0,
                sender = it.sender,
                daysLeft = it.daysLeft,
              }
              sBucket[k] = agg
              out[#out + 1] = agg
            end
            agg.count = agg.count + cnt
            agg.sources[itemSrc] = (agg.sources[itemSrc] or 0) + cnt
          end
        end
      end
    end

    if opts.includeBags then
      if opts.localSource == "bag" then
        appendFrom("bag", opts.localGetter)
      elseif type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.GetCachedItems) == "function" then
        appendFrom("bag", _G.PadBagAPI.GetCachedItems)
      end
    end
    if opts.includeBanks then
      if opts.localSource == "bank" then
        appendFrom("bank", opts.localGetter)
      elseif type(_G.PadBankAPI) == "table" and type(_G.PadBankAPI.GetCachedItems) == "function" then
        appendFrom("bank", _G.PadBankAPI.GetCachedItems)
      end
    end
    if opts.includeMail then
      if opts.localSource == "mail" then
        appendFrom("mail", opts.localGetter)
      elseif type(_G.PadMailAPI) == "table" and type(_G.PadMailAPI.GetCachedItems) == "function" then
        appendFrom("mail", _G.PadMailAPI.GetCachedItems)
      end
    end

    if unify then
      for i = 1, #out do
        local agg = out[i]
        agg._hMap = nil
        local holders = agg.holders
        if #holders > 1 then
          table.sort(holders, function(a, b)
            if a.count ~= b.count then return a.count > b.count end
            return a._lowOwner < b._lowOwner
          end)
        elseif #holders == 1 then
          local h1 = holders[1]
          agg.owner = h1.owner
          agg.class = h1.class
          agg.source = h1.source
          agg.isWarband = h1.isWarband
        end
      end
    end

    table.sort(out, function(a, b)
      if a.quality ~= b.quality then return a.quality > b.quality end
      if a.count ~= b.count then return a.count > b.count end
      return a._low < b._low
    end)

    putRealmCache(cacheKey, out)
    baseList = out
  end

  if not hasQ then
    return baseList
  end
  local filtered = {}
  for i = 1, #baseList do
    local entry = baseList[i]
    if strFind(entry._low, q, 1, true) then
      filtered[#filtered + 1] = entry
    end
  end
  return filtered
end

function Compat.AddSourceTooltipLines(tooltip, entry)
  if type(tooltip) ~= "table" or type(entry) ~= "table" then return end
  local function srcTag(src)
    local hex = Compat.SOURCE_HEX[src] or Compat.SOURCE_HEX.bag
    local lbl = src == "bank" and ns.L("srcBank") or (src == "mail" and ns.L("srcMail") or ns.L("srcBag"))
    return "|cff" .. hex .. lbl .. "|r"
  end
  tooltip:AddLine(" ")
  if type(entry.holders) == "table" and #entry.holders > 0 then
    for i = 1, math.min(#entry.holders, 10) do
      local h = entry.holders[i]
      local hex = h.isWarband and "6bc8ff" or (h.class and Compat.ClassColorHex(h.class) or "f4ead5")
      local left = string.format("|cff%s%s|r · %s", hex, tostring(h.owner), srcTag(h.source))
      tooltip:AddDoubleLine(left, "x" .. tostring(h.count), 1, 1, 1, 1, 0.88, 0.35)
    end
    if #entry.holders > 1 then
      tooltip:AddLine(ns.L("lblTotalCount", entry.count or 0), 0.45, 0.94, 0.50)
    end
  elseif entry.owner then
    local hex = entry.isWarband and "6bc8ff" or (entry.class and Compat.ClassColorHex(entry.class) or "f4ead5")
    local src = entry.source or "bag"
    local left = string.format("|cff%s%s|r · %s", hex, tostring(entry.owner), srcTag(src))
    tooltip:AddDoubleLine(left, "x" .. tostring(entry.count or 1), 1, 1, 1, 1, 0.88, 0.35)
  end
  if ns.Requests and ns.Requests.AddTooltipLines then
    ns.Requests:AddTooltipLines(tooltip, entry.id, entry.name, false, entry.link)
  end
end
