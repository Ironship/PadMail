-- PadMail: copied font objects with Central-European glyph support (Polish ą ć ę ł ń ó ś ź ż).
-- WoW's default Friz Quadrata lacks several Polish diacritics; copying the game's font objects
-- lets us swap in the chat font (Arial Narrow) cleanly when Polish UI is active.
local _, ns = ...

local Fonts = { name = {}, object = {} }
ns.Fonts = Fonts

local FALLBACK = "Fonts\\ARIALN.TTF"

local BASES = {
  Normal = "GameFontNormal",
  NormalSmall = "GameFontNormalSmall",
  NormalLarge = "GameFontNormalLarge",
  Highlight = "GameFontHighlight",
  HighlightSmall = "GameFontHighlightSmall",
  Disable = "GameFontDisable",
  DisableSmall = "GameFontDisableSmall",
  Number = "NumberFontNormalSmall",
}

local entries = {}

for key, base in pairs(BASES) do
  local name = "PMFont" .. key
  Fonts.name[key] = name
  local source = _G[base]
  if source and type(CreateFont) == "function" then
    local existing = _G[name]
    local font = (type(existing) == "table" and type(existing.CopyFontObject) == "function")
      and existing or CreateFont(name)
    font:CopyFontObject(source)
    Fonts.object[key] = font
    entries[#entries + 1] = { font = font, base = source }
  end
end

local SCRIPT_FONTS = {
  koKR = "Fonts\\2002.TTF",
  zhCN = "Fonts\\ARKai_T.ttf",
  zhTW = "Fonts\\bLEI00D.TTF",
}

local probeFont
local fontFileCache = {}

function Fonts:HasFontFile(path)
  if type(path) ~= "string" or path == "" then return false end
  if fontFileCache[path] ~= nil then return fontFileCache[path] end
  if type(CreateFont) ~= "function" then
    fontFileCache[path] = true
    return true
  end
  if not probeFont then
    local existing = _G.PMFontProbe
    probeFont = (type(existing) == "table" and type(existing.SetFont) == "function")
      and existing or CreateFont("PMFontProbe")
  end
  local ok, res = pcall(probeFont.SetFont, probeFont, path, 12, "")
  local loaded = false
  if ok and (res == true or res == 1) then
    local okG, gotPath = pcall(probeFont.GetFont, probeFont)
    loaded = okG and type(gotPath) == "string" and gotPath ~= ""
  end
  fontFileCache[path] = loaded
  return loaded
end

function Fonts:CanRenderLocale(langCode)
  local scriptPath = SCRIPT_FONTS[langCode]
  if not scriptPath then return true end
  local client = type(GetLocale) == "function" and GetLocale() or "enUS"
  if client == langCode then return true end
  return self:HasFontFile(scriptPath)
end

local function widePath()
  local chat = _G.ChatFontNormal
  if type(chat) == "table" and type(chat.GetFont) == "function" then
    local ok, path = pcall(chat.GetFont, chat)
    if ok and type(path) == "string" and path ~= "" then return path end
  end
  return FALLBACK
end

function Fonts:Update(langCode)
  if langCode then self.langCode = langCode end
  langCode = self.langCode
  local mode = (langCode == "plPL" or langCode == "ruRU") and "wide"
    or (SCRIPT_FONTS[langCode] and langCode or "default")
  -- User text-only size (Settings > Font size), independent of the panel scale.
  local userScale = 1.0
  if ns.db and ns.db.fontScale then
    userScale = math.max(75, math.min(150, tonumber(ns.db.fontScale) or 100)) / 100
  end
  if self.fontMode == mode and self.fontUserScale == userScale then return end
  self.fontMode = mode
  self.fontUserScale = userScale

  local path = nil
  local scale = userScale
  if mode == "wide" then
    path = widePath()
    scale = 1.07 * userScale
  elseif SCRIPT_FONTS[mode] then
    -- Only override on non-native clients when the CJK font file actually exists.
    local client = type(GetLocale) == "function" and GetLocale() or "enUS"
    if client ~= mode and self:HasFontFile(SCRIPT_FONTS[mode]) then
      path = SCRIPT_FONTS[mode]
    end
  end

  for _, entry in ipairs(entries) do
    local origPath, origSize, origFlags = entry.base:GetFont()
    local done = false
    if path and origPath then
      local ok, res = pcall(entry.font.SetFont, entry.font, path, math.floor((origSize or 12) * scale + 0.5), origFlags or "")
      if ok and (res == true or res == 1) then
        local okG, curPath = pcall(entry.font.GetFont, entry.font)
        done = okG and type(curPath) == "string" and curPath ~= ""
      end
    end
    if not done and origPath then
      local scaledDone = false
      if userScale ~= 1.0 then
        local ok, res = pcall(entry.font.SetFont, entry.font, origPath, math.floor((origSize or 12) * userScale + 0.5), origFlags or "")
        scaledDone = ok and (res == true or res == 1)
      end
      if not scaledDone then
        pcall(entry.font.SetFont, entry.font, origPath, origSize, origFlags or "")
      end
    end
  end
end

function Fonts:String(parent, layer, key)
  local base = BASES[key] or "GameFontHighlight"
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", base)
  if self.object[key] then fs:SetFontObject(self.object[key]) end
  return fs
end

local inkStrings = {}

local function applyInkStyle(fs)
  local dark = ns.Compat and ns.Compat.IsDarkTheme and ns.Compat.IsDarkTheme()
  if dark == nil then
    local t = ns.db and ns.db.theme
    dark = (t == "modern" or t == "transparent" or t == "midnight")
  end
  if type(fs.SetShadowOffset) == "function" then
    if dark then fs:SetShadowOffset(1, -1) else fs:SetShadowOffset(0, 0) end
  end
  if type(fs.SetShadowColor) == "function" then
    if dark then fs:SetShadowColor(0, 0, 0, 0.92) else fs:SetShadowColor(0, 0, 0, 0) end
  end
  if type(fs.SetTextColor) == "function" then
    if dark then fs:SetTextColor(0.94, 0.90, 0.80, 1.0) else fs:SetTextColor(0.14, 0.08, 0.02, 1.0) end
  end
end

function Fonts:Ink(parent, layer, key)
  local fs = self:String(parent, layer, key or "NormalSmall")
  applyInkStyle(fs)
  inkStrings[#inkStrings + 1] = fs
  return fs
end

-- Recolor every Ink string for the currently selected theme (called by
-- Compat.ApplyTheme). Classic parchment keeps crisp dark-brown ink without
-- shadow; dark/transparent themes switch to warm cream with a drop shadow
-- so labels stay legible over bright terrain.
function Fonts:ApplyInkTheme()
  for _, fs in ipairs(inkStrings) do
    if type(fs) == "table" and type(fs.SetTextColor) == "function" then
      pcall(applyInkStyle, fs)
    end
  end
end

function Fonts:ApplyTitle(frame)
  if type(frame) ~= "table" or not self.object.Normal then return end
  local fs = frame.TitleText
    or (type(frame.TitleContainer) == "table" and frame.TitleContainer.TitleText)
    or (type(frame.GetName) == "function" and frame:GetName() and _G[frame:GetName() .. "TitleText"])
  if type(fs) == "table" and type(fs.SetFontObject) == "function" then
    pcall(fs.SetFontObject, fs, self.object.Normal)
  end
end

function Fonts:Button(button, small)
  if type(button) ~= "table" then return button end
  local normal = small and self.object.NormalSmall or self.object.Normal
  local highlight = small and self.object.HighlightSmall or self.object.Highlight
  local disabled = small and self.object.DisableSmall or self.object.Disable
  if normal and type(button.SetNormalFontObject) == "function" then button:SetNormalFontObject(normal) end
  if highlight and type(button.SetHighlightFontObject) == "function" then button:SetHighlightFontObject(highlight) end
  if disabled and type(button.SetDisabledFontObject) == "function" then button:SetDisabledFontObject(disabled) end
  return button
end
