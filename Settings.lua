-- PadMail: Settings window (/pm) styled after NodeIcons & UsefulPlatesAndTooltips (/upt).
-- Native ButtonFrameTemplate chrome, black inset cards, gold caps section headers with subtle
-- hairlines, interactive live preview with animated SIMULATE run, full gamepad + mouse support,
-- and zero taint (no secure templates, no UISpecialFrames, no StaticPopup_Show).
local ADDON, ns = ...

local Settings = {
  window = nil,
  controls = {},
  previewMode = "inbox",   -- "inbox" | "send"
  previewInput = "gamepad", -- "gamepad" | "mouse"
  simTicker = nil,
  simStep = 0,
}
ns.Settings = Settings

local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROUNDED_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Rounded"

local WINDOW_WIDTH = 824
local WINDOW_HEIGHT = 572
local HEADER_HEIGHT = 28
local SWITCH_HEIGHT = 50
local PREVIEW_WIDTH = 296
local MARGIN = 10
local SIDE = 12
local ROW_HEIGHT = 26
local SCROLL_BAR_WIDTH = 16
local DISABLED_ALPHA = 0.35

local COLOR = {
  heading = { 1, 0.82, 0, 1 },
  muted   = { 0.63, 0.63, 0.63, 1 },
  track   = { 0.08, 0.08, 0.08, 1 },
  divider = { 1, 0.82, 0, 0.18 },
  green   = { 0.35, 0.90, 0.42, 1 },
  amber   = { 1.00, 0.68, 0.18, 1 },
  red     = { 0.96, 0.32, 0.32, 1 },
}

local LAYOUT = { label = 204, control = 224 }

local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

------------------------------------------------------------------------
-- Shared UI primitives (/upt & NodeIcons style)
------------------------------------------------------------------------

local function applyBackdrop(frame, alpha, thick)
  if type(frame) ~= "table" or type(frame.SetBackdrop) ~= "function" then return end
  frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true,
    tileSize = 16,
    edgeSize = thick and 16 or 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  frame:SetBackdropColor(0, 0, 0, alpha or 1)
  frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
end

local function makeButton(parent, text, width, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(width or 100, 22)
  if type(btn.SetText) == "function" then btn:SetText(text or "") end
  ns.Fonts:Button(btn)
  btn:SetScript("OnClick", onClick)
  return btn
end

local function fitButton(parent, text, minW, onClick)
  local btn = makeButton(parent, text, minW or 84, onClick)
  local fs = type(btn.GetFontString) == "function" and btn:GetFontString() or nil
  local w = fs and type(fs.GetStringWidth) == "function" and fs:GetStringWidth() or 0
  if type(w) == "number" then
    btn:SetWidth(math.max(minW or 84, math.ceil(w) + 24))
  end
  return btn
end

local function skinCheck(box)
  box:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
  box:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
  box:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
  box:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
  return box
end

local function skinSlider(slider, thickness, vertical)
  local track = slider.skinTrack
  if type(track) ~= "table" then
    track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(ROUNDED_TEX)
    slider.skinTrack = track
  end
  local sz = thickness or 6
  track:ClearAllPoints()
  if vertical then
    track:SetPoint("TOP", 0, 0)
    track:SetPoint("BOTTOM", 0, 0)
    track:SetWidth(sz)
  else
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(sz)
  end
  track:SetVertexColor(COLOR.track[1], COLOR.track[2], COLOR.track[3], COLOR.track[4])
  return slider
end

local function closeOnEscape(frame, onEscape)
  if type(frame) ~= "table" or type(frame.EnableKeyboard) ~= "function" then return end
  local function syncKeys()
    if ns.Compat.InCombat() then
      pcall(frame.EnableKeyboard, frame, false)
    elseif frame:IsShown() then
      pcall(frame.EnableKeyboard, frame, true)
      if type(frame.SetPropagateKeyboardInput) == "function" then
        pcall(frame.SetPropagateKeyboardInput, frame, true)
      end
    end
  end
  frame:HookScript("OnShow", syncKeys)
  frame:HookScript("OnHide", function()
    if not ns.Compat.InCombat() then pcall(frame.EnableKeyboard, frame, false) end
  end)
  frame:HookScript("OnKeyDown", function(self, key)
    if ns.Compat.InCombat() then return end
    if key == "ESCAPE" then
      if type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() then
        if type(self.SetPropagateKeyboardInput) == "function" then
          pcall(self.SetPropagateKeyboardInput, self, true)
        end
        return
      end
      if type(self.SetPropagateKeyboardInput) == "function" then
        pcall(self.SetPropagateKeyboardInput, self, false)
      end
      if type(onEscape) == "function" then onEscape(self) else self:Hide() end
    elseif type(self.SetPropagateKeyboardInput) == "function" then
      pcall(self.SetPropagateKeyboardInput, self, true)
    end
  end)
  local watcher = CreateFrame("Frame", nil, frame)
  pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_DISABLED")
  pcall(watcher.RegisterEvent, watcher, "PLAYER_REGEN_ENABLED")
  watcher:SetScript("OnEvent", syncKeys)
  syncKeys()
end

local function cardHeader(pane, text)
  local title = ns.Fonts:String(pane, "OVERLAY", "Normal")
  title:SetPoint("TOPLEFT", pane, "TOPLEFT", SIDE, -12)
  title:SetText(text)
  local rule = pane:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", pane, "TOPLEFT", 8, -34)
  rule:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -8, -34)
  return title, rule
end

local function cardHint(pane, text)
  local hint = ns.Fonts:String(pane, "OVERLAY", "DisableSmall")
  hint:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", SIDE, 12)
  hint:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -SIDE, 12)
  hint:SetJustifyH("LEFT")
  hint:SetWordWrap(true)
  hint:SetText(text)
  local rule = pane:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  rule:SetHeight(1)
  rule:SetPoint("BOTTOMLEFT", hint, "TOPLEFT", 0, 8)
  rule:SetPoint("RIGHT", pane, "RIGHT", -SIDE, 0)
  return hint, rule
