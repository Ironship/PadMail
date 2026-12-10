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

function Compat.SetLiveGamepadActive(active)
  if active == true or active == false then
    Compat.livePadActive = active
  end
end

function Compat.IsGamepadMode()
  if type(C_InputInterfaceStyle) == "table" and type(C_InputInterfaceStyle.GetCurrentStyle) == "function"
      and type(Enum) == "table" and type(Enum.InputDeviceInterfaceType) == "table" then
    local ok, style = pcall(C_InputInterfaceStyle.GetCurrentStyle)
    if ok and style ~= nil then
      return style == Enum.InputDeviceInterfaceType.Gamepad
    end
  end
  if type(InputUtil) == "table" and type(InputUtil.IsGamepadUIEnabled) == "function" then
    local ok, uiPad = pcall(InputUtil.IsGamepadUIEnabled)
    if ok and type(uiPad) == "boolean" then
      return uiPad
    end
  end
  if ConsolePort and type(ConsolePort.IsCursorActive) == "function" then
    local ok, active = pcall(ConsolePort.IsCursorActive, ConsolePort)
    if ok and active then return true end
  end
  if Compat.livePadActive ~= nil then
    return Compat.livePadActive == true
  end
  if type(C_GamePad) == "table" and type(C_GamePad.IsEnabled) == "function" then
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if ok and enabled then
      if type(IsGamePadFreelookEnabled) == "function" then
        local ok2, fl = pcall(IsGamePadFreelookEnabled)
        if ok2 and fl then return true end
      end
      if type(IsGamePadCursorControlEnabled) == "function" then
        local ok3, cur = pcall(IsGamePadCursorControlEnabled)
        if ok3 and cur then return true end
      end
    end
  end
  return false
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
