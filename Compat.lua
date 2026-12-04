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

------------------------------------------------------------------------
-- Gamepad Mode & Native Controller Glyphs
------------------------------------------------------------------------

function Compat.IsGamepadMode()
  if type(C_InputInterfaceStyle) == "table" and type(C_InputInterfaceStyle.GetCurrentStyle) == "function"
      and type(Enum) == "table" and type(Enum.InputDeviceInterfaceType) == "table" then
    local ok, style = pcall(C_InputInterfaceStyle.GetCurrentStyle)
    if ok and style ~= nil then
      return style == Enum.InputDeviceInterfaceType.Gamepad
    end
  end
  if ConsolePort and type(ConsolePort.IsCursorActive) == "function" then
    local ok, active = pcall(ConsolePort.IsCursorActive, ConsolePort)
    if ok and active then return true end
  end
  if type(C_GamePad) == "table" and type(C_GamePad.IsEnabled) == "function" then
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if ok and enabled then
      if type(IsGamePadFreelookEnabled) == "function" then
        local ok2, fl = pcall(IsGamePadFreelookEnabled)
        if ok2 and fl then return true end
      end
      if type(GetCVarBool) == "function" and GetCVarBool("GamePadEnable") then
        return true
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

function Compat.GetItemInfo(item)
  if type(C_Item) == "table" and type(C_Item.GetItemInfo) == "function" then
    return C_Item.GetItemInfo(item)
  end
  if type(GetItemInfo) == "function" then
    return GetItemInfo(item)
  end
  return nil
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
  local parts = {}
  if g > 0 then parts[#parts + 1] = string.format("|cffffffff%d|r%s", g, ICON_GOLD) end
  if s > 0 or g > 0 then parts[#parts + 1] = string.format("|cffffffff%d|r%s", s, ICON_SILVER) end
  parts[#parts + 1] = string.format("|cffffffff%d|r%s", c, ICON_COPPER)
  return table.concat(parts, " ")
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