end

local function sectionHeader(parent, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(20)
  row.label = ns.Fonts:String(row, "OVERLAY", "NormalSmall")
  row.label:SetPoint("LEFT", 0, 0)
  row.label:SetText(text)
  row.label:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])
  local rule = row:CreateTexture(nil, "ARTWORK")
  rule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  rule:SetHeight(1)
  rule:SetPoint("LEFT", row.label, "RIGHT", 8, 0)
  rule:SetPoint("RIGHT", row, "RIGHT", 0, 0)
  return row
end

local function scrollColumn(parent)
  local holder = CreateFrame("Frame", nil, parent)
  local scroll = CreateFrame("ScrollFrame", nil, holder)
  scroll:SetPoint("TOPLEFT", 0, 0)
  scroll:SetPoint("BOTTOMRIGHT", -SCROLL_BAR_WIDTH + 2, 0)
  scroll:EnableMouseWheel(true)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)

  local bar = CreateFrame("Slider", nil, holder)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(12)
  bar:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
  bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(1)
  bar.pmSkipPad = true
  if type(bar.SetThumbTexture) == "function" then
    bar:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Vertical")
  end
  skinSlider(bar, 6, true)

  local function offset()
    local v = type(scroll.GetVerticalScroll) == "function" and scroll:GetVerticalScroll() or 0
    return type(v) == "number" and v or 0
  end
  local function maxScroll()
    return math.max(0, (content:GetHeight() or 0) - (scroll:GetHeight() or 0))
  end
  local function sync()
    local mx = maxScroll()
    bar._sync = true
    bar:SetMinMaxValues(0, math.max(mx, 0.001))
    bar:SetShown(mx > 0)
    if offset() > mx and type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(mx)
    end
    bar:SetValue(mx - math.min(offset(), mx))
    bar._sync = false
  end
  scroll.pmSyncScroll = sync

  local function fitWidth()
    local w = type(scroll.GetWidth) == "function" and scroll:GetWidth() or 0
    if type(w) == "number" and w > 0 then content:SetWidth(w) end
  end
  scroll:SetScript("OnMouseWheel", function(_, delta)
    if type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(math.min(math.max(offset() - (delta or 0) * 26, 0), maxScroll()))
    end
    sync()
  end)
  scroll:SetScript("OnSizeChanged", function(_, width)
    if type(width) == "number" and width > 0 then content:SetWidth(width) else fitWidth() end
    sync()
  end)
  holder:SetScript("OnShow", function()
    fitWidth()
    sync()
  end)
  bar:SetScript("OnValueChanged", function(_, value)
    if bar._sync or type(value) ~= "number" then return end
    local mx = maxScroll()
    if type(scroll.SetVerticalScroll) == "function" then
      scroll:SetVerticalScroll(math.min(math.max(mx - value, 0), mx))
    end
  end)
  holder.scroll, holder.content, holder.bar = scroll, content, bar
  function holder:Fit(height)
    fitWidth()
    content:SetHeight(math.max(1, height))
    sync()
  end
  return holder
end

------------------------------------------------------------------------
-- Taint-free confirm modal (no StaticPopup_Show)
------------------------------------------------------------------------

local confirmDlg

local function showConfirm(title, message, acceptLabel, onAccept)
  if not confirmDlg then
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(100)
    local shade = catcher:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.45)
    catcher:Hide()

    local okTpl, box = pcall(CreateFrame, "Frame", "PadMailConfirm", catcher, "BackdropTemplate")
    if not okTpl or type(box) ~= "table" then box = CreateFrame("Frame", "PadMailConfirm", catcher) end
    box:SetSize(372, 138)
    box:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetFrameLevel(105)
    box:EnableMouse(true)
    box:SetClampedToScreen(true)
    applyBackdrop(box, 0.98, true)

    local heading = ns.Fonts:String(box, "OVERLAY", "Normal")
    heading:SetPoint("TOPLEFT", 16, -14)
    heading:SetPoint("RIGHT", -16, 0)
    heading:SetJustifyH("LEFT")
    heading:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])

    local rule = box:CreateTexture(nil, "ARTWORK")
    rule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 12, -34)
    rule:SetPoint("TOPRIGHT", -12, -34)

    local body = ns.Fonts:String(box, "OVERLAY", "HighlightSmall")
    body:SetPoint("TOPLEFT", 16, -44)
    body:SetWidth(340)
    body:SetJustifyH("LEFT")
    body:SetWordWrap(true)

    local function dismiss()
      box.pendingAccept = nil
      box:Hide()
      catcher:Hide()
    end
    catcher:SetScript("OnClick", dismiss)

    local cancelBtn = fitButton(box, ns.L("btnCancel"), 90, dismiss)
    cancelBtn:SetPoint("BOTTOMRIGHT", -14, 14)

    local acceptBtn = fitButton(box, ns.L("btnReset"), 110, function()
      local fn = box.pendingAccept
      dismiss()
      if type(fn) == "function" then fn() end
    end)
    acceptBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -8, 0)

    closeOnEscape(box, dismiss)
    confirmDlg = {
      catcher = catcher, box = box, heading = heading, body = body,
      acceptBtn = acceptBtn, cancelBtn = cancelBtn, dismiss = dismiss,
    }
  end
  local d = confirmDlg
  d.heading:SetText(title)
  d.body:SetText(message)
  d.acceptBtn:SetText(acceptLabel)
  d.cancelBtn:SetText(ns.L("btnCancel"))
  d.box.pendingAccept = onAccept
  d.catcher:Show()
  d.box:Show()
end

------------------------------------------------------------------------
-- LookRows-style settings row builders
------------------------------------------------------------------------

