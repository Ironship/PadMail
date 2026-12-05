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

local function widePath()
  local chat = _G.ChatFontNormal
  if type(chat) == "table" and type(chat.GetFont) == "function" then
    local ok, path = pcall(chat.GetFont, chat)
    if ok and type(path) == "string" and path ~= "" then return path end
  end
  return FALLBACK
end

function Fonts:Update(langCode)
  local mode = (langCode == "plPL" or langCode == "ruRU") and "wide"
    or (SCRIPT_FONTS[langCode] and langCode or "default")
  if self.fontMode == mode then return end
  self.fontMode = mode

  local path = nil
  local scale = 1.0
  if mode == "wide" then
    path = widePath()
    scale = 1.07
  elseif SCRIPT_FONTS[mode] then
    -- Only override on non-native clients; native CJK clients already have CJK glyphs in GameFontNormal.
    local client = type(GetLocale) == "function" and GetLocale() or "enUS"
    if client ~= mode then
      path = SCRIPT_FONTS[mode]
    end
  end

  for _, entry in ipairs(entries) do
    local origPath, origSize, origFlags = entry.base:GetFont()
    local done = false
    if path and origPath then
      local ok, res = pcall(entry.font.SetFont, entry.font, path, math.floor((origSize or 12) * scale + 0.5), origFlags or "")
      done = ok and res ~= false
    end
    if not done and origPath then
      pcall(entry.font.SetFont, entry.font, origPath, origSize, origFlags or "")
    end
  end
end

function Fonts:String(parent, layer, key)
  local base = BASES[key] or "GameFontHighlight"
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", base)
  if self.object[key] then fs:SetFontObject(self.object[key]) end
  return fs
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
