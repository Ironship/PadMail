-- PadMail: cross-client compatibility helpers (WoW Forever 16001, Classic Era, TBC, Retail),
-- safe container APIs, gold formatting, gamepad mode detection, and native controller glyphs.
local _, ns = ...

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

function Compat.IsAnyBagOpen()
  if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown() then
    return true
  end
  -- Baganator reparents Blizzard's ContainerFrameCombinedBags into a hidden parent, so
  -- IsBagOpen(0) and ContainerFrameCombinedBags:IsShown() stay true even when Baganator is closed!
  if type(_G.Baganator) == "table" then
    for _, f in ipairs(findAddonBagFrames()) do
      if isFrameVisible(f) then return true end
    end
    return false
  end

  if isFrameVisible(_G.ContainerFrameCombinedBags) or isFrameVisible(_G.ContainerFrame1) then
    return true
  end
  for _, f in ipairs(findAddonBagFrames()) do
    if isFrameVisible(f) then return true end
  end
  if type(IsBagOpen) == "function" then
    local ok, open = pcall(IsBagOpen, 0)
    if ok and open then return true end
  end
  return false
end

function Compat.OpenBags()
  if Compat.InCombat() or Compat.IsAnyBagOpen() then return false end
  if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.Open) == "function" then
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
  if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.Toggle) == "function" then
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

function Compat.IconMarkup(path, size)
  size = size or 14
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", tostring(path), size, size)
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

-- Returns (fullName, firstName) for the logged-in character.
-- On WoW Forever (RegionalUniqueNamesEnabled), UnitName("player") returns (firstName, surname) -> "First Last".
-- On Classic/Retail, returns the single-word character name.
function Compat.GetPlayerName()
  local first, second
  if type(UnitName) == "function" then
    first, second = UnitName("player")
  end
  if (not Compat.IsReadable(first) or type(first) ~= "string" or first == "")
      and type(UnitFullName) == "function" then
    first, second = UnitFullName("player")
  end
  if not Compat.IsReadable(first) or type(first) ~= "string" or first == "" then
    return nil, nil
  end

  local regional = Compat.HasRegionalUniqueNames()
  if (not Compat.IsReadable(second) or type(second) ~= "string" or second == "")
      and regional and type(UnitFullName) == "function" then
    local _, s2 = UnitFullName("player")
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
      return first .. Compat.NameSurnameSeparator() .. second, first
    end
  end

  return first, first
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
    pane = { 1.00, 0.96, 0.88 }, paneAlpha = 1.0,
    colors = {},
  },
  modern = {
    pane = { 0.10, 0.12, 0.16 }, paneAlpha = 0.97,
    colors = {
      rowBg = { 0.13, 0.15, 0.19, 0.96 }, rowHov = { 0.20, 0.24, 0.31, 0.98 }, rowBd = { 0.35, 0.42, 0.52, 1.00 },
      hotBg = { 0.16, 0.23, 0.30, 0.97 }, hotBd = { 0.45, 0.75, 0.95, 1.00 },
      emptyBg = { 0.10, 0.12, 0.16, 0.55 }, emptyBd = { 0.30, 0.38, 0.48, 0.70 },
      slotBg = { 0.07, 0.09, 0.12, 0.97 }, slotBd = { 0.38, 0.48, 0.60, 1.00 },
      barBg = { 0.08, 0.10, 0.13, 0.95 }, barBd = { 0.32, 0.40, 0.50, 0.95 },
      insetBg = { 0.11, 0.13, 0.18, 0.96 }, insetBd = { 0.35, 0.42, 0.52, 1.00 },
      inkRule = { 0.45, 0.55, 0.68, 0.55 },
    },
  },
  transparent = {
    pane = { 0.05, 0.06, 0.08 }, paneAlpha = 0.30,
    colors = {
      rowBg = { 0.08, 0.09, 0.11, 0.48 }, rowHov = { 0.16, 0.18, 0.22, 0.58 }, rowBd = { 0.45, 0.50, 0.58, 0.75 },
      hotBg = { 0.12, 0.20, 0.26, 0.58 }, hotBd = { 0.55, 0.80, 0.98, 0.90 },
      emptyBg = { 0.06, 0.07, 0.09, 0.35 }, emptyBd = { 0.35, 0.42, 0.52, 0.50 },
      slotBg = { 0.05, 0.06, 0.08, 0.52 }, slotBd = { 0.42, 0.52, 0.64, 0.80 },
      barBg = { 0.05, 0.06, 0.08, 0.45 }, barBd = { 0.35, 0.42, 0.52, 0.70 },
      insetBg = { 0.07, 0.08, 0.10, 0.50 }, insetBd = { 0.38, 0.44, 0.54, 0.80 },
      inkRule = { 0.50, 0.58, 0.70, 0.40 },
    },
  },
  midnight = {
    pane = { 0.06, 0.05, 0.13 }, paneAlpha = 0.98,
    colors = {
      rowBg = { 0.11, 0.10, 0.20, 0.96 }, rowHov = { 0.18, 0.16, 0.32, 0.98 }, rowBd = { 0.42, 0.36, 0.62, 1.00 },
      hotBg = { 0.20, 0.16, 0.34, 0.97 }, hotBd = { 0.72, 0.58, 1.00, 1.00 },
      emptyBg = { 0.08, 0.07, 0.16, 0.55 }, emptyBd = { 0.34, 0.28, 0.54, 0.65 },
      slotBg = { 0.06, 0.05, 0.12, 0.97 }, slotBd = { 0.46, 0.38, 0.68, 1.00 },
      barBg = { 0.06, 0.05, 0.13, 0.95 }, barBd = { 0.38, 0.32, 0.58, 0.95 },
      insetBg = { 0.09, 0.08, 0.18, 0.96 }, insetBd = { 0.42, 0.36, 0.62, 1.00 },
      inkRule = { 0.48, 0.40, 0.72, 0.55 },
    },
  },
}

