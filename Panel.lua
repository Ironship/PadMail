-- PadMail: Unified native WoW-styled Mailbox window replacing Blizzard's MailFrame (taint-free).
-- Single focus on gamepad & mouse: dual-pane Inbox (Incoming Mail list + inline Reader | Quick Collect)
-- and dual-pane Send Mail (Compose + 12 live Attachment slots | Alts, Quick Attach & Quick Gold).
local _, ns = ...

local Panel = {
  frame = nil,
  activeTab = "inbox", -- "inbox" | "send" | "contacts" | "search" | "settings"
  inboxPageNum = 1,
  contactsQuery = "",
  contactsFilter = "all", -- "all" | "fav" | "alts" | "saved" | "met"
  contactsPageNum = 1,
  contactsSelected = nil,
  contactsDeleteArmedUntil = 0,
  contactsFeedback = nil,
  contactsFeedbackWarn = false,
  searchQuery = "",
  searchGridPage = 1,
  searchListPage = 1,
  searchIncMail = true,
  searchIncBanks = true,
  searchIncBags = true,
  searchUnifyChars = true,
  cleanArmedUntil = 0,
  sendFeedback = nil,
  sendFeedbackWarn = false,
  toFilterMode = "all", -- "all" | "alts" | "fav" | "met"
  toAuto = false,
  subjAuto = false,
  hoverTip = nil,
  showingBlizzard = false,
  blizzardSuppressed = false,
  mailHooksDone = false,
}
ns.Panel = Panel

local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIN_WIDTH = 724
local WIN_HEIGHT = 512
local RIGHT_PANE_W = 282
local SETTINGS_RIGHT_W = 336
local SEARCH_RIGHT_W = 258
local CONTACTS_RIGHT_W = 248
local MAILS_PER_PAGE = 6
local CONTACTS_PER_PAGE = 8
local SEARCH_RESULTS_PER_PAGE = 5

local COLOR = {
  gold    = { 1.00, 0.85, 0.30, 1.00 },
  cream   = { 0.96, 0.92, 0.84, 1.00 },
  muted   = { 0.85, 0.80, 0.70, 1.00 },
  green   = { 0.36, 0.92, 0.42, 1.00 },
  amber   = { 1.00, 0.68, 0.18, 1.00 },
  red     = { 0.96, 0.34, 0.32, 1.00 },
  rowBg   = { 0.19, 0.14, 0.09, 0.96 },
  rowHov  = { 0.31, 0.23, 0.10, 0.98 },
  rowBd   = { 0.42, 0.32, 0.18, 1.00 },
  hotBg   = { 0.31, 0.18, 0.07, 0.96 },
  hotBd   = { 0.90, 0.56, 0.14, 1.00 },
  codBg   = { 0.28, 0.10, 0.09, 0.96 },
  codBd   = { 0.84, 0.28, 0.24, 1.00 },
  emptyBg = { 0.20, 0.14, 0.07, 0.30 },
  emptyBd = { 0.32, 0.22, 0.10, 0.42 },
  slotBg  = { 0.10, 0.07, 0.04, 1.00 },
  slotBd  = { 0.58, 0.46, 0.26, 1.00 },
  barBg   = { 0.07, 0.05, 0.04, 0.94 },
  barBd   = { 0.36, 0.28, 0.18, 0.95 },
  insetBg = { 0.11, 0.08, 0.05, 0.95 },
  insetBd = { 0.42, 0.32, 0.18, 1.00 },
  pillBg  = { 0.09, 0.07, 0.05, 0.98 },
  pillBd  = { 0.55, 0.43, 0.24, 1.00 },
  paperBg = { 0.95, 0.89, 0.74, 0.55 },
  paperBd = { 0.32, 0.21, 0.09, 0.72 },
  popBg   = { 0.09, 0.07, 0.05, 0.98 },
  popBd   = { 0.86, 0.68, 0.28, 1.00 },
  ink     = { 0.14, 0.08, 0.02, 1.00 },
  inkRule = { 0.24, 0.15, 0.05, 0.60 },
}
Panel.COLOR = COLOR

local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function posDim(v, fallback)
  v = tonumber(v)
  return (v and v > 1) and v or fallback
end

------------------------------------------------------------------------
-- Shared native WoW widget builders
------------------------------------------------------------------------

local function setShadow(fs)
  if type(fs) == "table" and type(fs.SetShadowOffset) == "function" then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
  return fs
end

local function makeWoWButton(parent, width, height, text, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(width, height)
  if type(btn.SetText) == "function" then btn:SetText(text or "") end
  ns.Fonts:Button(btn, height <= 22)
  btn.pmHideFocusGlyph = true
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  btn:HookScript("OnEnter", function(self)
    if self.pmTip then
      Panel.hoverTip = self.pmTip
      Panel:UpdateTrayText()
      if GameTooltip and not ns.Compat.IsGamepadMode() then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.pmTip, 1, 0.85, 0.30, 1, true)
        GameTooltip:Show()
      end
    end
  end)
  btn:HookScript("OnLeave", function(self)
    if Panel.hoverTip == self.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip and self.pmTip then GameTooltip:Hide() end
  end)
  return btn
end

local function makeParchmentPane(parent)
  return ns.Compat.CreateParchmentPane(parent)
end