local function makeRow(parent, labelText, opts)
  opts = opts or {}
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(LAYOUT.label + LAYOUT.control + 40, ROW_HEIGHT)
  row.label = ns.Fonts:String(row, "OVERLAY", "Highlight")
  row.label:SetPoint("LEFT", 6, 0)
  row.label:SetWidth(LAYOUT.label - 10)
  row.label:SetJustifyH("LEFT")
  row.label:SetText(labelText)
  row.enabledIf = opts.enabledIf

  if opts.tooltip then
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(labelText, 1, 0.82, 0)
      GameTooltip:AddLine(opts.tooltip, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
  end

  function row:ApplyEnabled(widget)
    local enabled = true
    if type(self.enabledIf) == "function" then
      local ok, res = pcall(self.enabledIf)
      enabled = not ok or (res and true or false)
    end
    self:SetAlpha(enabled and 1 or DISABLED_ALPHA)
    if widget then
      widget.pmDimmed = not enabled
      widget:EnableMouse(enabled)
      if type(widget.EnableMouseWheel) == "function" then widget:EnableMouseWheel(enabled) end
    end
  end
  return row
end

local function checkRow(parent, labelText, get, set, opts)
  opts = opts or {}
  local row = makeRow(parent, labelText, opts)
  local box = CreateFrame("CheckButton", nil, row)
  box:SetSize(24, 24)
  box:SetPoint("LEFT", row, "LEFT", LAYOUT.label, 0)
  skinCheck(box)
  box:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
  end)
  function row:Refresh()
    box:SetChecked(get() and true or false)
    self:ApplyEnabled(box)
  end
  row.widget = box
  row:Refresh()
  return row
end

local function sliderRow(parent, labelText, minVal, maxVal, step, get, set, opts)
  opts = opts or {}
  local row = makeRow(parent, labelText, opts)
  local slider = CreateFrame("Slider", nil, row)
  slider:SetOrientation("HORIZONTAL")
  slider:SetSize(LAYOUT.control - 58, 18)
  slider:SetPoint("LEFT", row, "LEFT", LAYOUT.label + 2, 0)
  slider:SetMinMaxValues(minVal, maxVal)
  slider:SetValueStep(step)
  if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
  if type(slider.SetThumbTexture) == "function" then
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local thumb = slider:GetThumbTexture()
    if thumb and type(thumb.SetSize) == "function" then thumb:SetSize(18, 24) end
  end
  skinSlider(slider, 6, false)

  local valText = ns.Fonts:String(row, "OVERLAY", "HighlightSmall")
  valText:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  local suffix = opts.suffix or ""
  local function formatVal(v)
    if type(opts.format) == "function" then return opts.format(v) end
    return string.format("%d", math.floor(v + 0.5)) .. suffix
  end

  local updating = false
  slider:SetScript("OnValueChanged", function(_, value)
    if type(value) ~= "number" then return end
    local snapped = math.floor(value / step + 0.5) * step
    snapped = tonumber(string.format("%.4f", math.max(minVal, math.min(maxVal, snapped))))
    valText:SetText(formatVal(snapped))
    if updating then return end
    set(snapped)
  end)
  slider:SetScript("OnMouseWheel", function(self, delta)
    self:SetValue((self:GetValue() or minVal) + (delta or 0) * step)
  end)

  function row:Refresh()
    updating = true
    local v = tonumber(get()) or minVal
    slider:SetValue(v)
    valText:SetText(formatVal(v))
    updating = false
    self:ApplyEnabled(slider)
  end
  row.widget = slider
  row:Refresh()
  return row
end

local function choiceRow(parent, labelText, choices, get, set, opts)
  opts = opts or {}
  local row = makeRow(parent, labelText, opts)
  local btn = makeButton(row, "", 168, nil)
  btn:SetPoint("LEFT", row, "LEFT", LAYOUT.label, 0)

  local function currentIdx()
    local cur = get()
    for i, c in ipairs(choices) do
      if c.value == cur then return i end
    end
    return 1
  end

  local function stepChoice(delta)
    local idx = currentIdx() + (delta or 1)
    if idx > #choices then idx = 1 elseif idx < 1 then idx = #choices end
    set(choices[idx].value)
  end

  btn:SetScript("OnClick", function() stepChoice(1) end)
  btn.pmStepChoice = stepChoice

  function row:Refresh()
    local c = choices[currentIdx()]
    btn:SetText(c and c.label or "")
    self:ApplyEnabled(btn)
  end
  row.widget = btn
  row:Refresh()
  return row
end

------------------------------------------------------------------------
-- Live Preview Pane (Left Card)
------------------------------------------------------------------------

local function stopSimulation()
  if Settings.simTicker then
    if type(Settings.simTicker.Cancel) == "function" then Settings.simTicker:Cancel() end
    Settings.simTicker = nil
  end
  Settings.simStep = 0
  if Settings.simBtn then Settings.simBtn:SetText(ns.L("previewSimBtn")) end
end