local COLOR_SNAPSHOTS = {}

function Compat.GetTheme()
  local t = ns.db and ns.db.theme
  for _, name in ipairs(Compat.THEME_ORDER) do
    if t == name then return t end
  end
  return "classic"
end

-- Hide/show only the CENTER fill texture of a NineSlice frame (identified by
-- name or by its large geometry; unnamed regions are common). Returns true
-- when a center texture was found. Borders/corners stay visible.
local function collectSliceTextures(frame, out, depth)
  if type(frame) ~= "table" or depth > 2 then return end
  if type(frame.GetRegions) == "function" then
    for _, r in ipairs({ frame:GetRegions() }) do
      if type(r) == "table" and type(r.IsObjectType) == "function" and r:IsObjectType("Texture") then
        out[#out + 1] = r
      end
    end
  end
  if type(frame.GetChildren) == "function" then
    for _, c in ipairs({ frame:GetChildren() }) do
      collectSliceTextures(c, out, depth + 1)
    end
  end
end

local function hideNineSliceCenter(nsFrame, hide)
  if type(nsFrame) ~= "table" then return false end
  local textures = {}
  collectSliceTextures(nsFrame, textures, 0)
  local found = false
  for _, tex in ipairs(textures) do
    local n = type(tex.GetName) == "function" and tex:GetName() or nil
    local isCenter = (type(n) == "string" and n:find("Center", 1, true)) or false
    if not isCenter and type(tex.GetNumPoints) == "function" and type(tex.GetPoint) == "function" then
      -- The center fill is the only slice anchored to opposite corners.
      local hasTL, hasBR = false, false
      for i = 1, tex:GetNumPoints() or 0 do
        local p = tex:GetPoint(i)
        if p == "TOPLEFT" then hasTL = true elseif p == "BOTTOMRIGHT" then hasBR = true end
      end
      isCenter = hasTL and hasBR
    end
    if not isCenter and type(tex.GetWidth) == "function" and type(tex.GetHeight) == "function" then
      local w = tex:GetWidth() or 0
      local h = tex:GetHeight() or 0
      if w > 80 and h > 80 then isCenter = true end
    end
    if isCenter then
      found = true
      if hide then tex:Hide() else tex:Show() end
    end
  end
  return found
end


-- Recursively locate the NineSlice frame belonging to a window/pane (it may
-- be exposed as .NineSlice or only exist as an unnamed/named child frame).
local function findNineSliceFrame(root)
  if type(root) ~= "table" then return nil end
  if type(root.NineSlice) == "table" then return root.NineSlice end
  local visited, queue = {}, {}
  local function add(f)
    if type(f) == "table" and not visited[f] then visited[f] = true; queue[#queue + 1] = f end
  end
  add(root)
  local i = 1
  while i <= #queue and i <= 120 do
    local f = queue[i]; i = i + 1
    if f ~= root and type(f.GetName) == "function" then
      local n = f:GetName()
      if type(n) == "string" and n:find("NineSlice", 1, true) then return f end
    end
    if type(f.GetChildren) == "function" then
      for _, c in ipairs({ f:GetChildren() }) do add(c) end
    end
  end
  return nil
end

function Compat.ApplyPaneTheme(pane, theme)
  if type(pane) ~= "table" or type(pane.parchment) ~= "table" then return end
  theme = theme or Compat.GetTheme()
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local userAlpha = 0.94
  if ns.db and ns.db.panelAlpha then
    userAlpha = math.max(0.15, math.min(1.0, (tonumber(ns.db.panelAlpha) or 94) / 100))
  end
  local vigs = { pane.vigTop, pane.vigBot, pane.vigLeft, pane.vigRight }
  if theme == "classic" then
    if type(pane.themeBg) == "table" and type(pane.themeBg.Hide) == "function" then pane.themeBg:Hide() end
    pane.parchment:Show()
    pane.parchment:SetAlpha(userAlpha)
    pane.parchment:SetVertexColor(1.00, 0.96, 0.88, 1.0)
    if type(pane.grain) == "table" and type(pane.grain.Show) == "function" then pane.grain:Show() end
    for _, v in ipairs(vigs) do
      if type(v) == "table" and type(v.Show) == "function" then v:Show() end
    end
    local nsFrame = findNineSliceFrame(pane)
    if type(nsFrame) == "table" and type(nsFrame.Show) == "function" then
      nsFrame:Show()
      hideNineSliceCenter(nsFrame, false)
    end
  else
    pane.parchment:Hide()
    local bg = pane.themeBg
    if type(bg) ~= "table" then
      bg = pane:CreateTexture(nil, "BACKGROUND", nil, 1)
      bg:SetPoint("TOPLEFT", pane, "TOPLEFT", 3, -3)
      bg:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -3, 3)
      bg:SetTexture("Interface\\Buttons\\WHITE8X8")
      pane.themeBg = bg
    end
    local a = (pal.paneAlpha or 0.97) * userAlpha
    bg:SetVertexColor(pal.pane[1], pal.pane[2], pal.pane[3], a)
    bg:Show()
    if type(pane.grain) == "table" and type(pane.grain.Hide) == "function" then pane.grain:Hide() end
    for _, v in ipairs(vigs) do
      if type(v) == "table" and type(v.Hide) == "function" then v:Hide() end
    end
    -- The InsetFrameTemplate's own NineSlice center fill is opaque: hide it
    -- in every non-classic theme so the themed fill shows cleanly (whole
    -- NineSlice as a last-resort fallback for Transparent when the center
    -- texture still cannot be identified).
    local nsFrame = findNineSliceFrame(pane)
    if type(nsFrame) == "table" and type(nsFrame.Show) == "function" then
      nsFrame:Show()
      if not hideNineSliceCenter(nsFrame, true) and theme == "transparent" then
        nsFrame:Hide()
      end
    end
  end
end

function Compat.ApplyTheme()
  local theme = Compat.GetTheme()
  local pal = THEME_PALETTES[theme] or THEME_PALETTES.classic
  local targets = {}
  if ns.Panel and type(ns.Panel.COLOR) == "table" then targets[#targets + 1] = ns.Panel.COLOR end
  if ns.Settings and type(ns.Settings.COLOR) == "table" then targets[#targets + 1] = ns.Settings.COLOR end
  for _, tbl in ipairs(targets) do
    local orig = COLOR_SNAPSHOTS[tbl]
    if not orig then
      orig = {}
      for k, v in pairs(tbl) do
        if type(v) == "table" then orig[k] = { v[1], v[2], v[3], v[4] } end
      end
      COLOR_SNAPSHOTS[tbl] = orig
    end
    local src = (theme == "classic") and orig or pal.colors
    for k, vals in pairs(src) do
      local cur = tbl[k]
      if type(cur) == "table" and type(vals) == "table" then
        for i = 1, 4 do
          if vals[i] ~= nil then cur[i] = vals[i] end
        end
      end
    end
  end
  if ns.Fonts and ns.Fonts.ApplyInkTheme then ns.Fonts:ApplyInkTheme() end
  if Compat._themePanes then
    for pane in pairs(Compat._themePanes) do
      Compat.ApplyPaneTheme(pane, theme)
    end
  end
end

-- Makes the OUTER window frame itself translucent in the Transparent
-- theme: a ButtonFrameTemplate's NineSlice center fill (and any backdrop
-- fallback color) is opaque, so a translucent pane over it still looks
-- solid. Hiding the center in Transparent lets the world show through;
-- borders, portrait and close button stay. Restored for other themes.
function Compat.ApplyWindowTheme(frame, theme)
  if type(frame) ~= "table" then return end
  theme = theme or Compat.GetTheme()
  if type(frame.SetBackdropColor) == "function" and type(frame.GetBackdrop) == "function" then
    local ok, bd = pcall(frame.GetBackdrop, frame)
    if ok and type(bd) == "table" then
      local ua = 0.94
      if ns.db and ns.db.panelAlpha then ua = math.max(0.15, math.min(1.0, (tonumber(ns.db.panelAlpha) or 94) / 100)) end
      if theme == "transparent" then
        frame:SetBackdropColor(0.05, 0.06, 0.08, 0.30 * ua)
      elseif theme == "modern" then
        frame:SetBackdropColor(0.08, 0.10, 0.13, 0.95 * ua)
      elseif theme == "midnight" then
        frame:SetBackdropColor(0.06, 0.05, 0.13, 0.98 * ua)
      else
        frame:SetBackdropColor(0.11, 0.09, 0.07, 0.98 * ua)
      end
      return
    end
  end
  local nsFrame = findNineSliceFrame(frame)
  if type(nsFrame) == "table" and type(nsFrame.Show) == "function" then
    nsFrame:Show()
    if theme == "transparent" then
      if not hideNineSliceCenter(nsFrame, true) then nsFrame:Hide() end
    else
      hideNineSliceCenter(nsFrame, false)
    end
  end
  if type(frame.Bg) == "table" and type(frame.Bg.Hide) == "function" then
    if theme == "transparent" then frame.Bg:Hide() else frame.Bg:Show() end
  end
end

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
      end
    end
  end

  if type(pane.Bg) == "table" and type(pane.Bg.Hide) == "function" then
    pane.Bg:Hide()
  end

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
    -- Crop strictly inside QuestBG-Parchment's ragged edges for smooth, high-res parchment
    bg:SetTexCoord(l + du * 0.10, r - du * 0.12, t + dv * 0.09, b - dv * 0.09)
  else
    bg:SetTexture("Interface\\QuestFrame\\QuestBG")
    bg:SetTexCoord(0.08, 0.56, 0.08, 0.66)
  end
  bg:SetVertexColor(1.00, 0.96, 0.88, 1.0)
  pane.parchment = bg

  -- 1:1 native-pixel tiled fine grain overlay (eliminates both blur on wide panes and pixelation)
  local grain = pane:CreateTexture(nil, "BACKGROUND", nil, 2)
  grain:SetPoint("TOPLEFT", pane, "TOPLEFT", inset, -inset)
  grain:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -inset, inset)
  grain:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble", "REPEAT", "REPEAT")
  if type(grain.SetHorizTile) == "function" then grain:SetHorizTile(true) end
  if type(grain.SetVertTile) == "function" then grain:SetVertTile(true) end
  grain:SetVertexColor(1.00, 0.94, 0.80, 0.14)
  pane.grain = grain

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

  if not Compat._themePanes then Compat._themePanes = {} end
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
  bag  = { 1.00, 0.86, 0.16, 1.00 }, -- yellow (top-left corner)
  bank = { 0.24, 0.72, 1.00, 1.00 }, -- blue (top-right corner)
  mail = { 0.98, 0.98, 1.00, 1.00 }, -- white (bottom-left corner)
}