local function makeSection(parent, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(16)
  row.label = ns.Fonts:Ink(row, "OVERLAY", "NormalSmall")
  row.label:SetPoint("LEFT", 0, 0)
  row.label:SetText(text)
  row.rule = row:CreateTexture(nil, "ARTWORK")
  row.rule:SetColorTexture(unpack(COLOR.inkRule))
  if ns.Compat and ns.Compat.RegisterThemedRule then ns.Compat.RegisterThemedRule(row.rule) end
  row.rule:SetHeight(1)
  row.rule:SetPoint("LEFT", row.label, "RIGHT", 6, 0)
  row.rule:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  return row
end

local function makeEditBox(parent, height, multiLine)
  local okBg, box = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okBg or type(box) ~= "table" then box = CreateFrame("Frame", nil, parent) end
  box:SetHeight(height)
  if type(box.SetBackdrop) == "function" then
    box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    if multiLine then
      box:SetBackdropColor(unpack(COLOR.paperBg))
      box:SetBackdropBorderColor(unpack(COLOR.paperBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(box, "paperBg", "paperBd")
      end
    else
      box:SetBackdropColor(unpack(COLOR.pillBg))
      box:SetBackdropBorderColor(unpack(COLOR.pillBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(box, "pillBg", "pillBd")
      end
    end
  end

  local edit
  if multiLine then
    -- Clip multiline compose body inside a ScrollFrame so 500-char letters never bleed onto Attachments.
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", 6, -5)
    scroll:SetPoint("BOTTOMRIGHT", -6, 5)
    scroll:EnableMouseWheel(true)

    edit = CreateFrame("EditBox", nil, scroll)
    edit:SetWidth(350)
    edit:SetMultiLine(true)
    edit:SetMaxLetters(500)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
    local function applyComposeInk()
      if ns.Compat and ns.Compat.IsDarkTheme and ns.Compat.IsDarkTheme() then
        edit:SetTextColor(0.96, 0.92, 0.84)
      else
        edit:SetTextColor(0.16, 0.09, 0.03)
      end
    end
    applyComposeInk()
    if ns.Compat and ns.Compat.RegisterThemedCallback then
      ns.Compat.RegisterThemedCallback(applyComposeInk)
    end
    scroll:SetScrollChild(edit)

    scroll:SetScript("OnSizeChanged", function(_, w)
      if w and w > 40 then edit:SetWidth(w - 4) end
    end)
    local scrollKey = "pmScroll_" .. tostring(scroll)
    scroll:SetScript("OnMouseWheel", function(s, delta)
      local mx = math.max(0, (edit:GetHeight() or 0) - (s:GetHeight() or 0))
      local base = (s._pmScrollTarget ~= nil) and s._pmScrollTarget or (s:GetVerticalScroll() or 0)
      local target = math.max(0, math.min(mx, base - (delta or 0) * 18))
      if ns.Anim and ns.Anim.IsEnabled and ns.Anim:IsEnabled() and ns.Anim.Register then
        s._pmScrollTarget = target
        ns.Anim:Register(scrollKey, function(dt)
          if not s:IsVisible() then
            s._pmScrollTarget = nil
            return false
          end
          local cur = s:GetVerticalScroll() or 0
          local nxt = ns.Anim:StepExp(cur, s._pmScrollTarget, 22, dt)
          if math.abs(nxt - s._pmScrollTarget) < 0.35 then
            s:SetVerticalScroll(s._pmScrollTarget)
            s._pmScrollTarget = nil
            return false
          end
          s:SetVerticalScroll(nxt)
          return true
        end)
      else
        s._pmScrollTarget = nil
        s:SetVerticalScroll(target)
      end
    end)
    scroll:HookScript("OnHide", function(s)
      s._pmScrollTarget = nil
      if ns.Anim and ns.Anim.Unregister then ns.Anim:Unregister(scrollKey) end
    end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
      local viewH = scroll:GetHeight() or 60
      local cur = scroll:GetVerticalScroll() or 0
      local cursorTop = -(y or 0)
      local cursorBot = cursorTop + (h or 14)
      if cursorTop < cur then
        scroll._pmScrollTarget = nil
        if ns.Anim and ns.Anim.Unregister then ns.Anim:Unregister(scrollKey) end
        scroll:SetVerticalScroll(math.max(0, cursorTop))
      elseif cursorBot > cur + viewH then
        scroll._pmScrollTarget = nil
        if ns.Anim and ns.Anim.Unregister then ns.Anim:Unregister(scrollKey) end
        scroll:SetVerticalScroll(math.max(0, cursorBot - viewH))
      end
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() edit:SetFocus() end)
    edit:SetHeight(math.max(height - 10, 60))
    box.scroll = scroll
  else
    edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 7, -2)
    edit:SetPoint("BOTTOMRIGHT", -7, 2)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(64)
    edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
    edit:SetTextColor(0.96, 0.92, 0.84)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
  end

  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  edit:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  edit:HookScript("OnKeyDown", function()
    if ns.Compat and not ns.Compat.OnScreenKeyboardOpen() and ns.Compat.NotifyInputActivity then
      ns.Compat.NotifyInputActivity(false)
    end
  end)
  edit:SetScript("OnEditFocusGained", function()
    if type(box.SetBackdropBorderColor) == "function" then
      box:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnEditFocusLost", function()
    if type(box.SetBackdropBorderColor) == "function" then
      if multiLine then box:SetBackdropBorderColor(unpack(COLOR.paperBd))
      else box:SetBackdropBorderColor(unpack(COLOR.pillBd)) end
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit.pmHighlightFrame = box
  box.edit = edit
  return box, edit
end

local function qualityBorder(quality)
  if type(quality) == "number" and quality >= 2 then
    local r, g, b = ns.Compat.GetItemQualityColor(quality)
    if r and g and b then return r, g, b, 1 end
  end
  return unpack(COLOR.slotBd)
end

local function makeSearchBox(parent, placeholder, onChanged)
  local okBg, box = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okBg or type(box) ~= "table" then box = CreateFrame("Frame", nil, parent) end
  box:SetHeight(24)
  if type(box.SetBackdrop) == "function" then
    box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    box:SetBackdropColor(unpack(COLOR.pillBg))
    box:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(box, "pillBg", "pillBd")
    end
  end

  local clearBtn = ns.Compat.CreateClearButton(box, 16)
  clearBtn:SetPoint("RIGHT", -3, 0)
  clearBtn.pmSkipPad = true
  clearBtn.pmPadFocus = false
  clearBtn:Hide()

  local mag = box:CreateTexture(nil, "ARTWORK")
  mag:SetSize(12, 12)
  mag:SetPoint("LEFT", 6, -1)
  mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  mag:SetVertexColor(0.82, 0.74, 0.56, 0.85)

  local edit = CreateFrame("EditBox", nil, box)
  edit:SetPoint("TOPLEFT", 21, -2)
  edit:SetPoint("BOTTOMRIGHT", -22, 2)
  edit:SetAutoFocus(false)
  edit:SetMaxLetters(48)
  edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
  edit:SetTextColor(0.96, 0.92, 0.84)
  edit.pmHighlightFrame = box
  edit:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  edit:HookScript("OnKeyDown", function(_, key)
    if type(key) == "string" and not key:match("^PAD") then
      if ns.Compat and not ns.Compat.OnScreenKeyboardOpen() and ns.Compat.NotifyInputActivity then
        ns.Compat.NotifyInputActivity(false)
      end
    end
  end)

  local ph = setShadow(ns.Fonts:String(box, "OVERLAY", "HighlightSmall"))
  ph:SetPoint("LEFT", 22, 0)
  ph:SetPoint("RIGHT", -22, 0)
  ph:SetJustifyH("LEFT")
  ph:SetMaxLines(1)
  ph:SetWordWrap(false)
  ph:SetTextColor(unpack(COLOR.muted))
  ph:SetText(placeholder or "")

  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  edit:SetScript("OnEditFocusGained", function()
    if type(box.SetBackdropBorderColor) == "function" then box:SetBackdropBorderColor(1, 0.85, 0.30, 1) end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnEditFocusLost", function()
    if type(box.SetBackdropBorderColor) == "function" then box:SetBackdropBorderColor(unpack(COLOR.pillBd)) end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnTextChanged", function(self)
    local txt = self:GetText() or ""
    ph:SetShown(txt == "")
    clearBtn:SetShown(txt ~= "")
    if type(onChanged) == "function" then onChanged(txt) end
  end)
  clearBtn:SetScript("OnClick", function()
    edit:SetText("")
    edit:ClearFocus()
    ns.Compat.PlaySound("click")
  end)

  box.edit = edit
  box.placeholder = ph
  return box, edit
end

local function formatRealmResultSub(it)
  local function srcTag(src)
    local hex = (ns.Compat.SOURCE_HEX and ns.Compat.SOURCE_HEX[src]) or "ffdc28"
    local lbl = src == "bank" and ns.L("srcBank") or (src == "mail" and ns.L("srcMail") or ns.L("srcBag"))
    return "|cff" .. hex .. lbl .. "|r"
  end
  if it.unified and type(it.holders) == "table" and #it.holders > 1 then
    local tags = {}
    if it.sources then
      if (it.sources.bag or 0) > 0 then tags[#tags + 1] = srcTag("bag") end
      if (it.sources.bank or 0) > 0 then tags[#tags + 1] = srcTag("bank") end
      if (it.sources.mail or 0) > 0 then tags[#tags + 1] = srcTag("mail") end
    end
    local seen, owners = {}, {}
    for _, h in ipairs(it.holders) do
      if not seen[h.owner] then
        seen[h.owner] = true
        owners[#owners + 1] = h.owner
      end
    end
    local who
    if #owners == 1 then
      local h1 = it.holders[1]
      local hex = h1.isWarband and "6bc8ff" or ns.Compat.ClassColorHex(h1.class)
      who = "|cff" .. hex .. owners[1] .. "|r"
    else
      who = ns.L("lblCharsCount", #owners)
    end
    return who .. " · " .. table.concat(tags, "/")
  end
  local ownerHex = it.isWarband and "6bc8ff" or ns.Compat.ClassColorHex(it.class)
  local src = it.source or "mail"
  return string.format("|cff%s%s|r · %s", ownerHex, tostring(it.owner or "?"), srcTag(src))
end

local function layoutFilterChecks(bar, checks, maxW, legend)
  if not bar or not checks then return 0 end
  local x, y, rows = 0, 0, 1
  local rowH = 19
  local gapX = 6
  local shownAny = false
  for _, chk in ipairs(checks) do
    if chk and chk:IsShown() then
      shownAny = true
      local w = posDim(chk:GetWidth(), 60)
      if x > 0 and (x + w) > maxW then
        x = 0
        y = y + rowH
        rows = rows + 1
      end
      chk:ClearAllPoints()
      chk:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
      x = x + w + gapX
    end
  end
  if legend and legend:IsShown() then
    if type(legend.Refresh) == "function" then legend:Refresh() end
    local lw = posDim(legend:GetWidth(), 140)
    if not shownAny then
      shownAny = true
      legend:ClearAllPoints()
      legend:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    elseif x > 0 and (x + 4 + lw) <= maxW then
      legend:ClearAllPoints()
      legend:SetPoint("TOPRIGHT", bar, "TOPLEFT", maxW, -y)
    else
      if x > 0 then
        y = y + rowH
        rows = rows + 1
      end
      legend:ClearAllPoints()
      legend:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -y)
    end
  end
  local h = shownAny and (rows * rowH) or 0
  bar:SetHeight(math.max(1, h))
  bar:SetShown(shownAny)
  return h
end

local function makeSlotFrame(parent, size)
  local okS, slot = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okS or type(slot) ~= "table" then slot = CreateFrame("Frame", nil, parent) end
  slot:SetSize(size, size)
  if type(slot.SetBackdrop) == "function" then
    slot:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    slot:SetBackdropColor(unpack(COLOR.slotBg))
    slot:SetBackdropBorderColor(unpack(COLOR.slotBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(slot, "slotBg", "slotBd", { onlyBg = true })
    end
  end
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetPoint("TOPLEFT", 2, -2)
  slot.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  slot.count = setShadow(ns.Fonts:String(slot, "OVERLAY", "Number"))
  slot.count:SetPoint("BOTTOMRIGHT", -2, 1)
  return slot
end

local function attachSlotHover(btn, visualParent)
  local host = visualParent or btn
  local hover = CreateFrame("Frame", nil, host)
  hover:SetAllPoints(host)
  hover:EnableMouse(false)
  if type(hover.SetFrameStrata) == "function" and type(host.GetFrameStrata) == "function" then
    pcall(hover.SetFrameStrata, hover, host:GetFrameStrata() or "MEDIUM")
  end
  if type(hover.SetFrameLevel) == "function" and type(host.GetFrameLevel) == "function" then
    pcall(hover.SetFrameLevel, hover, (host:GetFrameLevel() or 1) + 1)
  end

  local sheen = hover:CreateTexture(nil, "OVERLAY", nil, 4)
  sheen:SetPoint("TOPLEFT", 2, -2)
  sheen:SetPoint("BOTTOMRIGHT", -2, 2)
  sheen:SetColorTexture(1.0, 0.90, 0.55, 0.24)
  if type(sheen.SetBlendMode) == "function" then pcall(sheen.SetBlendMode, sheen, "ADD") end

  local function edge()
    local t = hover:CreateTexture(nil, "OVERLAY", nil, 6)
    t:SetColorTexture(1.0, 0.88, 0.32, 0.96)
    if type(t.SetSnapToPixelGrid) == "function" then pcall(t.SetSnapToPixelGrid, t, false) end
    if type(t.SetTexelSnappingBias) == "function" then pcall(t.SetTexelSnappingBias, t, 0) end
    return t
  end
  local top = edge()
  top:SetHeight(2)
  top:SetPoint("TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", 0, 0)

  local bot = edge()
  bot:SetHeight(2)
  bot:SetPoint("BOTTOMLEFT", 0, 0)
  bot:SetPoint("BOTTOMRIGHT", 0, 0)

  local left = edge()
  left:SetWidth(2)
  left:SetPoint("TOPLEFT", 0, -2)
  left:SetPoint("BOTTOMLEFT", 0, 2)

  local right = edge()
  right:SetWidth(2)
  right:SetPoint("TOPRIGHT", 0, -2)
  right:SetPoint("BOTTOMRIGHT", 0, 2)

  hover.sheen = sheen
  hover:Hide()
  if ns.Anim and ns.Anim.AttachHoverFade then
    local showHover, hideHover = ns.Anim:AttachHoverFade(hover, hover.sheen or hover)
    btn:HookScript("OnEnter", function() showHover() end)
    btn:HookScript("OnLeave", function() hideHover(false) end)
    btn:HookScript("OnHide", function() hideHover(true) end)
  else
    btn:HookScript("OnEnter", function() hover:Show() end)
    btn:HookScript("OnLeave", function() hover:Hide() end)
    btn:HookScript("OnHide", function() hover:Hide() end)
  end
  return hover
end

local function makeSolidRow(parent, height, slotSize, iconPath, shortcutKey, onClick)
  local okTpl, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okTpl or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(height)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(COLOR.rowBg))
    btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end

  local slot = makeSlotFrame(btn, slotSize)
  slot:SetPoint("LEFT", 7, 0)
  if iconPath then slot.icon:SetTexture(iconPath) end
  btn.slot = slot

  btn.activeBar = btn:CreateTexture(nil, "OVERLAY")
  btn.activeBar:SetWidth(3)
  btn.activeBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -2)
  btn.activeBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 2)
  btn.activeBar:SetColorTexture(unpack(COLOR.gold))
  btn.activeBar:Hide()

  btn.topRight = setShadow(ns.Fonts:String(btn, "OVERLAY", "NormalSmall"))
  btn.topRight:SetPoint("TOPRIGHT", -8, -7)
  btn.topRight:SetJustifyH("RIGHT")

  btn.botRight = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.botRight:SetPoint("BOTTOMRIGHT", -8, 5)
  btn.botRight:SetJustifyH("RIGHT")
  btn.pmShortcutKey = shortcutKey

  btn.title = setShadow(ns.Fonts:String(btn, "OVERLAY", "Normal"))
  btn.title:SetPoint("TOPLEFT", slot, "TOPRIGHT", 9, -1)
  btn.title:SetPoint("RIGHT", btn.topRight, "LEFT", -6, 0)
  btn.title:SetJustifyH("LEFT")
  btn.title:SetMaxLines(1)
  btn.title:SetWordWrap(false)
  btn.title:SetTextColor(1, 0.88, 0.42)

  btn.sub = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.sub:SetPoint("BOTTOMLEFT", slot, "BOTTOMRIGHT", 9, 1)
  btn.sub:SetPoint("RIGHT", btn.botRight, "LEFT", -6, 0)
  btn.sub:SetJustifyH("LEFT")
  btn.sub:SetMaxLines(1)
  btn.sub:SetWordWrap(false)
  btn.sub:SetTextColor(unpack(COLOR.cream))

  btn.pmHideFocusGlyph = true
  btn.pmShowArrow = true

local function firstInboxAttachment(mailIdx)
  if type(GetInboxItem) ~= "function" then return nil, nil, nil end
  local maxAtt = ATTACHMENTS_MAX_RECEIVE or 16
  for slot = 1, maxAtt do
    local name, _, tex, cnt = GetInboxItem(mailIdx, slot)
    if name or tex then
      return slot, tex, cnt
    end
  end
  return nil, nil, nil
end

  btn:SetScript("OnEnter", function(self)
    if self.pmEmpty then return end
    if type(self.SetBackdropColor) == "function" then
      self:SetBackdropColor(unpack(COLOR.rowHov))
      self:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if type(self.slot.SetBackdropBorderColor) == "function" then
      self.slot:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if self.pmTip then
      Panel.hoverTip = self.pmTip
      Panel:UpdateTrayText()
    end
    if self.pmMailIndex and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local _, _, sender, subject, money, cod, _, hasItem = GetInboxHeaderInfo(self.pmMailIndex)
      if (tonumber(hasItem) or 0) > 0 then
        local firstSlot = firstInboxAttachment(self.pmMailIndex) or 1
        local ok = pcall(GameTooltip.SetInboxItem, GameTooltip, self.pmMailIndex, firstSlot)
        if not ok then
          GameTooltip:SetText(tostring(subject or sender or "Mail"), 1, 0.82, 0)
        end
      else
        GameTooltip:SetText(tostring(sender or "Mail"), 1, 0.82, 0)
        if subject and subject ~= "" then GameTooltip:AddLine(subject, 1, 1, 1, true) end
        if (tonumber(money) or 0) > 0 then
          GameTooltip:AddLine(ns.Compat.FormatMoney(money), 1, 0.85, 0.3)
        end
      end
      if (tonumber(cod) or 0) > 0 then
        GameTooltip:AddLine(ns.L("mailCodTag", ns.Compat.FormatMoney(cod)), 1, 0.32, 0.32)
      end
      GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function(self)
    if not self.pmEmpty then
      if type(self.SetBackdropColor) == "function" then
        self:SetBackdropColor(unpack(self.pmBaseBg or COLOR.rowBg))
        self:SetBackdropBorderColor(unpack(self.pmBaseBd or COLOR.rowBd))
      end
      if type(self.slot.SetBackdropBorderColor) == "function" then
        self.slot:SetBackdropBorderColor(unpack(COLOR.slotBd))
      end
    end
    if Panel.hoverTip == self.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function makeAltRow(parent, onClick)
  local okTpl, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okTpl or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(27)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(COLOR.rowBg))
    btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn.nameText = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.nameText:SetPoint("LEFT", 9, 0)
  btn.nameText:SetJustifyH("LEFT")
  btn.nameText:SetWordWrap(false)
  if type(btn.nameText.SetMaxLines) == "function" then btn.nameText:SetMaxLines(1) end
  btn.tag = setShadow(ns.Fonts:String(btn, "OVERLAY", "DisableSmall"))
  btn.tag:SetPoint("RIGHT", -9, 0)
  btn.tag:SetJustifyH("RIGHT")
  btn.tag:SetWordWrap(false)
  if type(btn.tag.SetMaxLines) == "function" then btn.tag:SetMaxLines(1) end
  btn.nameText:SetPoint("RIGHT", btn.tag, "LEFT", -6, 0)
  btn.pmHideFocusGlyph = true
  btn.pmShowArrow = true

  btn:SetScript("OnEnter", function(self)
    if not self.pmContactName and not self.pmAlwaysHover then return end
    if type(self.SetBackdropColor) == "function" then
      self:SetBackdropColor(unpack(COLOR.rowHov))
      self:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if self.pmTip then
      Panel.hoverTip = self.pmTip
      Panel:UpdateTrayText()
    end
  end)
  btn:SetScript("OnLeave", function(self)
    if not self.pmContactName and not self.pmAlwaysHover then return end
    if type(self.SetBackdropColor) == "function" then
      self:SetBackdropColor(unpack(COLOR.rowBg))
      self:SetBackdropBorderColor(unpack(COLOR.rowBd))
    end
    if Panel.hoverTip == self.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
  end)
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function makeSideTab(parent, iconPath, tipKey, onClick)
  local okTpl, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okTpl or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(36, 36)
  btn:SetFrameLevel((parent:GetFrameLevel() or 45) + 4)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 10,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
  end
  btn.accentBar = btn:CreateTexture(nil, "OVERLAY")
  btn.accentBar:SetWidth(3)
  btn.accentBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -5)
  btn.accentBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 5)
  btn.accentBar:SetColorTexture(1.0, 0.86, 0.30, 1.0)
  btn.accentBar:Hide()

  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetSize(22, 22)
  btn.icon:SetPoint("CENTER", 0, 0)
  btn.icon:SetTexture(iconPath)
  btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  btn.pmTipKey = tipKey
  btn.pmPadFocus = false
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  btn:SetScript("OnEnter", function(selfBtn)
    local tip = ns.L(selfBtn.pmTipKey)
    Panel.hoverTip = tip
    Panel:UpdateTrayText()
    if not selfBtn.pmIsActive and type(selfBtn.SetBackdropBorderColor) == "function" then
      selfBtn:SetBackdropBorderColor(0.95, 0.80, 0.30, 1.0)
    end
    if GameTooltip and tip then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
      GameTooltip:SetText(tip, 1, 0.85, 0.30)
      GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function(selfBtn)
    local tip = ns.L(selfBtn.pmTipKey)
    if Panel.hoverTip == tip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if not selfBtn.pmIsActive and type(selfBtn.SetBackdropBorderColor) == "function" then
      selfBtn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  return btn
end

------------------------------------------------------------------------
-- Taint-free Blizzard MailFrame suppression & restoration
------------------------------------------------------------------------

local returnToPadMailBtn
local returnBtnHooked = false
local showReturnButton

local function ensureReturnBtnHook()
  local mail = _G.MailFrame
  if returnBtnHooked or type(mail) ~= "table" or type(mail.HookScript) ~= "function" then return end
  returnBtnHooked = true
  mail:HookScript("OnShow", function()
    if Panel.showingBlizzard then showReturnButton(true) end
  end)
  mail:HookScript("OnHide", function()
    showReturnButton(false)
  end)
end

showReturnButton = function(shown)
  if not shown or not Panel.showingBlizzard then
    if returnToPadMailBtn then returnToPadMailBtn:Hide() end
    return
  end
  ensureReturnBtnHook()
  local mail = _G.MailFrame
  if type(mail) ~= "table" or not (type(mail.IsVisible) == "function" and mail:IsVisible()) then
    if returnToPadMailBtn then returnToPadMailBtn:Hide() end
    return
  end
  if not returnToPadMailBtn then
    returnToPadMailBtn = makeWoWButton(UIParent, 94, 24, "PadMail", function()
      Panel.showingBlizzard = false
      showReturnButton(false)
      Panel:ShowForMailbox()
    end)
    returnToPadMailBtn:SetFrameStrata("HIGH")
  end
  returnToPadMailBtn:ClearAllPoints()
  -- Inside the MailFrame title bar (left of its close button) instead of floating above it.
  returnToPadMailBtn:SetPoint("TOPRIGHT", mail, "TOPRIGHT", -38, -5)
  returnToPadMailBtn:Show()
end

-- Suppresses stale tooltips owned by Blizzard's hidden MailFrame while PadMail replaces it.
local function hideMailFrameTooltip()
  if not (GameTooltip and GameTooltip:IsShown()) then return end
  local owner = type(GameTooltip.GetOwner) == "function" and GameTooltip:GetOwner() or nil
  local mail = _G.MailFrame
  while owner do
    if owner == mail then
      GameTooltip:Hide()
      return
    end
    owner = type(owner.GetParent) == "function" and owner:GetParent() or nil
  end
end

local function disableTreeMouse(root, saved)
  if type(root) ~= "table" then return end
  local function visit(node)
    if type(node) ~= "table" then return end
    if not (type(node.IsProtected) == "function" and node:IsProtected()) then
      if type(node.EnableMouse) == "function" then
        local wasEnabled = (type(node.IsMouseEnabled) ~= "function") or node:IsMouseEnabled()
        if wasEnabled and not saved[node] then
          saved[node] = true
          pcall(node.EnableMouse, node, false)
        end
      end
    end
    if type(node.GetChildren) == "function" then
      for _, child in ipairs({ node:GetChildren() }) do
        visit(child)
      end
    end
  end
  visit(root)
end

local function restoreTreeMouse(saved)
  if type(saved) ~= "table" then return end
  for node in pairs(saved) do
    if type(node) == "table" and type(node.EnableMouse) == "function"
        and not (type(node.IsProtected) == "function" and node:IsProtected()) then
      pcall(node.EnableMouse, node, true)
    end
    saved[node] = nil
  end
end

function Panel:SuppressFrameMouse(frame)
  if not self.blizzardSuppressed or type(frame) ~= "table" or ns.Compat.InCombat() then return end
  self.suppressedMouseFrames = self.suppressedMouseFrames or {}
  disableTreeMouse(frame, self.suppressedMouseFrames)
end

function Panel:SuppressBlizzardMail(suppress)
  local mail = _G.MailFrame
  local openMail = _G.OpenMailFrame
  self.suppressedMouseFrames = self.suppressedMouseFrames or {}
  if suppress then
    self.blizzardSuppressed = true
    if type(mail) == "table" then
      mail:SetAlpha(0)
      if not ns.Compat.InCombat() then
        disableTreeMouse(mail, self.suppressedMouseFrames)
      end
    end
    if type(openMail) == "table" then
      openMail:SetAlpha(0)
      if not ns.Compat.InCombat() then
        disableTreeMouse(openMail, self.suppressedMouseFrames)
      end
    end
    hideMailFrameTooltip()
  elseif self.blizzardSuppressed then
    self.blizzardSuppressed = false
    restoreTreeMouse(self.suppressedMouseFrames)
    if type(mail) == "table" then
      mail:SetAlpha(1)
      if type(mail.EnableMouse) == "function" and not (type(mail.IsProtected) == "function" and mail:IsProtected()) then
        pcall(mail.EnableMouse, mail, true)
      end
    end
    if type(openMail) == "table" then
      openMail:SetAlpha(1)
      if type(openMail.EnableMouse) == "function" and not (type(openMail.IsProtected) == "function" and openMail:IsProtected()) then
        pcall(openMail.EnableMouse, openMail, true)
      end
    end
  end
end

function Panel:SwitchToBlizzardUI()
  if ns.Send and ns.Send.CancelRequestedJob then ns.Send:CancelRequestedJob() end
  self.showingBlizzard = true
  self:Hide()
  self:SuppressBlizzardMail(false)
  ensureReturnBtnHook()
  if ns.mailOpen then showReturnButton(true) end
end

function Panel:CloseMailbox()
  if ns.Send and ns.Send.SyncHiddenSendFrame then
    ns.Send:SyncHiddenSendFrame(false)
  end
  local mailType = type(Enum) == "table" and type(Enum.PlayerInteractionType) == "table"
    and Enum.PlayerInteractionType.MailInfo or nil
  if type(C_PlayerInteractionManager) == "table" and type(C_PlayerInteractionManager.ClearInteraction) == "function" then
    if mailType ~= nil then
      pcall(C_PlayerInteractionManager.ClearInteraction, mailType)
    else
      pcall(C_PlayerInteractionManager.ClearInteraction)
    end
  end
  if type(CloseMail) == "function" then pcall(CloseMail) end
  local mail = _G.MailFrame
  if not ns.Compat.IsGamepadMode() and not ns.Compat.InCombat()
      and type(mail) == "table" and type(mail.IsShown) == "function" and mail:IsShown() then
    if type(HideUIPanel) == "function" then
      pcall(HideUIPanel, mail)
    elseif type(mail.Hide) == "function" then
      pcall(mail.Hide, mail)
    end
  end
  self:OnMailClosed()
end

function Panel:OnInputModeChanged()
  if not self.frame then return end
  local isPad = ns.Compat.IsGamepadMode()
  self._lastPadMode = isPad
  if not isPad then
    if self.bagFocus then self:SetBagFocus(false) end
    if ns.Gamepad then
      ns.Gamepad:ClearSelection()
      ns.Gamepad:SyncBridge()
    end
  else
    if GameTooltip and GameTooltip:IsShown() then GameTooltip:Hide() end
  end
  self:UpdateInputHints()
  if self.frame:IsShown() then
    self:LayoutPanes()
    self:Refresh()
    if isPad and ns.Gamepad then
      ns.Gamepad:SyncBridge()
      if not self.bagFocus and not ns.Compat.ConsolePortActive() then
        local target = self:GetDefaultFocusNode()
        if target then ns.Gamepad:SelectNode(self.frame, target) end
      end
    end
  end
end

function Panel:UpdateInputHints()
  if not self.frame then return end
  self:UpdateChrome()
  self:UpdateTrayText()
  self:UpdatePromptBar()
  local showPad = ns.Compat.ShouldShowGamepadHints()
  local G = ns.Compat.KeyGlyph
  if self.sendUI then
    if self.sendUI.attHead and self.sendUI.attHead.label then
      self.sendUI.attHead.label:SetText(showPad and ns.L("secAttachmentsPad", G("PAD1", 14)) or ns.L("secAttachmentsMKB"))
    end
    if self.sendUI.toDropBtn then
      self.sendUI.toDropBtn.pmTip = showPad
        and ns.L("sendFavTipPad", G("PAD1", 14), G("PAD4", 14))
        or ns.L("sendFavTipMKB")
    end
    if self.sendUI.sendBtn then
      local sendPrefix = showPad and (G("PAD3", 18) .. " ") or ""
      if ns.Send and ns.Send:IsConfirmArmed() then
        local confKey = ns.Send.codMode and "sendConfirmCod" or "sendConfirmGold"
        self.sendUI.sendBtn:SetText(sendPrefix .. ns.L(confKey, ns.Compat.FormatMoneyCompact(ns.Send.moneyCopper)))
      else
        self.sendUI.sendBtn:SetText(sendPrefix .. ns.L("sendSubmit"))
      end
    end
  end
  if self.sendRight and self.sendRight.profBanner and type(self.UpdateProfBanner) == "function" then
    self:UpdateProfBanner(self.hoveredProf)
  end
  if self.inboxListBox and self.inboxListBox.pager then
    local s = ns.Engine and ns.Engine.stats or {}
    local num = s.numItems or 0
    local maxPage = math.max(1, math.ceil(num / MAILS_PER_PAGE))
    local rsHint = (showPad and maxPage > 1) and (G("PADRSTICK", 15) .. " ") or ""
    self.inboxListBox.pager.label:SetText(rsHint .. ns.L("pageLabel", self.inboxPageNum or 1, maxPage, num))
  end
  if ns.Reader and ns.Reader:IsOpen() then
    ns.Reader:Refresh()
  end
end

------------------------------------------------------------------------
-- Saved Position
------------------------------------------------------------------------

function Panel:SavePosition()
  local f = self.frame
  if not f or not ns.db or type(f.GetPoint) ~= "function" then return end
  local point, _, relPoint, x, y = f:GetPoint(1)
  if VALID_POINTS[point] and type(x) == "number" and type(y) == "number" then
    ns.db.panelPos = {
      point = point,
      relPoint = VALID_POINTS[relPoint] and relPoint or point,
      x = x,
      y = y,
    }
  end
end

function Panel:ApplyPosition()
  local f = self.frame
  if not f then return end
  f:ClearAllPoints()
  local scale = (type(f.GetScale) == "function" and f:GetScale()) or 1
  if scale <= 0 then scale = 1 end
  local p = ns.db and ns.db.panelPos
  if type(p) == "table" and VALID_POINTS[p.point] and type(p.x) == "number" and type(p.y) == "number" then
    f:SetPoint(p.point, UIParent, VALID_POINTS[p.relPoint] and p.relPoint or p.point, p.x, p.y)
    ns.Compat.ClampFrameToViewport(f, 48, 8, 8, 48)
    return
  end
  -- Smart viewport-aware side-by-side centering (mirrors PadBank so PadMail + PadBag never overlap!)
  if ns.Compat.IsAnyBagOpen() then
    local screenW = (type(UIParent) == "table" and type(UIParent.GetWidth) == "function" and UIParent:GetWidth()) or 1366
    local mailW = posDim(f:GetWidth(), WIN_WIDTH) * scale
    local bagF = _G.PadBagPanel
    local bagScale = (bagF and type(bagF.GetScale) == "function" and bagF:GetScale()) or 1
    if bagScale <= 0 then bagScale = 1 end
    local bagW = posDim(bagF and type(bagF.GetWidth) == "function" and bagF:GetWidth(), 584) * bagScale
    local gap = math.floor(52 * bagScale)
    local leftPx = math.max(math.floor(48 * scale), math.floor((screenW - (mailW + gap + bagW)) / 2))
    f:SetPoint("LEFT", UIParent, "LEFT", math.floor(leftPx / scale), 20)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  end
  ns.Compat.ClampFrameToViewport(f, 48, 8, 8, 48)
end

------------------------------------------------------------------------
-- Inbox Pagination, Reader & Send helpers
------------------------------------------------------------------------

function Panel:PageStep(delta)
  local num = (ns.Engine.stats and ns.Engine.stats.numItems) or 0
  local maxPage = math.max(1, math.ceil(num / MAILS_PER_PAGE))
  local nextPage = math.max(1, math.min(maxPage, (self.inboxPageNum or 1) + delta))
  if nextPage ~= self.inboxPageNum then
    self.inboxPageNum = nextPage
    ns.Compat.PlaySound("click")
    self:Refresh()
  end
end

function Panel:OnReaderToggled(open, prevOrWasOpen)
  if self.inboxListBox then self.inboxListBox:Show() end
  if self.activeTab ~= "inbox" then
    if not open then
      if self.inboxListBox and self.inboxHero then
        self.inboxListBox:ClearAllPoints()
        self.inboxListBox:SetAllPoints(self.inboxHero)
      end
      if self.inboxDivider then self.inboxDivider:Hide() end
    end
    return
  end
  self:LayoutPanes()
  self:Refresh()
  if self.frame then
    local sel = ns.Gamepad and ns.Gamepad.selectedNode or nil
    local function inList(node)
      local cur = node
      while cur do
        if cur == self.inboxListBox then return true end
        cur = type(cur.GetParent) == "function" and cur:GetParent() or nil
      end
      return false
    end
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      if open then
        local wasOpen = (prevOrWasOpen == true)
        if wasOpen and sel and inList(sel) and sel:IsShown() then
          ns.Gamepad:SyncSelection()
        else
          ns.Gamepad:ClearSelection()
          local target = ns.Reader and ns.Reader.GetPreferredFocusNode and ns.Reader:GetPreferredFocusNode()
          if not target then
            local nodes = ns.Gamepad:CollectNodes(self.frame)
            target = nodes[1]
          end
          if target then ns.Gamepad:SelectNode(self.frame, target) end
        end
      else
        ns.Gamepad:ClearSelection()
        local prevIdx = tonumber(prevOrWasOpen)
        local target = nil
        if prevIdx and self.inboxListBox and self.inboxListBox.rows then
          for _, row in ipairs(self.inboxListBox.rows) do
            if row:IsShown() and row.pmPadFocus and row.pmMailIndex == prevIdx then
              target = row
              break
            end
          end
        end
        if not target and self.inboxListBox and self.inboxListBox.rows then
          local firstRow = self.inboxListBox.rows[1]
          if firstRow and firstRow.pmPadFocus and firstRow:IsShown() then
            target = firstRow
          end
        end
        if not target then
          local nodes = ns.Gamepad:CollectNodes(self.frame)
          target = nodes[1]
        end
        if target then ns.Gamepad:SelectNode(self.frame, target) end
      end
    else
      ns.Gamepad:ClearSelection()
    end
  end
  self:UpdatePromptBar()
end

function Panel:OpenComposeWith(recipient, subject)
  self:SelectTab("send")
  if self.sendUI and self.sendUI.toEdit then
    self:SetSendTo(recipient or "", false)
  end
  if self.sendUI and self.sendUI.subjEdit then
    self:SetSendSubject(subject or "", false)
  end
  self:SetSendFeedback(ns.L("sendRecipientSet", recipient or ""), false)
  self:UpdateTrayText()
end

function Panel:SubmitSendMail()
  if not self.sendUI then return end
  if self.CommitMoneyInputs then self.CommitMoneyInputs() end
  local target = self.sendUI.toEdit:GetText()
  local subj = self.sendUI.subjEdit:GetText()
  local body = self.sendUI.bodyEdit:GetText()
  local ok, msg = ns.Send:Submit(target, subj, body)
  self:SetSendFeedback(msg, not ok)
  self:Refresh()
  return ok
end

function Panel:OnSendSuccess()
  if self.sendUI then
    self:SetSendSubject("", false)
    self.sendUI.bodyEdit:SetText("")
  end
  if self.SyncMoneyInputs then self.SyncMoneyInputs(true) end
  self:SetSendFeedback(ns.L("sendSentOk"), false)
  self:Refresh()
end

function Panel:HandleCleanClick()
  if ns.Engine:IsRunning() and ns.Engine.mode == "clean" then
    ns.Engine:Stop(true)
    return
  end
  if ns.mailOpen and ns.Engine and ns.Engine.Scan then ns.Engine:Scan() end
  local count = ns.Engine.stats and ns.Engine.stats.cleanEligible or 0
  if count <= 0 then
    ns.Engine.statusText = ns.L("statusNothingClean")
    self:UpdateTrayText()
    return
  end
  local now = GetTime()
  if self.cleanArmedUntil and now < self.cleanArmedUntil then
    self.cleanArmedUntil = 0
    ns.Engine:Start("clean")
    return
  end
  self.cleanArmedUntil = now + 4.0
  ns.Compat.PlaySound("click")
  self:Refresh()
  ns.ScheduleOnce("clean_confirm", 4.1, function()
    if Panel.cleanArmedUntil > 0 and GetTime() >= Panel.cleanArmedUntil then
      Panel.cleanArmedUntil = 0
      Panel:Refresh()
    end
  end)
end

local TAB_ORDER = { "inbox", "send", "contacts", "search", "settings" }

function Panel:CloseActivePopup()
  if self.reqUI and self.reqUI:IsShown() then
    self.reqUI:Close()
    return true
  end
  if self.sendUI and self.sendUI.toMenu and self.sendUI.toMenu:IsShown() then
    self:ToggleToDropdown(false)
    return true
  end
  if self.settingsView and self.settingsView.HasOpenPopup and self.settingsView:HasOpenPopup() then
    self.settingsView:ClosePopups()
    return true
  end
  return false
end

function Panel:GetDefaultFocusNode()
  if not self.frame then return nil end
  local nodes = ns.Gamepad:CollectNodes(self.frame)
  if #nodes == 0 then return nil end
  if self.activeTab == "inbox" and not (type(self.frame.pmPopup) == "table" and self.frame.pmPopup:IsShown()) then
    if ns.Reader and ns.Reader:IsOpen() then
      local pref = ns.Reader.GetPreferredFocusNode and ns.Reader:GetPreferredFocusNode()
      if pref then return pref end
    end
    if self.inboxListBox and self.inboxListBox.rows then
      for _, row in ipairs(self.inboxListBox.rows) do
        if row and row.pmPadFocus and row:IsShown() and not row.pmEmpty then
          return row
        end
      end
    end
    if self.topBar and self.topBar.tiles then
      for _, t in ipairs(self.topBar.tiles) do
        if t and t:IsShown() and not t.pmDisabled then return t end
      end
    end
    local ib = self.inboxListBox and self.inboxListBox.sendReqBtn
    for _, n in ipairs(nodes) do
      if n ~= ib then return n end
    end
  end
  return nodes[1]
end

function Panel:HandleSendRequestedClick()
  if not ns.Send or not ns.Send.RunSendRequested then return end
  local ok, msg, warn = ns.Send:RunSendRequested()
  self:SetSendFeedback(msg, warn or (not ok))
  if (not ok or warn) and self.activeTab ~= "send" and type(msg) == "string" and msg ~= "" then
    ns.Print(msg)
  end
  self:Refresh()
end

function Panel:ShowSendRequestedTooltip(anchor, plan, ful)
  if not GameTooltip then return end
  GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
  GameTooltip:SetText(ns.L("reqSendBtnTitle"), 1, 0.85, 0.30)
  if plan then
    local hex = ns.Compat.ClassColorHex(plan.class)
    GameTooltip:AddLine(ns.L("reqSendTipTo", "|cff" .. hex .. plan.requester .. "|r"), 0.45, 0.94, 0.50, true)
    for i = 1, math.min(#plan.itemsSummary, 8) do
      local it = plan.itemsSummary[i]
      GameTooltip:AddDoubleLine("  " .. (it.name or ""), "x" .. tostring(it.qty), 0.96, 0.92, 0.84, 1.0, 0.88, 0.35)
    end
    if #plan.itemsSummary > 8 then
      GameTooltip:AddLine("  +" .. tostring(#plan.itemsSummary - 8), 0.82, 0.78, 0.68)
    end
    if plan.hasOverflow then
      GameTooltip:AddLine(ns.L("reqSendTipMoreSlots"), 1.0, 0.68, 0.18, true)
    end
    if (plan.moreRequesters or 0) > 0 then
      GameTooltip:AddLine(ns.L("reqSendTipMoreAlts", plan.moreRequesters), 0.45, 0.92, 1.0, true)
    end
    GameTooltip:AddLine(ns.L("reqSendTipClick"), 0.72, 0.68, 0.60, true)
  elseif ful and (ful.totalBankTypes or 0) > 0 then
    GameTooltip:AddLine(ns.L("reqSendInBankOnly", ful.totalBankTypes), 0.45, 0.92, 1.0, true)
  else
    GameTooltip:AddLine(ns.L("reqSendNone"), 0.78, 0.74, 0.64, true)
  end
  GameTooltip:Show()
end

local function isCursorBusy()
  return (type(CursorHasItem) == "function" and CursorHasItem())
    or (type(CursorHasSpell) == "function" and CursorHasSpell())
    or (type(CursorHasMoney) == "function" and CursorHasMoney())
    or (type(CursorHasMacro) == "function" and CursorHasMacro())
end

local function positionCursorBadge(badge)
  if type(GetCursorPosition) ~= "function" then return end
  local cx, cy = GetCursorPosition()
  local scale = (UIParent and type(UIParent.GetEffectiveScale) == "function" and UIParent:GetEffectiveScale()) or 1
  if scale <= 0 then scale = 1 end
  if badge._lastCx == cx and badge._lastCy == cy and badge._lastScale == scale then return end
  badge._lastCx = cx
  badge._lastCy = cy
  badge._lastScale = scale
  badge:ClearAllPoints()
  badge:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cx / scale) + 14, (cy / scale) - 14)
end

local function ensureActionCursorBadge(panel)
  local badge = panel._cursorBadge
  if type(badge) == "table" then return badge end
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(26, 26)
  f:SetFrameStrata("TOOLTIP")
  f:SetFrameLevel(100)
  f:EnableMouse(false)
  f.shadow = f:CreateTexture(nil, "BORDER")
  f.shadow:SetPoint("TOPLEFT", 1.5, -1.5)
  f.shadow:SetPoint("BOTTOMRIGHT", 1.5, -1.5)
  f.shadow:SetTexCoord(0, 1, 0, 1)
  f.shadow:SetVertexColor(0, 0, 0, 0.55)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetAllPoints()
  f.icon:SetTexCoord(0, 1, 0, 1)
  f:Hide()
  panel._cursorBadge = f
  return f
end

local function hideActionCursorBadge(panel)
  local badge = panel._cursorBadge
  if type(badge) == "table" then
    badge:SetScript("OnUpdate", nil)
    badge:Hide()
  end
end

local function actionCursorOnUpdate(selfB, elapsed)
  local slot = Panel._hoveredSlot
  if not Panel.frame or not Panel.frame:IsShown() or isCursorBusy()
      or Panel._lastPadMode == true
      or (Panel.reqUI and Panel.reqUI:IsShown())
      or (slot and (not slot:IsVisible() or (type(slot.IsMouseOver) == "function" and not slot:IsMouseOver()))) then
    Panel._hoveredSlot = nil
    Panel:SetActionCursor(nil)
    return
  end
  local acc = (selfB._padCheckAcc or 0) + (tonumber(elapsed) or 0.016)
  if acc >= 0.2 then
    selfB._padCheckAcc = 0
    if ns.Compat.IsGamepadMode() or ns.Compat.ConsolePortActive() then
      Panel._hoveredSlot = nil
      Panel:SetActionCursor(nil)
      return
    end
  else
    selfB._padCheckAcc = acc
  end
  positionCursorBadge(selfB)
end

-- Borderless 26x26 transparent cutout icon beside the pointer in MKB mode
-- (matches PadBag/PadBank's unified action-cutout style).
function Panel:SetActionCursor(iconPath, ownerSlot)
  if ownerSlot ~= nil then self._hoveredSlot = ownerSlot end
  local padLike = ns.Compat.IsGamepadMode() or ns.Compat.ConsolePortActive()
  local blocked = padLike or isCursorBusy()
    or (self.frame and not self.frame:IsShown())
    or (self.reqUI and self.reqUI:IsShown())
  if type(iconPath) ~= "string" or iconPath == "" or blocked then
    hideActionCursorBadge(self)
    return
  end
  local badge = ensureActionCursorBadge(self)
  if self._cursorBadgeIcon ~= iconPath then
    badge.shadow:SetTexture(iconPath)
    badge.icon:SetTexture(iconPath)
    self._cursorBadgeIcon = iconPath
  end
  positionCursorBadge(badge)
  if not badge:IsShown() then
    badge._padCheckAcc = 0
    badge:Show()
    badge:SetScript("OnUpdate", actionCursorOnUpdate)
  end
end

function Panel:SelectTab(tab)
  if tab ~= "inbox" and tab ~= "send" and tab ~= "contacts" and tab ~= "search" and tab ~= "settings" then tab = "inbox" end
  local prevTab = self.activeTab
  self._hoveredSlot = nil
  self:SetActionCursor(nil)
  self:CloseActivePopup()
  if tab ~= "send" and ns.Send and ns.Send.CancelRequestedJob then
    ns.Send:CancelRequestedJob()
  end
  self.activeTab = tab
  self.cleanArmedUntil = 0
  self.contactsDeleteArmedUntil = 0
  if ns.Settings and ns.Settings.DisarmReset then ns.Settings:DisarmReset() end
  if tab ~= "inbox" and ns.Reader and ns.Reader:IsOpen() then
    ns.Reader:Close()
  end
  ns.Send:SyncHiddenSendFrame(tab == "send")
  local isInbox = (tab == "inbox")
  if self.topBar then self.topBar:SetShown(isInbox) end
  if self.heroOuter then self.heroOuter:SetShown(isInbox) end
  if self.inboxHero then self.inboxHero:SetShown(isInbox) end
  if self.leftOuter then
    local rw = (tab == "settings") and SETTINGS_RIGHT_W
      or (tab == "search" and SEARCH_RIGHT_W
      or (tab == "contacts" and CONTACTS_RIGHT_W or RIGHT_PANE_W))
    self.leftOuter:ClearAllPoints()
    self.leftOuter:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 10, -64)
    self.leftOuter:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -(10 + rw + 10), 44)
    self.leftOuter:SetShown(not isInbox)
  end
  if self.rightOuter then self.rightOuter:SetShown(not isInbox) end
  if self.sendLeft then self.sendLeft:SetShown(tab == "send") end
  if self.sendRight then self.sendRight:SetShown(tab == "send") end
  if self.contactsLeft then self.contactsLeft:SetShown(tab == "contacts") end
  if self.contactsRight then self.contactsRight:SetShown(tab == "contacts") end
  if self.searchLeft then self.searchLeft:SetShown(tab == "search") end
  if self.searchRight then self.searchRight:SetShown(tab == "search") end
  if self.settingsLeft then self.settingsLeft:SetShown(tab == "settings") end
  if self.settingsRight then self.settingsRight:SetShown(tab == "settings") end
  if self._deferLayoutRefresh then return end
  self:LayoutPanes()
  self:Refresh()
  if ns.Anim and ns.Anim.PlayPaneReveal and prevTab ~= tab and self.frame and self.frame:IsShown() then
    if tab == "inbox" then
      ns.Anim:PlayPaneReveal(self.inboxHero)
    elseif tab == "send" then
      ns.Anim:PlayPaneReveal(self.sendLeft)
      ns.Anim:PlayPaneReveal(self.sendRight)
    elseif tab == "contacts" then
      ns.Anim:PlayPaneReveal(self.contactsLeft)
      ns.Anim:PlayPaneReveal(self.contactsRight)
    elseif tab == "search" then
      ns.Anim:PlayPaneReveal(self.searchLeft)
      ns.Anim:PlayPaneReveal(self.searchRight)
    elseif tab == "settings" then
      ns.Anim:PlayPaneReveal(self.settingsLeft)
      ns.Anim:PlayPaneReveal(self.settingsRight)
    end
  end
  if self.frame then
    ns.Gamepad:ClearSelection()
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local target = self:GetDefaultFocusNode()
      if target then ns.Gamepad:SelectNode(self.frame, target) end
    end
  end
end

function Panel:StepTab(delta)
  local idx = 1
  for i, t in ipairs(TAB_ORDER) do
    if t == self.activeTab then idx = i break end
  end
  idx = ((idx - 1 + delta) % #TAB_ORDER) + 1
  self:SelectTab(TAB_ORDER[idx])
end

------------------------------------------------------------------------
-- Direct Gamepad Input Handler (Single Focus — Zero Switching!)
------------------------------------------------------------------------

function Panel:EnsureBagReturnCatcher()
  if self.bagReturnCatcher then return self.bagReturnCatcher end
  local c = CreateFrame("Frame", "PadMailBagReturnCatcher", UIParent)
  c:SetSize(1, 1)
  c:SetPoint("CENTER")
  c:SetFrameStrata("TOOLTIP")
  c:SetFrameLevel(9997)
  c:EnableMouse(false)
  c:Hide()
  if type(c.EnableGamePadButton) == "function" then
    c:SetScript("OnGamePadButtonDown", function(selfFrame, key)
      if ns.Compat.InCombat() then return end
      local typing = type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() ~= nil
      local take = (not typing) and (key == "PADRSTICK" or key == "PADLTRIGGER" or key == "PADRTRIGGER")
      if type(selfFrame.SetPropagateKeyboardInput) == "function" then
        pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, not take)
      end
      if take then
        local now = GetTime()
        if not _G.PadSuiteFrameSwitchAt or (now - _G.PadSuiteFrameSwitchAt) >= 0.12 then
          _G.PadSuiteFrameSwitchAt = now
          Panel:SetBagFocus(false)
          ns.Compat.PlaySound("click")
        end
      end
    end)
    c:SetScript("OnGamePadButtonUp", function(selfFrame, key)
      if ns.Compat.InCombat() then return end
      local take = (key == "PADRSTICK" or key == "PADLTRIGGER" or key == "PADRTRIGGER")
      if type(selfFrame.SetPropagateKeyboardInput) == "function" then
        pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, not take)
      end
    end)
  end
  self.bagReturnCatcher = c
  return c
end

function Panel:SetBagFocus(on, skipBagNotify)
  if not self.frame then return end
  local padBagOpen = type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown()
  on = (on == true) and (not ns.Compat.InCombat())
  if on then
    if self.reqUI and self.reqUI:IsShown() then self.reqUI:Close(true) end
    if not skipBagNotify and not ns.Compat.IsAnyBagOpen() then
      ns.Compat.OpenBags()
      padBagOpen = type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown()
    end
    self.bagFocus = true
    self.frame.pmPadActive = false
    ns.Gamepad:ClearSelection()
    ns.Gamepad:SyncBridge()
    if padBagOpen then
      -- PadBag owns gamepad + handles [LT/RT] to jump straight back to PadMail!
      if self.bagReturnCatcher and self.bagReturnCatcher:IsShown() then
        if not ns.Compat.InCombat() and type(self.bagReturnCatcher.EnableGamePadButton) == "function" then
          pcall(self.bagReturnCatcher.EnableGamePadButton, self.bagReturnCatcher, false)
        end
        self.bagReturnCatcher:Hide()
      end
      if not skipBagNotify and type(_G.PadBagAPI.SetPadActive) == "function" then
        pcall(_G.PadBagAPI.SetPadActive, true)
      end
    elseif ns.Compat.IsGamepadMode() then
      local c = self:EnsureBagReturnCatcher()
      c:Show()
      if type(c.EnableGamePadButton) == "function" then pcall(c.EnableGamePadButton, c, true) end
      if type(c.SetPropagateKeyboardInput) == "function" then pcall(c.SetPropagateKeyboardInput, c, true) end
    end
  else
    self.bagFocus = false
    if not skipBagNotify and padBagOpen and type(_G.PadBagAPI.SetPadActive) == "function" then
      pcall(_G.PadBagAPI.SetPadActive, false)
    end
    if self.bagReturnCatcher and self.bagReturnCatcher:IsShown() then
      if not ns.Compat.InCombat() and type(self.bagReturnCatcher.EnableGamePadButton) == "function" then
        pcall(self.bagReturnCatcher.EnableGamePadButton, self.bagReturnCatcher, false)
      end
      self.bagReturnCatcher:Hide()
    end
    if self.frame:IsShown() then
      self.frame.pmPadActive = true
      ns.Gamepad:SyncBridge()
      if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
        local target = self:GetDefaultFocusNode()
        if target then ns.Gamepad:SelectNode(self.frame, target) end
      end
    end
  end
  self:UpdateChrome()
  self:UpdateTrayText()
  self:UpdatePromptBar()
  if ns.Gamepad and ns.Gamepad.SyncSelection then
    local hadSel = ns.Gamepad.selectedNode ~= nil and ns.Gamepad.selectedHost == self.frame
    local ok = ns.Gamepad:SyncSelection()
    if hadSel and not ok and ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() and not self.bagFocus then
      local target = self:GetDefaultFocusNode()
      if target then ns.Gamepad:SelectNode(self.frame, target) end
    end
  end
end

function Panel:FocusSelf()
  if not (self.frame and self.frame:IsShown()) then return end
  if self.bagFocus or self.frame.pmPadActive == false then
    self:SetBagFocus(false, false)
  end
end

function Panel:HandleBagsClick()
  if ns.Compat.IsGamepadMode() then
    if not ns.Compat.IsAnyBagOpen() then
      if ns.Compat.OpenBags() then
        self:SetBagFocus(true)
      end
    else
      self:SetBagFocus(not self.bagFocus)
    end
  else
    ns.Compat.ToggleBags()
  end
  ns.Compat.PlaySound("click")
end

function Panel:OnPadButton(key)
  if self.reqUI and self.reqUI:IsShown() then
    local handled = self.reqUI:HandlePadButton(key)
    self:UpdatePromptBar()
    if handled then return true end
    return ns.Gamepad:Navigate(self.frame, key)
  end
  if key == "PAD2" then
    if self:CloseActivePopup() then
      ns.Compat.PlaySound("click")
    elseif ns.Engine:IsRunning() then
      ns.Engine:Stop(true)
    elseif self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen() then
      ns.Reader:Close()
    else
      self:CloseMailbox()
    end
    return true
  elseif key == "PADLTRIGGER" or key == "PADRTRIGGER" or key == "PADRSTICK" then
    local now = GetTime()
    if not _G.PadSuiteFrameSwitchAt or (now - _G.PadSuiteFrameSwitchAt) >= 0.12 then
      _G.PadSuiteFrameSwitchAt = now
      self:HandleBagsClick()
    end
    return true
  elseif key == "PADLSHOULDER" then
    self:StepTab(-1)
    ns.Compat.PlaySound("click")
    return true
  elseif key == "PADRSHOULDER" then
    self:StepTab(1)
    ns.Compat.PlaySound("click")
    return true
  elseif key == "PADRSTICKLEFT" then
    if self.activeTab == "send" and self.sendUI and self.sendUI.toMenu and self.sendUI.toMenu:IsShown() then
      self.sendUI.toMenu.page = (self.sendUI.toMenu.page or 1) - 1
      ns.Compat.PlaySound("click")
      self:PopulateToDropdown()
    elseif self.activeTab == "inbox" then
      self:PageStep(-1)
    elseif self.activeTab == "contacts" then
      self:ContactsPageStep(-1)
    elseif self.activeTab == "search" then
      self.searchGridPage = math.max(1, (self.searchGridPage or 1) - 1)
      ns.Compat.PlaySound("click")
      self:Refresh()
    end
    return true
  elseif key == "PADRSTICKRIGHT" then
    if self.activeTab == "send" and self.sendUI and self.sendUI.toMenu and self.sendUI.toMenu:IsShown() then
      self.sendUI.toMenu.page = (self.sendUI.toMenu.page or 1) + 1
      ns.Compat.PlaySound("click")
      self:PopulateToDropdown()
    elseif self.activeTab == "inbox" then
      self:PageStep(1)
    elseif self.activeTab == "contacts" then
      self:ContactsPageStep(1)
    elseif self.activeTab == "search" then
      self.searchGridPage = (self.searchGridPage or 1) + 1
      ns.Compat.PlaySound("click")
      self:Refresh()
    end
    return true
  elseif key == "PADRSTICKUP" or key == "PADRSTICKDOWN" then
    local delta = (key == "PADRSTICKUP") and -1 or 1
    if self.activeTab == "send" and self.sendUI and self.sendUI.toMenu and self.sendUI.toMenu:IsShown() then
      self.sendUI.toMenu.page = (self.sendUI.toMenu.page or 1) + delta
      ns.Compat.PlaySound("click")
      self:PopulateToDropdown()
    elseif self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen()
        and type(ns.Reader.ScrollBodyBy) == "function" and ns.Reader.bodyScroll then
      local bs = ns.Reader.bodyScroll
      local sc = ns.Reader.scrollContent
      local range = math.max(
        (type(bs.GetVerticalScrollRange) == "function" and bs:GetVerticalScrollRange()) or 0,
        ((sc and sc:GetHeight()) or 0) - (bs:GetHeight() or 0)
      )
      if range > 2 then
        ns.Reader:ScrollBodyBy(delta * 48)
        return true
      end
      self:PageStep(delta)
    elseif self.activeTab == "inbox" then
      self:PageStep(delta)
    elseif self.activeTab == "contacts" then
      self:ContactsPageStep(delta)
    elseif self.activeTab == "search" then
      self.searchGridPage = math.max(1, (self.searchGridPage or 1) + delta)
      ns.Compat.PlaySound("click")
      self:Refresh()
    end
    return true
  elseif key == "PADLSTICK" then
    if self.frame and type(self.frame.pmPopup) == "table" and self.frame.pmPopup:IsShown() then
      return true
    end
    local sel = ns.Gamepad and ns.Gamepad.selectedNode or nil
    local function inTree(node, root)
      local cur = node
      while cur do
        if cur == root then return true end
        cur = type(cur.GetParent) == "function" and cur:GetParent() or nil
      end
      return false
    end
    local function firstNodeIn(root)
      if not root then return nil end
      local nodes = ns.Gamepad:CollectNodes(self.frame)
      for _, n in ipairs(nodes) do
        if inTree(n, root) then return n end
      end
      return nil
    end
    if self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen() then
      if inTree(sel, ns.Reader.frame) then
        local target = nil
        if self.inboxListBox and self.inboxListBox.rows then
          for _, row in ipairs(self.inboxListBox.rows) do
            if row:IsShown() and row.pmPadFocus and row.pmMailIndex == ns.Reader.mailIndex then
              target = row
              break
            end
          end
        end
        target = target or firstNodeIn(self.inboxListBox)
        if target then
          ns.Gamepad:SelectNode(self.frame, target)
          ns.Compat.PlaySound("click")
        end
      else
        local target = (ns.Reader.GetPreferredFocusNode and ns.Reader:GetPreferredFocusNode())
          or firstNodeIn(ns.Reader.frame)
        if target then
          ns.Gamepad:SelectNode(self.frame, target)
          ns.Compat.PlaySound("click")
        end
      end
      return true
    end
    local leftPane, rightPane
    if self.activeTab == "send" then
      leftPane, rightPane = self.sendLeft, self.sendRight
    elseif self.activeTab == "contacts" then
      leftPane, rightPane = self.contactsLeft, self.contactsRight
    elseif self.activeTab == "search" then
      leftPane, rightPane = self.searchLeft, self.searchRight
    elseif self.activeTab == "settings" then
      leftPane, rightPane = self.settingsLeft, self.settingsRight
    end
    if leftPane and rightPane then
      local targetRoot = inTree(sel, leftPane) and rightPane or leftPane
      local target = firstNodeIn(targetRoot)
      if target then
        ns.Gamepad:SelectNode(self.frame, target)
        ns.Compat.PlaySound("click")
      end
    end
    return true
  elseif key == "PAD3" then
    if self.activeTab == "inbox" then
      if ns.Reader and ns.Reader:IsOpen() then
        ns.Reader:TakeCurrentMail()
      elseif ns.Engine:IsRunning() then
        ns.Engine:Stop(true)
      else
        ns.Engine:Start("all")
      end
      return true
    elseif self.activeTab == "send" then
      self:CloseActivePopup()
      self:SubmitSendMail()
      return true
    elseif self.activeTab == "contacts" then
      if self.contactsSelected then
        self:OpenComposeWith(self.contactsSelected, "")
        ns.Compat.PlaySound("click")
      end
      return true
    end
  elseif key == "PAD4" then
    if self.activeTab == "inbox" then
      if ns.Reader and ns.Reader:IsOpen() then
        ns.Reader:ReplyCurrentMail()
      else
        ns.Engine:Start("money")
      end
      return true
    elseif self.activeTab == "send" then
      local sel = ns.Gamepad.selectedNode
      if self.sendUI and self.sendUI.toMenu and self.sendUI.toMenu:IsShown() and sel and sel.pmContactName then
        ns.ToggleFavoriteRecipient(sel.pmContactName)
        self:PopulateToDropdown()
        ns.Compat.PlaySound("click")
        return true
      end
      self:ToggleToDropdown()
      ns.Compat.PlaySound("click")
      return true
    elseif self.activeTab == "contacts" then
      local sel = ns.Gamepad.selectedNode
      local target = (sel and sel.pmContactName) or self.contactsSelected
      if target then
        ns.ToggleFavoriteRecipient(target)
        ns.Compat.PlaySound("click")
      end
      return true
    elseif self.activeTab == "search" then
      local sel = ns.Gamepad.selectedNode
      if sel and sel.pmEntry and self.reqUI then
        self:CloseActivePopup()
        self.reqUI:OpenRealmItemMenu(sel.pmEntry, sel)
        ns.Compat.PlaySound("click")
      end
      return true
    end
  end
  return ns.Gamepad:Navigate(self.frame, key)
end

------------------------------------------------------------------------
-- Pane Builders
------------------------------------------------------------------------

local function makeQuickPill(parent, iconPath, shortcutKey, onClick)
  local okB, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okB or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(36)
  btn.pmBaseBg = COLOR.rowBg
  btn.pmBaseBd = COLOR.rowBd
  btn.pmIconPath = iconPath
  btn.pmShortcutKey = shortcutKey
  btn.pmHideFocusGlyph = true
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(COLOR.rowBg))
    btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end
  btn.label = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.label:SetPoint("TOP", btn, "TOP", 8, -4)
  btn.label:SetJustifyH("CENTER")
  btn.label:SetMaxLines(1)
  btn.label:SetWordWrap(false)
  btn.label:SetTextColor(unpack(COLOR.cream))

  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetSize(14, 14)
  btn.icon:SetPoint("RIGHT", btn.label, "LEFT", -4, 0)
  if iconPath then btn.icon:SetTexture(iconPath) end
  btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

  btn.value = setShadow(ns.Fonts:String(btn, "OVERLAY", "NormalSmall"))
  btn.value:SetPoint("BOTTOMLEFT", 4, 3)
  btn.value:SetPoint("BOTTOMRIGHT", -4, 3)
  btn.value:SetJustifyH("CENTER")
  btn.value:SetMaxLines(1)
  btn.value:SetWordWrap(false)
  btn.value:SetTextColor(unpack(COLOR.muted))
  btn:SetScript("OnEnter", function(selfBtn)
    if not selfBtn.pmDisabled and type(selfBtn.SetBackdropColor) == "function" then
      selfBtn:SetBackdropColor(unpack(COLOR.rowHov))
      selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if selfBtn.pmTip then
      Panel.hoverTip = selfBtn.pmTip
      Panel:UpdateTrayText()
    end
    if GameTooltip and not ns.Compat.IsGamepadMode() and selfBtn.pmTitle then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
      GameTooltip:SetText(selfBtn.pmTitle, 1, 0.85, 0.30)
      if selfBtn.pmTip and selfBtn.pmTip ~= "" then
        GameTooltip:AddLine(selfBtn.pmTip, 0.88, 0.85, 0.78, true)
      end
      GameTooltip:Show()
    end
  end)
  btn:SetScript("OnLeave", function(selfBtn)
    if type(selfBtn.SetBackdropColor) == "function" then
      selfBtn:SetBackdropColor(unpack(selfBtn.pmBaseBg or COLOR.rowBg))
      selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd or COLOR.rowBd))
    end
    if Panel.hoverTip == selfBtn.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  btn:SetScript("OnClick", function(selfBtn, mouseBtn)
    if selfBtn.pmDisabled then return end
    if type(onClick) == "function" then onClick(selfBtn, mouseBtn) end
  end)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function buildInboxPanes(heroPane, topBar)
  -- Incoming Mail List + Summary Pill + Pager (100% width when closed, 44% left split-pane when Reader is open)
  local listBox = CreateFrame("Frame", nil, heroPane)
  listBox:SetAllPoints(heroPane)
  listBox:EnableMouseWheel(true)
  listBox:SetScript("OnMouseWheel", function(_, delta)
    Panel:PageStep((delta or 0) > 0 and -1 or 1)
  end)
  Panel.inboxListBox = listBox

  listBox.head = makeSection(listBox, ns.L("secIncoming"))
  listBox.head:SetPoint("TOPLEFT", 0, 0)
  listBox.head:SetPoint("TOPRIGHT", 0, 0)

  local okIR, inboxReqBtn = pcall(CreateFrame, "Button", nil, listBox, "BackdropTemplate")
  if not okIR or type(inboxReqBtn) ~= "table" then inboxReqBtn = CreateFrame("Button", nil, listBox) end
  inboxReqBtn:SetHeight(18)
  inboxReqBtn:SetPoint("RIGHT", listBox.head, "RIGHT", 0, 0)
  inboxReqBtn.pmBaseBg = { 0.09, 0.25, 0.12, 0.96 }
  inboxReqBtn.pmBaseBd = COLOR.green
  if type(inboxReqBtn.SetBackdrop) == "function" then
    inboxReqBtn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    inboxReqBtn:SetBackdropColor(unpack(inboxReqBtn.pmBaseBg))
    inboxReqBtn:SetBackdropBorderColor(unpack(inboxReqBtn.pmBaseBd))
  end
  inboxReqBtn.label = setShadow(ns.Fonts:String(inboxReqBtn, "OVERLAY", "DisableSmall"))
  inboxReqBtn.label:SetPoint("LEFT", 6, 0)
  inboxReqBtn.label:SetPoint("RIGHT", -6, 0)
  inboxReqBtn.label:SetJustifyH("CENTER")
  inboxReqBtn.label:SetWordWrap(false)
  if type(inboxReqBtn.label.SetMaxLines) == "function" then inboxReqBtn.label:SetMaxLines(1) end
  inboxReqBtn.label:SetTextColor(0.88, 1.0, 0.90)
  inboxReqBtn:SetScript("OnClick", function(selfBtn)
    if selfBtn.pmReqPlan then
      Panel:HandleSendRequestedClick()
    elseif Panel.reqUI and selfBtn.pmReqFul and (selfBtn.pmReqFul.totalBankTypes or 0) > 0 then
      Panel:CloseActivePopup()
      Panel.reqUI:OpenManager(selfBtn, "others")
      ns.Compat.PlaySound("click")
    end
  end)
  inboxReqBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  inboxReqBtn:SetScript("OnEnter", function(selfBtn)
    if type(selfBtn.SetBackdropBorderColor) == "function" then
      selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if selfBtn.pmHoverTip then
      Panel.hoverTip = selfBtn.pmHoverTip
      Panel:UpdateTrayText()
    end
    if GameTooltip and not ns.Compat.IsGamepadMode() then
      Panel:ShowSendRequestedTooltip(selfBtn, selfBtn.pmReqPlan, selfBtn.pmReqFul)
    end
  end)
  inboxReqBtn:SetScript("OnLeave", function(selfBtn)
    if type(selfBtn.SetBackdropBorderColor) == "function" and selfBtn.pmBaseBd then
      selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd))
    end
    if selfBtn.pmHoverTip and Panel.hoverTip == selfBtn.pmHoverTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  inboxReqBtn:Hide()
  listBox.sendReqBtn = inboxReqBtn

  local okSum, sumPill = pcall(CreateFrame, "Frame", nil, listBox, "BackdropTemplate")
  if not okSum or type(sumPill) ~= "table" then sumPill = CreateFrame("Frame", nil, listBox) end
  sumPill:SetHeight(20)
  sumPill:SetPoint("TOPLEFT", listBox.head, "BOTTOMLEFT", 0, -3)
  sumPill:SetPoint("TOPRIGHT", listBox.head, "BOTTOMRIGHT", 0, -3)
  if type(sumPill.SetBackdrop) == "function" then
    sumPill:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    sumPill:SetBackdropColor(unpack(COLOR.pillBg))
    sumPill:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(sumPill, "pillBg", "pillBd")
    end
  end
  sumPill.text = setShadow(ns.Fonts:String(sumPill, "OVERLAY", "HighlightSmall"))
  sumPill.text:SetPoint("LEFT", 7, 0)
  sumPill.text:SetPoint("RIGHT", -7, 0)
  sumPill.text:SetJustifyH("CENTER")
  sumPill.text:SetWordWrap(false)
  if type(sumPill.text.SetMaxLines) == "function" then sumPill.text:SetMaxLines(1) end
  listBox.summaryPill = sumPill

  listBox.rows = {}
  for i = 1, MAILS_PER_PAGE do
    local row = makeSolidRow(listBox, 44, 32, "Interface\\Icons\\INV_Letter_15", nil, function(selfBtn, mouseBtn)
      local mailIdx = selfBtn.pmMailIndex
      if not mailIdx then return end
      if mouseBtn == "RightButton" then
        if type(GetInboxHeaderInfo) ~= "function" then return end
        local _, _, _, _, money, cod, _, hasItem = GetInboxHeaderInfo(mailIdx)
        if (tonumber(cod) or 0) > 0 then
          ns.Compat.PlaySound("warn")
          ns.Reader:Open(mailIdx)
          return
        end
        if (tonumber(hasItem) or 0) > 0 and type(AutoLootMailItem) == "function" then
          pcall(AutoLootMailItem, mailIdx)
          ns.Compat.PlaySound("click")
        elseif (tonumber(money) or 0) > 0 and type(TakeInboxMoney) == "function" then
          pcall(TakeInboxMoney, mailIdx)
          ns.Compat.PlaySound("click")
        else
          ns.Reader:Open(mailIdx)
          ns.Compat.PlaySound("click")
        end
      else
        ns.Reader:Open(mailIdx)
        ns.Compat.PlaySound("click")
      end
    end)
    if type(row.RegisterForClicks) == "function" then
      row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    row:HookScript("OnEnter", function(selfBtn)
      local mailIdx = selfBtn.pmMailIndex
      local icons = ns.Compat and ns.Compat.ACTION_ICONS
      if mailIdx and icons and type(GetInboxHeaderInfo) == "function" then
        local _, _, _, _, money, cod, _, hasItem = GetInboxHeaderInfo(mailIdx)
        local ico = icons.read
        if (tonumber(cod) or 0) > 0 then
          ico = icons.read
        elseif (tonumber(hasItem) or 0) > 0 then
          ico = icons.take
        elseif (tonumber(money) or 0) > 0 then
          ico = icons.money
        end
        Panel:SetActionCursor(ico, selfBtn)
      else
        Panel:SetActionCursor(nil)
      end
    end)
    row:HookScript("OnLeave", function(selfBtn)
      if Panel._hoveredSlot == selfBtn then Panel._hoveredSlot = nil end
      Panel:SetActionCursor(nil)
    end)
    listBox.rows[i] = row
  end

  local pager = CreateFrame("Frame", nil, listBox)
  pager:SetHeight(24)
  pager:SetPoint("BOTTOMLEFT", 0, 0)
  pager:SetPoint("BOTTOMRIGHT", 0, 0)
  pager.prevBtn = ns.Compat.CreateArrowButton(pager, "left", 24, function() Panel:PageStep(-1) end)
  pager.prevBtn:SetPoint("LEFT", 2, 0)
  pager.prevBtn.pmHideFocusGlyph = true
  pager.prevBtn.pmTip = ns.L("btnPrev")
  pager.prevBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  pager.prevBtn:HookScript("OnEnter", function(selfBtn)
    Panel.hoverTip = ns.L("btnPrev")
    Panel:UpdateTrayText()
    if GameTooltip and not ns.Compat.IsGamepadMode() then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
      GameTooltip:SetText(ns.L("btnPrev"), 1, 0.85, 0.30)
      GameTooltip:Show()
    end
  end)
  pager.prevBtn:HookScript("OnLeave", function()
    if Panel.hoverTip == ns.L("btnPrev") then Panel.hoverTip = nil; Panel:UpdateTrayText() end
    if GameTooltip then GameTooltip:Hide() end
  end)

  pager.nextBtn = ns.Compat.CreateArrowButton(pager, "right", 24, function() Panel:PageStep(1) end)
  pager.nextBtn:SetPoint("RIGHT", -2, 0)
  pager.nextBtn.pmHideFocusGlyph = true
  pager.nextBtn.pmTip = ns.L("btnNext")
  pager.nextBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  pager.nextBtn:HookScript("OnEnter", function(selfBtn)
    Panel.hoverTip = ns.L("btnNext")
    Panel:UpdateTrayText()
    if GameTooltip and not ns.Compat.IsGamepadMode() then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
      GameTooltip:SetText(ns.L("btnNext"), 1, 0.85, 0.30)
      GameTooltip:Show()
    end
  end)
  pager.nextBtn:HookScript("OnLeave", function()
    if Panel.hoverTip == ns.L("btnNext") then Panel.hoverTip = nil; Panel:UpdateTrayText() end
    if GameTooltip then GameTooltip:Hide() end
  end)

  pager.label = ns.Fonts:Ink(pager, "OVERLAY", "NormalSmall")
  pager.label:SetPoint("CENTER", 0, 0)
  listBox.pager = pager

  -- 1px themed vertical divider + Inline Split-Pane Mail Reader on the right
  local divider = heroPane:CreateTexture(nil, "ARTWORK")
  divider:SetWidth(1)
  divider:SetColorTexture(unpack(COLOR.inkRule))
  if ns.Compat and ns.Compat.RegisterThemedRule then ns.Compat.RegisterThemedRule(divider) end
  divider:Hide()
  Panel.inboxDivider = divider

  ns.Reader:Create(heroPane)

  -- BOTTOM ACTION BAR: 5 labeled Quick Collect buttons (icon + label + count/gold) above the status tray!
  topBar.tiles = {}
  local defs = {
    { key = "all",      icon = "Interface\\Icons\\INV_Misc_Bag_08",         shortcut = "PAD3", fn = function() ns.Engine:Start("all") end },
    { key = "money",    icon = "Interface\\Icons\\INV_Misc_Coin_02",        shortcut = "PAD4", fn = function() ns.Engine:Start("money") end },
    { key = "expiring", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", shortcut = nil,    fn = function() ns.Engine:Start("expiring") end },
    { key = "ah",       icon = "Interface\\Icons\\INV_Hammer_04",           shortcut = nil,    fn = function() ns.Engine:Start("ah") end },
    { key = "clean",    icon = "Interface\\Icons\\INV_Misc_Note_01",        shortcut = nil,    fn = function() Panel:HandleCleanClick() end },
  }
  for _, d in ipairs(defs) do
    local t = makeQuickPill(topBar, d.icon, d.shortcut, d.fn)
    t.pmKey = d.key
    topBar.tiles[d.key] = t
    topBar.tiles[#topBar.tiles + 1] = t
  end
end

local function getProfBannerHintText(profName)
  if ns.Compat.ShouldShowGamepadHints() then
    return ns.L("profBannerHintPad", ns.Compat.KeyGlyph("PAD1", 14), profName)
  end
  return ns.L("profBannerHintMKB", profName)
end

local function updateProfBanner(profKey)
  local sr = Panel.sendRight
  if not sr or not sr.profBanner then return end
  local prof = profKey and ns.PROFESSION_BY_KEY[profKey] or nil
  if not prof then
    -- Pick first active profession as default summary, else Alchemy
    for _, p in ipairs(ns.PROFESSIONS) do
      local r = ns.ResolveProfessionRecipient(p.key)
      if r.recipient then prof = p break end
    end
    prof = prof or ns.PROFESSIONS[1]
  end
  local profName = ns.L(prof.labelKey)
  local route = ns.ResolveProfessionRecipient(prof.key)
  if route.recipient then
    local hex = route.class and ns.Compat.ClassColorHex(route.class) or "f4ead5"
    local suffix = ""
    if route.isOverride then
      suffix = " |cffffd200(" .. ns.L("profOverrideTag") .. ")|r"
    elseif route.rank then
      suffix = " |cff5ceb6b(" .. tostring(route.rank) .. ")|r"
    end
    sr.profBanner.head:SetText("|cffffd966" .. profName .. "|r  ->  |cff" .. hex .. route.recipient .. "|r" .. suffix)
    sr.profBanner.sub:SetText(getProfBannerHintText(profName))
  elseif route.isSelfOverride then
    sr.profBanner.head:SetText("|cffffad2e" .. ns.L("profBannerSelfOvr", route.overrideName or "") .. "|r")
    sr.profBanner.sub:SetText(ns.L("profBannerNoAltSub", profName))
  elseif route.selfRank then
    sr.profBanner.head:SetText("|cffd9b066" .. ns.L("profBannerSelfOnly", profName, route.selfRank) .. "|r")
    sr.profBanner.sub:SetText(ns.L("profBannerNoAltSub", profName))
  else
    sr.profBanner.head:SetText("|cffb0a48e" .. ns.L("profBannerNoAlt", profName) .. "|r")
    sr.profBanner.sub:SetText(ns.L("profBannerNoAltSub", profName))
  end
end

function Panel:UpdateProfBanner(profKey)
  updateProfBanner(profKey)
end

------------------------------------------------------------------------
-- Send Mail: programmatic To:/Subject helpers, feedback & Quick Attach rules UI
------------------------------------------------------------------------

function Panel:SetSendFeedback(msg, warn)
  self.sendFeedback = msg
  self.sendFeedbackWarn = warn == true
end

function Panel:SetSendTo(text, isAuto)
  local ui = self.sendUI
  if not (ui and ui.toEdit) then return end
  self._settingTo = true
  ui.toEdit:SetText(text or "")
  self._settingTo = false
  self.toAuto = isAuto == true
end

function Panel:SetSendSubject(text, isAuto)
  local ui = self.sendUI
  if not (ui and ui.subjEdit) then return end
  self._settingSubj = true
  ui.subjEdit:SetText(text or "")
  self._settingSubj = false
  self.subjAuto = isAuto == true
end

function Panel:GetSendRuleTrayTip(rule)
  if rule.kind == "clear" then
    return rule.label .. " — " .. ns.L("qaTipClearHint")
  end
  local res = ns.ResolveSendRuleRecipient(rule.route)
  if res.mode == "none" then
    return rule.label .. " — " .. ns.L("qaTipAttachesOnly")
  elseif res.ok then
    return rule.label .. " — " .. ns.L("qaFillsToPrefix") .. res.recipient .. " (" .. res.detail .. ")"
  end
  return rule.label .. " — " .. (res.unresolved or "")
end

function Panel:GetSendRuleMatchSummary(rule)
  if rule.kind == "lockbox" or rule.id == "lockboxes" then return ns.L("qaTipLockboxesDesc")
  elseif rule.kind == "trade" then return ns.L("sendAttachTradeTip")
  elseif rule.kind == "boe" then return ns.L("sendAttachBoETip")
  elseif rule.kind == "consumable" then return ns.L("sendAttachConsumTip") end
  local parts = {}
  local labels = {}
  local function addLabel(text)
    for i = 1, #labels do if labels[i] == text then return end end
    labels[#labels + 1] = text
  end
  for _, cid in ipairs(rule.classes or {}) do
    local n = tonumber(cid)
    if n == 0 then addLabel(ns.L("qaChipConsumable"))
    elseif n == 1 then addLabel(ns.L("qaChipContainer"))
    elseif n == 2 or n == 4 then addLabel(ns.L("qaChipEquip"))
    elseif n == 3 then addLabel(ns.L("qaChipGem"))
    elseif n == 7 then addLabel(ns.L("qaChipTrade"))
    elseif n == 9 then addLabel(ns.L("qaChipRecipe"))
    elseif n == 12 then addLabel(ns.L("qaChipQuest"))
    elseif n == 15 then addLabel(ns.L("qaChipMisc")) end
  end
  if #labels > 0 then parts[#parts + 1] = table.concat(labels, " / ") end
  local kws = rule.keywords or {}
  if #kws > 0 then parts[#parts + 1] = ns.L("qaMatchNameHas", table.concat(kws, ", ")) end
  local minQ = tonumber(rule.minQuality) or 0
  if minQ > 0 then
    local qKeys = { "qaQualAny", "qaQualCommon", "qaQualUncommon", "qaQualRare", "qaQualEpic" }
    local q = ns.L(qKeys[math.max(1, math.min(5, minQ + 1))] or "qaQualAny")
    q = q:gsub("%+$", "")
    parts[#parts + 1] = ns.L("qaMatchQuality", q)
  end
  return table.concat(parts, " + ")
end

function Panel:ShowSendRuleTooltip(anchor, rule)
  if not (GameTooltip and rule) then return end
  if rule.kind == "clear" then
    GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
    GameTooltip:SetText(rule.label, 1, 0.85, 0.30)
    GameTooltip:AddLine(ns.L("qaTipClearHint"), 0.82, 0.78, 0.68, true)
    GameTooltip:Show()
    return
  end
  local res = ns.ResolveSendRuleRecipient(rule.route)
  GameTooltip:SetOwner(anchor, "ANCHOR_TOP")
  GameTooltip:SetText(rule.label, 1, 0.85, 0.30)
  if res.mode == "none" then
    GameTooltip:AddLine(ns.L("qaTipAttachesOnly"), 0.82, 0.78, 0.68, true)
  elseif res.ok then
    GameTooltip:AddLine(ns.L("qaFillsToPrefix") .. res.recipient .. " (" .. res.detail .. ")", 0.45, 0.94, 0.50, true)
  else
    GameTooltip:AddLine(ns.L("qaTipUnresolved", res.unresolved or ""), 1, 0.68, 0.18, true)
  end
  local matches, capped = ns.Send:GetRuleMatchSummary(rule, 12)
  local count = #matches
  local countLine
  if count > 0 then
    countLine = ns.L("qaTipInBags", count) .. (capped and "+" or "")
  elseif ns.Send.lastSource == ("rule:" .. tostring(rule.id)) and ns.Send:CountAttachments() > 0 then
    countLine = ns.L("qaTipAllAttached")
  else
    countLine = ns.L("qaTipNoMatches")
  end
  GameTooltip:AddLine(countLine, 1, 1, 1, true)
  local summary = self:GetSendRuleMatchSummary(rule)
  if summary ~= "" then GameTooltip:AddLine(summary, 0.78, 0.74, 0.64, true) end
  local hint
  if res.mode == "none" then hint = ns.L("qaTipActionAttach")
  elseif res.ok and res.mode == "auto" then hint = ns.L("qaTipActionAuto")
  elseif res.ok then hint = ns.L("qaTipActionFills")
  else hint = ns.L("qaTipActionAttachOnly") end
  GameTooltip:AddLine(hint, 0.62, 0.58, 0.52, true)
  GameTooltip:Show()
end

function Panel:OnSendGearEnter(btn)
  local tip = ns.L("qaTipGearTitle") .. " — " .. ns.L("qaSubtabQuickAttach")
  btn.pmHoverTip = tip
  self.hoverTip = tip
  self:UpdateTrayText()
  if GameTooltip and not ns.Compat.IsGamepadMode() then
    GameTooltip:SetOwner(btn, "ANCHOR_TOP")
    GameTooltip:SetText(ns.L("qaTipGearTitle"), 1, 0.85, 0.30)
    GameTooltip:AddLine(ns.L("qaTipGearDesc"), 1, 1, 1, true)
    GameTooltip:AddLine(ns.L("qaTipGearHint"), 0.62, 0.58, 0.52, true)
    GameTooltip:Show()
  end
end

function Panel:OnSendGearLeave(btn)
  if btn and btn.pmHoverTip and self.hoverTip == btn.pmHoverTip then
    self.hoverTip = nil
    self:UpdateTrayText()
  end
  if GameTooltip then GameTooltip:Hide() end
end

function Panel:OnQuickAttachEnter(btn)
  local rule = btn and btn.pmRule
  if not rule then return end
  local tip = self:GetSendRuleTrayTip(rule)
  btn.pmHoverTip = tip
  self.hoverTip = tip
  self:UpdateTrayText()
  if GameTooltip and not ns.Compat.IsGamepadMode() then
    self:ShowSendRuleTooltip(btn, rule)
  end
end

function Panel:OnQuickAttachLeave(btn)
  if btn and btn.pmHoverTip and self.hoverTip == btn.pmHoverTip then
    self.hoverTip = nil
    self:UpdateTrayText()
  end
  if GameTooltip then GameTooltip:Hide() end
end

function Panel:OpenQuickAttachSettings()
  if ns.Settings and ns.Settings.OpenQuickAttach then
    ns.Settings:OpenQuickAttach(true)
  end
end

function Panel:RunQuickAttachButton(btn)
  local id = btn and btn.pmRuleId
  if not id then return end
  self.hoverTip = nil
  if GameTooltip then GameTooltip:Hide() end
  if id == "clear" then
    ns.Send:ClearAttachments()
    self:SetSendFeedback(ns.L("sendClearedMsg"), false)
    self:Refresh()
    return
  end
  local added, msg, warn = ns.Send:RunSendRule(id)
  self:SetSendFeedback(msg, warn)
  self:Refresh()
end

-- Rebuilds the dynamic Quick Attach button pool (built-ins + up to 5 custom rules + Clear).
function Panel:ConfigureQuickAttachButtons(sr)
  if not (sr and sr.attachBtns) then return end
  local list = ns.GetSendRuleList()
  local descs = {}
  for i = 1, #list do descs[#descs + 1] = list[i] end
  descs[#descs + 1] = {
    id = "clear", kind = "clear", label = ns.L("sendAttachClear"),
    icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", route = { mode = "none" },
  }
  for i, b in ipairs(sr.attachBtns) do
    local d = descs[i]
    if d then
      b.pmRule = d
      b.pmRuleId = d.id
      b.ico:SetTexture(d.icon)
      if d.kind == "clear" then
        b.ico:SetTexCoord(0, 1, 0, 1)
        b.dot:Hide()
      else
        b.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local res = ns.ResolveSendRuleRecipient(d.route)
        if d.route and d.route.mode ~= "none" and res.ok then
          local r, g, bl = ns.Compat.ClassColorRGB(res.class)
          b.dot:SetColorTexture(r, g, bl, 1)
          b.dot:Show()
        else
          b.dot:Hide()
        end
      end
      b:Show()
    else
      b.pmRule = nil
      b.pmRuleId = nil
      b:Hide()
      if b.dot then b.dot:Hide() end
    end
  end
  sr.attachCount = #descs
end

local TO_PAGE_SIZE = 6

local function formatMetLine(c)
  if type(c) ~= "table" or not c.metWhere then return "" end
  local whereLbl = ns.L(c.metWhere == "raid" and "contactsWhereRaid" or "contactsWhereParty")
  local rel = ns.FormatRelativeTime(c.lastSeen)
  return rel ~= "" and (whereLbl .. " · " .. rel) or whereLbl
end

local function formatContactNameLine(c, prefix)
  local hex = c.class and ns.Compat.ClassColorHex(c.class) or "f4ead5"
  local lvl = tonumber(c.level)
  local lvlTag = (lvl and lvl > 0) and (" |cffcfc0a3" .. ns.L("contactsLvlShort", math.floor(lvl)) .. "|r") or ""
  return (prefix or "") .. "|cff" .. hex .. (c.name or "") .. "|r" .. lvlTag
end

local function showContactTooltip(selfBtn)
  if not (GameTooltip and not ns.Compat.IsGamepadMode() and selfBtn and selfBtn.pmContactName) then return end
  if not (selfBtn.pmContactNote or selfBtn.pmContactProf or selfBtn.pmContactClassLvl or selfBtn.pmContactMet) then return end
  GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
  if selfBtn.pmContactClass then
    local r, g, b = ns.Compat.ClassColorRGB(selfBtn.pmContactClass)
    GameTooltip:SetText(selfBtn.pmContactName, r, g, b)
    if selfBtn.pmContactClassLvl then GameTooltip:AddLine(selfBtn.pmContactClassLvl, r, g, b, true) end
  else
    GameTooltip:SetText(selfBtn.pmContactName, 1, 0.85, 0.30)
    if selfBtn.pmContactClassLvl then GameTooltip:AddLine(selfBtn.pmContactClassLvl, 0.85, 0.80, 0.70, true) end
  end
  if selfBtn.pmContactProf then GameTooltip:AddLine(selfBtn.pmContactProf, 0.45, 0.94, 0.50, true) end
  if selfBtn.pmContactMet then GameTooltip:AddLine(selfBtn.pmContactMet, 0.78, 0.72, 0.60, true) end
  if selfBtn.pmContactNote then GameTooltip:AddLine(selfBtn.pmContactNote, 0.96, 0.92, 0.84, true) end
  GameTooltip:Show()
end

local function makeFilterPill(parent, height, text, onClick)
  local okP, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okP or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(height)
  btn.pmBaseBg = COLOR.rowBg
  btn.pmBaseBd = COLOR.rowBd
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(COLOR.rowBg))
    btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end
  btn.label = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.label:SetPoint("LEFT", 4, 0)
  btn.label:SetPoint("RIGHT", -4, 0)
  btn.label:SetJustifyH("CENTER")
  btn.label:SetWordWrap(false)
  if type(btn.label.SetMaxLines) == "function" then btn.label:SetMaxLines(1) end
  btn.label:SetText(text or "")
  btn.pmHideFocusGlyph = true
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  btn:SetScript("OnEnter", function(selfBtn)
    if type(selfBtn.SetBackdropBorderColor) == "function" then
      selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
  end)
  btn:SetScript("OnLeave", function(selfBtn)
    if type(selfBtn.SetBackdropBorderColor) == "function" and selfBtn.pmBaseBd then
      selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd))
    end
  end)
  return btn
end

local function paintFilterPill(btn, active)
  if not btn then return end
  btn.pmBaseBg = active and COLOR.hotBg or COLOR.rowBg
  btn.pmBaseBd = active and COLOR.hotBd or COLOR.rowBd
  if type(btn.SetBackdropColor) == "function" then
    btn:SetBackdropColor(unpack(btn.pmBaseBg))
    btn:SetBackdropBorderColor(unpack(btn.pmBaseBd))
  end
  if btn.label then
    btn.label:SetTextColor(unpack(active and COLOR.gold or COLOR.cream))
  end
end

function Panel:PopulateToDropdown()
  local ui = self.sendUI
  if not ui or not ui.toMenu then return end
  local menu = ui.toMenu
  local mode = self.toFilterMode or "all"
  local contacts
  if mode == "met" then
    contacts = ns.GetMetContacts and ns.GetMetContacts() or {}
  else
    local all = ns.GetContacts()
    if mode == "alts" or mode == "fav" then
      contacts = {}
      for _, c in ipairs(all) do
        if (mode == "alts" and c.isAlt) or (mode == "fav" and c.isFavorite) then
          contacts[#contacts + 1] = c
        end
      end
    else
      contacts = all
    end
  end
  local total = #contacts
  local maxPage = math.max(1, math.ceil(total / TO_PAGE_SIZE))
  menu.page = math.max(1, math.min(maxPage, menu.page or 1))
  local startIdx = (menu.page - 1) * TO_PAGE_SIZE

  local shown = 0
  for i = 1, #menu.rows do
    local row = menu.rows[i]
    local c = contacts[startIdx + i]
    if c then
      shown = shown + 1
      local star = c.isFavorite and "|cffffd200* |r" or ""
      row.nameText:SetText(formatContactNameLine(c, star))
      local profStr = ns.FormatAltProfSummary(c.profs)
      local className = ns.Compat.LocalizedClassName(c.class)
      local clsLvl = ns.FormatContactClassLevel(c)
      local metLine = (not c.isAlt) and formatMetLine(c) or ""
      if profStr ~= "" then
        row.tag:SetText(profStr)
      elseif c.note then
        row.tag:SetText(c.note)
      elseif className ~= "" then
        row.tag:SetText("|cff" .. ns.Compat.ClassColorHex(c.class) .. className .. "|r")
      elseif c.isAlt then
        row.tag:SetText(ns.L("contactsAltTag"))
      elseif c.isManual then
        row.tag:SetText(ns.L("contactsSavedTag"))
      else
        row.tag:SetText("")
      end
      row.pmContactName = c.name
      row.pmContactClass = c.class
      row.pmContactClassLvl = clsLvl ~= "" and clsLvl or nil
      row.pmContactMet = metLine ~= "" and metLine or nil
      row.pmContactNote = c.note
      row.pmContactProf = profStr ~= "" and profStr or nil
      if row.delBtn then
        local showDel = not c.isAlt
        row.delBtn.pmDelName = showDel and c.name or nil
        row.delBtn:SetShown(showDel)
        row.tag:ClearAllPoints()
        row.tag:SetPoint("RIGHT", showDel and -26 or -9, 0)
      end
      row:Show()
    else
      row.pmContactName = nil
      row.pmContactClass = nil
      row.pmContactClassLvl = nil
      row.pmContactMet = nil
      row.pmContactNote = nil
      row.pmContactProf = nil
      if row.delBtn then row.delBtn:Hide() end
      row:Hide()
    end
  end
  local emptyKey = (mode == "met" and "contactsMetEmpty")
    or ((mode == "alts" or mode == "fav") and "contactsNoMatch")
    or "toDropdownEmpty"
  menu.emptyText:SetText(ns.L(emptyKey))
  menu.emptyText:SetShown(total == 0)
  menu.manualBtn.label:SetText(ns.L("toDropdownManual"))

  local showPager = maxPage > 1
  if menu.prevBtn and menu.nextBtn and menu.pageLbl then
    menu.prevBtn:SetShown(showPager)
    menu.nextBtn:SetShown(showPager)
    menu.pageLbl:SetShown(showPager)
    if showPager then
      menu.prevBtn:SetEnabled(menu.page > 1)
      menu.nextBtn:SetEnabled(menu.page < maxPage)
      menu.pageLbl:SetText(string.format("%d/%d", menu.page, maxPage))
    end
  end

  local rowsH = shown > 0 and (shown * 25 + 6) or 34
  local pagerH = showPager and 24 or 0
  menu:SetHeight(rowsH + pagerH + 30)
end

local function syncDropdownTreeLayers(menu, strata, baseLevel)
  if type(menu) ~= "table" then return end
  if type(menu.SetFrameStrata) == "function" then pcall(menu.SetFrameStrata, menu, strata) end
  if type(menu.SetFrameLevel) == "function" then pcall(menu.SetFrameLevel, menu, baseLevel) end
  for _, row in ipairs(menu.rows or {}) do
    pcall(row.SetFrameStrata, row, strata)
    pcall(row.SetFrameLevel, row, baseLevel + 5)
    pcall(row.EnableMouse, row, true)
    if row.delBtn then
      pcall(row.delBtn.SetFrameStrata, row.delBtn, strata)
      pcall(row.delBtn.SetFrameLevel, row.delBtn, baseLevel + 10)
    end
  end
  for _, btn in ipairs({ menu.prevBtn, menu.nextBtn, menu.manualBtn }) do
    if type(btn) == "table" then
      pcall(btn.SetFrameStrata, btn, strata)
      pcall(btn.SetFrameLevel, btn, baseLevel + 5)
      pcall(btn.EnableMouse, btn, true)
    end
  end
end

function Panel:ToggleToDropdown(forceState)
  local ui = self.sendUI
  if not ui or not ui.toMenu then return end
  local want = forceState
  if want == nil then want = not ui.toMenu:IsShown() end
  if want then
    if ui.toEdit and type(ui.toEdit.HasFocus) == "function" and ui.toEdit:HasFocus() then
      ui.toEdit:ClearFocus()
    end
    ui.toMenu.page = 1
    self:PopulateToDropdown()
    if self.frame and type(self.frame.GetScale) == "function" then
      pcall(ui.toMenu.SetScale, ui.toMenu, self.frame:GetScale() or 1)
    end
    syncDropdownTreeLayers(ui.toMenu, "DIALOG", 100)
    ui.toMenu:Show()
    self.frame.pmPopup = ui.toMenu
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(self.frame)
      if nodes[1] then ns.Gamepad:SelectNode(self.frame, nodes[1]) end
    end
  else
    ui.toMenu:Hide()
    if self.frame.pmPopup == ui.toMenu then self.frame.pmPopup = nil end
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(self.frame)
      if nodes[1] then ns.Gamepad:SelectNode(self.frame, nodes[1]) end
    end
  end
end

local function buildSendPanes(leftPane, rightPane)
  -- LEFT: Compose (To: combo + dropdown, Subject:, Message:, 12 live Attachment slots, Gold/C.O.D. + Send Mail)
  local ui = {}
  Panel.sendUI = ui

  local toLbl = ns.Fonts:Ink(leftPane, "OVERLAY", "NormalSmall")
  toLbl:SetPoint("TOPLEFT", 2, -6)
  toLbl:SetWidth(52)
  toLbl:SetJustifyH("RIGHT")
  ui.toLbl = toLbl

  local postageText = ns.Fonts:Ink(leftPane, "OVERLAY", "NormalSmall")
  postageText:SetPoint("TOPRIGHT", -2, -6)
  postageText:SetWidth(112)
  postageText:SetJustifyH("RIGHT")
  postageText:SetWordWrap(false)
  if type(postageText.SetMaxLines) == "function" then postageText:SetMaxLines(1) end
  ui.postageText = postageText

  local toDropBtn = ns.Compat.CreateDropdownButton(leftPane, 24, function()
    Panel:ToggleToDropdown()
    ns.Compat.PlaySound("click")
  end)
  toDropBtn:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", -120, -2)
  toDropBtn.pmHideFocusGlyph = true
  toDropBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  toDropBtn:HookScript("OnEnter", function(selfBtn)
    local tip = ns.Compat.ShouldShowGamepadHints()
      and ns.L("sendFavTipPad", ns.Compat.KeyGlyph("PAD1", 14), ns.Compat.KeyGlyph("PAD4", 14))
      or ns.L("sendFavTipMKB")
    selfBtn.pmTip = tip
    Panel.hoverTip = tip
    Panel:UpdateTrayText()
    if GameTooltip and not ns.Compat.IsGamepadMode() then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
      GameTooltip:SetText(tip, 1, 0.85, 0.30, 1, true)
      GameTooltip:Show()
    end
  end)
  toDropBtn:HookScript("OnLeave", function(selfBtn)
    if Panel.hoverTip == selfBtn.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  ui.toDropBtn = toDropBtn

  local toBox, toEdit = makeEditBox(leftPane, 24, false)
  toBox:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 60, -2)
  toBox:SetPoint("TOPRIGHT", toDropBtn, "TOPLEFT", -2, 0)
  ui.toEdit = toEdit
  toEdit:HookScript("OnTextChanged", function()
    if not Panel._settingTo then Panel.toAuto = false end
  end)

  -- Quick Contact Filter Chips (All / Alts / Fav / Met) directly under To:
  local chipBar = CreateFrame("Frame", nil, leftPane)
  chipBar:SetHeight(19)
  chipBar:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 60, -28)
  chipBar:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", 0, -28)
  ui.toFilterBar = chipBar

  ui.toFilterChips = {}
  local chipDefs = {
    { key = "all",  lbl = "contactsFilterAll" },
    { key = "alts", lbl = "contactsFilterAlts" },
    { key = "fav",  lbl = "contactsFilterFav" },
    { key = "met",  lbl = "contactsFilterMet" },
  }
  for i, fd in ipairs(chipDefs) do
    local chip = makeFilterPill(chipBar, 19, ns.L(fd.lbl), function()
      Panel.toFilterMode = fd.key
      ns.Compat.PlaySound("click")
      if ui.toMenu then ui.toMenu.page = 1 end
      if ui.toMenu and ui.toMenu:IsShown() then
        Panel:PopulateToDropdown()
      else
        Panel:ToggleToDropdown(true)
      end
      for _, cBtn in ipairs(ui.toFilterChips) do
        paintFilterPill(cBtn, Panel.toFilterMode == cBtn.pmFilterKey)
      end
    end)
    chip.pmFilterKey = fd.key
    chip.pmLabelKey = fd.lbl
    paintFilterPill(chip, (Panel.toFilterMode or "all") == fd.key)
    ui.toFilterChips[i] = chip
  end

  -- Floating To: Alts & Contacts Dropdown (parented directly to UIParent on DIALOG strata so
  -- PadMailPanel's SetToplevel(true) or a full-screen catcher can NEVER intercept row clicks;
  -- click-outside closes cleanly via GLOBAL_MOUSE_DOWN).
  local okM, menu = pcall(CreateFrame, "Frame", "PadMailToDropdown", UIParent, "BackdropTemplate")
  if not okM or type(menu) ~= "table" then menu = CreateFrame("Frame", "PadMailToDropdown", UIParent) end
  menu:SetScript("OnHide", function()
    if Panel.frame and Panel.frame.pmPopup == menu then Panel.frame.pmPopup = nil end
  end)
  if type(_G.UISpecialFrames) == "table" then
    local found = false
    for _, n in ipairs(_G.UISpecialFrames) do
      if n == "PadMailToDropdown" then found = true; break end
    end
    if not found then _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "PadMailToDropdown" end
  end
  menu:SetFrameStrata("DIALOG")
  menu:SetFrameLevel(100)
  menu:SetWidth(264)
  menu:SetHeight(160)
  menu:SetPoint("TOPLEFT", chipBar, "BOTTOMLEFT", 0, -2)
  menu:EnableMouse(true)
  menu:EnableMouseWheel(true)
  menu:SetScript("OnMouseWheel", function(m, delta)
    m.page = (m.page or 1) + ((delta or 0) > 0 and -1 or 1)
    Panel:PopulateToDropdown()
  end)
  if type(menu.SetBackdrop) == "function" then
    menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    menu:SetBackdropColor(unpack(COLOR.popBg))
    menu:SetBackdropBorderColor(unpack(COLOR.popBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(menu, "popBg", "popBd")
    end
  end
  menu:Hide()

  if ns.Compat and ns.Compat.AttachClickOutsideWatcher then
    ns.Compat.AttachClickOutsideWatcher(menu, function()
      if toDropBtn and type(toDropBtn.IsMouseOver) == "function" and toDropBtn:IsMouseOver() then return true end
      for _, chip in ipairs(ui.toFilterChips or {}) do
        if chip:IsShown() and chip:IsMouseOver() then return true end
      end
      for _, row in ipairs(menu.rows or {}) do
        if row:IsShown() and row:IsMouseOver() then return true end
      end
      return false
    end, function()
      Panel:ToggleToDropdown(false)
    end)
  end
  menu.rows = {}
  for i = 1, TO_PAGE_SIZE do
    local r = makeAltRow(menu, function(selfBtn, mouseBtn)
      if not selfBtn.pmContactName then return end
      if mouseBtn == "RightButton" then
        ns.ToggleFavoriteRecipient(selfBtn.pmContactName)
        Panel:PopulateToDropdown()
        ns.Compat.PlaySound("click")
      else
        Panel:SetSendTo(selfBtn.pmContactName, false)
        if type(ui.toEdit.SetCursorPosition) == "function" then pcall(ui.toEdit.SetCursorPosition, ui.toEdit, 0) end
        ns.Compat.PlaySound("click")
        Panel:SetSendFeedback(ns.L("sendRecipientSet", selfBtn.pmContactName), false)
        Panel:ToggleToDropdown(false)
        Panel:UpdateTrayText()
      end
    end)
    r:SetHeight(23)
    r:SetPoint("TOPLEFT", 5, -(5 + (i - 1) * 25))
    r:SetPoint("TOPRIGHT", -5, -(5 + (i - 1) * 25))
    r:HookScript("OnEnter", showContactTooltip)
    r:HookScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    local del = ns.Compat.CreateClearButton(r, 16, function(selfDel)
      if selfDel.pmDelName and ns.RemoveRecentRecipient(selfDel.pmDelName) then
        ns.Compat.PlaySound("click")
        Panel:PopulateToDropdown()
      end
    end)
    del:SetPoint("RIGHT", -4, 0)
    del.pmSkipPad = true
    del.pmPadFocus = false
    del:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    del:HookScript("OnEnter", function()
      Panel.hoverTip = ns.L("toDropdownRemoveTip")
      Panel:UpdateTrayText()
    end)
    del:HookScript("OnLeave", function()
      if Panel.hoverTip == ns.L("toDropdownRemoveTip") then
        Panel.hoverTip = nil
        Panel:UpdateTrayText()
      end
    end)
    del:Hide()
    r.delBtn = del
    menu.rows[i] = r
  end
  menu.emptyText = setShadow(ns.Fonts:String(menu, "OVERLAY", "HighlightSmall"))
  menu.emptyText:SetPoint("TOPLEFT", 8, -8)
  menu.emptyText:SetPoint("TOPRIGHT", -8, -8)
  menu.emptyText:SetWordWrap(true)
  menu.emptyText:SetTextColor(unpack(COLOR.muted))
  menu.emptyText:Hide()

  menu.prevBtn = ns.Compat.CreateArrowButton(menu, "left", 22, function()
    menu.page = (menu.page or 1) - 1
    Panel:PopulateToDropdown()
    ns.Compat.PlaySound("click")
  end)
  menu.prevBtn:SetPoint("BOTTOMLEFT", 6, 29)
  menu.prevBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  menu.prevBtn:Hide()

  menu.nextBtn = ns.Compat.CreateArrowButton(menu, "right", 22, function()
    menu.page = (menu.page or 1) + 1
    Panel:PopulateToDropdown()
    ns.Compat.PlaySound("click")
  end)
  menu.nextBtn:SetPoint("BOTTOMRIGHT", -6, 29)
  menu.nextBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  menu.nextBtn:Hide()

  menu.pageLbl = setShadow(ns.Fonts:String(menu, "OVERLAY", "HighlightSmall"))
  menu.pageLbl:SetPoint("BOTTOM", 0, 34)
  menu.pageLbl:SetTextColor(unpack(COLOR.muted))
  menu.pageLbl:Hide()

  local manualBtn = makeAltRow(menu, function()
    Panel:ToggleToDropdown(false)
    ui.toEdit:SetFocus()
    ns.Gamepad:SyncBridge()
  end)
  manualBtn.pmAlwaysHover = true
  manualBtn:SetHeight(22)
  manualBtn:SetPoint("BOTTOMLEFT", 5, 5)
  manualBtn:SetPoint("BOTTOMRIGHT", -5, 5)
  manualBtn.label = setShadow(ns.Fonts:String(manualBtn, "OVERLAY", "HighlightSmall"))
  manualBtn.label:SetPoint("LEFT", 7, 0)
  manualBtn.label:SetTextColor(unpack(COLOR.gold))
  menu.manualBtn = manualBtn
  ui.toMenu = menu

  local subjLbl = ns.Fonts:Ink(leftPane, "OVERLAY", "NormalSmall")
  subjLbl:SetPoint("TOPLEFT", 2, -55)
  subjLbl:SetWidth(52)
  subjLbl:SetJustifyH("RIGHT")
  ui.subjLbl = subjLbl

  local subjBox, subjEdit = makeEditBox(leftPane, 24, false)
  subjBox:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 60, -51)
  subjBox:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", 0, -51)
  ui.subjEdit = subjEdit
  subjEdit:HookScript("OnTextChanged", function()
    if not Panel._settingSubj then Panel.subjAuto = false end
    if Panel.UpdateSendButtonStates then Panel:UpdateSendButtonStates() end
  end)

  local bodyBox, bodyEdit = makeEditBox(leftPane, 70, true)
  bodyBox:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 0, -79)
  bodyBox:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", 0, -79)
  ui.bodyEdit = bodyEdit
  bodyEdit:HookScript("OnTextChanged", function()
    if Panel.UpdateSendButtonStates then Panel:UpdateSendButtonStates() end
  end)
  toEdit:HookScript("OnTextChanged", function()
    if Panel.UpdateSendButtonStates then Panel:UpdateSendButtonStates() end
  end)

  -- Smooth keyboard compose flow: Tab / Shift+Tab cycles To -> Subject -> Body, Ctrl+Enter sends
  local function isShiftHeld() return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() end
  local function isCtrlHeld() return type(IsControlKeyDown) == "function" and IsControlKeyDown() end
  toEdit:HookScript("OnEditFocusGained", function()
    if ui.toMenu and ui.toMenu:IsShown() then Panel:ToggleToDropdown(false) end
  end)
  toEdit:SetScript("OnTabPressed", function()
    if ui.toMenu and ui.toMenu:IsShown() then Panel:ToggleToDropdown(false) end
    if isShiftHeld() then bodyEdit:SetFocus() else subjEdit:SetFocus() end
  end)
  subjEdit:SetScript("OnTabPressed", function()
    if isShiftHeld() then toEdit:SetFocus() else bodyEdit:SetFocus() end
  end)
  bodyEdit:SetScript("OnTabPressed", function()
    if isShiftHeld() then subjEdit:SetFocus() else toEdit:SetFocus() end
  end)
  toEdit:SetScript("OnEnterPressed", function(self)
    if isCtrlHeld() then self:ClearFocus(); Panel:SubmitSendMail()
    else subjEdit:SetFocus() end
  end)
  subjEdit:SetScript("OnEnterPressed", function(self)
    if isCtrlHeld() then self:ClearFocus(); Panel:SubmitSendMail()
    else bodyEdit:SetFocus() end
  end)
  bodyEdit:HookScript("OnKeyDown", function(self, key)
    if key == "ENTER" and isCtrlHeld() then
      self:ClearFocus()
      Panel:SubmitSendMail()
    end
  end)

  ui.attHead = makeSection(leftPane, ns.L("secAttachments"))
  ui.attHead:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 0, -6)
  ui.attHead:SetPoint("TOPRIGHT", bodyBox, "BOTTOMRIGHT", 0, -6)

  -- 12 Live Attachment Slots (6 x 2)
  ui.attSlots = {}
  for i = 1, 12 do
    local okS, s = pcall(CreateFrame, "Button", nil, leftPane, "BackdropTemplate")
    if not okS or type(s) ~= "table" then s = CreateFrame("Button", nil, leftPane) end
    s:SetSize(46, 46)
    if type(s.SetBackdrop) == "function" then
      s:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
      s:SetBackdropColor(unpack(COLOR.emptyBg))
      s:SetBackdropBorderColor(unpack(COLOR.emptyBd))
    end
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 2, -2)
    s.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.count = setShadow(ns.Fonts:String(s, "OVERLAY", "Number"))
    s.count:SetPoint("BOTTOMRIGHT", -3, 2)
    s.pmHideFocusGlyph = true
    s.pmSendSlot = i
    if type(s.RegisterForClicks) == "function" then
      s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    s:SetScript("OnClick", function(selfBtn)
      ns.Send:ClickSlot(selfBtn.pmSendSlot)
      Panel:Refresh()
    end)
    s:SetScript("OnReceiveDrag", function(selfBtn)
      ns.Send:ClickSlot(selfBtn.pmSendSlot)
      Panel:Refresh()
    end)
    s:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    s:SetScript("OnEnter", function(selfBtn)
      local hasAtt = ns.Send:GetAttachment(selfBtn.pmSendSlot)
      if hasAtt then
        Panel:SetActionCursor(ns.Compat.ACTION_ICONS and ns.Compat.ACTION_ICONS.detach, selfBtn)
      else
        Panel:SetActionCursor(nil)
      end
      if GameTooltip and hasAtt then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetSendMailItem, GameTooltip, selfBtn.pmSendSlot)
        if ns.Requests and ns.Requests.AddTooltipLines then
          local attLink = type(GetSendMailItemLink) == "function" and GetSendMailItemLink(selfBtn.pmSendSlot) or nil
          ns.Requests:AddTooltipLines(GameTooltip, hasAtt.itemID, hasAtt.name, false, attLink)
        end
        GameTooltip:Show()
      end
    end)
    s:SetScript("OnLeave", function(selfBtn)
      if Panel._hoveredSlot == selfBtn then Panel._hoveredSlot = nil end
      Panel:SetActionCursor(nil)
      if GameTooltip then GameTooltip:Hide() end
    end)
    s.pmHover = attachSlotHover(s)
    ui.attSlots[i] = s
  end

  -- Bottom Send Footer Bar (Gold/COD readout + Mode toggle with icon + Send Mail button)
  local okFoot, foot = pcall(CreateFrame, "Frame", nil, leftPane, "BackdropTemplate")
  if not okFoot or type(foot) ~= "table" then foot = CreateFrame("Frame", nil, leftPane) end
  foot:SetHeight(32)
  foot:SetPoint("BOTTOMLEFT", 0, 0)
  foot:SetPoint("BOTTOMRIGHT", 0, 0)
  if type(foot.SetBackdrop) == "function" then
    foot:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    foot:SetBackdropColor(unpack(COLOR.insetBg))
    foot:SetBackdropBorderColor(unpack(COLOR.insetBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(foot, "insetBg", "insetBd")
    end
  end

  ui.sendBtn = makeWoWButton(foot, 108, 24, ns.L("sendSubmit"), function() Panel:SubmitSendMail() end)
  ui.sendBtn:SetPoint("RIGHT", -5, 0)

  ui.modeBtn = makeWoWButton(foot, 108, 24, ns.L("sendModeGold"), function()
    ns.Send:ToggleCODMode()
    Panel:Refresh()
  end)
  ui.modeBtn:SetPoint("RIGHT", ui.sendBtn, "LEFT", -5, 0)

  ui.goldDisplay = setShadow(ns.Fonts:String(foot, "OVERLAY", "HighlightSmall"))
  ui.goldDisplay:SetPoint("LEFT", 8, 0)
  ui.goldDisplay:SetPoint("RIGHT", ui.modeBtn, "LEFT", -6, 0)
  ui.goldDisplay:SetJustifyH("LEFT")

  -- RIGHT: Dynamic Quick Attach rules (Lockboxes/Trade/BoE/Consumables + custom rules + Clear) + gear
  rightPane.attachHead = makeSection(rightPane, ns.L("sendAttachHeader"))
  rightPane.attachHead.rule:SetPoint("RIGHT", rightPane.attachHead, "RIGHT", -20, 0)

  local okG, gear = pcall(CreateFrame, "Button", nil, rightPane, "BackdropTemplate")
  if not okG or type(gear) ~= "table" then gear = CreateFrame("Button", nil, rightPane) end
  gear:SetSize(17, 17)
  if type(gear.SetBackdrop) == "function" then
    gear:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    gear:SetBackdropColor(unpack(COLOR.rowBg))
    gear:SetBackdropBorderColor(unpack(COLOR.rowBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(gear, "rowBg", "rowBd")
    end
  end
  gear.ico = gear:CreateTexture(nil, "ARTWORK")
  gear.ico:SetSize(13, 13)
  gear.ico:SetPoint("CENTER", 0, 0)
  gear.ico:SetTexture("Interface\\Icons\\Trade_Engineering")
  gear.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  gear:SetPoint("TOPRIGHT", rightPane.attachHead, "TOPRIGHT", 0, 2)
  gear.pmHideFocusGlyph = true
  gear:SetScript("OnClick", function()
    Panel.hoverTip = nil
    if GameTooltip then GameTooltip:Hide() end
    Panel:OpenQuickAttachSettings()
    ns.Compat.PlaySound("click")
  end)
  gear:SetScript("OnEnter", function(selfBtn) Panel:OnSendGearEnter(selfBtn) end)
  gear:SetScript("OnLeave", function(selfBtn) Panel:OnSendGearLeave(selfBtn) end)
  gear:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  rightPane.attachGear = gear

  rightPane.attachBtns = {}
  for i = 1, 10 do
    local okA, b = pcall(CreateFrame, "Button", nil, rightPane, "BackdropTemplate")
    if not okA or type(b) ~= "table" then b = CreateFrame("Button", nil, rightPane) end
    b:SetSize(25, 26)
    b.pmBaseBg = COLOR.rowBg
    b.pmBaseBd = COLOR.rowBd
    if type(b.SetBackdrop) == "function" then
      b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      b:SetBackdropColor(unpack(COLOR.rowBg))
      b:SetBackdropBorderColor(unpack(COLOR.rowBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(b, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
      end
    end
    b.ico = b:CreateTexture(nil, "ARTWORK")
    b.ico:SetSize(18, 18)
    b.ico:SetPoint("CENTER", 0, 0)
    b.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.dot = b:CreateTexture(nil, "OVERLAY")
    b.dot:SetSize(6, 6)
    b.dot:SetPoint("TOPRIGHT", -2, -2)
    b.dot:Hide()
    b.pmHideFocusGlyph = true
    b:SetScript("OnClick", function(selfBtn)
      if selfBtn.pmDisabled then return end
      Panel:RunQuickAttachButton(selfBtn)
    end)
    b:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    b:HookScript("OnEnter", function(selfBtn)
      if not selfBtn.pmDisabled and type(selfBtn.SetBackdropBorderColor) == "function" then
        selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
      end
      Panel:OnQuickAttachEnter(selfBtn)
    end)
    b:HookScript("OnLeave", function(selfBtn)
      if type(selfBtn.SetBackdropBorderColor) == "function" and selfBtn.pmBaseBd then
        selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd))
      end
      Panel:OnQuickAttachLeave(selfBtn)
    end)
    b:Hide()
    rightPane.attachBtns[i] = b
  end
  rightPane.attachCount = 0

  rightPane.profHead = makeSection(rightPane, ns.L("secSendByProf"))
  rightPane.profTiles = {}
  for i, prof in ipairs(ns.PROFESSIONS) do
    local okT, tile = pcall(CreateFrame, "Button", nil, rightPane, "BackdropTemplate")
    if not okT or type(tile) ~= "table" then tile = CreateFrame("Button", nil, rightPane) end
    tile:SetSize(48, 34)
    if type(tile.SetBackdrop) == "function" then
      tile:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      tile:SetBackdropColor(unpack(COLOR.rowBg))
      tile:SetBackdropBorderColor(unpack(COLOR.rowBd))
    end
    tile.ico = tile:CreateTexture(nil, "ARTWORK")
    tile.ico:SetSize(20, 20)
    tile.ico:SetPoint("CENTER", 0, 1)
    tile.ico:SetTexture(prof.icon)
    tile.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    tile.dot = tile:CreateTexture(nil, "OVERLAY")
    tile.dot:SetSize(6, 6)
    tile.dot:SetPoint("TOPRIGHT", -3, -3)
    tile.dot:SetColorTexture(1, 1, 1, 1)
    tile.dot:Hide()

    tile.lbl = setShadow(ns.Fonts:String(tile, "OVERLAY", "DisableSmall"))
    tile.lbl:Hide()

    tile.pmProfKey = prof.key
    tile.pmHideFocusGlyph = true

    tile:SetScript("OnEnter", function(selfBtn)
      Panel.hoveredProf = selfBtn.pmProfKey
      updateProfBanner(selfBtn.pmProfKey)
      local route = ns.ResolveProfessionRecipient(selfBtn.pmProfKey)
      local pName = ns.L(prof.labelKey)
      if route.recipient then
        Panel.hoverTip = pName .. " -> " .. route.recipient .. (route.rank and (" (" .. route.rank .. ")") or "")
      elseif route.isSelfOverride then
        Panel.hoverTip = ns.L("profBannerSelfOvr", route.overrideName or "")
      else
        Panel.hoverTip = ns.L("profNoAltMsg", pName)
      end
      Panel:UpdateTrayText()
      if GameTooltip and not ns.Compat.IsGamepadMode() then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:SetText(pName, 1, 0.85, 0.30)
        if route.recipient then
          GameTooltip:AddLine(route.recipient .. (route.rank and (" (" .. route.rank .. ")") or ""), 0.45, 0.94, 0.50)
          GameTooltip:AddLine(getProfBannerHintText(pName), 0.85, 0.82, 0.74, true)
        elseif route.isSelfOverride then
          GameTooltip:AddLine(ns.L("profBannerSelfOvr", route.overrideName or ""), 1, 0.68, 0.18, true)
        else
          GameTooltip:AddLine(ns.L("profNoAltMsg", pName), 0.72, 0.68, 0.60, true)
        end
        GameTooltip:Show()
      end
      if type(selfBtn.SetBackdropBorderColor) == "function" then
        selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
      end
    end)
    tile:SetScript("OnLeave", function(selfBtn)
      if Panel.hoveredProf == selfBtn.pmProfKey then Panel.hoveredProf = nil end
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
      if GameTooltip then GameTooltip:Hide() end
      if type(selfBtn.SetBackdropBorderColor) == "function" and selfBtn.pmBaseBd then
        selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd))
      end
    end)
    tile:SetScript("OnClick", function(selfBtn)
      Panel.hoverTip = nil
      if GameTooltip then GameTooltip:Hide() end
      local added, msg, warn = ns.Send:RunProfessionTile(selfBtn.pmProfKey)
      Panel:SetSendFeedback(msg, warn)
      updateProfBanner(selfBtn.pmProfKey)
      Panel:Refresh()
    end)
    tile:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    rightPane.profTiles[i] = tile
  end

  local okB, banner = pcall(CreateFrame, "Frame", nil, rightPane, "BackdropTemplate")
  if not okB or type(banner) ~= "table" then banner = CreateFrame("Frame", nil, rightPane) end
  banner:SetHeight(56)
  if type(banner.SetBackdrop) == "function" then
    banner:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    banner:SetBackdropColor(unpack(COLOR.insetBg))
    banner:SetBackdropBorderColor(unpack(COLOR.insetBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(banner, "insetBg", "insetBd")
    end
  end
  banner.head = setShadow(ns.Fonts:String(banner, "OVERLAY", "HighlightSmall"))
  banner.head:SetPoint("TOPLEFT", 7, -6)
  banner.head:SetPoint("TOPRIGHT", -7, -6)
  banner.head:SetJustifyH("LEFT")
  banner.head:SetWordWrap(false)
  if type(banner.head.SetMaxLines) == "function" then banner.head:SetMaxLines(1) end
  banner.sub = setShadow(ns.Fonts:String(banner, "OVERLAY", "HighlightSmall"))
  banner.sub:SetPoint("TOPLEFT", banner.head, "BOTTOMLEFT", 0, -4)
  banner.sub:SetPoint("BOTTOMRIGHT", banner, "BOTTOMRIGHT", -7, 5)
  banner.sub:SetJustifyH("LEFT")
  banner.sub:SetJustifyV("TOP")
  banner.sub:SetWordWrap(true)
  if type(banner.sub.SetMaxLines) == "function" then banner.sub:SetMaxLines(3) end
  banner.sub:SetTextColor(unpack(COLOR.muted))
  rightPane.profBanner = banner

  local okSR, sendReqBtn = pcall(CreateFrame, "Button", nil, rightPane, "BackdropTemplate")
  if not okSR or type(sendReqBtn) ~= "table" then sendReqBtn = CreateFrame("Button", nil, rightPane) end
  sendReqBtn:SetHeight(32)
  sendReqBtn.pmBaseBg = COLOR.rowBg
  sendReqBtn.pmBaseBd = COLOR.rowBd
  if type(sendReqBtn.SetBackdrop) == "function" then
    sendReqBtn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    sendReqBtn:SetBackdropColor(unpack(COLOR.rowBg))
    sendReqBtn:SetBackdropBorderColor(unpack(COLOR.rowBd))
  end
  sendReqBtn.ico = sendReqBtn:CreateTexture(nil, "ARTWORK")
  sendReqBtn.ico:SetSize(18, 18)
  sendReqBtn.ico:SetPoint("LEFT", 7, 0)
  sendReqBtn.ico:SetTexture("Interface\\Icons\\INV_Letter_15")
  sendReqBtn.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  sendReqBtn.label = setShadow(ns.Fonts:String(sendReqBtn, "OVERLAY", "HighlightSmall"))
  sendReqBtn.label:SetPoint("LEFT", sendReqBtn.ico, "RIGHT", 6, 0)
  sendReqBtn.label:SetPoint("RIGHT", -7, 0)
  sendReqBtn.label:SetJustifyH("LEFT")
  sendReqBtn.label:SetMaxLines(1)
  sendReqBtn.label:SetWordWrap(false)
  sendReqBtn.pmShowArrow = true
  sendReqBtn:SetScript("OnClick", function(selfBtn)
    if ns.Send and ns.Send.IsSendingRequested and ns.Send:IsSendingRequested() then
      return
    end
    if selfBtn.pmReqPlan then
      Panel:HandleSendRequestedClick()
    elseif Panel.reqUI and ((selfBtn.pmTotalReqs or 0) > 0) then
      Panel:CloseActivePopup()
      local preferTab = (selfBtn.pmReqFul and (selfBtn.pmReqFul.totalBankTypes or 0) > 0) and "others" or nil
      Panel.reqUI:OpenManager(selfBtn, preferTab)
      ns.Compat.PlaySound("click")
    end
  end)
  sendReqBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  sendReqBtn:SetScript("OnEnter", function(selfBtn)
    if not selfBtn.pmDisabled and type(selfBtn.SetBackdropBorderColor) == "function" then
      selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if selfBtn.pmHoverTip then
      Panel.hoverTip = selfBtn.pmHoverTip
      Panel:UpdateTrayText()
    end
    if GameTooltip and not ns.Compat.IsGamepadMode() then
      Panel:ShowSendRequestedTooltip(selfBtn, selfBtn.pmReqPlan, selfBtn.pmReqFul)
    end
  end)
  sendReqBtn:SetScript("OnLeave", function(selfBtn)
    if type(selfBtn.SetBackdropBorderColor) == "function" and selfBtn.pmBaseBd then
      selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd))
    end
    if selfBtn.pmHoverTip and Panel.hoverTip == selfBtn.pmHoverTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  rightPane.sendReqBtn = sendReqBtn

  rightPane.goldHead = makeSection(rightPane, ns.L("sendGoldHeader"))

  -- Manual Gold / Silver / Copper numeric inputs (live-synced with ns.Send.moneyCopper)
  local function updateCoinPlaceholder(ed)
    if not ed or not ed.pmPlaceholder then return end
    local txt = ed:GetText() or ""
    local focused = type(ed.HasFocus) == "function" and ed:HasFocus()
    ed.pmPlaceholder:SetShown(txt == "" and not focused)
  end

  local function makeCoinEdit(maxChars, iconPath)
    local box, edit = makeEditBox(rightPane, 24, false)
    if type(edit.SetNumeric) == "function" then pcall(edit.SetNumeric, edit, true) end
    edit:SetMaxLetters(maxChars)
    edit:SetJustifyH("RIGHT")
    edit:ClearAllPoints()
    edit:SetPoint("TOPLEFT", 5, -2)
    edit:SetPoint("BOTTOMRIGHT", -18, 2)
    local ico = box:CreateTexture(nil, "OVERLAY")
    ico:SetSize(12, 12)
    ico:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    ico:SetTexture(iconPath)
    box.coinIcon = ico
    local ph = ns.Fonts:String(box, "OVERLAY", "HighlightSmall")
    ph:SetPoint("RIGHT", ico, "LEFT", -3, 0)
    ph:SetJustifyH("RIGHT")
    ph:SetText("0")
    ph:SetTextColor(0.55, 0.50, 0.42, 0.55)
    box.placeholder = ph
    edit.pmPlaceholder = ph
    return box, edit
  end

  local gBox, gEdit = makeCoinEdit(7, "Interface\\MoneyFrame\\UI-GoldIcon")
  local sBox, sEdit = makeCoinEdit(2, "Interface\\MoneyFrame\\UI-SilverIcon")
  local cBox, cEdit = makeCoinEdit(2, "Interface\\MoneyFrame\\UI-CopperIcon")
  rightPane.goldBox, rightPane.goldEdit = gBox, gEdit
  rightPane.silverBox, rightPane.silverEdit = sBox, sEdit
  rightPane.copperBox, rightPane.copperEdit = cBox, cEdit

  local function parseCoinText(ed, maxVal)
    local raw = (ed and ed:GetText() or ""):gsub("%D", "")
    local n = tonumber(raw) or 0
    if n < 0 then n = 0 end
    if maxVal and n > maxVal then n = maxVal end
    return math.floor(n)
  end

  local function readCoinInputs()
    local g = parseCoinText(gEdit, 9999999)
    local s = parseCoinText(sEdit, 99)
    local c = parseCoinText(cEdit, 99)
    return g * 10000 + s * 100 + c
  end

  function Panel:FormatSendMoneyDisplay()
    local copper = ns.Send.moneyCopper or 0
    local goldLbl = ns.Send.codMode and ns.L("sendCodLabel") or ns.L("sendGoldLabel")
    local insufficient = false
    if not ns.Send.codMode and copper > 0 then
      local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
      insufficient = (copper + ns.Send:GetPostage()) > playerMoney
    end
    local lblColor = insufficient and "|cffff5555" or "|cffe2be68"
    local valStr = ns.Compat.FormatMoney(copper)
    if insufficient then
      valStr = valStr:gsub("|cffffffff", "|cffff5555")
    end
    return lblColor .. goldLbl .. "|r " .. valStr
  end

  function Panel:UpdateSendSubmitText(showPad)
    local ui = self.sendUI
    if not (ui and ui.sendBtn) then return end
    if showPad == nil then showPad = ns.Compat.ShouldShowGamepadHints() end
    local sendPrefix = showPad and (ns.Compat.KeyGlyph("PAD3", 18) .. " ") or ""
    if ns.Send:IsConfirmArmed() then
      local confKey = ns.Send.codMode and "sendConfirmCod" or "sendConfirmGold"
      ui.sendBtn:SetText(sendPrefix .. ns.L(confKey, ns.Compat.FormatMoneyCompact(ns.Send.moneyCopper)))
    else
      ui.sendBtn:SetText(sendPrefix .. ns.L("sendSubmit"))
    end
  end

  local function syncCoinDisplayOnly()
    local ui = Panel.sendUI
    if not ui then return end
    if ui.goldDisplay then
      ui.goldDisplay:SetText(Panel:FormatSendMoneyDisplay())
    end
    Panel:UpdateSendSubmitText()
    if Panel.UpdateSendButtonStates then Panel:UpdateSendButtonStates() end
  end

  local function syncCoinBoxesFromModel(force, targetEdit)
    if Panel._syncingMoneyInputs then return end
    local total = math.max(0, math.floor(tonumber(ns.Send.moneyCopper) or 0))
    local g = math.floor(total / 10000)
    local s = math.floor((total % 10000) / 100)
    local c = total % 100
    Panel._syncingMoneyInputs = true
    if force or targetEdit == gEdit or not gEdit:HasFocus() then gEdit:SetText(g > 0 and tostring(g) or "") end
    if force or targetEdit == sEdit or not sEdit:HasFocus() then sEdit:SetText(s > 0 and tostring(s) or "") end
    if force or targetEdit == cEdit or not cEdit:HasFocus() then cEdit:SetText(c > 0 and tostring(c) or "") end
    Panel._syncingMoneyInputs = false
    updateCoinPlaceholder(gEdit)
    updateCoinPlaceholder(sEdit)
    updateCoinPlaceholder(cEdit)
  end
  Panel.SyncMoneyInputs = syncCoinBoxesFromModel

  Panel.CommitMoneyInputs = function()
    if Panel._syncingMoneyInputs then return end
    local amt = readCoinInputs()
    if amt ~= (ns.Send.moneyCopper or 0) then
      ns.Send:SetMoneyCopper(amt, true)
      syncCoinBoxesFromModel(false)
      syncCoinDisplayOnly()
    end
  end

  local function onCoinChanged(selfEdit)
    if Panel._syncingMoneyInputs then return end
    updateCoinPlaceholder(selfEdit)
    ns.Send:SetMoneyCopper(readCoinInputs(), true)
    syncCoinDisplayOnly()
  end

  local function commitCoinEdit(targetEdit)
    if Panel._syncingMoneyInputs then return end
    ns.Send:SetMoneyCopper(readCoinInputs(), true)
    syncCoinBoxesFromModel(false, targetEdit)
    syncCoinDisplayOnly()
  end

  local function onCoinCommit(selfEdit)
    if selfEdit and type(selfEdit.HasFocus) == "function" and selfEdit:HasFocus() and type(selfEdit.ClearFocus) == "function" then
      selfEdit:ClearFocus()
    else
      commitCoinEdit(selfEdit)
    end
  end

  for _, ed in ipairs({ gEdit, sEdit, cEdit }) do
    ed:SetScript("OnTextChanged", onCoinChanged)
    ed:SetScript("OnEnterPressed", onCoinCommit)
    ed:HookScript("OnEditFocusGained", function(selfEdit)
      updateCoinPlaceholder(selfEdit)
      if type(selfEdit.HighlightText) == "function" then
        selfEdit:HighlightText()
      end
    end)
    ed:HookScript("OnEditFocusLost", function(selfEdit)
      if type(selfEdit.HighlightText) == "function" then
        selfEdit:HighlightText(0, 0)
      end
      if not Panel._syncingMoneyInputs then
        commitCoinEdit(selfEdit)
      else
        updateCoinPlaceholder(selfEdit)
      end
    end)
  end
  gEdit:SetScript("OnTabPressed", function()
    if isShiftHeld() then cEdit:SetFocus() else sEdit:SetFocus() end
  end)
  sEdit:SetScript("OnTabPressed", function()
    if isShiftHeld() then gEdit:SetFocus() else cEdit:SetFocus() end
  end)
  cEdit:SetScript("OnTabPressed", function()
    if isShiftHeld() then sEdit:SetFocus() else gEdit:SetFocus() end
  end)

  rightPane.goldBtns = {}
  local coinG = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t"
  local goldDefs = {
    { label = "+1" .. coinG,  delta = 1 },
    { label = "+10" .. coinG, delta = 10 },
    { label = "+50" .. coinG, delta = 50 },
    { label = "-1" .. coinG,  delta = -1 },
    { label = "0" .. coinG,   delta = 0 },
  }
  for i, d in ipairs(goldDefs) do
    local gb = makeWoWButton(rightPane, 50, 24, d.label, function()
      ns.Send:AddGold(d.delta)
      syncCoinBoxesFromModel(true)
      Panel:Refresh()
    end)
    gb.pmDelta = d.delta
    rightPane.goldBtns[i] = gb
  end
end

function Panel:UpdateSendButtonStates()
  local ui = self.sendUI
  if ui and ui.sendBtn then
    local toTxt = (ui.toEdit and ui.toEdit:GetText() or ""):match("^%s*(.-)%s*$") or ""
    local subjTxt = (ui.subjEdit and ui.subjEdit:GetText() or ""):match("^%s*(.-)%s*$") or ""
    local bodyTxt = (ui.bodyEdit and ui.bodyEdit:GetText() or ""):match("^%s*(.-)%s*$") or ""
    local attCount = ns.Send:CountAttachments()
    local copper = ns.Send.moneyCopper or 0
    local hasContent = (attCount > 0) or (copper > 0) or (subjTxt ~= "") or (bodyTxt ~= "")
    local canSend = (ns.mailOpen == true) and (toTxt ~= "") and hasContent
    ui.sendBtn:SetEnabled(canSend)
    ui.sendBtn:SetAlpha(canSend and 1.0 or 0.50)
  end
  local sr = self.sendRight
  if sr and sr.goldBtns then
    local copper = ns.Send.moneyCopper or 0
    local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local maxSend = math.max(0, playerMoney - ns.Send:GetPostage())
    for _, gb in ipairs(sr.goldBtns) do
      local delta = gb.pmDelta or 0
      local enabled = (ns.mailOpen == true)
      if enabled then
        if delta <= 0 then
          enabled = (copper > 0)
        elseif not ns.Send.codMode then
          enabled = (maxSend > copper)
        end
      end
      gb:SetEnabled(enabled)
      gb:SetAlpha(enabled and 1.0 or 0.45)
    end
  end
end

function Panel:ContactsPageStep(delta)
  local list = self:GetFilteredContacts()
  local maxPage = math.max(1, math.ceil(#list / CONTACTS_PER_PAGE))
  local nextPage = math.max(1, math.min(maxPage, (self.contactsPageNum or 1) + delta))
  if nextPage ~= self.contactsPageNum then
    self.contactsPageNum = nextPage
    ns.Compat.PlaySound("click")
    self:Refresh()
  end
end

function Panel:SetContactsFeedback(msg, warn)
  self.contactsFeedback = msg
  self.contactsFeedbackWarn = warn == true
end

function Panel:GetFilteredContacts()
  local filter = self.contactsFilter or "all"
  local all = (filter == "met" and ns.GetMetContacts) and ns.GetMetContacts() or ns.GetContacts()
  local q = ns.Compat.LowerUTF8((tostring(self.contactsQuery or ""):match("^%s*(.-)%s*$") or ""))
  local out = {}
  for _, c in ipairs(all) do
    local ok = true
    if filter == "fav" and not c.isFavorite then ok = false
    elseif filter == "alts" and not c.isAlt then ok = false
    elseif filter == "saved" and not c.isManual then ok = false end
    if ok and q ~= "" then
      local nameLow = ns.Compat.LowerUTF8(c.name or "")
      local noteLow = ns.Compat.LowerUTF8(c.note or "")
      local profLow = ns.Compat.LowerUTF8(ns.FormatAltProfSummary(c.profs) or "")
      local clsLocLow = ns.Compat.LowerUTF8(ns.Compat.LocalizedClassName(c.class) or "")
      local clsRawLow = ns.Compat.LowerUTF8(c.class or "")
      local lvlStr = (tonumber(c.level) and tonumber(c.level) > 0) and tostring(math.floor(tonumber(c.level))) or ""
      local lvlLocLow = lvlStr ~= "" and ns.Compat.LowerUTF8(ns.L("contactsLvlShort", math.floor(tonumber(c.level)))) or ""
      local whereRaw = (filter == "met" and c.metWhere) or ""
      local whereLocLow = whereRaw ~= "" and ns.Compat.LowerUTF8(ns.L(whereRaw == "raid" and "contactsWhereRaid" or "contactsWhereParty")) or ""
      if not (nameLow:find(q, 1, true)
          or noteLow:find(q, 1, true)
          or profLow:find(q, 1, true)
          or (clsLocLow ~= "" and clsLocLow:find(q, 1, true))
          or (clsRawLow ~= "" and clsRawLow:find(q, 1, true))
          or (lvlStr ~= "" and (lvlStr:find(q, 1, true) or lvlLocLow:find(q, 1, true)))
          or (whereRaw ~= "" and (whereRaw:find(q, 1, true) or whereLocLow:find(q, 1, true)))) then
        ok = false
      end
    end
    if ok then out[#out + 1] = c end
  end
  return out
end

function Panel:FindContactByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local targetLow = ns.Compat.LowerUTF8(name)
  local first = (self.contactsFilter == "met" and ns.GetMetContacts) and ns.GetMetContacts() or ns.GetContacts()
  local second = (self.contactsFilter == "met") and ns.GetContacts() or (ns.GetMetContacts and ns.GetMetContacts() or {})
  for _, list in ipairs({ first, second }) do
    for _, c in ipairs(list) do
      if ns.Compat.LowerUTF8(c.name or "") == targetLow then
        return c
      end
    end
  end
  return nil
end

function Panel:SelectContact(name)
  self.contactsSelected = name
  self.contactsDeleteArmedUntil = 0
  local ui = self.contactsUI
  if ui and ui.selNoteEdit then
    local c = self:FindContactByName(name)
    self._syncingContactNote = true
    ui.selNoteEdit:SetText((c and c.note) or "")
    self._syncingContactNote = false
  end
  self:Refresh()
end

function Panel:HandleAddContact()
  local ui = self.contactsUI
  if not ui then return end
  local rawName = ui.addNameEdit and ui.addNameEdit:GetText() or ""
  local rawNote = ui.addNoteEdit and ui.addNoteEdit:GetText() or ""
  local ok, canonical, status = ns.AddContact(rawName, rawNote)
  if not ok then
    ns.Compat.PlaySound("warn")
    self:SetContactsFeedback(ns.L(status or "contactsErrEmpty"), true)
    self:Refresh()
    return
  end
  ui.addNameEdit:SetText("")
  ui.addNoteEdit:SetText("")
  ui.addNameEdit:ClearFocus()
  ui.addNoteEdit:ClearFocus()
  self.contactsQuery = ""
  if ui.searchEdit then ui.searchEdit:SetText("") end
  self.contactsFilter = "all"
  self.contactsSelected = canonical
  self.contactsDeleteArmedUntil = 0
  local list = self:GetFilteredContacts()
  local targetLow = ns.Compat.LowerUTF8(canonical or "")
  for idx, c in ipairs(list) do
    if ns.Compat.LowerUTF8(c.name or "") == targetLow then
      self.contactsPageNum = math.floor((idx - 1) / CONTACTS_PER_PAGE) + 1
      break
    end
  end
  if ui.selNoteEdit then
    local c = self:FindContactByName(canonical)
    self._syncingContactNote = true
    ui.selNoteEdit:SetText((c and c.note) or "")
    self._syncingContactNote = false
  end
  if status == "updated" then
    self:SetContactsFeedback(ns.L("contactsUpdatedMsg", canonical), false)
  elseif status == "exists" then
    self:SetContactsFeedback(ns.L("contactsExistsMsg", canonical), false)
  else
    self:SetContactsFeedback(ns.L("contactsAddedMsg", canonical), false)
  end
  ns.Compat.PlaySound("click")
  self:Refresh()
end

function Panel:HandleSaveContactNote()
  local ui = self.contactsUI
  if not (ui and self.contactsSelected) then return end
  local note = ui.selNoteEdit and ui.selNoteEdit:GetText() or ""
  local c = self:FindContactByName(self.contactsSelected)
  if c and c.isMet and not c.isAlt and not c.isManual then
    local ok, canonical, status = ns.AddContact(self.contactsSelected, note)
    if ok then
      if ui.selNoteEdit then ui.selNoteEdit:ClearFocus() end
      self.contactsSelected = canonical or self.contactsSelected
      local msgKey = status == "updated" and "contactsUpdatedMsg" or (status == "exists" and "contactsExistsMsg" or "contactsAddedMsg")
      self:SetContactsFeedback(ns.L(msgKey, self.contactsSelected), false)
      ns.Compat.PlaySound("click")
      self:Refresh()
    end
    return
  end
  ns.SetContactNote(self.contactsSelected, note)
  if ui.selNoteEdit then ui.selNoteEdit:ClearFocus() end
  self:SetContactsFeedback(ns.L("contactsNoteSavedMsg", self.contactsSelected), false)
  ns.Compat.PlaySound("click")
  self:Refresh()
end

function Panel:HandleDeleteContact()
  local name = self.contactsSelected
  if not name then return end
  local c = self:FindContactByName(name)
  if not c or c.isAlt then return end
  local now = GetTime()
  if self.contactsDeleteArmedUntil and now < self.contactsDeleteArmedUntil then
    self.contactsDeleteArmedUntil = 0
    local removed = (self.contactsFilter == "met" and c.isMet and ns.RemoveMetContact)
      and ns.RemoveMetContact(name)
      or ns.RemoveContact(name)
    if removed then
      self.contactsSelected = nil
      self:SetContactsFeedback(ns.L("contactsDeletedMsg", name), false)
      if self.contactsUI and self.contactsUI.selNoteEdit then
        self._syncingContactNote = true
        self.contactsUI.selNoteEdit:SetText("")
        self._syncingContactNote = false
      end
      ns.Compat.PlaySound("click")
      self:Refresh()
    end
    return
  end
  self.contactsDeleteArmedUntil = now + 4.0
  self:SetContactsFeedback(ns.L("contactsDeleteArmed", name), true)
  ns.Compat.PlaySound("click")
  self:Refresh()
  ns.ScheduleOnce("contacts_del_confirm", 4.1, function()
    if Panel.contactsDeleteArmedUntil > 0 and GetTime() >= Panel.contactsDeleteArmedUntil then
      Panel.contactsDeleteArmedUntil = 0
      Panel:Refresh()
    end
  end)
end

local function buildContactsPanes(leftPane, rightPane)
  local ui = {}
  Panel.contactsUI = ui

  -- LEFT: Searchable, filterable, paginated Contacts list
  leftPane:EnableMouseWheel(true)
  leftPane:SetScript("OnMouseWheel", function(_, delta)
    Panel:ContactsPageStep((delta or 0) > 0 and -1 or 1)
  end)

  ui.head = makeSection(leftPane, ns.L("secContacts", 0))
  ui.head:SetPoint("TOPLEFT", 0, 0)
  ui.head:SetPoint("TOPRIGHT", 0, 0)

  local sBox, sEdit = makeSearchBox(leftPane, ns.L("contactsSearchPh"), function(txt)
    Panel.contactsQuery = txt
    Panel.contactsPageNum = 1
    Panel:Refresh()
  end)
  sBox:SetHeight(22)
  sBox:SetPoint("TOPLEFT", ui.head, "BOTTOMLEFT", 0, -4)
  sBox:SetPoint("TOPRIGHT", ui.head, "BOTTOMRIGHT", 0, -4)
  ui.searchBox = sBox
  ui.searchEdit = sEdit

  local fBar = CreateFrame("Frame", nil, leftPane)
  fBar:SetHeight(20)
  fBar:SetPoint("TOPLEFT", sBox, "BOTTOMLEFT", 0, -4)
  fBar:SetPoint("TOPRIGHT", sBox, "BOTTOMRIGHT", 0, -4)
  ui.filterBar = fBar

  ui.filterBtns = {}
  local fDefs = {
    { key = "all",   lbl = "contactsFilterAll" },
    { key = "fav",   lbl = "contactsFilterFav" },
    { key = "alts",  lbl = "contactsFilterAlts" },
    { key = "saved", lbl = "contactsFilterSaved" },
    { key = "met",   lbl = "contactsFilterMet" },
  }
  for i, fd in ipairs(fDefs) do
    local b = makeFilterPill(fBar, 20, ns.L(fd.lbl), function()
      Panel.contactsFilter = fd.key
      Panel.contactsPageNum = 1
      Panel.contactsDeleteArmedUntil = 0
      ns.Compat.PlaySound("click")
      Panel:Refresh()
    end)
    b.pmFilterKey = fd.key
    b.pmLabelKey = fd.lbl
    ui.filterBtns[i] = b
  end

  ui.rows = {}
  for i = 1, CONTACTS_PER_PAGE do
    local okR, row = pcall(CreateFrame, "Button", nil, leftPane, "BackdropTemplate")
    if not okR or type(row) ~= "table" then row = CreateFrame("Button", nil, leftPane) end
    row:SetHeight(32)
    row.pmBaseBg = COLOR.rowBg
    row.pmBaseBd = COLOR.rowBd
    if type(row.SetBackdrop) == "function" then
      row:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      row:SetBackdropColor(unpack(COLOR.rowBg))
      row:SetBackdropBorderColor(unpack(COLOR.rowBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(row, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
      end
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local favBtn = CreateFrame("Button", nil, row)
    favBtn:SetSize(20, 20)
    favBtn:SetPoint("LEFT", 5, 0)
    favBtn.ico = favBtn:CreateTexture(nil, "ARTWORK")
    favBtn.ico:SetSize(14, 14)
    favBtn.ico:SetPoint("CENTER", 0, 0)
    favBtn.ico:SetTexture("Interface\\TARGETINGFRAME\\UI-RaidTargetingIcon_1")
    favBtn.pmSkipPad = true
    favBtn.pmPadFocus = false
    favBtn:SetScript("OnClick", function()
      if row.pmContactName then
        ns.ToggleFavoriteRecipient(row.pmContactName)
        ns.Compat.PlaySound("click")
      end
    end)
    favBtn:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    row.favBtn = favBtn

    row.tag = setShadow(ns.Fonts:String(row, "OVERLAY", "DisableSmall"))
    row.tag:SetPoint("TOPRIGHT", -8, -4)
    row.tag:SetJustifyH("RIGHT")
    row.tag:SetWordWrap(false)
    if type(row.tag.SetMaxLines) == "function" then row.tag:SetMaxLines(1) end

    row.nameText = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.nameText:SetPoint("TOPLEFT", favBtn, "TOPRIGHT", 4, 2)
    row.nameText:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)
    if type(row.nameText.SetMaxLines) == "function" then row.nameText:SetMaxLines(1) end

    row.noteText = setShadow(ns.Fonts:String(row, "OVERLAY", "DisableSmall"))
    row.noteText:SetPoint("BOTTOMLEFT", favBtn, "BOTTOMRIGHT", 4, -2)
    row.noteText:SetPoint("BOTTOMRIGHT", -8, 3)
    row.noteText:SetJustifyH("LEFT")
    row.noteText:SetWordWrap(false)
    if type(row.noteText.SetMaxLines) == "function" then row.noteText:SetMaxLines(1) end
    row.noteText:SetTextColor(unpack(COLOR.muted))

    row.pmHideFocusGlyph = true
    row.pmShowArrow = true
    row:SetScript("OnEnter", function(selfBtn)
      if not selfBtn.pmContactName then return end
      if type(selfBtn.SetBackdropColor) == "function" then
        selfBtn:SetBackdropColor(unpack(COLOR.rowHov))
        selfBtn:SetBackdropBorderColor(1, 0.85, 0.30, 1)
      end
      showContactTooltip(selfBtn)
    end)
    row:SetScript("OnLeave", function(selfBtn)
      if type(selfBtn.SetBackdropColor) == "function" then
        selfBtn:SetBackdropColor(unpack(selfBtn.pmBaseBg or COLOR.rowBg))
        selfBtn:SetBackdropBorderColor(unpack(selfBtn.pmBaseBd or COLOR.rowBd))
      end
      if GameTooltip then GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", function(selfBtn, mouseBtn)
      if not selfBtn.pmContactName then return end
      if mouseBtn == "RightButton" then
        ns.ToggleFavoriteRecipient(selfBtn.pmContactName)
        ns.Compat.PlaySound("click")
      else
        Panel:SelectContact(selfBtn.pmContactName)
        ns.Compat.PlaySound("click")
      end
    end)
    row:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    ui.rows[i] = row
  end

  ui.emptyText = ns.Fonts:Ink(leftPane, "OVERLAY", "HighlightSmall")
  ui.emptyText:SetPoint("TOPLEFT", fBar, "BOTTOMLEFT", 6, -18)
  ui.emptyText:SetPoint("TOPRIGHT", fBar, "BOTTOMRIGHT", -6, -18)
  ui.emptyText:SetWordWrap(true)
  ui.emptyText:Hide()

  local pager = CreateFrame("Frame", nil, leftPane)
  pager:SetHeight(24)
  pager:SetPoint("BOTTOMLEFT", 0, 0)
  pager:SetPoint("BOTTOMRIGHT", 0, 0)
  pager.prevBtn = ns.Compat.CreateArrowButton(pager, "left", 24, function() Panel:ContactsPageStep(-1) end)
  pager.prevBtn:SetPoint("LEFT", 2, 0)
  pager.prevBtn.pmHideFocusGlyph = true
  pager.nextBtn = ns.Compat.CreateArrowButton(pager, "right", 24, function() Panel:ContactsPageStep(1) end)
  pager.nextBtn:SetPoint("RIGHT", -2, 0)
  pager.nextBtn.pmHideFocusGlyph = true
  pager.label = ns.Fonts:Ink(pager, "OVERLAY", "NormalSmall")
  pager.label:SetPoint("CENTER", 0, 0)
  ui.pager = pager

  -- RIGHT: Add Contact + Selected Contact editor
  ui.addHead = makeSection(rightPane, ns.L("secContactsAdd"))
  ui.addHead:SetPoint("TOPLEFT", 0, 0)
  ui.addHead:SetPoint("TOPRIGHT", 0, 0)

  ui.addNameLbl = ns.Fonts:Ink(rightPane, "OVERLAY", "NormalSmall")
  ui.addNameLbl:SetPoint("TOPLEFT", ui.addHead, "BOTTOMLEFT", 0, -6)
  ui.addNameLbl:SetPoint("TOPRIGHT", ui.addHead, "BOTTOMRIGHT", 0, -6)
  ui.addNameLbl:SetJustifyH("LEFT")

  local addNameBox, addNameEdit = makeEditBox(rightPane, 24, false)
  addNameBox:SetPoint("TOPLEFT", ui.addNameLbl, "BOTTOMLEFT", 0, -3)
  addNameBox:SetPoint("TOPRIGHT", ui.addNameLbl, "BOTTOMRIGHT", 0, -3)
  addNameEdit:SetMaxLetters(48)
  ui.addNameBox = addNameBox
  ui.addNameEdit = addNameEdit

  ui.addNoteLbl = ns.Fonts:Ink(rightPane, "OVERLAY", "NormalSmall")
  ui.addNoteLbl:SetPoint("TOPLEFT", addNameBox, "BOTTOMLEFT", 0, -6)
  ui.addNoteLbl:SetPoint("TOPRIGHT", addNameBox, "BOTTOMRIGHT", 0, -6)
  ui.addNoteLbl:SetJustifyH("LEFT")

  local addNoteBox, addNoteEdit = makeEditBox(rightPane, 24, false)
  addNoteBox:SetPoint("TOPLEFT", ui.addNoteLbl, "BOTTOMLEFT", 0, -3)
  addNoteBox:SetPoint("TOPRIGHT", ui.addNoteLbl, "BOTTOMRIGHT", 0, -3)
  addNoteEdit:SetMaxLetters(ns.MAX_CONTACT_NOTE_LEN or 60)
  ui.addNoteBox = addNoteBox
  ui.addNoteEdit = addNoteEdit

  ui.addBtn = makeWoWButton(rightPane, 120, 24, ns.L("contactsAddBtn"), function() Panel:HandleAddContact() end)
  ui.addBtn:SetPoint("TOPLEFT", addNoteBox, "BOTTOMLEFT", 0, -7)
  ui.addBtn:SetPoint("TOPRIGHT", addNoteBox, "BOTTOMRIGHT", 0, -7)

  ui.addStatus = ns.Fonts:Ink(rightPane, "OVERLAY", "DisableSmall")
  ui.addStatus:SetPoint("TOPLEFT", ui.addBtn, "BOTTOMLEFT", 0, -5)
  ui.addStatus:SetPoint("TOPRIGHT", ui.addBtn, "BOTTOMRIGHT", 0, -5)
  ui.addStatus:SetJustifyH("LEFT")
  ui.addStatus:SetWordWrap(true)
  if type(ui.addStatus.SetMaxLines) == "function" then ui.addStatus:SetMaxLines(2) end

  addNameEdit:SetScript("OnTabPressed", function() addNoteEdit:SetFocus() end)
  addNoteEdit:SetScript("OnTabPressed", function() addNameEdit:SetFocus() end)
  addNameEdit:SetScript("OnEnterPressed", function() addNoteEdit:SetFocus() end)
  addNoteEdit:SetScript("OnEnterPressed", function() Panel:HandleAddContact() end)

  ui.selHead = makeSection(rightPane, ns.L("secContactsSelected"))
  ui.selHead:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, -172)
  ui.selHead:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, -172)

  ui.selEmpty = ns.Fonts:Ink(rightPane, "OVERLAY", "HighlightSmall")
  ui.selEmpty:SetPoint("TOPLEFT", ui.selHead, "BOTTOMLEFT", 0, -10)
  ui.selEmpty:SetPoint("TOPRIGHT", ui.selHead, "BOTTOMRIGHT", 0, -10)
  ui.selEmpty:SetWordWrap(true)

  local selWrap = CreateFrame("Frame", nil, rightPane)
  selWrap:SetPoint("TOPLEFT", ui.selHead, "BOTTOMLEFT", 0, -6)
  selWrap:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", 0, 0)
  ui.selWrap = selWrap

  ui.selName = setShadow(ns.Fonts:String(selWrap, "OVERLAY", "Normal"))
  ui.selName:SetPoint("TOPLEFT", 0, 0)
  ui.selName:SetPoint("TOPRIGHT", 0, 0)
  ui.selName:SetJustifyH("LEFT")
  ui.selName:SetWordWrap(false)
  if type(ui.selName.SetMaxLines) == "function" then ui.selName:SetMaxLines(1) end

  ui.selMeta = ns.Fonts:Ink(selWrap, "OVERLAY", "DisableSmall")
  ui.selMeta:SetPoint("TOPLEFT", ui.selName, "BOTTOMLEFT", 0, -2)
  ui.selMeta:SetPoint("TOPRIGHT", ui.selName, "BOTTOMRIGHT", 0, -2)
  ui.selMeta:SetJustifyH("LEFT")
  ui.selMeta:SetWordWrap(true)
  if type(ui.selMeta.SetMaxLines) == "function" then ui.selMeta:SetMaxLines(2) end

  ui.selNoteLbl = ns.Fonts:Ink(selWrap, "OVERLAY", "NormalSmall")
  ui.selNoteLbl:SetPoint("TOPLEFT", ui.selMeta, "BOTTOMLEFT", 0, -8)
  ui.selNoteLbl:SetPoint("TOPRIGHT", ui.selMeta, "BOTTOMRIGHT", 0, -8)
  ui.selNoteLbl:SetJustifyH("LEFT")

  local selNoteBox, selNoteEdit = makeEditBox(selWrap, 24, false)
  selNoteBox:SetPoint("TOPLEFT", ui.selNoteLbl, "BOTTOMLEFT", 0, -3)
  selNoteBox:SetPoint("TOPRIGHT", ui.selNoteLbl, "BOTTOMRIGHT", 0, -3)
  selNoteEdit:SetMaxLetters(ns.MAX_CONTACT_NOTE_LEN or 60)
  selNoteEdit:SetScript("OnEnterPressed", function() Panel:HandleSaveContactNote() end)
  ui.selNoteBox = selNoteBox
  ui.selNoteEdit = selNoteEdit

  ui.saveNoteBtn = makeWoWButton(selWrap, 108, 24, ns.L("contactsSaveNoteBtn"), function() Panel:HandleSaveContactNote() end)
  ui.saveNoteBtn:SetPoint("TOPLEFT", selNoteBox, "BOTTOMLEFT", 0, -8)

  ui.favToggleBtn = makeWoWButton(selWrap, 108, 24, ns.L("contactsFavBtn"), function()
    if Panel.contactsSelected then
      ns.ToggleFavoriteRecipient(Panel.contactsSelected)
      ns.Compat.PlaySound("click")
    end
  end)
  ui.favToggleBtn:SetPoint("TOPLEFT", ui.saveNoteBtn, "TOPRIGHT", 6, 0)

  ui.sendToBtn = makeWoWButton(selWrap, 108, 24, ns.L("contactsSendBtn"), function()
    if Panel.contactsSelected then
      Panel:OpenComposeWith(Panel.contactsSelected, "")
      ns.Compat.PlaySound("click")
    end
  end)
  ui.sendToBtn:SetPoint("TOPLEFT", ui.saveNoteBtn, "BOTTOMLEFT", 0, -6)

  ui.deleteBtn = makeWoWButton(selWrap, 108, 24, ns.L("contactsDeleteBtn"), function() Panel:HandleDeleteContact() end)
  ui.deleteBtn:SetPoint("TOPLEFT", ui.sendToBtn, "TOPRIGHT", 6, 0)

  ui.selHint = ns.Fonts:Ink(selWrap, "OVERLAY", "DisableSmall")
  ui.selHint:SetPoint("TOPLEFT", ui.sendToBtn, "BOTTOMLEFT", 0, -6)
  ui.selHint:SetPoint("TOPRIGHT", ui.deleteBtn, "BOTTOMRIGHT", 0, -6)
  ui.selHint:SetJustifyH("LEFT")
  ui.selHint:SetWordWrap(true)
end

local function buildSearchPanes(leftPane, rightPane)
  local ui = {}
  Panel.searchUI = ui

  -- LEFT: Cross-Source Realm Item Grid (Incoming Mail + Banks + Bags, Unified or Per-Character)
  leftPane:EnableMouseWheel(true)
  leftPane:SetScript("OnMouseWheel", function(_, delta)
    Panel.searchGridPage = math.max(1, (Panel.searchGridPage or 1) + ((delta or 0) > 0 and -1 or 1))
    Panel:Refresh()
  end)

  ui.head = makeSection(leftPane, ns.L("secRealmItems"))
  ui.head:SetPoint("TOPLEFT", 0, 0)
  ui.head:SetPoint("TOPRIGHT", 0, 0)

  local sBox, sEdit = makeSearchBox(leftPane, ns.L("globalSearchPh"), function(txt)
    Panel.searchQuery = txt
    Panel.searchGridPage = 1
    Panel.searchListPage = 1
    Panel:Refresh()
  end)
  sBox:SetHeight(22)
  sBox:SetPoint("TOPLEFT", ui.head, "BOTTOMLEFT", 0, -4)
  sBox:SetPoint("TOPRIGHT", ui.head, "BOTTOMRIGHT", 0, -4)
  ui.searchBox = sBox
  ui.searchEdit = sEdit

  local fBar = CreateFrame("Frame", nil, leftPane)
  fBar:SetPoint("TOPLEFT", sBox, "BOTTOMLEFT", 0, -4)
  fBar:SetPoint("TOPRIGHT", sBox, "BOTTOMRIGHT", 0, -4)
  fBar:SetHeight(19)
  ui.filterBar = fBar

  ui.chkUnify = ns.Compat.CreateMiniCheck(fBar, ns.L("chkUnifyChars"), function(on)
    Panel.searchUnifyChars = on
    Panel.searchGridPage = 1
    Panel.searchListPage = 1
    Panel:Refresh()
  end)
  ui.chkMail = ns.Compat.CreateMiniCheck(fBar, ns.L("chkSearchMail"), function(on)
    Panel.searchIncMail = on
    Panel.searchGridPage = 1
    Panel.searchListPage = 1
    Panel:Refresh()
  end, "mail")
  ui.chkBanks = ns.Compat.CreateMiniCheck(fBar, ns.L("chkSearchBanks"), function(on)
    Panel.searchIncBanks = on
    Panel.searchGridPage = 1
    Panel.searchListPage = 1
    Panel:Refresh()
  end, "bank")
  ui.chkBags = ns.Compat.CreateMiniCheck(fBar, ns.L("chkSearchBags"), function(on)
    Panel.searchIncBags = on
    Panel.searchGridPage = 1
    Panel.searchListPage = 1
    Panel:Refresh()
  end, "bag")
  ui.filterChecks = { ui.chkUnify, ui.chkMail, ui.chkBanks, ui.chkBags }
  if ns.Compat and ns.Compat.CreateSourceLegend then
    ui.sourceLegend = ns.Compat.CreateSourceLegend(fBar)
  end

  ui.slots = {}
  for i = 1, 64 do
    local okS, s = pcall(CreateFrame, "Button", nil, leftPane, "BackdropTemplate")
    if not okS or type(s) ~= "table" then s = CreateFrame("Button", nil, leftPane) end
    s:SetSize(40, 40)
    if type(s.SetBackdrop) == "function" then
      s:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
      s:SetBackdropColor(unpack(COLOR.slotBg))
      s:SetBackdropBorderColor(unpack(COLOR.slotBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(s, "slotBg", "slotBd", { onlyBg = true })
      end
    end
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", 2, -2)
    s.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.count = setShadow(ns.Fonts:String(s, "OVERLAY", "Number"))
    s.count:SetPoint("BOTTOMRIGHT", -3, 2)
    ns.Compat.AttachSourceBadges(s)
    if ns.Requests and ns.Requests.AttachBadge then ns.Requests:AttachBadge(s, "realm") end
    if type(s.RegisterForClicks) == "function" then s:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    s:SetScript("OnClick", function(selfBtn, mouseBtn)
      if mouseBtn == "RightButton" or (ns.Compat.IsGamepadMode() and mouseBtn == "LeftButton") then
        if selfBtn.pmEntry and Panel.reqUI then
          Panel:CloseActivePopup()
          Panel.reqUI:OpenRealmItemMenu(selfBtn.pmEntry, selfBtn)
          ns.Compat.PlaySound("click")
        end
        return
      end
      if selfBtn.pmLink and IsShiftKeyDown() and not ns.Compat.IsGamepadMode() and type(ChatEdit_InsertLink) == "function" then
        pcall(ChatEdit_InsertLink, selfBtn.pmLink)
      end
    end)
    s:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    s:SetScript("OnEnter", function(selfBtn)
      if GameTooltip and (selfBtn.pmLink or selfBtn.pmEntry) then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        if selfBtn.pmLink then
          pcall(GameTooltip.SetHyperlink, GameTooltip, selfBtn.pmLink)
        elseif selfBtn.pmEntry and selfBtn.pmEntry.name then
          GameTooltip:SetText(selfBtn.pmEntry.name, 1, 1, 1)
        end
        ns.Compat.AddSourceTooltipLines(GameTooltip, selfBtn.pmEntry)
        GameTooltip:Show()
      end
    end)
    s:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    s.pmHover = attachSlotHover(s)
    ui.slots[i] = s
  end

  local gpager = CreateFrame("Frame", nil, leftPane)
  gpager:SetHeight(24)
  gpager:SetPoint("BOTTOMLEFT", 0, 0)
  gpager:SetPoint("BOTTOMRIGHT", 0, 0)
  gpager.prevBtn = makeWoWButton(gpager, 76, 22, ns.L("btnPrev"), function()
    Panel.searchGridPage = math.max(1, (Panel.searchGridPage or 1) - 1)
    Panel:Refresh()
  end)
  gpager.prevBtn:SetPoint("LEFT", 0, 0)
  gpager.nextBtn = makeWoWButton(gpager, 76, 22, ns.L("btnNext"), function()
    Panel.searchGridPage = (Panel.searchGridPage or 1) + 1
    Panel:Refresh()
  end)
  gpager.nextBtn:SetPoint("RIGHT", 0, 0)
  gpager.label = ns.Fonts:Ink(gpager, "OVERLAY", "NormalSmall")
  gpager.label:SetPoint("CENTER", 0, 0)
  ui.pager = gpager

  -- RIGHT: Matching Results Breakdown List
  rightPane:EnableMouseWheel(true)
  rightPane:SetScript("OnMouseWheel", function(_, delta)
    Panel.searchListPage = math.max(1, (Panel.searchListPage or 1) + ((delta or 0) > 0 and -1 or 1))
    Panel:Refresh()
  end)
  rightPane.head = makeSection(rightPane, ns.L("secGlobalSearchAll"))
  rightPane.head:SetPoint("TOPLEFT", 0, 0)
  rightPane.head:SetPoint("TOPRIGHT", 0, 0)

  rightPane.rows = {}
  for i = 1, SEARCH_RESULTS_PER_PAGE do
    local r = makeSolidRow(rightPane, 38, 26, "Interface\\Icons\\INV_Misc_QuestionMark", nil, function(selfBtn, mouseBtn)
      if mouseBtn == "RightButton" or (ns.Compat.IsGamepadMode() and mouseBtn == "LeftButton") then
        if selfBtn.pmEntry and Panel.reqUI then
          Panel:CloseActivePopup()
          Panel.reqUI:OpenRealmItemMenu(selfBtn.pmEntry, selfBtn)
          ns.Compat.PlaySound("click")
        end
        return
      end
      if selfBtn.pmLink and IsShiftKeyDown() and not ns.Compat.IsGamepadMode() and type(ChatEdit_InsertLink) == "function" then
        pcall(ChatEdit_InsertLink, selfBtn.pmLink)
      end
    end)
    if type(r.RegisterForClicks) == "function" then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    ns.Compat.AttachSourceBadges(r.slot)
    if ns.Requests and ns.Requests.AttachBadge then ns.Requests:AttachBadge(r.slot, "mini") end
    r:SetPoint("TOPLEFT", rightPane.head, "BOTTOMLEFT", 0, -(6 + (i - 1) * 42))
    r:SetPoint("TOPRIGHT", rightPane.head, "BOTTOMRIGHT", 0, -(6 + (i - 1) * 42))
    r:HookScript("OnEnter", function(selfBtn)
      if GameTooltip and (selfBtn.pmLink or selfBtn.pmEntry) then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        if selfBtn.pmLink then
          pcall(GameTooltip.SetHyperlink, GameTooltip, selfBtn.pmLink)
        elseif selfBtn.pmEntry and selfBtn.pmEntry.name then
          GameTooltip:SetText(selfBtn.pmEntry.name, 1, 1, 1)
        end
        ns.Compat.AddSourceTooltipLines(GameTooltip, selfBtn.pmEntry)
        GameTooltip:Show()
      end
    end)
    r:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rightPane.rows[i] = r
  end

  rightPane.hintText = ns.Fonts:Ink(rightPane, "OVERLAY", "HighlightSmall")
  rightPane.hintText:SetPoint("TOPLEFT", rightPane.head, "BOTTOMLEFT", 4, -14)
  rightPane.hintText:SetPoint("TOPRIGHT", rightPane.head, "BOTTOMRIGHT", -4, -14)
  rightPane.hintText:SetWordWrap(true)

  local spager = CreateFrame("Frame", nil, rightPane)
  spager:SetHeight(24)
  spager:SetPoint("BOTTOMLEFT", 0, 0)
  spager:SetPoint("BOTTOMRIGHT", 0, 0)
  spager.prevBtn = ns.Compat.CreateArrowButton(spager, "left", 24, function()
    Panel.searchListPage = math.max(1, (Panel.searchListPage or 1) - 1)
    Panel:Refresh()
  end)
  spager.prevBtn:SetPoint("LEFT", 2, 0)
  spager.prevBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  spager.nextBtn = ns.Compat.CreateArrowButton(spager, "right", 24, function()
    Panel.searchListPage = (Panel.searchListPage or 1) + 1
    Panel:Refresh()
  end)
  spager.nextBtn:SetPoint("RIGHT", -2, 0)
  spager.nextBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  spager.label = ns.Fonts:Ink(spager, "OVERLAY", "NormalSmall")
  spager.label:SetPoint("CENTER", 0, 0)
  rightPane.pager = spager
end

function Panel:LayoutPanes()
  if not self.inboxHero then return end
  local tab = self.activeTab or "inbox"
  self._lastLayoutTab = tab

  if tab == "inbox" then
    -- 1. Bottom Quick Collect strip: 5 equal labeled buttons above the status tray
    if self.topBar and self.topBar.tiles then
      local tbW = posDim(self.topBar:GetWidth(), WIN_WIDTH - 20)
      local padX = 4
      local gap = 4
      local n = #self.topBar.tiles
      local avail = math.max(200, tbW - padX * 2 - gap * (n - 1))
      local pW = math.floor(avail / n)
      local pRem = avail - pW * n
      for i, t in ipairs(self.topBar.tiles) do
        t:ClearAllPoints()
        t:SetSize(pW + (i == n and pRem or 0), 36)
        t:SetPoint("LEFT", self.topBar, "LEFT", padX + (i - 1) * (pW + gap), 0)
      end
    end

    -- 2. Inbox list (100% width when Reader closed, 44% left split-pane + 1px divider + 55% Reader on right when open)
    local readerOpen = (ns.Reader and ns.Reader:IsOpen()) == true
    if self.inboxListBox then
      self.inboxListBox:ClearAllPoints()
      if readerOpen then
        local hw = posDim(self.inboxHero:GetWidth(), WIN_WIDTH - 34)
        local leftW = math.floor(hw * 0.44)
        self.inboxListBox:SetPoint("TOPLEFT", self.inboxHero, "TOPLEFT", 0, 0)
        self.inboxListBox:SetPoint("BOTTOMLEFT", self.inboxHero, "BOTTOMLEFT", 0, 0)
        self.inboxListBox:SetWidth(leftW)
        if self.inboxDivider then
          self.inboxDivider:ClearAllPoints()
          self.inboxDivider:SetPoint("TOP", self.inboxHero, "TOPLEFT", leftW + 5, -2)
          self.inboxDivider:SetPoint("BOTTOM", self.inboxHero, "BOTTOMLEFT", leftW + 5, 2)
          self.inboxDivider:Show()
        end
        if ns.Reader and ns.Reader.frame then
          ns.Reader.frame:ClearAllPoints()
          ns.Reader.frame:SetPoint("TOPLEFT", self.inboxHero, "TOPLEFT", leftW + 11, 0)
          ns.Reader.frame:SetPoint("BOTTOMRIGHT", self.inboxHero, "BOTTOMRIGHT", 0, 0)
        end
      else
        self.inboxListBox:SetAllPoints(self.inboxHero)
        if self.inboxDivider then self.inboxDivider:Hide() end
      end
      self.inboxListBox:Show()
    end

    -- 3. Inbox rows: 6 evenly spaced mail rows below the summaryPill and above the 24px pager
    local hh = posDim(self.inboxHero:GetHeight(), WIN_HEIGHT - 64 - 94 - 14)
    local listAvail = math.max(200, hh - 16 - 3 - 20 - 4 - 28)
    local mGap = 4
    local mRowH = math.max(36, math.floor((listAvail - mGap * (MAILS_PER_PAGE - 1)) / MAILS_PER_PAGE))
    local rowAnchor = self.inboxListBox.summaryPill or self.inboxListBox.head
    for i = 1, MAILS_PER_PAGE do
      local r = self.inboxListBox.rows[i]
      r:ClearAllPoints()
      r:SetHeight(mRowH)
      r:SetPoint("TOPLEFT", rowAnchor, "BOTTOMLEFT", 0, -(4 + (i - 1) * (mRowH + mGap)))
      r:SetPoint("TOPRIGHT", rowAnchor, "BOTTOMRIGHT", 0, -(4 + (i - 1) * (mRowH + mGap)))
    end
    return
  end

  if tab == "send" then
    -- 3. Send Left: Contact Filter Chips + 6x2 PERFECTLY SQUARE (1:1) Attachment slots evenly centered across lw
    local lw = posDim(self.sendLeft and self.sendLeft:GetWidth(), WIN_WIDTH - 20 - RIGHT_PANE_W - 10 - 14)
    local lh = posDim(self.sendLeft and self.sendLeft:GetHeight(), WIN_HEIGHT - 64 - 44 - 14)
    local ui = self.sendUI
    if ui and ui.toFilterChips and #ui.toFilterChips > 0 and ui.toFilterBar then
      local barW = math.max(120, lw - 60)
      local cGap = 4
      local cCount = #ui.toFilterChips
      local cW = math.floor((barW - cGap * (cCount - 1)) / cCount)
      local cRem = barW - (cW * cCount + cGap * (cCount - 1))
      for i, chip in ipairs(ui.toFilterChips) do
        chip:ClearAllPoints()
        chip:SetSize(cW + (i == cCount and cRem or 0), 19)
        chip:SetPoint("TOPLEFT", ui.toFilterBar, "TOPLEFT", (i - 1) * (cW + cGap), 0)
      end
    end
    if ui and ui.attSlots then
      local availH = math.max(96, lh - 172 - 44)
      local gapY = 8
      local maxByH = math.floor((availH - gapY) / 2)
      local maxByW = math.floor((lw - 5 * 8) / 6)
      local slotSz = math.max(36, math.min(50, maxByH, maxByW))
      local gapX = math.max(6, math.floor((lw - slotSz * 6) / 5))
      local totalW = slotSz * 6 + gapX * 5
      local startX = math.max(0, math.floor((lw - totalW) / 2))
      for i = 1, 12 do
        local col = (i - 1) % 6
        local row = math.floor((i - 1) / 6)
        local s = ui.attSlots[i]
        s:ClearAllPoints()
        s:SetSize(slotSz, slotSz)
        s:SetPoint("TOPLEFT", ui.attHead, "BOTTOMLEFT", startX + col * (slotSz + gapX), -(8 + row * (slotSz + gapY)))
      end
    end

    -- 4. Send Right: single-row 4-icon Quick Attach -> Profession 3x3 icon tiles + Banner -> Quick Gold
    local rw = posDim(self.sendRight and self.sendRight:GetWidth(), RIGHT_PANE_W - 14)
    local sr = self.sendRight

    sr.attachHead:ClearAllPoints()
    sr.attachHead:SetPoint("TOPLEFT", sr, "TOPLEFT", 0, 0)
    sr.attachHead:SetPoint("TOPRIGHT", sr, "TOPRIGHT", 0, 0)

    local aGapX = 2
    local maxCols = 10
    local aCount = math.max(1, tonumber(sr.attachCount) or 4)
    local aW = math.max(22, math.min(26, math.floor((rw - aGapX * (maxCols - 1)) / maxCols)))
    local ruleIdx = 0
    for i, b in ipairs(sr.attachBtns) do
      if i <= aCount then
        b:ClearAllPoints()
        b:SetSize(aW, 26)
        if b.pmRule and b.pmRule.kind == "clear" then
          b:SetPoint("TOPRIGHT", sr.attachHead, "BOTTOMRIGHT", 0, -4)
        else
          ruleIdx = ruleIdx + 1
          b:SetPoint("TOPLEFT", sr.attachHead, "BOTTOMLEFT", (ruleIdx - 1) * (aW + aGapX), -4)
        end
      end
    end

    local profTopY = -(16 + 4 + 26 + 8)
    sr.profHead:ClearAllPoints()
    sr.profHead:SetPoint("TOPLEFT", sr, "TOPLEFT", 0, profTopY)
    sr.profHead:SetPoint("TOPRIGHT", sr, "TOPRIGHT", 0, profTopY)

    local pCols = 5
    local pRows = math.max(1, math.ceil(#sr.profTiles / pCols))
    local pGap = 4
    local pW = math.floor((rw - pGap * (pCols - 1)) / pCols)
    local pRem = rw - (pW * pCols + pGap * (pCols - 1))
    local pH = 34
    for i, tile in ipairs(sr.profTiles) do
      local col = (i - 1) % pCols
      local row = math.floor((i - 1) / pCols)
      tile:ClearAllPoints()
      tile:SetSize(pW + (col == (pCols - 1) and pRem or 0), pH)
      tile:SetPoint("TOPLEFT", sr.profHead, "BOTTOMLEFT", col * (pW + pGap), -(4 + row * (pH + pGap)))
    end

    sr.profBanner:ClearAllPoints()
    sr.profBanner:SetPoint("TOPLEFT", sr.profHead, "BOTTOMLEFT", 0, -(4 + pH * pRows + pGap * (pRows - 1) + 6))
    sr.profBanner:SetPoint("TOPRIGHT", sr.profHead, "BOTTOMRIGHT", 0, -(4 + pH * pRows + pGap * (pRows - 1) + 6))

    if sr.sendReqBtn then
      sr.sendReqBtn:ClearAllPoints()
      sr.sendReqBtn:SetPoint("TOPLEFT", sr.profBanner, "BOTTOMLEFT", 0, -8)
      sr.sendReqBtn:SetPoint("TOPRIGHT", sr.profBanner, "BOTTOMRIGHT", 0, -8)
    end

    local gCount = #sr.goldBtns
    local gGap = 4
    local qW = math.floor((rw - gGap * (gCount - 1)) / gCount)
    local qRem = rw - (qW * gCount + gGap * (gCount - 1))
    for i, b in ipairs(sr.goldBtns) do
      b:ClearAllPoints()
      b:SetSize(qW + (i == gCount and qRem or 0), 25)
      b:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", (i - 1) * (qW + gGap), 0)
    end
    if sr.goldBox and sr.silverBox and sr.copperBox then
      local cW = 54
      local sW = 54
      local gW = math.max(70, rw - sW - cW - 8)
      sr.goldBox:ClearAllPoints()
      sr.goldBox:SetSize(gW, 24)
      sr.goldBox:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", 0, 29)
      sr.silverBox:ClearAllPoints()
      sr.silverBox:SetSize(sW, 24)
      sr.silverBox:SetPoint("LEFT", sr.goldBox, "RIGHT", 4, 0)
      sr.copperBox:ClearAllPoints()
      sr.copperBox:SetSize(cW, 24)
      sr.copperBox:SetPoint("LEFT", sr.silverBox, "RIGHT", 4, 0)
    end
    sr.goldHead:ClearAllPoints()
    sr.goldHead:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", 0, 56)
    sr.goldHead:SetPoint("BOTTOMRIGHT", sr, "BOTTOMRIGHT", 0, 56)
    return
  end

  -- 5. Contacts Left: filter pills + 8 contact rows above the 24px pager; Right: paired buttons
  if tab == "contacts" and self.contactsUI and self.contactsLeft and self.contactsRight then
    local ui = self.contactsUI
    local clw = tonumber(self.contactsLeft:GetWidth()) or 0
    if clw < 100 then clw = WIN_WIDTH - 20 - CONTACTS_RIGHT_W - 10 - 14 end
    local fGap = 4
    local fCount = #ui.filterBtns
    local fW = math.floor((clw - fGap * (fCount - 1)) / fCount)
    local fRem = clw - (fW * fCount + fGap * (fCount - 1))
    for i, b in ipairs(ui.filterBtns) do
      b:ClearAllPoints()
      b:SetSize(fW + (i == fCount and fRem or 0), 20)
      b:SetPoint("TOPLEFT", ui.filterBar, "TOPLEFT", (i - 1) * (fW + fGap), 0)
    end
    local clh = tonumber(self.contactsLeft:GetHeight()) or 0
    if clh < 100 then clh = 390 end
    local listAvail = math.max(220, clh - 71 - 28)
    local cGap = 4
    local cRowH = math.max(28, math.min(34, math.floor((listAvail - cGap * (CONTACTS_PER_PAGE - 1)) / CONTACTS_PER_PAGE)))
    for i, r in ipairs(ui.rows) do
      r:ClearAllPoints()
      r:SetHeight(cRowH)
      r:SetPoint("TOPLEFT", ui.filterBar, "BOTTOMLEFT", 0, -(5 + (i - 1) * (cRowH + cGap)))
      r:SetPoint("TOPRIGHT", ui.filterBar, "BOTTOMRIGHT", 0, -(5 + (i - 1) * (cRowH + cGap)))
    end
    local crw = tonumber(self.contactsRight:GetWidth()) or 0
    if crw < 100 then crw = CONTACTS_RIGHT_W - 14 end
    local btnW = math.max(80, math.floor((crw - 6) / 2))
    ui.saveNoteBtn:SetWidth(btnW)
    ui.favToggleBtn:SetWidth(crw - 6 - btnW)
    ui.sendToBtn:SetWidth(btnW)
    ui.deleteBtn:SetWidth(crw - 6 - btnW)
    return
  end

  -- 6. Global Search Left: responsive item grid below filter checkboxes (cached layout signature!)
  if self.activeTab == "search" and self.searchUI and self.searchLeft then
    local slw = WIN_WIDTH - 20 - SEARCH_RIGHT_W - 10 - 14
    local fbH = layoutFilterChecks(self.searchUI.filterBar, self.searchUI.filterChecks, slw, self.searchUI.sourceLegend)
    local searchSig = string.format("%d:%d:%d", WIN_WIDTH, WIN_HEIGHT, fbH)
    if self._lastSearchLayoutSig ~= searchSig then
      self._lastSearchLayoutSig = searchSig
      local topGridY = 16 + 4 + 22 + 4 + fbH + 6
      local sGap = 4
      local sCols = math.max(6, math.min(10, math.floor((slw + sGap) / (38 + sGap))))
      local sSlot = math.max(28, math.min(42, math.floor((slw - sGap * (sCols - 1)) / sCols)))
      local totalW = sSlot * sCols + sGap * (sCols - 1)
      local startX = math.max(0, math.floor((slw - totalW) / 2))
      local availH = math.max(120, WIN_HEIGHT - 125 - 14 - topGridY - 28)
      local sRows = math.max(3, math.min(8, math.floor((availH + sGap) / (sSlot + sGap))))
      local perPage = math.min(#self.searchUI.slots, sCols * sRows)
      self.searchSlotsPerPage = perPage
      for i, s in ipairs(self.searchUI.slots) do
        if i <= perPage then
          local col = (i - 1) % sCols
          local row = math.floor((i - 1) / sCols)
          s:ClearAllPoints()
          s:SetSize(sSlot, sSlot)
          s:SetPoint("TOPLEFT", self.searchLeft, "TOPLEFT", startX + col * (sSlot + sGap), -(topGridY + row * (sSlot + sGap)))
        else
          s:Hide()
        end
      end
    end
  end
end

------------------------------------------------------------------------
-- Window Construction
------------------------------------------------------------------------

function Panel:Create()
  if self.frame then return self.frame end
  if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end

  local okTpl, f = pcall(CreateFrame, "Frame", "PadMailPanel", UIParent, "ButtonFrameTemplate")
  local nativeChrome = okTpl and type(f) == "table"
  if not nativeChrome then
    local okBg, fb = pcall(CreateFrame, "Frame", "PadMailPanel", UIParent, "BackdropTemplate")
    f = (okBg and type(fb) == "table") and fb or CreateFrame("Frame", "PadMailPanel", UIParent)
    if type(f.SetBackdrop) == "function" then
      f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
      })
      f:SetBackdropColor(0.11, 0.09, 0.07, 0.98)
      f:SetBackdropBorderColor(0.60, 0.48, 0.28, 1)
    end
    f.CloseButton = ns.Compat.CreateCloseButton(f, nil, function() Panel:CloseMailbox() end)
    f.CloseButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    f.CloseButton.pmSkipPad = true
  else
    if type(ButtonFrameTemplate_ShowPortrait) == "function" then pcall(ButtonFrameTemplate_ShowPortrait, f) end
    if type(ButtonFrameTemplate_HideButtonBar) == "function" then pcall(ButtonFrameTemplate_HideButtonBar, f) end
    if type(f.Inset) == "table" then f.Inset:Hide() end
    if type(f.SetPortraitToAsset) == "function" then
      pcall(f.SetPortraitToAsset, f, "Interface\\Icons\\INV_Letter_15")
    else
      local portrait = (type(f.PortraitContainer) == "table" and f.PortraitContainer.portrait) or f.portrait
      if type(portrait) == "table" then
        if type(SetPortraitToTexture) == "function" then
          pcall(SetPortraitToTexture, portrait, "Interface\\Icons\\INV_Letter_15")
        elseif type(portrait.SetTexture) == "function" then
          portrait:SetTexture("Interface\\Icons\\INV_Letter_15")
        end
      end
    end
    if type(f.CloseButton) ~= "table" then
      f.CloseButton = ns.Compat.CreateCloseButton(f, nil, function() Panel:CloseMailbox() end)
      f.CloseButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
    else
      f.CloseButton:SetScript("OnClick", function() Panel:CloseMailbox() end)
    end
    f.CloseButton.pmSkipPad = true
  end

  f:SetSize(WIN_WIDTH, WIN_HEIGHT)
  f:SetFrameStrata("MEDIUM")
  f:SetFrameLevel(10)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(selfFrame)
    Panel:CloseActivePopup()
    if type(selfFrame.StartMoving) == "function" then selfFrame:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(selfFrame)
    if type(selfFrame.StopMovingOrSizing) == "function" then selfFrame:StopMovingOrSizing() end
    Panel:SavePosition()
  end)
  f:Hide()
  self.frame = f
  if ns.Compat and ns.Compat.RegisterThemedWindow then ns.Compat.RegisterThemedWindow(f) end

  -- Softly rounded golden active border in Gamepad Mode
  local okGlow, glow = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okGlow or type(glow) ~= "table" then glow = CreateFrame("Frame", nil, f) end
  glow:SetPoint("TOPLEFT", f, "TOPLEFT", -4, 4)
  glow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 4, -4)
  glow:SetFrameLevel((f:GetFrameLevel() or 45) + 12)
  glow:EnableMouse(false)
  if type(glow.SetBackdrop) == "function" then
    glow:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
    glow:SetBackdropBorderColor(0.96, 0.80, 0.28, 0.92)
  end
  self.focusGlow = glow

  -- Bottom labeled Quick Collect action bar (Inbox tab, directly above the unified status tray)
  local okTop, topBar = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okTop or type(topBar) ~= "table" then topBar = CreateFrame("Frame", nil, f) end
  topBar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 44)
  topBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 44)
  topBar:SetHeight(44)
  if type(topBar.SetBackdrop) == "function" then
    topBar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    topBar:SetBackdropColor(unpack(COLOR.barBg))
    topBar:SetBackdropBorderColor(unpack(COLOR.barBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(topBar, "barBg", "barBd")
    end
  end
  self.topBar = topBar

  local function makeInner(outer, hidden)
    local c = CreateFrame("Frame", nil, outer)
    c:SetPoint("TOPLEFT", 7, -7)
    c:SetPoint("BOTTOMRIGHT", -7, 7)
    local nsLvl = (type(outer.NineSlice) == "table" and type(outer.NineSlice.GetFrameLevel) == "function")
      and (outer.NineSlice:GetFrameLevel() or 12) or 0
    c:SetFrameLevel(math.max((outer:GetFrameLevel() or 11) + 2, nsLvl + 1))
    if type(c.SetClipsChildren) == "function" then c:SetClipsChildren(true) end
    if hidden then c:Hide() end
    return c
  end

  -- Full-width hero parchment pane (Inbox, above the bottom Quick Collect bar) + Dual parchment panes (Send / Settings)
  local heroOuter = makeParchmentPane(f)
  heroOuter:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -64)
  heroOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 94)
  self.heroOuter = heroOuter

  local inboxHero = makeInner(heroOuter, false)
  self.inboxHero = inboxHero

  local leftOuter = makeParchmentPane(f)
  leftOuter:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -64)
  leftOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(10 + RIGHT_PANE_W + 10), 44)
  leftOuter:Hide()
  self.leftOuter = leftOuter

  local rightOuter = makeParchmentPane(f)
  rightOuter:SetPoint("TOPLEFT", leftOuter, "TOPRIGHT", 10, 0)
  rightOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 44)
  rightOuter:Hide()
  self.rightOuter = rightOuter

  local sendLeft = makeInner(leftOuter, true)
  self.sendLeft = sendLeft

  local sendRight = makeInner(rightOuter, true)
  self.sendRight = sendRight

  local contactsLeft = makeInner(leftOuter, true)
  self.contactsLeft = contactsLeft

  local contactsRight = makeInner(rightOuter, true)
  self.contactsRight = contactsRight

  local searchLeft = makeInner(leftOuter, true)
  self.searchLeft = searchLeft

  local searchRight = makeInner(rightOuter, true)
  self.searchRight = searchRight

  local settingsLeft = makeInner(leftOuter, true)
  self.settingsLeft = settingsLeft

  local settingsRight = makeInner(rightOuter, true)
  self.settingsRight = settingsRight

  buildInboxPanes(inboxHero, topBar)
  buildSendPanes(sendLeft, sendRight)
  buildContactsPanes(contactsLeft, contactsRight)
  buildSearchPanes(searchLeft, searchRight)
  if ns.Settings and ns.Settings.BuildView then
    self.settingsView = ns.Settings:BuildView(settingsLeft, settingsRight, f)
  end
  if ns.Requests and ns.Requests.CreatePopupController then
    self.reqUI = ns.Requests:CreatePopupController({
      host = f,
      prefix = "pm",
      color = COLOR,
      onChanged = function() Panel:RequestRefresh() end,
    })
    if self.reqUI and self.reqUI.frame and type(self.reqUI.frame.HookScript) == "function" then
      self.reqUI.frame:HookScript("OnShow", function()
        Panel._hoveredSlot = nil
        Panel:SetActionCursor(nil)
        Panel:UpdatePromptBar()
      end)
      self.reqUI.frame:HookScript("OnHide", function()
        Panel:UpdatePromptBar()
      end)
    end
  end

  -- Unified Bottom Stats + Status + Progress Bar
  local okTray, tray = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okTray or type(tray) ~= "table" then tray = CreateFrame("Frame", nil, f) end
  tray:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
  tray:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
  tray:SetHeight(30)
  if type(tray.SetBackdrop) == "function" then
    tray:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tray:SetBackdropColor(unpack(COLOR.barBg))
    tray:SetBackdropBorderColor(unpack(COLOR.barBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(tray, "barBg", "barBd")
    end
  end
  self.tray = tray

  tray.blizzBtn = makeWoWButton(tray, 32, 22, "", function()
    Panel:SwitchToBlizzardUI()
  end)
  tray.blizzBtn:SetPoint("RIGHT", -5, 0)

  tray.bagsBtn = makeWoWButton(tray, 32, 22, "", function()
    Panel:HandleBagsClick()
  end)
  tray.bagsBtn:SetPoint("RIGHT", tray.blizzBtn, "LEFT", -4, 0)

  tray.reqBtn = makeWoWButton(tray, 46, 22, "", function(selfBtn)
    if Panel.reqUI then
      Panel:CloseActivePopup()
      Panel.reqUI:OpenManager(selfBtn)
      ns.Compat.PlaySound("click")
    end
  end)
  do
    local rfs = tray.reqBtn.GetFontString and tray.reqBtn:GetFontString()
    if rfs then
      rfs:SetWordWrap(false)
      if type(rfs.SetMaxLines) == "function" then rfs:SetMaxLines(1) end
    end
  end
  tray.reqBtn:SetPoint("RIGHT", tray.bagsBtn, "LEFT", -4, 0)
  tray.reqBtn:HookScript("OnEnter", function(selfBtn)
    if selfBtn.pmTip then
      Panel.hoverTip = selfBtn.pmTip
      Panel:UpdateTrayText()
    end
    if GameTooltip and not ns.Compat.IsGamepadMode() and selfBtn.pmTip then
      GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
      GameTooltip:SetText(ns.L("reqMgrTitle"), 1, 0.85, 0.30)
      GameTooltip:AddLine(selfBtn.pmTip, 0.92, 0.90, 0.82, true)
      GameTooltip:Show()
    end
  end)
  tray.reqBtn:HookScript("OnLeave", function(selfBtn)
    if Panel.hoverTip == selfBtn.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
    if GameTooltip then GameTooltip:Hide() end
  end)
  tray.reqBtn:Hide()

  tray.resetBtn = makeWoWButton(tray, 96, 22, ns.L("btnReset"), function()
    if ns.Settings and ns.Settings.HandleResetClick then
      ns.Settings:HandleResetClick()
    end
  end)
  tray.resetBtn:SetPoint("RIGHT", tray.bagsBtn, "LEFT", -6, 0)
  tray.resetBtn:Hide()

  tray.statsLeft = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  tray.statsLeft:SetPoint("LEFT", 10, 0)
  tray.statsLeft:SetJustifyH("LEFT")
  tray.statsLeft:SetWordWrap(false)
  if type(tray.statsLeft.SetMaxLines) == "function" then tray.statsLeft:SetMaxLines(1) end

  tray.statsRight = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  tray.statsRight:SetPoint("RIGHT", tray.bagsBtn, "LEFT", -10, 0)
  tray.statsRight:SetJustifyH("RIGHT")
  tray.statsRight:SetWordWrap(false)
  if type(tray.statsRight.SetMaxLines) == "function" then tray.statsRight:SetMaxLines(1) end

  tray.status = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  tray.status:SetPoint("LEFT", tray.statsLeft, "RIGHT", 12, 0)
  tray.status:SetPoint("RIGHT", tray.statsRight, "LEFT", -12, 0)
  tray.status:SetJustifyH("CENTER")
  tray.status:SetWordWrap(false)
  if type(tray.status.SetMaxLines) == "function" then tray.status:SetMaxLines(1) end

  local bar = CreateFrame("StatusBar", nil, tray)
  bar:SetPoint("TOPLEFT", 4, -4)
  bar:SetPoint("BOTTOMRIGHT", -82, 4)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetStatusBarColor(0.86, 0.66, 0.14, 0.96)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  bar.bg:SetColorTexture(unpack(COLOR.pillBg))
  if ns.Compat and ns.Compat.RegisterThemedCallback then
    ns.Compat.RegisterThemedCallback(function()
      if type(bar.bg.SetColorTexture) == "function" then
        bar.bg:SetColorTexture(unpack(COLOR.pillBg))
      end
    end)
  end
  bar.text = setShadow(ns.Fonts:String(bar, "OVERLAY", "HighlightSmall"))
  bar.text:SetPoint("CENTER", 0, 0)
  bar:Hide()
  tray.bar = bar

  tray.stopBtn = makeWoWButton(tray, 72, 22, ns.L("actStop"), function() ns.Engine:Stop(true) end)
  tray.stopBtn:SetPoint("RIGHT", -5, 0)
  tray.stopBtn:Hide()

  -- Baganator-style Left Side Icon Tabs (Inbox | Send Mail | Contacts | Global Search | Settings)
  self.tabInbox = makeSideTab(f, "Interface\\Icons\\INV_Letter_15", "tabInbox", function() Panel:SelectTab("inbox") end)
  self.tabSend = makeSideTab(f, "Interface\\Icons\\INV_Letter_17", "tabSend", function() Panel:SelectTab("send") end)
  self.tabContacts = makeSideTab(f, "Interface\\Icons\\INV_Misc_GroupLooking", "tabContacts", function() Panel:SelectTab("contacts") end)
  self.tabSearch = makeSideTab(f, "Interface\\Icons\\INV_Misc_Spyglass_03", "tabSearch", function() Panel:SelectTab("search") end)
  self.tabSettings = makeSideTab(f, "Interface\\Icons\\Trade_Engineering", "tabSettings", function() Panel:SelectTab("settings") end)

  local lbGlyph = setShadow(ns.Fonts:String(f, "OVERLAY", "Normal"))
  lbGlyph:SetPoint("BOTTOM", self.tabInbox, "TOP", 0, 4)
  self.lbGlyph = lbGlyph

  local rbGlyph = setShadow(ns.Fonts:String(f, "OVERLAY", "Normal"))
  rbGlyph:SetPoint("TOP", self.tabSettings, "BOTTOM", 0, -4)
  self.rbGlyph = rbGlyph

  -- Unified 36px floating gamepad prompt bar docked flush beneath the window
  local okPrompt, prompt = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okPrompt or type(prompt) ~= "table" then prompt = CreateFrame("Frame", nil, f) end
  prompt:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -6)
  prompt:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -6)
  prompt:SetHeight(36)
  if type(prompt.SetBackdrop) == "function" then
    prompt:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    prompt:SetBackdropColor(unpack(COLOR.barBg))
    prompt:SetBackdropBorderColor(unpack(COLOR.barBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(prompt, "barBg", "barBd")
    end
  end
  prompt.text = setShadow(ns.Fonts:String(prompt, "OVERLAY", "Highlight"))
  prompt.text:SetPoint("CENTER", 0, 0)
  self.promptBar = prompt

  -- Never call EnableKeyboard(true) on PadMailPanel: Blizzard's native Escape handling closes
  -- MailFrame cleanly (triggering OnMailClosed) and WASD / action keys are never blocked in combat.

  f:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    if Panel.bagFocus then Panel:SetBagFocus(false) end
  end)

  -- Auto-hide watchdog + Secure Pad Bridge sync (reclaims after Blizzard InputBindingManager & yields to OSK)
  local watchAcc = 0
  local syncAcc = 0
  local padCursorX, padCursorY = nil, nil
  f:SetScript("OnUpdate", function(_, elapsed)
    local dt = elapsed or 0
    watchAcc = watchAcc + dt
    syncAcc = syncAcc + dt
    if watchAcc < 0.25 then return end
    watchAcc = 0
    local mail = _G.MailFrame
    if not ns.mailOpen or (type(mail) == "table" and not mail:IsShown()) then
      Panel:OnMailClosed()
      return
    end
    local padNow = ns.Compat.IsGamepadMode()
    if padNow and not (type(C_InputInterfaceStyle) == "table" and type(C_InputInterfaceStyle.GetCurrentStyle) == "function") then
      local gpCur = type(IsGamePadCursorControlEnabled) == "function" and IsGamePadCursorControlEnabled()
      local gpFree = type(IsGamePadFreelookEnabled) == "function" and IsGamePadFreelookEnabled()
      if not gpCur and not gpFree and type(GetCursorPosition) == "function" then
        local cx, cy = GetCursorPosition()
        if padCursorX and padCursorY and cx and cy
            and (math.abs(cx - padCursorX) > 8 or math.abs(cy - padCursorY) > 8) then
          padCursorX, padCursorY = nil, nil
          ns.Compat.NotifyInputActivity(false)
          padNow = ns.Compat.IsGamepadMode()
        else
          padCursorX, padCursorY = cx, cy
        end
      else
        padCursorX, padCursorY = nil, nil
      end
    else
      padCursorX, padCursorY = nil, nil
    end
    if Panel._lastPadMode ~= nil and Panel._lastPadMode ~= padNow then
      Panel._lastPadMode = padNow
      Panel:OnInputModeChanged()
      if type(ns.UpdateInputHints) == "function" then ns.UpdateInputHints() end
    else
      Panel._lastPadMode = padNow
    end
    if Panel.bagFocus and not ns.Compat.IsAnyBagOpen() then
      Panel:SetBagFocus(false)
    elseif syncAcc >= 1.0 then
      syncAcc = 0
      if ns.Gamepad and ns.Gamepad.SyncBridge and (padNow
          or (ns.Gamepad.bridge and ns.Gamepad.bridge:IsShown())
          or (ns.Gamepad.catcher and ns.Gamepad.catcher:IsShown())) then
        ns.Gamepad:SyncBridge()
      end
    end
    if Panel.blizzardSuppressed then hideMailFrameTooltip() end
  end)

  f:SetScript("OnShow", function()
    Panel.bagFocus = false
    f.pmPadActive = true
    Panel:ApplySettings()
    Panel:ApplyPosition()
    Panel:Refresh()
    if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown() then
      if type(_G.PadBagAPI.SetPadActive) == "function" then pcall(_G.PadBagAPI.SetPadActive, false) end
      if type(_G.PadBagAPI.SyncDock) == "function" then pcall(_G.PadBagAPI.SyncDock) end
    end
    ns.Gamepad:SyncFramePad(f)
  end)
  f:SetScript("OnHide", function()
    Panel._hoveredSlot = nil
    Panel:SetActionCursor(nil)
    f.pmPadActive = false
    Panel.bagFocus = false
    if Panel.bagReturnCatcher and Panel.bagReturnCatcher:IsShown() then
      if not ns.Compat.InCombat() and type(Panel.bagReturnCatcher.EnableGamePadButton) == "function" then
        pcall(Panel.bagReturnCatcher.EnableGamePadButton, Panel.bagReturnCatcher, false)
      end
      Panel.bagReturnCatcher:Hide()
    end
    Panel:CloseActivePopup()
    if ns.Gamepad.selectedHost == f then ns.Gamepad:ClearSelection() end
    ns.Gamepad:SyncFramePad(f)
    if type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown() then
      if type(_G.PadBagAPI.Focus) == "function" then pcall(_G.PadBagAPI.Focus) end
      if type(_G.PadBagAPI.SyncDock) == "function" then pcall(_G.PadBagAPI.SyncDock) end
    end
  end)

  ns.Gamepad:Attach(f, function(_, key) return Panel:OnPadButton(key) end)

  self:ApplySettings()
  return f
end

------------------------------------------------------------------------
-- Settings, Chrome & Full Live Refresh
------------------------------------------------------------------------

function Panel:UpdateClampInsets()
  local f = self.frame
  if not f or type(f.SetClampRectInsets) ~= "function" then return end
  -- Keep left side tabs (-44px) and optional flush gamepad promptBar (-44px) strictly inside the viewport even at 135% scale.
  local bottomPad = (self.promptBar and self.promptBar:IsShown()) and -44 or -6
  f:SetClampRectInsets(-44, 4, 4, bottomPad)
end

function Panel:ApplySettings()
  local f = self.frame
  if not f or not ns.db then return end
  local scale = math.max(0.75, math.min(1.35, (tonumber(ns.db.panelScale) or 100) / 100))
  f:SetScale(scale)
  if self.reqUI and self.reqUI.SyncScale then self.reqUI:SyncScale() end
  if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end

  if ns.mailOpen and not self.showingBlizzard then
    if ns.db.enabled and ns.db.replaceBlizzard ~= false then
      self:SuppressBlizzardMail(true)
    else
      self:SuppressBlizzardMail(false)
    end
  end

  self:LayoutPanes()
  self:UpdateChrome()
  self:UpdatePromptBar()
  self:UpdateClampInsets()
end

local function paintSideTab(btn, active, baseY)
  if not btn then return end
  btn.pmIsActive = (active == true)
  btn:ClearAllPoints()
  if active then
    btn:SetSize(42, 38)
    btn:SetPoint("TOPRIGHT", btn:GetParent(), "TOPLEFT", 2, baseY + 1)
    if type(btn.SetBackdropColor) == "function" then
      btn:SetBackdropColor(unpack(COLOR.hotBg))
      btn:SetBackdropBorderColor(unpack(COLOR.hotBd))
    end
    if btn.icon then
      btn.icon:SetSize(24, 24)
      btn.icon:SetAlpha(1.0)
    end
    if btn.accentBar then btn.accentBar:Show() end
  else
    btn:SetSize(36, 36)
    btn:SetPoint("TOPRIGHT", btn:GetParent(), "TOPLEFT", 2, baseY)
    if type(btn.SetBackdropColor) == "function" then
      btn:SetBackdropColor(unpack(COLOR.rowBg))
      btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
    end
    if btn.icon then
      btn.icon:SetSize(22, 22)
      btn.icon:SetAlpha(0.78)
    end
    if btn.accentBar then btn.accentBar:Hide() end
  end
end

function Panel:UpdateChrome()
  if not self.frame then return end
  local showPad = ns.Compat.ShouldShowGamepadHints()
  local titleStr = self.activeTab == "send" and ns.L("titleSend")
    or (self.activeTab == "contacts" and ns.L("titleContacts")
    or (self.activeTab == "search" and ns.L("titleSearch")
    or (self.activeTab == "settings" and ns.L("titleSettings") or ns.L("titleInbox"))))
  if type(self.frame.SetTitle) == "function" then self.frame:SetTitle(titleStr)
  elseif type(self.frame.TitleText) == "table" then self.frame.TitleText:SetText(titleStr) end
  if ns.Fonts and ns.Fonts.ApplyTitle then ns.Fonts:ApplyTitle(self.frame) end

  local inCombat = ns.Compat.InCombat()
  if self.focusGlow then self.focusGlow:SetShown(ns.Compat.IsGamepadMode() and not inCombat and not self.bagFocus) end
  if type(self.frame.CloseButton) == "table" then
    self.frame.CloseButton:SetShown((not ns.Compat.IsGamepadMode()) or inCombat)
  end

  paintSideTab(self.tabInbox, self.activeTab == "inbox", -84)
  paintSideTab(self.tabSend, self.activeTab == "send", -128)
  paintSideTab(self.tabContacts, self.activeTab == "contacts", -172)
  paintSideTab(self.tabSearch, self.activeTab == "search", -216)
  paintSideTab(self.tabSettings, self.activeTab == "settings", -260)

  if self.lbGlyph and self.rbGlyph then
    if showPad then
      self.lbGlyph:SetText(ns.Compat.KeyGlyph("PADLSHOULDER", 22))
      self.rbGlyph:SetText(ns.Compat.KeyGlyph("PADRSHOULDER", 22))
      self.lbGlyph:ClearAllPoints()
      self.lbGlyph:SetPoint("BOTTOM", self.tabInbox, "TOP", 0, 4)
      self.rbGlyph:ClearAllPoints()
      self.rbGlyph:SetPoint("TOP", self.tabSettings, "BOTTOM", 0, -4)
      self.lbGlyph:Show()
      self.rbGlyph:Show()
    else
      self.lbGlyph:Hide()
      self.rbGlyph:Hide()
    end
  end
end

function Panel:UpdateTrayText()
  if not self.tray then return end
  local eng = ns.Engine
  local running = eng:IsRunning()
  local isSet = self.activeTab == "settings"
  local totalReqs = (ns.Requests and ns.Requests.GetTotalCount and ns.Requests:GetTotalCount()) or 0
  local ful = (totalReqs > 0 and ns.Requests and ns.Requests.GetCurrentCharFulfillment) and ns.Requests:GetCurrentCharFulfillment() or nil
  local holdBag = (ful and ful.totalBagTypes) or 0
  local holdBank = (ful and ful.totalBankTypes) or 0
  local showReqBtn = (not running) and (not isSet) and (totalReqs > 0)

  self.tray.bar:SetShown(running)
  self.tray.stopBtn:SetShown(running)
  if self.tray.statsLeft then self.tray.statsLeft:SetShown(not running) end
  if self.tray.statsRight then self.tray.statsRight:SetShown(not running) end
  self.tray.status:SetShown(not running)
  self.tray.blizzBtn:SetShown(not running)
  self.tray.bagsBtn:SetShown(not running)
  self.tray.resetBtn:SetShown((not running) and isSet)
  if self.tray.reqBtn then
    self.tray.reqBtn:ClearAllPoints()
    self.tray.reqBtn:SetPoint("RIGHT", self.tray.bagsBtn, "LEFT", -4, 0)
    self.tray.reqBtn:SetShown(showReqBtn)
    if showReqBtn then
      local cHex = (holdBag > 0 or holdBank > 0) and "6ef282" or "5ce1ff"
      self.tray.reqBtn:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 13) .. " |cff" .. cHex .. tostring(totalReqs) .. "|r")
      local fScale = (ns.Fonts and tonumber(ns.Fonts.fontUserScale)) or 1
      local baseW = (fScale > 1.0) and math.ceil(46 * math.min(1.35, fScale)) or 46
      local rfs = self.tray.reqBtn.GetFontString and self.tray.reqBtn:GetFontString()
      local tw = (rfs and type(rfs.GetStringWidth) == "function" and tonumber(rfs:GetStringWidth())) or 0
      self.tray.reqBtn:SetWidth(math.max(baseW, math.min(76, math.ceil(tw) + 14)))
      self.tray.reqBtn.pmTip = (holdBag > 0 or holdBank > 0)
        and ns.L("reqTrayHoldTip", holdBag, holdBank)
        or ns.L("reqTrayManageTip", totalReqs)
    end
  end

  local rightAnchor = isSet and self.tray.resetBtn or (showReqBtn and self.tray.reqBtn or self.tray.bagsBtn)
  if self.tray.statsRight then
    self.tray.statsRight:ClearAllPoints()
    self.tray.statsRight:SetPoint("RIGHT", rightAnchor, "LEFT", -10, 0)
  end
  self.tray.status:ClearAllPoints()
  if self.tray.statsLeft and self.tray.statsRight then
    self.tray.status:SetPoint("LEFT", self.tray.statsLeft, "RIGHT", 10, 0)
    self.tray.status:SetPoint("RIGHT", self.tray.statsRight, "LEFT", -10, 0)
  else
    self.tray.status:SetPoint("LEFT", 10, 0)
    self.tray.status:SetPoint("RIGHT", rightAnchor, "LEFT", -8, 0)
  end

  if running then
    local pct = eng:GetProgress()
    if ns.Anim and ns.Anim.SetBarValue then
      ns.Anim:SetBarValue(self.tray.bar, pct)
    else
      self.tray.bar:SetValue(pct)
    end
    self.tray.bar.text:SetText(eng.statusText or "")
    self.tray.stopBtn:SetText(ns.L("actStop"))
    return
  end
  if ns.Anim and ns.Anim.SetBarValue and self.tray.bar._paCurVal and self.tray.bar._paCurVal > 0 then
    ns.Anim:SetBarValue(self.tray.bar, 0, true)
  end

  local resetArmed = ns.Settings and ns.Settings.IsResetArmed and ns.Settings:IsResetArmed() or false
  self.tray.resetBtn:SetText(resetArmed and ns.L("resetArmedBtn") or ns.L("btnReset"))
  self.tray.bagsBtn:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Bag_08", 15))
  self.tray.bagsBtn.pmTip = ns.L("btnBags")
  self.tray.blizzBtn:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Gear_01", 15))
  self.tray.blizzBtn.pmTip = ns.L("btnBlizzardUI")
  if isSet then
    if resetArmed then
      self.tray.status:SetText(ns.L("resetArmedMsg"))
      self.tray.status:SetTextColor(unpack(COLOR.red))
    else
      self.tray.status:SetText("")
    end
  elseif self.hoverTip then
    self.tray.status:SetText(self.hoverTip)
    self.tray.status:SetTextColor(0.92, 0.88, 0.78)
  elseif self.activeTab == "send" then
    self.tray.status:SetText(self.sendFeedback or "")
    if self.sendFeedbackWarn then
      self.tray.status:SetTextColor(unpack(COLOR.amber))
    else
      self.tray.status:SetTextColor(0.75, 0.92, 0.78)
    end
  elseif self.activeTab == "contacts" then
    if self.contactsFeedback then
      self.tray.status:SetText(self.contactsFeedback)
      self.tray.status:SetTextColor(unpack(self.contactsFeedbackWarn and COLOR.amber or COLOR.green))
    else
      self.tray.status:SetText(ns.Compat.ShouldShowMouseHints() and ns.L("contactsTipMouse") or "")
      self.tray.status:SetTextColor(unpack(COLOR.muted))
    end
  elseif self.activeTab == "search" then
    self.tray.status:SetText(ns.Compat.ShouldShowMouseHints() and ns.L("hintMouseSearchReq") or "")
    self.tray.status:SetTextColor(unpack(COLOR.muted))
  elseif eng.lastSummary then
    self.tray.status:SetText(ns.L("statusLastRun", eng.lastSummary))
    self.tray.status:SetTextColor(0.68, 0.94, 0.70)
  elseif eng.stats and eng.stats.codCount > 0 then
    self.tray.status:SetText(ns.L("statusCodProtected", eng.stats.codCount))
    self.tray.status:SetTextColor(unpack(COLOR.amber))
  elseif eng.stats and eng.stats.numItems == 0 then
    self.tray.status:SetText(ns.L("statusEmpty"))
    self.tray.status:SetTextColor(unpack(COLOR.muted))
  else
    self.tray.status:SetText(ns.Compat.ShouldShowMouseHints() and ns.L("hintMouseInbox") or "")
    self.tray.status:SetTextColor(unpack(COLOR.muted))
  end
end

function Panel:UpdatePromptBar()
  if not self.promptBar then return end
  if not ns.Compat.ShouldShowGamepadHints() then
    self.promptBar:Hide()
    self:UpdateClampInsets()
    return
  end
  local padBagOpen = type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.IsShown) == "function" and _G.PadBagAPI.IsShown()
  if self.bagFocus and padBagOpen then
    self.promptBar:Hide()
    self:UpdateClampInsets()
    return
  end
  self.promptBar:Show()
  self:UpdateClampInsets()
  local G = ns.Compat.KeyGlyph
  if self.reqUI and self.reqUI:IsShown() then
    if self.reqUI.mode == "manager" then
      if self.reqUI.mgrTab == "mine" then
        self.promptBar.text:SetText(ns.L("reqMgrHintPad", G("PAD1", 24), G("PAD4", 24), G("PAD2", 24)))
      else
        self.promptBar.text:SetText(ns.L("reqMgrHintOthersPad", G("PAD4", 24), G("PAD2", 24)))
      end
    elseif self.reqUI.mode == "qty" then
      self.promptBar.text:SetText(ns.L("reqHintQtyPad", G("PAD1", 24), G("PAD2", 24)))
    else
      self.promptBar.text:SetText(ns.L("hintMenu", G("PAD1", 24), G("PAD2", 24)))
    end
  elseif self.bagFocus then
    self.promptBar.text:SetText(ns.L("bagFocusBanner", G("PADLTRIGGER", 20), G("PADRTRIGGER", 20)))
  elseif self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen() then
    self.promptBar.text:SetText(ns.L("hintUnifiedReader", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PAD2", 24)))
  elseif self.activeTab == "send" then
    self.promptBar.text:SetText(string.format("%s %s   %s %s   %s %s   %s %s   %s/%s Tab   %s %s",
      G("PAD1", 24), ns.L("hintFocus"), G("PAD3", 24), ns.L("sendSubmit"),
      G("PAD4", 24), ns.L("promptAltsList"),
      G("PADRTRIGGER", 22), ns.L("btnBags"),
      G("PADLSHOULDER", 24), G("PADRSHOULDER", 24),
      G("PAD2", 24), ns.L("hintBack")))
  elseif self.activeTab == "contacts" then
    self.promptBar.text:SetText(ns.L("contactsTipPad", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), G("PAD2", 24)))
  elseif self.activeTab == "search" then
    self.promptBar.text:SetText(ns.L("hintUnifiedSearchReq", G("PAD1", 24), G("PAD4", 24), G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), G("PAD2", 24)))
  elseif self.activeTab == "settings" then
    self.promptBar.text:SetText(string.format("%s %s    %s/%s %s    %s/%s %s    %s %s",
      G("PAD1", 24), ns.L("promptTogglePick"),
      G("PADDLEFT", 20), G("PADDRIGHT", 20), ns.L("promptAdjust"),
      G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), "Tab",
      G("PAD2", 24), ns.L("hintBack")))
  else
    self.promptBar.text:SetText(ns.L("hintUnifiedInbox", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), G("PAD2", 24)))
  end