function Settings:RefreshPreview()
  local pv = self.preview
  if not pv or not ns.db then return end
  local db = ns.db
  local enabled = db.enabled and true or false
  local expDays = tonumber(db.expiringDays) or 3
  local keep = tonumber(db.keepFreeSlots) or 0
  local alpha = math.max(0.5, math.min(1.0, (tonumber(db.panelAlpha) or 94) / 100))
  local compact = db.compactMode == true
  local showPad = (self.previewInput == "gamepad") or (db.alwaysShowHints == true)

  pv.mockCard:SetAlpha(enabled and 1 or 0.32)
  if type(pv.mockCard.SetBackdropColor) == "function" then
    pv.mockCard:SetBackdropColor(0.14, 0.11, 0.08, 0.96)
    if showPad then
      pv.mockCard:SetBackdropBorderColor(0.95, 0.78, 0.28, 1)
    else
      pv.mockCard:SetBackdropBorderColor(0.50, 0.42, 0.26, 0.95)
    end
  end
  if pv.mockParchment then
    pv.mockParchment:SetAlpha(math.max(0.72, alpha))
  end

  local isInbox = (self.previewMode == "inbox")
  pv.inboxBox:SetShown(isInbox)
  pv.sendBox:SetShown(not isInbox)

  local step = self.simStep or 0
  local totalMails = math.max(0, 12 - step)
  local mockMoney = math.max(0, 143208 - step * 11934)
  -- Sample expiring counts scale realistically with threshold slider
  local sampleExp = expDays <= 1 and 1 or (expDays <= 4 and 3 or (expDays <= 10 and 6 or 9))
  sampleExp = math.min(sampleExp, totalMails)
  local freeSlots = math.max(keep, 14 - math.floor(step * 0.5))

  pv.mailsText:SetText(ns.L("statusMails", totalMails, totalMails))
  pv.bagsText:SetText(ns.L("statusBagsFree", freeSlots))
  if freeSlots <= keep then
    pv.bagsText:SetTextColor(COLOR.red[1], COLOR.red[2], COLOR.red[3])
  elseif freeSlots <= keep + 4 then
    pv.bagsText:SetTextColor(COLOR.amber[1], COLOR.amber[2], COLOR.amber[3])
  else
    pv.bagsText:SetTextColor(COLOR.green[1], COLOR.green[2], COLOR.green[3])
  end
  pv.goldText:SetText(ns.Compat.FormatMoneyCompact(mockMoney))
  if sampleExp > 0 then
    pv.expText:SetText(ns.L("statusExpiring", sampleExp, expDays))
    pv.expText:SetTextColor(COLOR.amber[1], COLOR.amber[2], COLOR.amber[3])
  else
    pv.expText:SetText(ns.L("statusNoneExpiring"))
    pv.expText:SetTextColor(COLOR.muted[1], COLOR.muted[2], COLOR.muted[3])
  end

  local tileH = compact and 21 or 25
  local gap = compact and 3 or 4
  local y = 40
  local mockRows = {
    { label = ns.L("actTakeAll"), badge = tostring(totalMails), key = "PAD3" },
    { label = ns.L("actTakeMoney"), badge = ns.Compat.FormatMoneyCompact(mockMoney), key = "PAD4" },
    { label = ns.L("actTakeExpiring", expDays), badge = tostring(sampleExp), amber = sampleExp > 0 },
    { label = ns.L("actTakeAH"), badge = tostring(math.min(7, totalMails)) },
  }
  for i, r in ipairs(pv.mockTiles) do
    local data = mockRows[i]
    r:ClearAllPoints()
    r:SetHeight(tileH)
    r:SetPoint("TOPLEFT", pv.inboxBox, "TOPLEFT", 0, -y)
    r:SetPoint("TOPRIGHT", pv.inboxBox, "TOPRIGHT", 0, -y)
    local prefix = (showPad and data.key) and (ns.Compat.KeyGlyph(data.key, 13) .. " ") or ""
    r.label:SetText(prefix .. data.label)
    r.badge:SetText(data.badge)
    if data.amber then
      r.badge:SetTextColor(COLOR.amber[1], COLOR.amber[2], COLOR.amber[3])
      if type(r.SetBackdropBorderColor) == "function" then r:SetBackdropBorderColor(1, 0.68, 0.18, 0.9) end
    else
      r.badge:SetTextColor(1, 1, 1)
      if type(r.SetBackdropBorderColor) == "function" then r:SetBackdropBorderColor(0.30, 0.30, 0.35, 0.9) end
    end
    y = y + tileH + gap
  end

  if self.simTicker then
    pv.simBar:Show()
    pv.simBar:SetValue(step / 12)
    pv.simBar.text:SetText(ns.L("statusCollecting", step, 12))
  else
    pv.simBar:Hide()
  end

  pv.hintStrip:SetShown(showPad)
  if showPad then
    local G = ns.Compat.KeyGlyph
    pv.hintStrip:SetText(G("PADDUP", 12) .. " " .. G("PAD1", 12) .. " " .. G("PAD3", 12) .. " " .. G("PAD4", 12) .. " " .. G("PAD2", 12))
  end

  -- Highlight active preview mode buttons
  local function paintToggle(btn, active)
    local fs = type(btn.GetFontString) == "function" and btn:GetFontString() or nil
    if fs then
      if active then fs:SetTextColor(1, 1, 1) else fs:SetTextColor(1, 0.82, 0) end
    end
  end
  paintToggle(pv.btnInbox, self.previewMode == "inbox")
  paintToggle(pv.btnSend, self.previewMode == "send")
  paintToggle(pv.btnPad, self.previewInput == "gamepad")
  paintToggle(pv.btnMouse, self.previewInput == "mouse")
end

local function startSimulation()
  stopSimulation()
  Settings.previewMode = "inbox"
  Settings.simStep = 0
  if type(C_Timer) ~= "table" or type(C_Timer.NewTicker) ~= "function" then
    Settings:RefreshPreview()
    return
  end
  if Settings.simBtn then Settings.simBtn:SetText(ns.L("previewStopBtn")) end
  Settings.simTicker = C_Timer.NewTicker(0.28, function()
    Settings.simStep = Settings.simStep + 1
    Settings:RefreshPreview()
    if Settings.simStep >= 12 then
      stopSimulation()
      Settings:RefreshPreview()
    end
  end)
  Settings:RefreshPreview()
end