Compat.SOURCE_HEX = {
  bag  = "ffdc28",
  bank = "3db8ff",
  mail = "ffffff",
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

local function makeCornerTriangle(slot, corner, color)
  local slotW = (type(slot.GetWidth) == "function" and tonumber(slot:GetWidth())) or 36
  local sz = (slotW > 0 and slotW <= 28) and 8 or 10
  local f = CreateFrame("Frame", nil, slot)
  f:SetSize(sz, sz)
  if corner == "TOPLEFT" then
    f:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
  elseif corner == "TOPRIGHT" then
    f:SetPoint("TOPRIGHT", slot, "TOPRIGHT", -2, -2)
  else
    f:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 2, 2)
  end
  f:SetFrameLevel((slot:GetFrameLevel() or 2) + 3)
  f:EnableMouse(false)

  local function addStrip(layer, subLvl, w, row, r, g, b, a)
    local t = f:CreateTexture(nil, layer, nil, subLvl)
    t:SetSize(w, 1)
    if corner == "TOPLEFT" then
      t:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -row)
    elseif corner == "TOPRIGHT" then
      t:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -row)
    else
      t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, row)
    end
    t:SetColorTexture(r, g, b, a)
    if type(t.SetSnapToPixelGrid) == "function" then pcall(t.SetSnapToPixelGrid, t, false) end
    if type(t.SetTexelSnappingBias) == "function" then pcall(t.SetTexelSnappingBias, t, 0) end
    return t
  end

  -- Dark diagonal backing + crisp colored corner triangle (zero external assets, 45-deg smooth edge)
  for row = 0, sz - 1 do
    addStrip("OVERLAY", 2, sz - row, row, 0.04, 0.03, 0.02, 0.92)
  end
  local fillSz = math.max(3, sz - 2)
  for row = 0, fillSz - 1 do
    addStrip("OVERLAY", 3, fillSz - row, row, color[1], color[2], color[3], color[4] or 1)
  end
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

local realmIndexCacheKey = nil
local realmIndexCacheList = nil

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

  local baseList
  if realmIndexCacheKey == cacheKey and realmIndexCacheList then
    baseList = realmIndexCacheList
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
            local k = it.id or lowName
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
            local k = it.id or lowName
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

    realmIndexCacheKey = cacheKey
    realmIndexCacheList = out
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
end