end

local function updateQuickActionPill(tiles, showPad, key, shortLabel, title, tip, valText, valColor, hot, greenActive, enabled)
  local t = tiles and tiles[key]
  if not t then return end
  t.pmEmpty = false
  t.pmTitle = title
  t.pmTip = tip
  local runningThis = ns.Engine:IsRunning() and ns.Engine.mode == key
  local disabled = (enabled == false) and (not runningThis)
  t.pmDisabled = disabled
  local glyph = (showPad and t.pmShortcutKey and not disabled) and (ns.Compat.KeyGlyph(t.pmShortcutKey, 14) .. " ") or ""
  t.label:SetText(tostring(shortLabel or title or ""))
  local subText = (key == "clean" and hot)
    and ns.L("actConfirmCleanShort", tonumber(valText) or 0)
    or (glyph .. tostring(valText or ""))
  if t.value then
    t.value:SetText(subText)
  end
  if disabled then
    t.pmBaseBg, t.pmBaseBd = COLOR.rowBg, COLOR.rowBd
    if t.icon then
      if type(t.icon.SetDesaturated) == "function" then t.icon:SetDesaturated(true) end
      t.icon:SetVertexColor(0.55, 0.55, 0.55, 0.65)
    end
    t.label:SetTextColor(0.52, 0.50, 0.46, 1)
    if t.value then t.value:SetTextColor(0.50, 0.48, 0.44, 1) end
    t:SetAlpha(0.45)
  else
    if t.icon then
      if type(t.icon.SetDesaturated) == "function" then t.icon:SetDesaturated(false) end
      t.icon:SetVertexColor(1, 1, 1, 1)
    end
    t.label:SetTextColor(unpack((key == "clean" and hot) and COLOR.red or COLOR.cream))
    if t.value then t.value:SetTextColor(unpack(valColor or COLOR.cream)) end
    if runningThis then
      t.pmBaseBg, t.pmBaseBd = COLOR.rowHov, COLOR.gold
    elseif hot then
      t.pmBaseBg, t.pmBaseBd = (key == "clean") and COLOR.codBg or COLOR.hotBg, (key == "clean") and COLOR.codBd or COLOR.hotBd
    elseif greenActive then
      t.pmBaseBg, t.pmBaseBd = { 0.10, 0.24, 0.13, 0.96 }, COLOR.green
    else
      t.pmBaseBg, t.pmBaseBd = COLOR.rowBg, COLOR.rowBd
    end
    t:SetAlpha(1.0)
  end
  if type(t.SetBackdropColor) == "function" then
    t:SetBackdropColor(unpack(t.pmBaseBg))
    t:SetBackdropBorderColor(unpack(t.pmBaseBd))
  end