local function buildPreviewPane(pane)
  applyBackdrop(pane, 1)
  cardHeader(pane, ns.L("previewTitle"))

  local cardW = PREVIEW_WIDTH - 2 * SIDE
  local okMock, mock = pcall(CreateFrame, "Frame", nil, pane, "BackdropTemplate")
  if not okMock or type(mock) ~= "table" then mock = CreateFrame("Frame", nil, pane) end
  mock:SetSize(cardW, 238)
  mock:SetPoint("TOP", pane, "TOP", 0, -44)
  applyBackdrop(mock, 0.94, false)

  local mTitle = ns.Fonts:String(mock, "OVERLAY", "NormalSmall")
  mTitle:SetPoint("TOPLEFT", 10, -8)
  mTitle:SetText("PadMail")
  mTitle:SetTextColor(1, 0.82, 0)

  local mRule = mock:CreateTexture(nil, "ARTWORK")
  mRule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  mRule:SetHeight(1)
  mRule:SetPoint("TOPLEFT", 8, -24)
  mRule:SetPoint("TOPRIGHT", -8, -24)

  -- Mock Inbox view (warm WoW parchment interior)
  local inboxBox = CreateFrame("Frame", nil, mock)
  inboxBox:SetPoint("TOPLEFT", 8, -28)
  inboxBox:SetPoint("BOTTOMRIGHT", -8, 22)

  local mockParchment = mock:CreateTexture(nil, "BACKGROUND", nil, 1)
  mockParchment:SetPoint("TOPLEFT", 7, -64)
  mockParchment:SetPoint("BOTTOMRIGHT", -7, 22)
  local okAtlas = type(mockParchment.SetAtlas) == "function" and pcall(mockParchment.SetAtlas, mockParchment, "QuestBG-Parchment")
  if not okAtlas then
    mockParchment:SetTexture("Interface\\QuestFrame\\QuestBG")
    mockParchment:SetTexCoord(0.02, 0.62, 0.02, 0.72)
  end
  mockParchment:SetVertexColor(0.95, 0.90, 0.78, 0.98)

  local mailsText = ns.Fonts:String(inboxBox, "OVERLAY", "HighlightSmall")
  mailsText:SetPoint("TOPLEFT", 2, -2)
  local bagsText = ns.Fonts:String(inboxBox, "OVERLAY", "HighlightSmall")
  bagsText:SetPoint("TOPRIGHT", -2, -2)
  local goldText = ns.Fonts:String(inboxBox, "OVERLAY", "HighlightSmall")
  goldText:SetPoint("TOPLEFT", 2, -18)
  local expText = ns.Fonts:String(inboxBox, "OVERLAY", "HighlightSmall")
  expText:SetPoint("TOPRIGHT", -2, -18)

  local mockTiles = {}
  for i = 1, 4 do
    local okT, t = pcall(CreateFrame, "Frame", nil, inboxBox, "BackdropTemplate")
    if not okT or type(t) ~= "table" then t = CreateFrame("Frame", nil, inboxBox) end
    if type(t.SetBackdrop) == "function" then
      t:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      t:SetBackdropColor(0.11, 0.11, 0.14, 0.92)
      t:SetBackdropBorderColor(0.30, 0.30, 0.35, 0.9)
    end
    t.label = ns.Fonts:String(t, "OVERLAY", "HighlightSmall")
    t.label:SetPoint("LEFT", 6, 0)
    t.badge = ns.Fonts:String(t, "OVERLAY", "HighlightSmall")
    t.badge:SetPoint("RIGHT", -6, 0)
    mockTiles[i] = t
  end

  local simBar = CreateFrame("StatusBar", nil, inboxBox)
  simBar:SetHeight(16)
  simBar:SetPoint("BOTTOMLEFT", 0, 2)
  simBar:SetPoint("BOTTOMRIGHT", 0, 2)
  simBar:SetStatusBarTexture(WHITE)
  simBar:SetStatusBarColor(0.88, 0.68, 0.12, 0.92)
  simBar:SetMinMaxValues(0, 1)
  simBar.text = ns.Fonts:String(simBar, "OVERLAY", "HighlightSmall")
  simBar.text:SetPoint("CENTER")
  simBar:Hide()

  -- Mock Send view
  local sendBox = CreateFrame("Frame", nil, mock)
  sendBox:SetPoint("TOPLEFT", 8, -28)
  sendBox:SetPoint("BOTTOMRIGHT", -8, 22)
  sendBox:Hide()

  local sHead = sectionHeader(sendBox, ns.L("sendAltsHeader"))
  sHead:SetPoint("TOPLEFT", 0, 0)
  sHead:SetPoint("TOPRIGHT", 0, 0)
  local sampleAlts = {
    "|cffffd200* |r|cffc79c6eBankship|r",
    "|cff69ccf0Frostalt|r",
    "|cfffff569Herbalt|r",
  }
  for i, line in ipairs(sampleAlts) do
    local fs = ns.Fonts:String(sendBox, "OVERLAY", "HighlightSmall")
    fs:SetPoint("TOPLEFT", 6, -20 - (i - 1) * 18)
    fs:SetText(line)
  end
  local sAtt = sectionHeader(sendBox, ns.L("sendAttachHeader"))
  sAtt:SetPoint("TOPLEFT", 0, -82)
  sAtt:SetPoint("TOPRIGHT", 0, -82)
  local sAttLine = ns.Fonts:String(sendBox, "OVERLAY", "DisableSmall")
  sAttLine:SetPoint("TOPLEFT", 4, -104)
  sAttLine:SetPoint("TOPRIGHT", -4, -104)
  sAttLine:SetJustifyH("LEFT")
  sAttLine:SetWordWrap(true)
  sAttLine:SetText("[" .. ns.L("sendAttachTrade") .. "]  [" .. ns.L("sendAttachBoE") .. "]  [" .. ns.L("sendAttachConsum") .. "]")

  local hintStrip = ns.Fonts:String(mock, "OVERLAY", "DisableSmall")
  hintStrip:SetPoint("BOTTOMLEFT", 8, 6)
  hintStrip:SetPoint("BOTTOMRIGHT", -8, 6)
  hintStrip:SetJustifyH("CENTER")

  -- PREVIEW MODE controls
  local tryHead = sectionHeader(pane, ns.L("previewTry"))
  tryHead:SetPoint("TOPLEFT", mock, "BOTTOMLEFT", 0, -10)
  tryHead:SetPoint("RIGHT", pane, "RIGHT", -SIDE, 0)

  local halfW = math.floor((cardW - 6) / 2)
  local btnInbox = makeButton(pane, ns.L("previewInbox"), halfW, function()
    Settings.previewMode = "inbox"
    Settings:RefreshPreview()
  end)
  btnInbox:SetPoint("TOPLEFT", tryHead, "BOTTOMLEFT", 0, -6)
  local btnSend = makeButton(pane, ns.L("previewSend"), halfW, function()
    stopSimulation()
    Settings.previewMode = "send"
    Settings:RefreshPreview()
  end)
  btnSend:SetPoint("LEFT", btnInbox, "RIGHT", 6, 0)

  local btnPad = makeButton(pane, ns.L("previewGamepad"), halfW, function()
    Settings.previewInput = "gamepad"
    Settings:RefreshPreview()
  end)
  btnPad:SetPoint("TOPLEFT", btnInbox, "BOTTOMLEFT", 0, -6)
  local btnMouse = makeButton(pane, ns.L("previewMouse"), halfW, function()
    Settings.previewInput = "mouse"
    Settings:RefreshPreview()
  end)
  btnMouse:SetPoint("LEFT", btnPad, "RIGHT", 6, 0)

  -- SIMULATE block
  local sim = CreateFrame("Frame", nil, pane)
  sim:SetPoint("TOPLEFT", btnPad, "BOTTOMLEFT", 0, -12)
  sim:SetPoint("RIGHT", pane, "RIGHT", -SIDE, 0)
  sim:SetHeight(24)

  local simHead = ns.Fonts:String(sim, "OVERLAY", "NormalSmall")
  simHead:SetPoint("LEFT", 0, 0)
  simHead:SetText(ns.L("previewSimulate"))
  simHead:SetTextColor(COLOR.heading[1], COLOR.heading[2], COLOR.heading[3])

  local simBtn = makeButton(sim, ns.L("previewSimBtn"), 96, function()
    if Settings.simTicker then
      stopSimulation()
      Settings:RefreshPreview()
    else
      startSimulation()
    end
  end)
  simBtn:SetHeight(20)
  simBtn:SetPoint("RIGHT", sim, "RIGHT", 0, 0)
  Settings.simBtn = simBtn

  local simRule = sim:CreateTexture(nil, "ARTWORK")
  simRule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  simRule:SetHeight(1)
  simRule:SetPoint("LEFT", simHead, "RIGHT", 8, 0)
  simRule:SetPoint("RIGHT", simBtn, "LEFT", -8, 0)

  cardHint(pane, ns.L("previewHint"))

  Settings.preview = {
    mockCard = mock, mockParchment = mockParchment, inboxBox = inboxBox, sendBox = sendBox,
    mailsText = mailsText, bagsText = bagsText, goldText = goldText, expText = expText,
    mockTiles = mockTiles, simBar = simBar, hintStrip = hintStrip,
    btnInbox = btnInbox, btnSend = btnSend, btnPad = btnPad, btnMouse = btnMouse,
  }
end

------------------------------------------------------------------------
-- Settings Pane (Right Card)
------------------------------------------------------------------------

local function buildSettingsPane(area)
  applyBackdrop(area, 1)
  cardHeader(area, ns.L("actSettings"))

  local column = scrollColumn(area)
  column:SetPoint("TOPLEFT", area, "TOPLEFT", 6, -40)
  column:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -6, 42)
  local content = column.content

  Settings.controls = {}
  local function enabledCheck() return ns.db and ns.db.enabled end
  local function place(row, y, height)
    Settings.controls[#Settings.controls + 1] = row
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -y)
    row:SetPoint("RIGHT", content, "RIGHT", -6, 0)
    return y + (height or ROW_HEIGHT)
  end
  local function section(y, title)
    if y > 0 then y = y + 8 end
    return place(sectionHeader(content, title), y, 24)
  end

  local y = section(0, ns.L("setSecGeneral"))
  y = place(checkRow(content, ns.L("setReplaceBlizzard"),
    function() return ns.db.replaceBlizzard ~= false end,
    function(v) ns.Set("replaceBlizzard", v) end,
    { tooltip = ns.L("setReplaceBlizzardTip"), enabledIf = enabledCheck }), y)

  y = place(checkRow(content, ns.L("setAutoOpen"),
    function() return ns.db.autoOpen end,
    function(v) ns.Set("autoOpen", v) end,
    { tooltip = ns.L("setAutoOpenTip"), enabledIf = enabledCheck }), y)

  y = place(choiceRow(content, ns.L("setLanguage"), {
    { value = "auto", label = ns.L("langAuto") },
    { value = "enUS", label = ns.L("langEN") },
    { value = "plPL", label = ns.L("langPL") },
  }, function() return ns.db.language end,
    function(v) ns.Set("language", v) end,
    { tooltip = ns.L("setLanguageTip") }), y, 28)

  y = section(y, ns.L("setSecCollection"))
  y = place(sliderRow(content, ns.L("setExpiringDays"), 1, 29, 1,
    function() return ns.db.expiringDays end,
    function(v) ns.Set("expiringDays", v) end,
    { suffix = ns.L("unitDays"), tooltip = ns.L("setExpiringDaysTip"), enabledIf = enabledCheck }), y, 30)

  y = place(checkRow(content, ns.L("setWarnExpiring"),
    function() return ns.db.warnExpiring end,
    function(v) ns.Set("warnExpiring", v) end,
    { tooltip = ns.L("setWarnExpiringTip"), enabledIf = enabledCheck }), y)

  y = place(sliderRow(content, ns.L("setKeepFreeSlots"), 0, 16, 1,
    function() return ns.db.keepFreeSlots end,
    function(v) ns.Set("keepFreeSlots", v) end,
    { tooltip = ns.L("setKeepFreeSlotsTip"), enabledIf = enabledCheck }), y, 30)

  y = place(checkRow(content, ns.L("setMoneyWhenFull"),
    function() return ns.db.moneyWhenFull end,
    function(v) ns.Set("moneyWhenFull", v) end,
    { tooltip = ns.L("setMoneyWhenFullTip"), enabledIf = enabledCheck }), y)

  y = place(checkRow(content, ns.L("setAutoCollectMoney"),
    function() return ns.db.autoCollectMoney end,
    function(v) ns.Set("autoCollectMoney", v) end,
    { tooltip = ns.L("setAutoCollectMoneyTip"), enabledIf = enabledCheck }), y)

  y = place(checkRow(content, ns.L("setAutoRefresh"),
    function() return ns.db.autoRefresh end,
    function(v) ns.Set("autoRefresh", v) end,
    { tooltip = ns.L("setAutoRefreshTip"), enabledIf = enabledCheck }), y)

  y = place(checkRow(content, ns.L("setSkipUnreadClean"),
    function() return ns.db.skipUnreadClean end,
    function(v) ns.Set("skipUnreadClean", v) end,
    { tooltip = ns.L("setSkipUnreadCleanTip"), enabledIf = enabledCheck }), y)

  y = place(sliderRow(content, ns.L("setLootSpeed"), 0.15, 0.60, 0.05,
    function() return ns.db.lootInterval end,
    function(v) ns.Set("lootInterval", v) end,
    { format = function(v) return string.format("%.2fs", v) end,
      tooltip = ns.L("setLootSpeedTip"), enabledIf = enabledCheck }), y, 30)

  y = place(checkRow(content, ns.L("setPrintSummary"),
    function() return ns.db.printSummary end,
    function(v) ns.Set("printSummary", v) end,
    { tooltip = ns.L("setPrintSummaryTip"), enabledIf = enabledCheck }), y)

  y = place(checkRow(content, ns.L("setPlaySound"),
    function() return ns.db.playSound end,
    function(v) ns.Set("playSound", v) end,
    { tooltip = ns.L("setPlaySoundTip"), enabledIf = enabledCheck }), y)

  y = section(y, ns.L("setSecGamepad"))
  y = place(checkRow(content, ns.L("setAlwaysShowHints"),
    function() return ns.db.alwaysShowHints end,
    function(v) ns.Set("alwaysShowHints", v) end,
    { tooltip = ns.L("setAlwaysShowHintsTip"), enabledIf = enabledCheck }), y)

  y = section(y, ns.L("setSecAppearance"))
  y = place(sliderRow(content, ns.L("setPanelScale"), 75, 135, 5,
    function() return ns.db.panelScale end,
    function(v) ns.Set("panelScale", v) end,
    { suffix = "%", tooltip = ns.L("setPanelScaleTip"), enabledIf = enabledCheck }), y, 30)

  y = place(sliderRow(content, ns.L("setPanelAlpha"), 50, 100, 5,
    function() return ns.db.panelAlpha end,
    function(v) ns.Set("panelAlpha", v) end,
    { suffix = "%", tooltip = ns.L("setPanelAlphaTip"), enabledIf = enabledCheck }), y, 30)

  y = place(checkRow(content, ns.L("setCompactMode"),
    function() return ns.db.compactMode end,
    function(v) ns.Set("compactMode", v) end,
    { tooltip = ns.L("setCompactModeTip"), enabledIf = enabledCheck }), y)

  column:Fit(y + 12)

  -- Footer: pad hint (left) + Reset defaults button (right)
  local padHint = ns.Fonts:String(area, "OVERLAY", "DisableSmall")
  padHint:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", 12, 14)
  padHint:SetPoint("RIGHT", area, "RIGHT", -156, 0)
  padHint:SetJustifyH("LEFT")
  Settings.padHint = padHint

  local resetBtn = fitButton(area, ns.L("btnReset"), 126, function()
    showConfirm(ns.L("confirmResetTitle"), ns.L("confirmResetMsg"), ns.L("btnReset"), function()
      ns.ResetDefaults()
    end)
  end)
  resetBtn:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -10, 10)