end

function Panel:RequestRefresh()
  if not (self.frame and self.frame:IsShown()) then return end
  if self._refreshQueued then return end
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    self._refreshQueued = true
    C_Timer.After(0, function()
      Panel._refreshQueued = false
      if Panel.frame and Panel.frame:IsShown() then
        Panel:Refresh()
      end
    end)
  else
    self:Refresh()
  end
end

function Panel:Refresh()
  if not self.frame then return end
  self._refreshQueued = false
  local tab = self.activeTab or "inbox"
  local s = ns.Engine.stats or {}
  local expDays = (ns.db and tonumber(ns.db.expiringDays)) or 3
  local showPad = ns.Compat.ShouldShowGamepadHints()

  -- Bottom summary stats (moved from top into the unified bottom footer!)
  local free = s.freeSlots or 0
  local keep = (ns.db and tonumber(ns.db.keepFreeSlots)) or 0
  local bagColor = free <= keep and COLOR.red or (free <= keep + 4 and COLOR.amber or COLOR.green)
  if self.tray and self.tray.statsRight then
    self.tray.statsRight:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Bag_08", 13) .. " " .. tostring(free))
    self.tray.statsRight:SetTextColor(unpack(bagColor))
  end

  if tab == "settings" then
    local contacts = ns.GetContacts()
    local altN = 0
    for _, c in ipairs(contacts) do if c.isAlt then altN = altN + 1 end end
    if self.tray and self.tray.statsLeft then
      self.tray.statsLeft:SetText(string.format("|cffffd200PadMail|r v%s   |cffc8bca6%s|r   %s |cff5ceb6b%d|r",
        ns.VERSION, ns.RealmKey(), ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_GroupLooking", 13), altN))
    end
    if self.settingsView then
      self.settingsView:Refresh()
    end
    self:UpdateChrome()
    self:UpdateTrayText()
    self:UpdatePromptBar()
    return
  elseif tab == "contacts" then
    local contacts = ns.GetContacts()
    local metN = ns.GetMetContacts and #ns.GetMetContacts() or 0
    local favN, savedN = 0, 0
    for _, c in ipairs(contacts) do
      if c.isFavorite then favN = favN + 1 end
      if c.isManual then savedN = savedN + 1 end
    end
    if self.tray and self.tray.statsLeft then
      self.tray.statsLeft:SetText(string.format("%s |cffe2be68%d|r   %s |cffffd200%d|r   |cffc8bca6%s:|r %d   |cffc8bca6%s:|r %d",
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_GroupLooking", 13), #contacts,
        ns.Compat.IconMarkup("Interface\\TARGETINGFRAME\\UI-RaidTargetingIcon_1", 12), favN,
        ns.L("contactsSavedTag"), savedN,
        ns.L("contactsFilterMet"), metN))
    end
  elseif tab == "search" then
    local contacts = ns.GetContacts()
    local altN = 0
    for _, c in ipairs(contacts) do if c.isAlt then altN = altN + 1 end end
    if self.tray and self.tray.statsLeft then
      self.tray.statsLeft:SetText(string.format("%s |cffe2be68%s|r   %s |cff5ceb6b%d|r",
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Spyglass_03", 13), ns.L("tabSearch"),
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_GroupLooking", 13), math.max(1, altN + 1)))
    end
  elseif tab == "send" then
    local attCount = ns.Send:CountAttachments()
    local postage = ns.Compat.FormatMoney(ns.Send:GetPostage())
    local ownGold = ns.Compat.FormatMoneyCompact((type(GetMoney) == "function" and GetMoney()) or 0)
    if self.tray and self.tray.statsLeft then
      self.tray.statsLeft:SetText(string.format("%s |cffe2be68%d/12|r   %s %s   %s %s",
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Bag_08", 13), attCount,
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 13), postage,
        ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Coin_02", 13), ownGold))
    end
  else
    local parts = {}
    local mailCountStr = ((s.totalItems or 0) > (s.numItems or 0))
      and string.format("%d/%d (+%d)", s.numItems or 0, s.totalItems or 0, (s.totalItems or 0) - (s.numItems or 0))
      or string.format("%d/%d", s.numItems or 0, s.totalItems or 0)
    parts[#parts + 1] = ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 13) .. " " .. mailCountStr
    parts[#parts + 1] = ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Coin_02", 13) .. " " .. ns.Compat.FormatMoney(s.totalMoney or 0)
    if (s.expiring or 0) > 0 then
      parts[#parts + 1] = ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_PocketWatch_01", 13) .. " |cffffad2e" .. tostring(s.expiring) .. "|r"
    end
    if (s.codCount or 0) > 0 then
      parts[#parts + 1] = ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_17", 13) .. " |cffff5550" .. tostring(s.codCount) .. "|r"
    end
    if self.tray and self.tray.statsLeft then
      self.tray.statsLeft:SetText(table.concat(parts, "   "))
    end
  end

  -- Only refresh the visible tab's widgets (zero wasted work on hidden tabs!)
  if tab == "inbox" then
    -- Inbox Left: Incoming Mail list + Summary Pill + Pager
  local num = s.numItems or 0
  local maxPage = math.max(1, math.ceil(num / MAILS_PER_PAGE))
  if self.inboxPageNum > maxPage then self.inboxPageNum = maxPage end
  if self.inboxPageNum < 1 then self.inboxPageNum = 1 end

  local readerOpen = (ns.Reader and ns.Reader:IsOpen()) == true
  self.inboxListBox.head.label:SetText(ns.L("secIncoming"))
  if self.inboxListBox.sendReqBtn then
    local reqPlan = ns.Send and ns.Send.BuildRequestedPlan and ns.Send:BuildRequestedPlan() or nil
    local reqFul = ns.Requests and ns.Requests.GetCurrentCharFulfillment and ns.Requests:GetCurrentCharFulfillment() or nil
    local ib = self.inboxListBox.sendReqBtn
    ib.pmReqPlan = reqPlan
    ib.pmReqFul = reqFul
    local showBagPill = (reqPlan ~= nil) and (not readerOpen)
    local showBankPill = (not showBagPill) and (not readerOpen) and reqFul and ((reqFul.totalBankTypes or 0) > 0)
    if showBagPill or showBankPill then
      local fScale = (ns.Fonts and tonumber(ns.Fonts.fontUserScale)) or 1
      local pillH = math.max(18, math.min(23, math.ceil(18 * math.min(1.25, math.max(1.0, fScale)))))
      ib:SetHeight(pillH)
      local txt
      if showBagPill then
        txt = ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 11) .. " " .. ns.L("reqSendInboxPill", reqPlan.requester, #reqPlan.itemsSummary)
        ib.pmBaseBg = { 0.09, 0.25, 0.12, 0.96 }
        ib.pmBaseBd = COLOR.green
        ib.label:SetTextColor(0.88, 1.0, 0.90)
        ib.pmHoverTip = ns.L("reqSendTipTo", reqPlan.requester)
      else
        txt = ns.Compat.IconMarkup("Interface\\Icons\\INV_Box_02", 11) .. " " .. ns.L("reqSendInBankShort", reqFul.totalBankTypes)
        ib.pmBaseBg = { 0.06, 0.16, 0.24, 0.94 }
        ib.pmBaseBd = { 0.36, 0.88, 1.00, 1.0 }
        ib.label:SetTextColor(0.55, 0.92, 1.00)
        ib.pmHoverTip = ns.L("reqSendInBankOnly", reqFul.totalBankTypes)
      end
      ib.label:SetText(txt)
      local headW = posDim(self.inboxListBox.head and self.inboxListBox.head:GetWidth(), WIN_WIDTH - 34)
      local secW = (self.inboxListBox.head and self.inboxListBox.head.label
        and type(self.inboxListBox.head.label.GetStringWidth) == "function"
        and tonumber(self.inboxListBox.head.label:GetStringWidth())) or 120
      local maxPillW = math.max(100, math.min(280, math.floor(headW - secW - 18)))
      local tw = (type(ib.label.GetStringWidth) == "function" and tonumber(ib.label:GetStringWidth())) or 140
      ib:SetWidth(math.max(96, math.min(maxPillW, math.ceil(tw) + 16)))
      if type(ib.SetBackdropColor) == "function" then
        ib:SetBackdropColor(unpack(ib.pmBaseBg))
        ib:SetBackdropBorderColor(unpack(ib.pmBaseBd))
      end
      if self.inboxListBox.head and self.inboxListBox.head.rule then
        self.inboxListBox.head.rule:SetPoint("RIGHT", self.inboxListBox.head, "RIGHT", -(ib:GetWidth() + 6), 0)
      end
      ib:Show()
    else
      ib.pmHoverTip = nil
      if self.inboxListBox.head and self.inboxListBox.head.rule then
        self.inboxListBox.head.rule:SetPoint("RIGHT", self.inboxListBox.head, "RIGHT", 0, 0)
      end
      ib:Hide()
    end
  end
  if self.inboxListBox.summaryPill and self.inboxListBox.summaryPill.text then
    local total = s.totalItems or 0
    local mailStr
    if readerOpen then
      mailStr = (total > num) and string.format("%d/%d", num, total) or tostring(num)
    else
      mailStr = (total > num)
        and ns.L("statusMailsMore", num, total, total - num)
        or ns.L("statusMails", num, total)
    end
    local sumParts = {
      ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 12) .. " |cfff4ead5" .. mailStr .. "|r",
      readerOpen and ns.Compat.FormatMoneyCompact(s.totalMoney or 0) or ns.Compat.FormatMoney(s.totalMoney or 0),
      ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Bag_08", 12) .. " |cffe2be68"
        .. (readerOpen and tostring(s.totalAttachments or 0) or ns.L("mailItemCount", s.totalAttachments or 0)) .. "|r",
    }
    if (s.codCount or 0) > 0 then
      local codStr = readerOpen and (tostring(s.codCount) .. " C.O.D.") or ns.L("statusCodProtected", s.codCount)
      sumParts[#sumParts + 1] = ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_17", 12) .. " |cffff5550" .. codStr .. "|r"
    end
    self.inboxListBox.summaryPill.text:SetText(table.concat(sumParts, "  |cff8c7a5c•|r  "))
  end

  local activeMailIdx = readerOpen and ns.Reader.mailIndex or nil
  local startIdx = (self.inboxPageNum - 1) * MAILS_PER_PAGE
  for i = 1, MAILS_PER_PAGE do
    local row = self.inboxListBox.rows[i]
    local mailIdx = startIdx + i
    if mailIdx <= num and type(GetInboxHeaderInfo) == "function" then
      local pkgIcon, statIcon, sender, subject, money, cod, daysLeft, hasItem, wasRead = GetInboxHeaderInfo(mailIdx)
      money = tonumber(money) or 0
      cod = tonumber(cod) or 0
      hasItem = tonumber(hasItem) or 0
      daysLeft = tonumber(daysLeft) or 30

      local iconTex = pkgIcon or (money > 0 and "Interface\\Icons\\INV_Misc_Coin_02") or statIcon or "Interface\\Icons\\INV_Letter_15"
      local stackStr = ""
      if hasItem > 0 and type(GetInboxItem) == "function" then
        local _, tex, cnt
        local maxAtt = ATTACHMENTS_MAX_RECEIVE or 16
        for attSlot = 1, maxAtt do
          local attName, _, attTex, attCnt = GetInboxItem(mailIdx, attSlot)
          if attName or attTex then
            tex, cnt = attTex, attCnt
            break
          end
        end
        if tex then iconTex = tex end
        if hasItem > 1 then stackStr = "+" .. hasItem
        elseif tonumber(cnt) and cnt > 1 then stackStr = tostring(cnt) end
      end

      row.pmEmpty = false
      row.pmMailIndex = mailIdx
      row.pmPadFocus = true
      row:EnableMouse(true)
      row.slot:Show()
      row.slot.icon:SetTexture(iconTex)
      row.slot.count:SetText(stackStr)
      row.title:SetText(tostring(sender or "Unknown"))
      row.sub:SetText(tostring(subject or ""))

      local watchIco = ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_PocketWatch_01", 11) .. " "
      if daysLeft < 1 then
        row.topRight:SetText(watchIco .. string.format("%dh", math.max(1, math.floor(daysLeft * 24))))
        row.topRight:SetTextColor(unpack(COLOR.red))
      elseif ns.Engine.IsExpiring(daysLeft) then
        row.topRight:SetText(watchIco .. string.format("%dd", math.floor(daysLeft)))
        row.topRight:SetTextColor(unpack(COLOR.amber))
      else
        row.topRight:SetText(string.format("%dd", math.floor(daysLeft)))
        row.topRight:SetTextColor(unpack(COLOR.green))
      end

      if cod > 0 then
        row.botRight:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_17", 11) .. " " .. ns.Compat.FormatMoneyCompact(cod))
        row.botRight:SetTextColor(unpack(COLOR.red))
        row.pmBaseBg, row.pmBaseBd = COLOR.codBg, COLOR.codBd
      elseif money > 0 then
        row.botRight:SetText(ns.Compat.FormatMoneyCompact(money))
        row.botRight:SetTextColor(unpack(COLOR.gold))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      elseif hasItem > 0 then
        row.botRight:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Misc_Bag_08", 11) .. " " .. tostring(hasItem))
        row.botRight:SetTextColor(unpack(COLOR.cream))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      else
        row.botRight:SetText(wasRead and ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 11) or "")
        row.botRight:SetTextColor(unpack(COLOR.muted))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      end

      local isActiveMail = (activeMailIdx ~= nil and activeMailIdx == mailIdx)
      if isActiveMail then
        row.pmBaseBg = COLOR.hotBg
        row.pmBaseBd = COLOR.gold
      end
      if row.activeBar then row.activeBar:SetShown(isActiveMail) end

      if type(row.SetBackdropColor) == "function" then
        row:SetBackdropColor(unpack(row.pmBaseBg))
        row:SetBackdropBorderColor(unpack(row.pmBaseBd))
      end
      row:SetAlpha(1.0)
    else
      row.pmEmpty = true
      row.pmMailIndex = nil
      row.pmPadFocus = false
      row:EnableMouse(false)
      row.slot:Hide()
      if row.activeBar then row.activeBar:Hide() end
      row.title:SetText("")
      row.sub:SetText("")
      row.topRight:SetText("")
      row.botRight:SetText("")
      if type(row.SetBackdropColor) == "function" then
        row:SetBackdropColor(unpack(COLOR.emptyBg))
        row:SetBackdropBorderColor(unpack(COLOR.emptyBd))
      end
      row:SetAlpha(1.0)
    end
  end

  local pager = self.inboxListBox.pager
  local rsHint = (showPad and maxPage > 1) and (ns.Compat.KeyGlyph("PADRSTICK", 15) .. " ") or ""
  pager.prevBtn:SetEnabled(self.inboxPageNum > 1)
  pager.nextBtn:SetEnabled(self.inboxPageNum < maxPage)
  pager.label:SetText(rsHint .. ns.L("pageLabel", self.inboxPageNum, maxPage, num))

  if ns.Reader and ns.Reader:IsOpen() then
    ns.Reader:Refresh()
  end

  -- Bottom Labeled Quick Collect Strip (5 icon + label + count/gold pills above the status tray; greyed out when 0)
  local tiles = self.topBar and self.topBar.tiles
  if tiles then
    local canAll = (s.allEligible or 0) > 0
    local canMoney = (s.totalMoney or 0) > 0
    local canExp = (s.expiring or 0) > 0
    local canAH = (s.ahEligible or 0) > 0
    local armed = self.cleanArmedUntil and GetTime() < self.cleanArmedUntil
    local canClean = ((s.cleanEligible or 0) > 0) or armed
    updateQuickActionPill(tiles, showPad, "all", ns.L("actTakeAllShort"), ns.L("actTakeAll"), ns.L("actTakeAllTip"),
      tostring(s.allEligible or 0), canAll and COLOR.green or COLOR.muted, false, canAll, canAll)
    updateQuickActionPill(tiles, showPad, "money", ns.L("actTakeMoneyShort"), ns.L("actTakeMoney"), ns.L("actTakeMoneyTip"),
      ns.Compat.FormatMoneyCompact(s.totalMoney or 0), canMoney and COLOR.gold or COLOR.muted, canMoney, false, canMoney)
    updateQuickActionPill(tiles, showPad, "expiring", ns.L("actTakeExpiringShort", expDays), ns.L("actTakeExpiring", expDays), ns.L("actTakeExpiringTip", expDays),
      tostring(s.expiring or 0), canExp and COLOR.amber or COLOR.muted, canExp, false, canExp)
    updateQuickActionPill(tiles, showPad, "ah", ns.L("actTakeAHShort"), ns.L("actTakeAH"), ns.L("actTakeAHTip"),
      tostring(s.ahEligible or 0), canAH and COLOR.green or COLOR.muted, false, false, canAH)
    updateQuickActionPill(tiles, showPad, "clean",
      ns.L("actCleanEmptyShort"),
      armed and ns.L("actConfirmClean", s.cleanEligible or 0) or ns.L("actCleanEmpty"),
      ns.L("actCleanEmptyTip"),
      tostring(s.cleanEligible or 0),
      armed and COLOR.red or ((s.cleanEligible or 0) > 0 and COLOR.cream or COLOR.muted), armed, false, canClean)
  end
  elseif tab == "send" then
  -- Send Mail Left: Compose + 12 Live Attachment Slots
  local ui = self.sendUI
  ui.toLbl:SetText(ns.L("sendToLabel"))
  ui.subjLbl:SetText(ns.L("sendSubjectLabel"))
  ui.postageText:SetText(ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_15", 12) .. " " .. ns.Compat.FormatMoney(ns.Send:GetPostage()))
  ui.attHead.label:SetText(showPad and ns.L("secAttachmentsPad", ns.Compat.KeyGlyph("PAD1", 14)) or ns.L("secAttachmentsMKB"))
  for _, chip in ipairs(ui.toFilterChips or {}) do
    chip.label:SetText(ns.L(chip.pmLabelKey))
    paintFilterPill(chip, (self.toFilterMode or "all") == chip.pmFilterKey)
  end

  for i = 1, 12 do
    local slotBtn = ui.attSlots[i]
    local item = ns.Send:GetAttachment(i)
    if item then
      slotBtn.pmEmpty = false
      slotBtn.icon:SetTexture(item.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
      slotBtn.icon:Show()
      slotBtn.count:SetText(item.count > 1 and tostring(item.count) or "")
      if type(slotBtn.SetBackdropColor) == "function" then
        slotBtn:SetBackdropColor(unpack(COLOR.slotBg))
        if item.quality >= 2 then
          local r, g, b = ns.Compat.GetItemQualityColor(item.quality)
          slotBtn:SetBackdropBorderColor(r or 0.6, g or 0.5, b or 0.3, 1)
        else
          slotBtn:SetBackdropBorderColor(unpack(COLOR.slotBd))
        end
      end
    else
      slotBtn.pmEmpty = true
      slotBtn.icon:SetTexture(nil)
      slotBtn.icon:Hide()
      slotBtn.count:SetText("")
      if type(slotBtn.SetBackdropColor) == "function" then
        slotBtn:SetBackdropColor(unpack(COLOR.emptyBg))
        slotBtn:SetBackdropBorderColor(unpack(COLOR.emptyBd))
      end
    end
  end

  ui.goldDisplay:SetText(self:FormatSendMoneyDisplay())
  if self.SyncMoneyInputs then self.SyncMoneyInputs(false) end
  local modeIcon = ns.Send.codMode
    and ns.Compat.IconMarkup("Interface\\Icons\\INV_Letter_17", 14)
    or "|TInterface\\MoneyFrame\\UI-GoldIcon:13:13:0:0|t"
  ui.modeBtn:SetText(modeIcon .. " " .. (ns.Send.codMode and ns.L("sendModeCod") or ns.L("sendModeGold")))
  self:UpdateSendSubmitText(showPad)

  -- Send Mail Right: Dynamic Quick Attach rules + Send by Profession tiles/banner + Quick Gold
  local sr = self.sendRight
  sr.attachHead.label:SetText(ns.L("sendAttachHeader"))
  local prevAttachCount = sr.attachCount
  self:ConfigureQuickAttachButtons(sr)
  local attCount = ns.Send:CountAttachments()
  for _, b in ipairs(sr.attachBtns or {}) do
    local d = b.pmRule
    if d and b:IsShown() then
      local enabled = false
      if d.kind == "clear" then
        enabled = (ns.mailOpen == true) and (attCount > 0)
      else
        enabled = (ns.mailOpen == true) and (attCount < 12) and ns.Send:HasRuleMatch(d)
      end
      b.pmDisabled = not enabled
      b:SetEnabled(enabled)
      if b.ico then
        if type(b.ico.SetDesaturated) == "function" then b.ico:SetDesaturated(not enabled) end
        b.ico:SetVertexColor(enabled and 1 or 0.55, enabled and 1 or 0.55, enabled and 1 or 0.55, enabled and 1 or 0.65)
      end
      b:SetAlpha(enabled and 1.0 or 0.45)
    end
  end
  if sr.attachCount ~= prevAttachCount or self._lastLayoutTab ~= "send" then
    self:LayoutPanes()
  end
  sr.profHead.label:SetText(ns.L("secSendByProf"))
  sr.goldHead.label:SetText(ns.L("sendGoldHeader"))

  for _, tile in ipairs(sr.profTiles) do
    local prof = ns.PROFESSION_BY_KEY[tile.pmProfKey]
    if prof then
      local route = ns.ResolveProfessionRecipient(prof.key)
      local hasRoute = route.recipient ~= nil
      local hasItems = hasRoute and (ns.mailOpen == true) and (attCount < 12) and ns.Send:HasProfessionMatch(prof.key)
      tile.pmDimmed = not hasItems
      if type(tile.ico.SetDesaturated) == "function" then
        tile.ico:SetDesaturated(not hasItems)
      end
      tile.ico:SetVertexColor(hasItems and 1 or 0.55, hasItems and 1 or 0.55, hasItems and 1 or 0.55, hasItems and 1 or 0.65)
      if hasRoute then
        local r, g, b = ns.Compat.ClassColorRGB(route.class)
        tile.dot:SetColorTexture(r, g, b, hasItems and 1 or 0.55)
        tile.dot:Show()
      else
        tile.dot:Hide()
      end
      if hasItems then
        tile.pmBaseBg = COLOR.rowBg
        tile.pmBaseBd = COLOR.hotBd
        tile:SetAlpha(1.0)
      else
        tile.pmBaseBg = COLOR.rowBg
        tile.pmBaseBd = COLOR.rowBd
        tile.lbl:SetTextColor(unpack(COLOR.muted))
        tile:SetAlpha(0.45)
      end
      if type(tile.SetBackdropColor) == "function" then
        tile:SetBackdropColor(unpack(tile.pmBaseBg))
        tile:SetBackdropBorderColor(unpack(tile.pmBaseBd))
      end
    end
  end
  updateProfBanner(self.hoveredProf)
  if sr.sendReqBtn then
    local rb = sr.sendReqBtn
    local isBusyReq = ns.Send and ns.Send.IsSendingRequested and ns.Send:IsSendingRequested()
    local reqPlan = (not isBusyReq) and ns.Send and ns.Send.BuildRequestedPlan and ns.Send:BuildRequestedPlan() or nil
    local reqFul = ns.Requests and ns.Requests.GetCurrentCharFulfillment and ns.Requests:GetCurrentCharFulfillment() or nil
    local totalReqs = ns.Requests and ns.Requests.GetTotalCount and ns.Requests:GetTotalCount() or 0
    rb.pmReqPlan = reqPlan
    rb.pmReqFul = reqFul
    rb.pmTotalReqs = totalReqs
    if isBusyReq then
      rb.label:SetText(ns.L("reqSendBusy"))
      rb.label:SetTextColor(1.0, 0.88, 0.42)
      rb.pmBaseBg = COLOR.hotBg
      rb.pmBaseBd = COLOR.gold
      rb.pmDisabled = true
      rb.pmDimmed = true
      rb.pmHoverTip = ns.L("reqSendBusy")
      rb:SetAlpha(0.90)
      if rb.ico and type(rb.ico.SetDesaturated) == "function" then rb.ico:SetDesaturated(false) end
    elseif reqPlan then
      local hex = ns.Compat.ClassColorHex(reqPlan.class)
      local lbl = ns.L("reqSendBtnReady", "|cff" .. hex .. reqPlan.requester .. "|r", #reqPlan.itemsSummary)
      if (reqPlan.moreRequesters or 0) > 0 then
        lbl = lbl .. " |cff5ce1ff(+" .. tostring(reqPlan.moreRequesters) .. ")|r"
      end
      rb.label:SetText(lbl)
      rb.label:SetTextColor(0.92, 1.0, 0.92)
      rb.pmBaseBg = { 0.10, 0.26, 0.13, 0.96 }
      rb.pmBaseBd = COLOR.green
      rb.pmDisabled = false
      rb.pmDimmed = false
      rb.pmHoverTip = ns.L("reqSendTipTo", reqPlan.requester)
      rb:SetAlpha(1.0)
      if rb.ico and type(rb.ico.SetDesaturated) == "function" then rb.ico:SetDesaturated(false) end
    elseif reqFul and (reqFul.totalBankTypes or 0) > 0 then
      rb.label:SetText("|cff5ce1ff" .. ns.L("reqSendInBankShort", reqFul.totalBankTypes) .. "|r")
      rb.pmBaseBg = { 0.06, 0.16, 0.24, 0.94 }
      rb.pmBaseBd = { 0.36, 0.88, 1.00, 1.0 }
      rb.pmDisabled = false
      rb.pmDimmed = false
      rb.pmHoverTip = ns.L("reqSendInBankOnly", reqFul.totalBankTypes)
      rb:SetAlpha(0.95)
      if rb.ico and type(rb.ico.SetDesaturated) == "function" then rb.ico:SetDesaturated(false) end
    else
      rb.label:SetText(ns.L("reqSendBtnEmpty"))
      rb.label:SetTextColor(unpack(COLOR.muted))
      rb.pmBaseBg = COLOR.rowBg
      rb.pmBaseBd = COLOR.rowBd
      rb.pmDisabled = (totalReqs <= 0)
      rb.pmDimmed = (totalReqs <= 0)
      rb.pmHoverTip = (totalReqs > 0) and ns.L("reqTrayManageTip", totalReqs) or ns.L("reqSendNone")
      rb:SetAlpha(totalReqs > 0 and 0.72 or 0.45)
      if rb.ico and type(rb.ico.SetDesaturated) == "function" then rb.ico:SetDesaturated(true) end
    end
    if type(rb.SetBackdropColor) == "function" then
      rb:SetBackdropColor(unpack(rb.pmBaseBg))
      rb:SetBackdropBorderColor(unpack(rb.pmBaseBd))
    end
  end
  self:UpdateSendButtonStates()

  if ui.toMenu and ui.toMenu:IsShown() then
    self:PopulateToDropdown()
  end
  elseif tab == "contacts" then
    local ui = self.contactsUI
    if ui then
      local isMetView = (self.contactsFilter == "met")
      local allContacts = isMetView and (ns.GetMetContacts and ns.GetMetContacts() or {}) or ns.GetContacts()
      local filtered = self:GetFilteredContacts()
      ui.head.label:SetText(ns.L("secContacts", #filtered))
      ui.searchBox.placeholder:SetText(ns.L(isMetView and "contactsMetSearchPh" or "contactsSearchPh"))
      for _, fb in ipairs(ui.filterBtns or {}) do
        fb.label:SetText(ns.L(fb.pmLabelKey))
        paintFilterPill(fb, self.contactsFilter == fb.pmFilterKey)
      end

      local maxPage = math.max(1, math.ceil(#filtered / CONTACTS_PER_PAGE))
      if self.contactsPageNum > maxPage then self.contactsPageNum = maxPage end
      if self.contactsPageNum < 1 then self.contactsPageNum = 1 end
      local startIdx = (self.contactsPageNum - 1) * CONTACTS_PER_PAGE
      local selLow = self.contactsSelected and ns.Compat.LowerUTF8(self.contactsSelected) or nil

      for i = 1, CONTACTS_PER_PAGE do
        local row = ui.rows[i]
        local c = filtered[startIdx + i]
        if c then
          local hex = c.class and ns.Compat.ClassColorHex(c.class) or "f4ead5"
          local isSel = selLow ~= nil and ns.Compat.LowerUTF8(c.name or "") == selLow
          local profStr = ns.FormatAltProfSummary(c.profs)
          local className = ns.Compat.LocalizedClassName(c.class)
          local clsLvl = ns.FormatContactClassLevel(c)
          local metLine = (not c.isAlt) and formatMetLine(c) or ""
          row.pmContactName = c.name
          row.pmContactClass = c.class
          row.pmContactClassLvl = clsLvl ~= "" and clsLvl or nil
          row.pmContactMet = metLine ~= "" and metLine or nil
          row.pmContactNote = c.note
          row.pmContactProf = profStr ~= "" and profStr or nil
          row.pmPadFocus = true
          row:EnableMouse(true)
          row.nameText:SetText(formatContactNameLine(c))
          if isMetView then
            if className ~= "" then
              row.tag:SetText("|cff" .. hex .. className .. "|r")
            else
              row.tag:SetText(ns.L(c.metWhere == "raid" and "contactsWhereRaid" or "contactsWhereParty"))
            end
          elseif profStr ~= "" then
            row.tag:SetText(profStr)
          elseif className ~= "" then
            if c.isAlt then
              row.tag:SetText("|cff" .. hex .. className .. "|r · " .. ns.L("contactsAltTag"))
            elseif c.isManual then
              row.tag:SetText("|cff" .. hex .. className .. "|r · " .. ns.L("contactsSavedTag"))
            else
              row.tag:SetText("|cff" .. hex .. className .. "|r")
            end
          elseif c.isAlt then
            row.tag:SetText(ns.L("contactsAltTag"))
          elseif c.isManual then
            row.tag:SetText(ns.L("contactsSavedTag"))
          else
            row.tag:SetText(ns.L("contactsRecentTag"))
          end
          local subLine = c.note or ""
          if isMetView then
            local parts = {}
            if metLine ~= "" then parts[#parts + 1] = metLine end
            if c.isManual then parts[#parts + 1] = ns.L("contactsSavedTag") end
            if c.note and c.note ~= "" then parts[#parts + 1] = c.note end
            subLine = table.concat(parts, " · ")
          end
          if subLine ~= "" then
            row.noteText:SetText(subLine)
            row.noteText:Show()
            row.nameText:ClearAllPoints()
            row.nameText:SetPoint("TOPLEFT", row.favBtn, "TOPRIGHT", 4, 2)
            row.nameText:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
            row.tag:ClearAllPoints()
            row.tag:SetPoint("TOPRIGHT", -8, -4)
          else
            row.noteText:SetText("")
            row.noteText:Hide()
            row.nameText:ClearAllPoints()
            row.nameText:SetPoint("LEFT", row.favBtn, "RIGHT", 4, 0)
            row.nameText:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
            row.tag:ClearAllPoints()
            row.tag:SetPoint("RIGHT", -8, 0)
          end
          if row.favBtn and row.favBtn.ico then
            if type(row.favBtn.ico.SetDesaturated) == "function" then
              row.favBtn.ico:SetDesaturated(not c.isFavorite)
            end
            row.favBtn.ico:SetAlpha(c.isFavorite and 1.0 or 0.25)
          end
          row.pmBaseBg = isSel and COLOR.hotBg or COLOR.rowBg
          row.pmBaseBd = isSel and COLOR.hotBd or COLOR.rowBd
          if type(row.SetBackdropColor) == "function" then
            row:SetBackdropColor(unpack(row.pmBaseBg))
            row:SetBackdropBorderColor(unpack(row.pmBaseBd))
          end
          row:Show()
        else
          row.pmContactName = nil
          row.pmContactClass = nil
          row.pmContactClassLvl = nil
          row.pmContactMet = nil
          row.pmContactNote = nil
          row.pmContactProf = nil
          row.pmPadFocus = false
          row:EnableMouse(false)
          row:Hide()
        end
      end

      if #filtered == 0 then
        local emptyKey = isMetView and (#allContacts == 0 and "contactsMetEmpty" or "contactsNoMatch")
          or (#allContacts == 0 and "contactsEmpty" or "contactsNoMatch")
        ui.emptyText:SetText(ns.L(emptyKey))
        ui.emptyText:Show()
      else
        ui.emptyText:Hide()
      end

      local rsHint = (showPad and maxPage > 1) and (ns.Compat.KeyGlyph("PADRSTICK", 15) .. " ") or ""
      ui.pager.prevBtn:SetEnabled(self.contactsPageNum > 1)
      ui.pager.nextBtn:SetEnabled(self.contactsPageNum < maxPage)
      ui.pager.label:SetText(rsHint .. ns.L("pageLabel", self.contactsPageNum, maxPage, #filtered))

      ui.addHead.label:SetText(ns.L("secContactsAdd"))
      ui.addNameLbl:SetText(ns.L("contactsNameLabel"))
      ui.addNoteLbl:SetText(ns.L("contactsNoteLabel"))
      ui.addBtn:SetText(ns.L("contactsAddBtn"))
      ui.addStatus:SetText(self.contactsFeedback or "")
      ui.selHead.label:SetText(ns.L("secContactsSelected"))
      ui.selNoteLbl:SetText(ns.L("contactsSelNoteLabel"))
      ui.sendToBtn:SetText(ns.L("contactsSendBtn"))
      ui.selEmpty:SetText(ns.L("contactsSelectHint"))

      local sel = self:FindContactByName(self.contactsSelected)
      if not sel then
        self.contactsSelected = nil
        ui.saveNoteBtn:SetText(ns.L("contactsSaveNoteBtn"))
        ui.selWrap:Hide()
        ui.selEmpty:Show()
      else
        self.contactsSelected = sel.name
        local hex = sel.class and ns.Compat.ClassColorHex(sel.class) or "f4ead5"
        local profStr = ns.FormatAltProfSummary(sel.profs)
        local className = ns.Compat.LocalizedClassName(sel.class)
        local lvl = tonumber(sel.level)
        local kindStr = sel.isAlt and ns.L("contactsAltTag")
          or (sel.isManual and ns.L("contactsSavedTag")
            or (sel.isMet and formatMetLine(sel) or ns.L("contactsRecentTag")))
        local metaParts = {}
        if lvl and lvl > 0 then metaParts[#metaParts + 1] = ns.L("contactsLvlShort", math.floor(lvl)) end
        if className ~= "" then metaParts[#metaParts + 1] = "|cff" .. hex .. className .. "|r" end
        if kindStr ~= "" then metaParts[#metaParts + 1] = kindStr end
        if not sel.isAlt and not sel.isMet and sel.metWhere then
          local metStr = formatMetLine(sel)
          if metStr ~= "" then metaParts[#metaParts + 1] = metStr end
        end
        local metaText = table.concat(metaParts, " · ")
        if profStr ~= "" then
          metaText = metaText ~= "" and (metaText .. "\n" .. profStr) or profStr
        end
        ui.selName:SetText("|cff" .. hex .. sel.name .. "|r")
        ui.selMeta:SetText(metaText)
        if not self._syncingContactNote and not ui.selNoteEdit:HasFocus() then
          self._syncingContactNote = true
          ui.selNoteEdit:SetText(sel.note or "")
          self._syncingContactNote = false
        end
        local isMetUnsaved = sel.isMet and not sel.isAlt and not sel.isManual
        ui.saveNoteBtn:SetText(isMetUnsaved and ns.L("contactsAddShort") or ns.L("contactsSaveNoteBtn"))
        ui.favToggleBtn:SetText(sel.isFavorite and ns.L("contactsUnfavBtn") or ns.L("contactsFavBtn"))
        local armed = self.contactsDeleteArmedUntil and GetTime() < self.contactsDeleteArmedUntil
        ui.deleteBtn:SetText(armed and ns.L("contactsConfirmDeleteBtn") or ns.L("contactsDeleteBtn"))
        local canDel = not sel.isAlt
        ui.deleteBtn:SetEnabled(canDel)
        ui.deleteBtn:SetAlpha(canDel and 1.0 or 0.45)
        ui.selHint:SetText(sel.isAlt and ns.L("contactsAltProtected") or "")
        ui.selEmpty:Hide()
        ui.selWrap:Show()
      end
    end
  elseif tab == "search" then
    local ui = self.searchUI
    local rp = self.searchRight
    local hasPadBank = type(_G.PadBankAPI) == "table" and type(_G.PadBankAPI.GetCachedItems) == "function"
    local hasPadBag = type(_G.PadBagAPI) == "table" and type(_G.PadBagAPI.GetCachedItems) == "function"
    local hasCompanions = hasPadBank or hasPadBag

    ui.head.label:SetText(ns.L("secRealmItems"))
    ui.searchBox.placeholder:SetText(ns.L("globalSearchPh"))
    ui.chkUnify:SetLabel(ns.L("chkUnifyChars"))
    ui.chkUnify:SetChecked(self.searchUnifyChars == true)
    ui.chkUnify:Show()
    ui.chkMail:SetLabel(ns.L("chkSearchMail"))
    ui.chkMail:SetChecked(self.searchIncMail == true)
    ui.chkMail:SetShown(hasCompanions)
    ui.chkBanks:SetLabel(ns.L("chkSearchBanks"))
    ui.chkBanks:SetChecked(self.searchIncBanks == true)
    ui.chkBanks:SetShown(hasPadBank)
    ui.chkBags:SetLabel(ns.L("chkSearchBags"))
    ui.chkBags:SetChecked(self.searchIncBags == true)
    ui.chkBags:SetShown(hasPadBag)
    if ui.sourceLegend and type(ui.sourceLegend.Refresh) == "function" then
      ui.sourceLegend:Refresh()
    end
    local legendW = (ui.sourceLegend and ui.sourceLegend:GetWidth()) or 0
    local filterVisSig = (hasCompanions and "1" or "0") .. (hasPadBank and "1" or "0") .. (hasPadBag and "1" or "0") .. ":" .. tostring(legendW)
    if self._lastSearchFilterVis ~= filterVisSig or self._lastLayoutTab ~= "search" then
      self._lastSearchFilterVis = filterVisSig
      self:LayoutPanes()
    end

    local list = ns.Compat.CollectRealmItems({
      query = self.searchQuery,
      unifyChars = self.searchUnifyChars == true,
      includeMail = (not hasCompanions) or (self.searchIncMail == true),
      includeBanks = hasPadBank and (self.searchIncBanks == true),
      includeBags = hasPadBag and (self.searchIncBags == true),
      localSource = "mail",
      localGetter = ns.GetCachedMailItems,
    })

    local perPage = self.searchSlotsPerPage or 35
    local maxP = math.max(1, math.ceil(#list / perPage))
    if self.searchGridPage > maxP then self.searchGridPage = maxP end
    local gStart = (self.searchGridPage - 1) * perPage
    for i = 1, #ui.slots do
      local s = ui.slots[i]
      local it = (i <= perPage) and list[gStart + i] or nil
      if it then
        s.pmLink = it.link
        s.pmEntry = it
        s.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        s.icon:Show()
        s.count:SetText((tonumber(it.count) or 1) > 1 and tostring(it.count) or "")
        if type(s.SetBackdropBorderColor) == "function" then
          s:SetBackdropBorderColor(qualityBorder(it.quality))
        end
        ns.Compat.ApplySourceBadges(s, it, true)
        if ns.Requests and ns.Requests.UpdateBadge then
          ns.Requests:UpdateBadge(s, it.id, it.name, "realm", false, it.link)
        end
        s:Show()
      else
        s.pmLink = nil
        s.pmEntry = nil
        ns.Compat.ApplySourceBadges(s, nil)
        if ns.Requests and ns.Requests.UpdateBadge then
          ns.Requests:UpdateBadge(s, nil)
        end
        s:Hide()
      end
    end
    ui.pager.prevBtn:SetText(ns.L("btnPrev"))
    ui.pager.nextBtn:SetText(ns.L("btnNext"))
    ui.pager.prevBtn:SetEnabled(self.searchGridPage > 1)
    ui.pager.nextBtn:SetEnabled(self.searchGridPage < maxP)
    ui.pager.label:SetText(ns.L("pageLabel", self.searchGridPage, maxP, #list))

    -- Right Pane: Matching Results List
    rp.head.label:SetText(ns.L("secGlobalSearchAll"))
    local maxLP = math.max(1, math.ceil(#list / SEARCH_RESULTS_PER_PAGE))
    if self.searchListPage > maxLP then self.searchListPage = maxLP end
    local rStart = (self.searchListPage - 1) * SEARCH_RESULTS_PER_PAGE
    for i = 1, SEARCH_RESULTS_PER_PAGE do
      local r = rp.rows[i]
      local it = list[rStart + i]
      if it then
        local qr, qg, qb = ns.Compat.GetItemQualityColor(it.quality)
        r.pmEmpty = false
        r.pmMailIndex = nil
        r.pmLink = it.link
        r.pmEntry = it
        r.pmPadFocus = true
        r:EnableMouse(true)
        r.slot:Show()
        r.slot.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        ns.Compat.ApplySourceBadges(r.slot, it, true)
        if ns.Requests and ns.Requests.UpdateBadge then
          ns.Requests:UpdateBadge(r.slot, it.id, it.name, "mini", false, it.link)
        end
        r.title:SetText(it.name or "")
        r.title:SetTextColor(qr or 1, qg or 1, qb or 1)
        r.sub:SetText(formatRealmResultSub(it))
        r.topRight:SetText("x" .. tostring(it.count))
        r.topRight:SetTextColor(unpack(COLOR.gold))
        local rSum = ns.Requests and ns.Requests.GetItemSummary and ns.Requests:GetItemSummary(it.id, it.name, it.link) or nil
        if rSum and rSum.totalQty > 0 then
          local cHex = (rSum.myQty > 0) and "5ce1ff" or "6ef282"
          r.botRight:SetText("|cff" .. cHex .. ns.L("reqShortTag", rSum.myQty > 0 and rSum.myQty or rSum.othersQty) .. "|r")
        else
          r.botRight:SetText("")
        end
        r:Show()
      else
        r.pmEmpty = true
        r.pmLink = nil
        r.pmEntry = nil
        ns.Compat.ApplySourceBadges(r.slot, nil)
        if ns.Requests and ns.Requests.UpdateBadge then
          ns.Requests:UpdateBadge(r.slot, nil)
        end
        r:Hide()
      end
    end
    local hasQuery = (tostring(self.searchQuery or ""):match("^%s*(.-)%s*$") or "") ~= ""
    if #list == 0 then
      rp.hintText:SetText(hasQuery and ns.L("globalSearchNone") or ns.L("globalSearchAllHint"))
      rp.hintText:Show()
    else
      rp.hintText:Hide()
    end
    rp.pager:SetShown(maxLP > 1)
    rp.pager.prevBtn:SetEnabled(self.searchListPage > 1)
    rp.pager.nextBtn:SetEnabled(self.searchListPage < maxLP)
    rp.pager.label:SetText(string.format("%d / %d", self.searchListPage, maxLP))
  end -- if tab == "inbox" / "send" / "contacts" / "search"

  self:UpdateChrome()
  self:UpdateTrayText()
  self:UpdatePromptBar()
  if ns.Gamepad and ns.Gamepad.SyncSelection then
    local hadSel = ns.Gamepad.selectedNode ~= nil and ns.Gamepad.selectedHost == self.frame
    local ok = ns.Gamepad:SyncSelection()
    if hadSel and not ok and ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() and not self.bagFocus then
      local target = self:GetDefaultFocusNode()
      if target then ns.Gamepad:SelectNode(self.frame, target) end
    end
  end
end

function Panel:Relocalize()
  if not self.frame then return end
  if self.reqUI and self.reqUI.Relocalize then self.reqUI:Relocalize() end
  self:Refresh()
end

------------------------------------------------------------------------
-- Blizzard MailFrame hooks (100% read-only post-hooks)
------------------------------------------------------------------------

function Panel:InstallMailHooks()
  if self.mailHooksDone then return end
  self.mailHooksDone = true

  local mail = _G.MailFrame
  if type(mail) == "table" and type(mail.HookScript) == "function" then
    mail:HookScript("OnShow", function()
      if Panel.showingBlizzard then
        showReturnButton(true)
      elseif not ns.mailOpen and ns.db and ns.db.enabled and ns.db.autoOpen and not Panel.showingBlizzard then
        ns.mailOpen = true
        if ns.Engine and ns.Engine.OnMailShow then ns.Engine:OnMailShow() end
        Panel:ShowForMailbox()
      elseif ns.mailOpen and ns.db and ns.db.enabled and ns.db.replaceBlizzard ~= false and not Panel.showingBlizzard then
        Panel:SuppressBlizzardMail(true)
      end
    end)
    mail:HookScript("OnHide", function()
      Panel:OnMailClosed()
    end)
  end

  local openMail = _G.OpenMailFrame
  if type(openMail) == "table" and type(openMail.HookScript) == "function" then
    openMail:HookScript("OnShow", function()
      if Panel.blizzardSuppressed then Panel:SuppressBlizzardMail(true) end
    end)
  end
end

function Panel:ShowForMailbox()
  if ns.Settings and ns.Settings.window and ns.Settings.window:IsShown() then
    ns.Settings.window:Hide()
  end
  self:InstallMailHooks()
  if not self.frame then self:Create() end
  self.showingBlizzard = false
  showReturnButton(false)
  self:SetSendFeedback(nil, false)
  self:SetContactsFeedback(nil, false)
  self.contactsDeleteArmedUntil = 0
  self.toAuto = false
  self.subjAuto = false
  self.cleanArmedUntil = 0
  self.inboxPageNum = 1
  if ns.Reader and ns.Reader:IsOpen() then ns.Reader:Close() end

  if ns.db and ns.db.replaceBlizzard ~= false then
    self:SuppressBlizzardMail(true)
  end

  local wasShown = self.frame:IsShown()
  self._deferLayoutRefresh = true
  self:SelectTab("inbox")
  self._deferLayoutRefresh = false
  if not wasShown then
    self.frame:Show()
  else
    self:ApplySettings()
    self:ApplyPosition()
    self:Refresh()
  end

  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    C_Timer.After(0.05, function()
      if ns.mailOpen and Panel.frame and Panel.frame:IsShown() then
        if ns.db and ns.db.replaceBlizzard ~= false and not Panel.showingBlizzard then
          Panel:SuppressBlizzardMail(true)
        end
        if ns.db and ns.db.autoOpenBags ~= false and not ns.Compat.IsAnyBagOpen() then
          Panel.autoOpenedBags = ns.Compat.OpenBags()
          Panel:ApplyPosition()
        end
        if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() and not Panel.bagFocus then
          ns.Gamepad:SyncBridge()
          local target = Panel:GetDefaultFocusNode()
          if target then ns.Gamepad:SelectNode(Panel.frame, target) end
        end
      end
    end)
  elseif ns.db and ns.db.autoOpenBags ~= false and not ns.Compat.IsAnyBagOpen() then
    self.autoOpenedBags = ns.Compat.OpenBags()
    self:ApplyPosition()
  end
end

function Panel:OnMailClosed()
  ns.mailOpen = false
  self.showingBlizzard = false
  showReturnButton(false)
  if self.bagFocus then self:SetBagFocus(false) end
  if self.autoOpenedBags then
    self.autoOpenedBags = false
    ns.Compat.CloseBags()
  end
  if ns.Engine and ns.Engine:IsRunning() then ns.Engine:Stop(false) end
  if ns.Reader and ns.Reader:IsOpen() then ns.Reader:Close() end
  self:SuppressBlizzardMail(false)
  self:Hide()
end

function Panel:OnCombatChanged(inCombat)
  if inCombat then
    if type(GetCurrentKeyBoardFocus) == "function" then
      local focus = GetCurrentKeyBoardFocus()
      if focus and ((self.sendUI and (focus == self.sendUI.toEdit or focus == self.sendUI.subjEdit or focus == self.sendUI.bodyEdit))
          or (self.sendRight and (focus == self.sendRight.goldEdit or focus == self.sendRight.silverEdit or focus == self.sendRight.copperEdit))
          or (self.contactsUI and (focus == self.contactsUI.searchEdit or focus == self.contactsUI.addNameEdit or focus == self.contactsUI.addNoteEdit or focus == self.contactsUI.selNoteEdit))
          or (self.searchUI and focus == self.searchUI.searchEdit)) then
        if type(focus.ClearFocus) == "function" then pcall(focus.ClearFocus, focus) end
      end
    end
    self.bagFocus = false
    if self.bagReturnCatcher and self.bagReturnCatcher:IsShown() then
      self.bagReturnCatcher:Hide()
    end
    if ns.Send and ns.Send.IsSendingRequested and ns.Send:IsSendingRequested() then
      ns.Send:CancelRequestedJob()
      self:SetSendFeedback(ns.L("chatCombatBlocked"), true)
    elseif ns.Send and ns.Send.CancelRequestedJob then
      ns.Send:CancelRequestedJob()
    end
    self:CloseActivePopup()
  end
  if self.frame and self.frame:IsShown() then
    self:UpdateChrome()
    self:UpdateTrayText()
  end
end

function Panel:Hide()
  self.cleanArmedUntil = 0
  self.contactsDeleteArmedUntil = 0
  self._hoveredSlot = nil
  if self.SetActionCursor then self:SetActionCursor(nil) end
  if ns.Send and ns.Send.CancelRequestedJob then ns.Send:CancelRequestedJob() end
  if ns.Settings and ns.Settings.DisarmReset then ns.Settings:DisarmReset() end
  if self.bagFocus then self:SetBagFocus(false) end
  self:CloseActivePopup()
  if self.frame and self.frame:IsShown() then self.frame:Hide() end
end

function Panel:Toggle()
  if not self.frame then self:Create() end
  if self.frame:IsShown() then
    self:SwitchToBlizzardUI()
  else
    self:ShowForMailbox()
  end
end