end

------------------------------------------------------------------------
-- Saved window position & creation
------------------------------------------------------------------------

local function applyWindowPoint(win)
  win:ClearAllPoints()
  local p = ns.db and ns.db.window
  if type(p) == "table" and VALID_POINTS[p.point] and type(p.x) == "number" and type(p.y) == "number" then
    win:SetPoint(p.point, UIParent, VALID_POINTS[p.relPoint] and p.relPoint or p.point, p.x, p.y)
  else
    win:SetPoint("CENTER")
  end
end

local function rememberWindowPoint(win)
  if not ns.db or type(win.GetPoint) ~= "function" then return end
  local point, _, relPoint, x, y = win:GetPoint(1)
  if VALID_POINTS[point] and type(x) == "number" and type(y) == "number" then
    ns.db.window = {
      point = point,
      relPoint = VALID_POINTS[relPoint] and relPoint or point,
      x = x,
      y = y,
    }
  end
end

function Settings:Create()
  local okTpl, f = pcall(CreateFrame, "Frame", "PadMailSettingsWindow", UIParent, "ButtonFrameTemplate")
  local nativeChrome = okTpl and type(f) == "table"
  if not nativeChrome then
    local okBg, fb = pcall(CreateFrame, "Frame", "PadMailSettingsWindow", UIParent, "BackdropTemplate")
    f = (okBg and type(fb) == "table") and fb or CreateFrame("Frame", "PadMailSettingsWindow", UIParent)
    applyBackdrop(f, 0.97, true)
  else
    if type(ButtonFrameTemplate_HidePortrait) == "function" then ButtonFrameTemplate_HidePortrait(f) end
    if type(f.Inset) == "table" then f.Inset:Hide() end
  end

  self.window = f
  f:Hide()
  f:SetSize(WINDOW_WIDTH, WINDOW_HEIGHT)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(selfFrame)
    if type(selfFrame.StopMovingOrSizing) == "function" then selfFrame:StopMovingOrSizing() end
    rememberWindowPoint(selfFrame)
  end)
  applyWindowPoint(f)
  closeOnEscape(f)

  if nativeChrome and (type(f.SetTitle) == "function" or type(f.TitleText) == "table") then
    if type(f.SetTitle) == "function" then f:SetTitle("PadMail") else f.TitleText:SetText("PadMail") end
    if type(f.CloseButton) == "table" then
      f.CloseButton:SetScript("OnClick", function() f:Hide() end)
      f.CloseButton.pmSkipPad = true
    end
  end

  -- Master switch strip
  local topY = HEADER_HEIGHT
  local master = CreateFrame("CheckButton", nil, f)
  master:SetSize(24, 24)
  master:SetPoint("TOPLEFT", MARGIN + 10, -(topY + 6))
  skinCheck(master)
  master.label = ns.Fonts:String(master, "OVERLAY", "Highlight")
  master.label:SetPoint("LEFT", master, "RIGHT", 4, 0)
  master.label:SetText(ns.L("setEnableAddon"))
  master:SetScript("OnClick", function(selfBox)
    ns.Set("enabled", selfBox:GetChecked() and true or false)
  end)
  self.masterSwitch = master

  local statusLine = ns.Fonts:String(f, "OVERLAY", "DisableSmall")
  statusLine:SetPoint("TOPLEFT", MARGIN + 38, -(topY + 29))
  statusLine:SetPoint("TOPRIGHT", -140, -(topY + 29))
  statusLine:SetJustifyH("LEFT")
  self.statusLine = statusLine

  local versionText = ns.Fonts:String(f, "OVERLAY", "DisableSmall")
  versionText:SetPoint("TOPRIGHT", -MARGIN - 10, -(topY + 12))
  versionText:SetText("v" .. tostring(ns.VERSION or "0.1.0"))

  local switchRule = f:CreateTexture(nil, "ARTWORK")
  switchRule:SetColorTexture(COLOR.divider[1], COLOR.divider[2], COLOR.divider[3], COLOR.divider[4])
  switchRule:SetHeight(1)
  switchRule:SetPoint("TOPLEFT", MARGIN, -(topY + SWITCH_HEIGHT - 2))
  switchRule:SetPoint("TOPRIGHT", -MARGIN, -(topY + SWITCH_HEIGHT - 2))

  local summaryY = topY + SWITCH_HEIGHT + 4
  local summary = ns.Fonts:String(f, "OVERLAY", "HighlightSmall")
  summary:SetPoint("TOPLEFT", MARGIN + 4, -summaryY)
  summary:SetPoint("TOPRIGHT", -MARGIN - 4, -summaryY)
  summary:SetJustifyH("LEFT")
  summary:SetText(ns.L("addonSummary"))

  local cardsTop = summaryY + 24
  local okPane, pane = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okPane or type(pane) ~= "table" then pane = CreateFrame("Frame", nil, f) end
  pane:SetPoint("TOPLEFT", MARGIN, -cardsTop)
  pane:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)
  pane:SetWidth(PREVIEW_WIDTH)
  buildPreviewPane(pane)
  self.previewPane = pane

  local okArea, area = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okArea or type(area) ~= "table" then area = CreateFrame("Frame", nil, f) end
  area:SetPoint("TOPLEFT", pane, "TOPRIGHT", MARGIN, 0)
  area:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
  buildSettingsPane(area)
  self.settingsArea = area

  f.pmPadActive = true
  ns.Gamepad:Attach(f, function(selfFrame, key)
    if key == "PAD2" then
      if confirmDlg and confirmDlg.box:IsShown() then
        confirmDlg.dismiss()
      else
        selfFrame:Hide()
      end
      return true
    end
    return ns.Gamepad:Navigate(selfFrame, key)
  end)

  f:HookScript("OnShow", function()
    self.previewInput = ns.Compat.IsGamepadMode() and "gamepad" or "mouse"
    self:Refresh()
    ns.Gamepad:SyncFramePad(f)
  end)
  f:HookScript("OnHide", function()
    stopSimulation()
    if confirmDlg and confirmDlg.dismiss then confirmDlg.dismiss() end
  end)

  self:Refresh()
  return f
end

function Settings:Refresh()
  if not self.window or not ns.db then return end
  if self.masterSwitch then self.masterSwitch:SetChecked(ns.db.enabled and true or false) end
  if self.statusLine then
    self.statusLine:SetText(ns.db.enabled and ns.L("statusRunning") or ns.L("statusSwitchedOff"))
  end
  for _, ctrl in ipairs(self.controls) do
    if type(ctrl.Refresh) == "function" then ctrl:Refresh() end
  end
  if self.padHint then
    if ns.Compat.ShouldShowGamepadHints() then
      local G = ns.Compat.KeyGlyph
      self.padHint:SetText(ns.L("hintSettings",
        G("PADDUP", 14), G("PADDDOWN", 14), G("PADDLEFT", 14), G("PADDRIGHT", 14), G("PAD1", 14), G("PAD2", 14)))
      self.padHint:Show()
    else
      self.padHint:Hide()
    end
  end
  self:RefreshPreview()
end

-- Rebuild settings window cleanly on language change so every label, tooltip & choice updates live.
function Settings:Relocalize()
  if not self.window then return end
  local wasShown = self.window:IsShown()
  stopSimulation()
  self.window:Hide()
  self.window:SetParent(nil)
  self.window = nil
  self.controls = {}
  self.preview = nil
  if wasShown then self:Open() end
end

function Settings:Open()
  if not self.window then self:Create() end
  self.window:Show()
end

function Settings:Toggle()
  if not self.window then self:Create() end
  if self.window:IsShown() then self.window:Hide() else self.window:Show() end
end

-- Register Options > AddOns launcher (taint-free: addSearchTags = false, deferred open).
function Settings:RegisterOptionsLauncher()
  local function openDeferred()
    local function show()
      if not (Settings.window and Settings.window:IsShown()) then Settings:Open() end
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
      C_Timer.After(0, show)
    else
      show()
    end
  end
  if type(_G.Settings) == "table"
      and type(_G.Settings.RegisterVerticalLayoutCategory) == "function"
      and type(_G.Settings.RegisterInitializer) == "function"
      and type(_G.Settings.RegisterAddOnCategory) == "function"
      and type(CreateSettingsButtonInitializer) == "function" then
    local cat = _G.Settings.RegisterVerticalLayoutCategory("PadMail")
    local init = CreateSettingsButtonInitializer("PadMail", ns.L("btnOpenSettings"), openDeferred,
      ns.L("openSettingsTip"), false)
    _G.Settings.RegisterInitializer(cat, init)
    _G.Settings.RegisterAddOnCategory(cat)
    return true
  end
  return false
end
