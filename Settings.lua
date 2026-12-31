-- PadMail: Shared DRY Settings UI (embedded as 3rd mailbox tab AND standalone /pm window),
-- plus Profession Mail Routing override picker (dropdown of alts + optional manual nick)
-- and Blizzard Options > AddOns launcher.
local _, ns = ...

local SettingsUI = {
  views = {},
  window = nil,
  optionsRegistered = false,
}
ns.Settings = SettingsUI

local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIN_W = 724
local WIN_H = 512
local RIGHT_W = 336

local COLOR = {
  gold    = { 1.00, 0.85, 0.30, 1.00 },
  cream   = { 0.96, 0.92, 0.84, 1.00 },
  muted   = { 0.85, 0.80, 0.70, 1.00 },
  green   = { 0.36, 0.92, 0.42, 1.00 },
  rowBg   = { 0.19, 0.14, 0.09, 0.96 },
  rowHov  = { 0.31, 0.23, 0.10, 0.98 },
  rowBd   = { 0.42, 0.32, 0.18, 1.00 },
  hotBg   = { 0.26, 0.18, 0.09, 0.98 },
  hotBd   = { 0.80, 0.62, 0.28, 1.00 },
  barBg   = { 0.07, 0.05, 0.04, 0.94 },
  barBd   = { 0.36, 0.28, 0.18, 0.95 },
  insetBg = { 0.11, 0.08, 0.05, 0.95 },
  insetBd = { 0.42, 0.32, 0.18, 1.00 },
  pillBg  = { 0.09, 0.07, 0.05, 0.98 },
  pillBd  = { 0.55, 0.43, 0.24, 1.00 },
  popBg   = { 0.09, 0.07, 0.05, 0.98 },
  popBd   = { 0.86, 0.68, 0.28, 1.00 },
  ink     = { 0.14, 0.08, 0.02, 1.00 },
  inkRule = { 0.24, 0.15, 0.05, 0.60 },
}
SettingsUI.COLOR = COLOR

-- Language choices come directly from ns.LOCALE_LIST (single source of truth in Locale.lua).

local function setShadow(fs)
  if type(fs) == "table" and type(fs.SetShadowOffset) == "function" then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
  return fs
end

local function makeSection(parent, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(15)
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

local function makeWoWButton(parent, w, h, text, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(w, h)
  if type(btn.SetText) == "function" then btn:SetText(text or "") end
  ns.Fonts:Button(btn, h <= 22)
  btn.pmHideFocusGlyph = true
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function setRowHovered(row, hovered)
  if type(row.SetBackdropColor) ~= "function" then return end
  if hovered then
    row:SetBackdropColor(unpack(COLOR.rowHov))
    row:SetBackdropBorderColor(1, 0.85, 0.30, 1)
  else
    row:SetBackdropColor(unpack(row.pmBaseBg))
    row:SetBackdropBorderColor(unpack(row.pmBaseBd))
  end
end

local function makeRowButton(parent, height, isHighlight, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(height)
  btn.pmBaseBg = isHighlight and COLOR.hotBg or COLOR.rowBg
  btn.pmBaseBd = isHighlight and COLOR.hotBd or COLOR.rowBd
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(btn.pmBaseBg))
    btn:SetBackdropBorderColor(unpack(btn.pmBaseBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, isHighlight and "hotBg" or "rowBg", isHighlight and "hotBd" or "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end
  btn.pmHideFocusGlyph = true
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  btn:SetScript("OnEnter", function(self)
    setRowHovered(self, true)
  end)
  btn:SetScript("OnLeave", function(self)
    setRowHovered(self, false)
  end)
  return btn
end

local function makeToggleRow(parent, height, isHighlight, labelKey, getVal, setVal)
  local chk
  local function toggleValue()
    setVal(not getVal())
    if chk and type(chk.SetChecked) == "function" then
      chk:SetChecked(getVal() == true)
    end
    ns.Compat.PlaySound("click")
  end

  local row = makeRowButton(parent, height, isHighlight, toggleValue)
  row.label = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
  row.label:SetPoint("LEFT", 8, 0)
  row.label:SetPoint("RIGHT", -34, 0)
  row.label:SetJustifyH("LEFT")
  row.label:SetMaxLines(1)
  row.label:SetWordWrap(false)
  row.label:SetTextColor(unpack(isHighlight and COLOR.gold or COLOR.cream))
  row.pmLabelKey = labelKey

  local chkSz = math.max(17, math.min(22, (height or 21) - 1))
  chk = ns.Compat.CreateCheckButton(row, chkSz)
  chk:SetPoint("RIGHT", row, "RIGHT", -5, 0)
  chk.pmSkipPad = true
  chk.pmPadFocus = false
  chk:SetScript("OnClick", toggleValue)
  chk:SetScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  chk:SetScript("OnEnter", function()
    setRowHovered(row, true)
  end)
  chk:SetScript("OnLeave", function()
    if not (type(row.IsMouseOver) == "function" and row:IsMouseOver()) then
      setRowHovered(row, false)
    end
  end)
  row:HookScript("OnEnter", function()
    if type(chk.LockHighlight) == "function" then chk:LockHighlight() end
  end)
  row:HookScript("OnLeave", function()
    if type(chk.UnlockHighlight) == "function" then chk:UnlockHighlight() end
  end)
  row.chk = chk

  -- Intentionally no pmStepChoice: [A] toggles, while D-Pad Left/Right crosses cleanly between panes.
  row.pmRefresh = function()
    if type(row.SetBackdropColor) == "function" then
      row:SetBackdropColor(unpack(row.pmBaseBg))
      row:SetBackdropBorderColor(unpack(row.pmBaseBd))
    end
    row.label:SetText(ns.L(labelKey))
    if type(chk.SetChecked) == "function" then
      chk:SetChecked(getVal() == true)
    end
  end
  return row
end

local function makeStepperRow(parent, height, labelKey, stepFn, formatFn, canStepFn, pillW)
  local row = makeRowButton(parent, height, false, function(_, mouseBtn)
    stepFn(mouseBtn == "RightButton" and -1 or 1)
    ns.Compat.PlaySound("click")
  end)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local arrSz = math.max(15, math.min(20, (height or 21) - 3))
  local pillH = math.max(15, math.min(18, (height or 21) - 4))

  local nextBtn = ns.Compat.CreateArrowButton(row, "right", arrSz, function()
    stepFn(1)
    ns.Compat.PlaySound("click")
  end)
  nextBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  nextBtn.pmSkipPad = true
  nextBtn.pmPadFocus = false

  local okP, pill = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
  if not okP or type(pill) ~= "table" then pill = CreateFrame("Frame", nil, row) end
  pill:SetSize(pillW or 74, pillH)
  pill:SetPoint("RIGHT", nextBtn, "LEFT", -2, 0)
  if type(pill.SetBackdrop) == "function" then
    pill:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    pill:SetBackdropColor(unpack(COLOR.pillBg))
    pill:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(pill, "pillBg", "pillBd")
    end
  end
  pill.text = setShadow(ns.Fonts:String(pill, "OVERLAY", "HighlightSmall"))
  pill.text:SetPoint("LEFT", 3, 0)
  pill.text:SetPoint("RIGHT", -3, 0)
  pill.text:SetJustifyH("CENTER")
  pill.text:SetMaxLines(1)
  pill.text:SetWordWrap(false)
  pill.text:SetTextColor(unpack(COLOR.gold))
  row.pill = pill

  local prevBtn = ns.Compat.CreateArrowButton(row, "left", arrSz, function()
    stepFn(-1)
    ns.Compat.PlaySound("click")
  end)
  prevBtn:SetPoint("RIGHT", pill, "LEFT", -2, 0)
  prevBtn.pmSkipPad = true
  prevBtn.pmPadFocus = false

  for _, ab in ipairs({ prevBtn, nextBtn }) do
    ab:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    ab:HookScript("OnEnter", function()
      setRowHovered(row, true)
    end)
    ab:HookScript("OnLeave", function()
      if not (type(row.IsMouseOver) == "function" and row:IsMouseOver()) then
        setRowHovered(row, false)
      end
    end)
  end
  row.prevBtn = prevBtn
  row.nextBtn = nextBtn

  row.label = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
  row.label:SetPoint("LEFT", 8, 0)
  row.label:SetPoint("RIGHT", prevBtn, "LEFT", -6, 0)
  row.label:SetJustifyH("LEFT")
  row.label:SetMaxLines(1)
  row.label:SetWordWrap(false)
  row.label:SetTextColor(unpack(COLOR.cream))

  row.pmStepChoice = function(dir)
    stepFn(dir)
    ns.Compat.PlaySound("click")
  end
  row.pmRefresh = function()
    if type(row.SetBackdropColor) == "function" then
      row:SetBackdropColor(unpack(row.pmBaseBg))
      row:SetBackdropBorderColor(unpack(row.pmBaseBd))
    end
    row.label:SetText(ns.L(labelKey))
    pill.text:SetText(tostring(formatFn()))
    if type(canStepFn) == "function" then
      prevBtn:SetEnabled(canStepFn(-1) == true)
      nextBtn:SetEnabled(canStepFn(1) == true)
    else
      prevBtn:SetEnabled(true)
      nextBtn:SetEnabled(true)
    end
  end
  return row
end

local function makeSliderRow(parent, height, labelKey, minV, maxV, stepV, getVal, setVal, fmtFn)
  local row = makeRowButton(parent, height, false, function() end)
  local pillH = math.max(15, (height or 21) - 4)

  local okP, pill = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
  if not okP or type(pill) ~= "table" then pill = CreateFrame("Frame", nil, row) end
  pill:SetSize(42, pillH)
  pill:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  if type(pill.SetBackdrop) == "function" then
    pill:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    pill:SetBackdropColor(unpack(COLOR.pillBg))
    pill:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(pill, "pillBg", "pillBd")
    end
  end
  pill.text = setShadow(ns.Fonts:String(pill, "OVERLAY", "HighlightSmall"))
  pill.text:SetAllPoints(pill)
  pill.text:SetJustifyH("CENTER")
  pill.text:SetMaxLines(1)
  pill.text:SetWordWrap(false)
  pill.text:SetTextColor(unpack(COLOR.gold))
  row.pill = pill

  local okT, track = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
  if not okT or type(track) ~= "table" then track = CreateFrame("Frame", nil, row) end
  track:SetSize(88, 6)
  track:SetPoint("RIGHT", pill, "LEFT", -6, 0)
  track:EnableMouse(false)
  if type(track.SetFrameLevel) == "function" and type(row.GetFrameLevel) == "function" then
    track:SetFrameLevel((row:GetFrameLevel() or 1) + 1)
  end
  if type(track.SetBackdrop) == "function" then
    track:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    track:SetBackdropColor(unpack(COLOR.pillBg))
    track:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(track, "pillBg", "pillBd")
    end
  end

  local fill = track:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
  fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1)
  fill:SetWidth(1)
  if type(fill.SetColorTexture) == "function" then
    fill:SetColorTexture(0.92, 0.74, 0.22, 0.96)
  else
    fill:SetTexture(WHITE)
    fill:SetVertexColor(0.92, 0.74, 0.22, 0.96)
  end

  local okS, slider = pcall(CreateFrame, "Slider", nil, row)
  if not okS or type(slider) ~= "table" then slider = CreateFrame("Slider", nil, row) end
  slider:SetSize(88, height or 21)
  slider:SetPoint("CENTER", track, "CENTER", 0, 0)
  if type(slider.SetFrameLevel) == "function" and type(track.GetFrameLevel) == "function" then
    slider:SetFrameLevel((track:GetFrameLevel() or 2) + 2)
  end
  if type(slider.SetOrientation) == "function" then slider:SetOrientation("HORIZONTAL") end
  if type(slider.SetMinMaxValues) == "function" then slider:SetMinMaxValues(minV, maxV) end
  if type(slider.SetValueStep) == "function" then slider:SetValueStep(stepV) end
  if type(slider.SetObeyStepOnDrag) == "function" then slider:SetObeyStepOnDrag(true) end
  slider:EnableMouse(true)
  slider:EnableMouseWheel(true)
  slider.pmSkipPad = true
  slider.pmPadFocus = false
  slider.track = track
  slider.fill = fill

  if type(slider.SetThumbTexture) == "function" then
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local thumb = type(slider.GetThumbTexture) == "function" and slider:GetThumbTexture() or nil
    if type(thumb) == "table" then thumb:SetSize(20, 20) end
  end

  local function snap(v)
    v = tonumber(v) or minV
    local n = math.floor(((v - minV) / stepV) + 0.5) * stepV + minV
    return math.max(minV, math.min(maxV, n))
  end

  local function updateVisual(v)
    local span = math.max(0.0001, maxV - minV)
    local frac = math.max(0, math.min(1, (v - minV) / span))
    local tw = (track and type(track.GetWidth) == "function" and track:GetWidth()) or 0
    if tw < 4 then tw = 88 end
    local fw = math.floor((tw - 2) * frac + 0.5)
    if fw <= 0 then
      fill:Hide()
    else
      fill:SetWidth(fw)
      fill:Show()
    end
    pill.text:SetText(tostring(fmtFn and fmtFn(v) or v))
  end

  slider:SetScript("OnSizeChanged", function() updateVisual(snap(getVal())) end)
  slider:SetScript("OnValueChanged", function(selfS, val)
    local sv = snap(val)
    updateVisual(sv)
    if not selfS._updating and sv ~= snap(getVal()) then
      setVal(sv)
    end
  end)
  slider:SetScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    setRowHovered(row, true)
  end)
  slider:SetScript("OnMouseUp", function() ns.Compat.PlaySound("click") end)
  slider:SetScript("OnMouseWheel", function(_, delta)
    local cur = snap(getVal())
    local nv = snap(cur + ((delta or 0) > 0 and 1 or -1) * stepV)
    if nv ~= cur then
      setVal(nv)
      ns.Compat.PlaySound("click")
    end
  end)
  slider:HookScript("OnEnter", function() setRowHovered(row, true) end)
  slider:HookScript("OnLeave", function()
    if not (type(row.IsMouseOver) == "function" and row:IsMouseOver()) then
      setRowHovered(row, false)
    end
  end)
  row.slider = slider

  row.label = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
  row.label:SetPoint("LEFT", 8, 0)
  row.label:SetPoint("RIGHT", slider, "LEFT", -8, 0)
  row.label:SetJustifyH("LEFT")
  row.label:SetMaxLines(1)
  row.label:SetWordWrap(false)
  row.label:SetTextColor(unpack(COLOR.cream))

  row.pmStepChoice = function(dir)
    local cur = snap(getVal())
    local nv = snap(cur + dir * stepV)
    if nv ~= cur then
      setVal(nv)
      ns.Compat.PlaySound("click")
    end
  end
  row.pmRefresh = function()
    if type(row.SetBackdropColor) == "function" then
      row:SetBackdropColor(unpack(row.pmBaseBg))
      row:SetBackdropBorderColor(unpack(row.pmBaseBd))
    end
    row.label:SetText(ns.L(labelKey))
    local v = snap(getVal())
    slider._updating = true
    if type(slider.SetValue) == "function" then slider:SetValue(v) end
    slider._updating = false
    updateVisual(v)
  end
  return row
end

------------------------------------------------------------------------
-- Reusable Profession Override Picker Popover (Paginated Dropdown + Custom Nick)
------------------------------------------------------------------------

local PICKER_PAGE_SIZE = 5

local function registerSpecialFrame(name)
  if type(name) ~= "string" or name == "" or type(_G.UISpecialFrames) ~= "table" then return end
  for _, existing in ipairs(_G.UISpecialFrames) do
    if existing == name then return end
  end
  _G.UISpecialFrames[#_G.UISpecialFrames + 1] = name
end

local function syncPickerTreeLayers(pop, strata, baseLevel)
  if type(pop) ~= "table" then return end
  pcall(pop.SetFrameStrata, pop, strata)
  pcall(pop.SetFrameLevel, pop, baseLevel)
  for _, btn in ipairs({ pop.closeBtn, pop.autoBtn, pop.prevBtn, pop.nextBtn, pop.saveBtn, pop.editBg }) do
    if type(btn) == "table" then
      pcall(btn.SetFrameStrata, btn, strata)
      pcall(btn.SetFrameLevel, btn, baseLevel + 5)
    end
  end
  for _, btn in ipairs(pop.altBtns or {}) do
    pcall(btn.SetFrameStrata, btn, strata)
    pcall(btn.SetFrameLevel, btn, baseLevel + 5)
    pcall(btn.EnableMouse, btn, true)
  end
  if pop.customEdit then
    pcall(pop.customEdit.SetFrameStrata, pop.customEdit, strata)
    pcall(pop.customEdit.SetFrameLevel, pop.customEdit, baseLevel + 8)
  end
end

local function buildOverridePicker(hostFrame, anchorParent, view)
  -- Parent directly to UIParent on DIALOG strata with GLOBAL_MOUSE_DOWN click-outside dismissal
  -- so hostFrame:SetToplevel(true) or a full-screen catcher can never intercept picker clicks.
  local popName = ((hostFrame and type(hostFrame.GetName) == "function" and hostFrame:GetName()) or "PadMail") .. "OverridePicker"
  local okP, pop = pcall(CreateFrame, "Frame", popName, UIParent, "BackdropTemplate")
  if not okP or type(pop) ~= "table" then pop = CreateFrame("Frame", popName, UIParent) end
  pop:SetFrameStrata("DIALOG")
  pop:SetFrameLevel(100)
  pop:SetSize(258, 266)
  pop:SetPoint("TOPRIGHT", anchorParent, "TOPRIGHT", -2, -46)
  pop:EnableMouse(true)
  pop:EnableMouseWheel(true)
  if type(pop.SetBackdrop) == "function" then
    pop:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    pop:SetBackdropColor(unpack(COLOR.popBg))
    pop:SetBackdropBorderColor(unpack(COLOR.popBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(pop, "popBg", "popBd")
    end
  end
  pop:SetScript("OnHide", function()
    if hostFrame and hostFrame.pmPopup == pop then hostFrame.pmPopup = nil end
  end)
  registerSpecialFrame(popName)
  pop:Hide()
  pop.altsList = {}
  pop.page = 1

  if ns.Compat and ns.Compat.AttachClickOutsideWatcher then
    ns.Compat.AttachClickOutsideWatcher(pop, function()
      return view.pickerAnchorRow and type(view.pickerAnchorRow.IsMouseOver) == "function" and view.pickerAnchorRow:IsMouseOver()
    end, function()
      view:ClosePicker()
    end)
  end

  pop.title = setShadow(ns.Fonts:String(pop, "OVERLAY", "NormalSmall"))
  pop.title:SetPoint("TOPLEFT", 8, -7)
  pop.title:SetPoint("RIGHT", -32, 0)
  pop.title:SetJustifyH("LEFT")
  pop.title:SetMaxLines(1)
  pop.title:SetWordWrap(false)
  pop.title:SetTextColor(unpack(COLOR.gold))

  local closeBtn = ns.Compat.CreateCloseButton(pop, 22, function()
    view:ClosePicker()
  end)
  closeBtn:SetPoint("TOPRIGHT", -2, -2)
  closeBtn.pmSkipPad = true
  closeBtn.pmPadFocus = false
  pop.closeBtn = closeBtn

  local autoBtn = makeRowButton(pop, 23, true, function()
    if pop.profKey then
      ns.SetProfessionOverride(pop.profKey, "")
      ns.Compat.PlaySound("click")
    end
    view:ClosePicker()
  end)
  autoBtn:SetPoint("TOPLEFT", 6, -26)
  autoBtn:SetPoint("TOPRIGHT", -6, -26)
  autoBtn.text = setShadow(ns.Fonts:String(autoBtn, "OVERLAY", "HighlightSmall"))
  autoBtn.text:SetPoint("LEFT", 7, 0)
  autoBtn.text:SetPoint("RIGHT", -7, 0)
  autoBtn.text:SetJustifyH("LEFT")
  autoBtn.text:SetMaxLines(1)
  autoBtn.text:SetWordWrap(false)
  autoBtn.text:SetTextColor(unpack(COLOR.gold))
  pop.autoBtn = autoBtn

  pop.altBtns = {}
  for i = 1, PICKER_PAGE_SIZE do
    local b = makeRowButton(pop, 23, false, function(selfBtn)
      if pop.profKey and selfBtn.pmAltName then
        if ns.db and not ns.db.overrideProfessionMails then
          ns.db.overrideProfessionMails = true
        end
        ns.SetProfessionOverride(pop.profKey, selfBtn.pmAltName)
        ns.Compat.PlaySound("click")
      end
      view:ClosePicker()
    end)
    b:SetPoint("TOPLEFT", 6, -53 - (i - 1) * 25)
    b:SetPoint("TOPRIGHT", -6, -53 - (i - 1) * 25)
    b.left = setShadow(ns.Fonts:String(b, "OVERLAY", "HighlightSmall"))
    b.left:SetPoint("LEFT", 7, 0)
    b.left:SetPoint("RIGHT", -64, 0)
    b.left:SetJustifyH("LEFT")
    b.left:SetMaxLines(1)
    b.left:SetWordWrap(false)
    b.right = setShadow(ns.Fonts:String(b, "OVERLAY", "HighlightSmall"))
    b.right:SetPoint("RIGHT", -7, 0)
    b.right:SetTextColor(unpack(COLOR.muted))
    pop.altBtns[i] = b
  end

  pop.prevBtn = ns.Compat.CreateArrowButton(pop, "left", 22, function()
    view:StepPickerPage(-1)
  end)
  pop.prevBtn:SetPoint("TOPLEFT", 6, -179)
  pop.prevBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  pop.prevBtn:Hide()

  pop.nextBtn = ns.Compat.CreateArrowButton(pop, "right", 22, function()
    view:StepPickerPage(1)
  end)
  pop.nextBtn:SetPoint("TOPRIGHT", -6, -179)
  pop.nextBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  pop.nextBtn:Hide()

  pop.pageText = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
  pop.pageText:SetPoint("LEFT", pop.prevBtn, "RIGHT", 4, 0)
  pop.pageText:SetPoint("RIGHT", pop.nextBtn, "LEFT", -4, 0)
  pop.pageText:SetJustifyH("CENTER")
  pop.pageText:SetTextColor(unpack(COLOR.muted))
  pop.pageText:Hide()

  pop:SetScript("OnMouseWheel", function(_, delta)
    if #(pop.altsList or {}) > PICKER_PAGE_SIZE then
      view:StepPickerPage(delta > 0 and -1 or 1)
    end
  end)

  pop.customLbl = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
  pop.customLbl:SetPoint("BOTTOMLEFT", 8, 36)
  pop.customLbl:SetPoint("BOTTOMRIGHT", -8, 36)
  pop.customLbl:SetJustifyH("LEFT")
  pop.customLbl:SetMaxLines(1)
  pop.customLbl:SetWordWrap(false)
  pop.customLbl:SetTextColor(unpack(COLOR.cream))

  local okBox, editBg = pcall(CreateFrame, "Frame", nil, pop, "BackdropTemplate")
  if not okBox or type(editBg) ~= "table" then editBg = CreateFrame("Frame", nil, pop) end
  editBg:SetPoint("BOTTOMLEFT", 6, 8)
  editBg:SetPoint("BOTTOMRIGHT", -64, 8)
  editBg:SetHeight(24)
  if type(editBg.SetBackdrop) == "function" then
    editBg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    editBg:SetBackdropColor(unpack(COLOR.pillBg))
    editBg:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(editBg, "pillBg", "pillBd")
    end
  end

  local edit = CreateFrame("EditBox", nil, editBg)
  edit:SetPoint("TOPLEFT", 6, -2)
  edit:SetPoint("BOTTOMRIGHT", -6, 2)
  edit:SetAutoFocus(false)
  edit:SetMaxLetters(64)
  edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
  edit:SetTextColor(0.96, 0.92, 0.84)
  edit.pmHighlightFrame = editBg
  editBg:EnableMouse(true)
  editBg:SetScript("OnMouseDown", function() edit:SetFocus() end)
  pop.editBg = editBg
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
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnEditFocusLost", function()
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  local function commitCustom()
    if not pop.profKey then return end
    local txt = (edit:GetText() or ""):match("^%s*(.-)%s*$"):gsub("%s+", " ")
    if txt ~= "" and ns.IsSelfName and ns.IsSelfName(txt) then
      ns.Compat.PlaySound("warn")
      pop.customLbl:SetText("|cffffaa44" .. ns.L("pickerSelfWarn", txt) .. "|r")
      return
    end
    if txt ~= "" and ns.db and not ns.db.overrideProfessionMails then
      ns.db.overrideProfessionMails = true
    end
    ns.SetProfessionOverride(pop.profKey, txt)
    ns.Compat.PlaySound("click")
    edit:ClearFocus()
    view:ClosePicker()
  end
  edit:SetScript("OnEnterPressed", commitCustom)
  pop.customEdit = edit

  pop.saveBtn = makeWoWButton(pop, 54, 24, ns.L("pickerSave"), commitCustom)
  pop.saveBtn:SetPoint("BOTTOMRIGHT", -6, 8)

  return pop
end

------------------------------------------------------------------------
-- Quick Attach Rule Editor popup (custom sending rules + built-in Lockboxes routing)
------------------------------------------------------------------------

local RULE_EDITOR_W = 456
local RULE_EDITOR_H_CUSTOM = 450
local RULE_EDITOR_H_BUILTIN = 366
local RULE_FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local RULE_CHIP_DEFS = {
  { id = "any",        msgKey = "qaChipAny",        classes = {} },
  { id = "consumable", msgKey = "qaChipConsumable", classes = { 0 } },
  { id = "trade",      msgKey = "qaChipTrade",      classes = { 7 } },
  { id = "recipe",     msgKey = "qaChipRecipe",     classes = { 9 } },
  { id = "gem",        msgKey = "qaChipGem",        classes = { 3 } },
  { id = "equip",      msgKey = "qaChipEquip",      classes = { 2, 4 } },
  { id = "container",  msgKey = "qaChipContainer",  classes = { 1 } },
  { id = "misc",       msgKey = "qaChipMisc",       classes = { 15 } },
  { id = "quest",      msgKey = "qaChipQuest",      classes = { 12 } },
}
local RULE_QUALITY_KEYS = { "qaQualAny", "qaQualCommon", "qaQualUncommon", "qaQualRare", "qaQualEpic" }
local RULE_AUTO_TARGETS = { "rogue" }
for _, prof in ipairs(ns.PROFESSIONS or {}) do
  RULE_AUTO_TARGETS[#RULE_AUTO_TARGETS + 1] = prof.key
end

local function ruleQualityLabel(q)
  q = math.max(0, math.min(4, tonumber(q) or 0))
  return ns.L(RULE_QUALITY_KEYS[q + 1] or RULE_QUALITY_KEYS[1])
end

local function raisePopupTree(frame, strata, baseLevel, depth)
  if type(frame) ~= "table" then return end
  pcall(frame.SetFrameStrata, frame, strata)
  pcall(frame.SetFrameLevel, frame, baseLevel + (depth or 0) * 2)
  if (depth or 0) >= 4 then return end
  if type(frame.GetChildren) == "function" then
    local ok, kids = pcall(function() return { frame:GetChildren() } end)
    if ok and type(kids) == "table" then
      for _, child in ipairs(kids) do
        raisePopupTree(child, strata, baseLevel, (depth or 0) + 1)
      end
    end
  end
end

local function newBackdropFrame(parent)
  local ok, frame = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not ok or type(frame) ~= "table" then frame = CreateFrame("Frame", nil, parent) end
  return frame
end

local function makeRuleInput(parent, maxLetters)
  local ok, bg = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not ok or type(bg) ~= "table" then bg = CreateFrame("Frame", nil, parent) end
  if type(bg.SetBackdrop) == "function" then
    bg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    bg:SetBackdropColor(unpack(COLOR.pillBg))
    bg:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(bg, "pillBg", "pillBd")
    end
  end
  local edit = CreateFrame("EditBox", nil, bg)
  edit:SetPoint("TOPLEFT", 6, -2)
  edit:SetPoint("BOTTOMRIGHT", -6, 2)
  edit:SetAutoFocus(false)
  edit:SetMaxLetters(maxLetters or 64)
  edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
  edit:SetTextColor(0.96, 0.92, 0.84)
  edit.pmHighlightFrame = bg
  bg:EnableMouse(true)
  bg:SetScript("OnMouseDown", function() edit:SetFocus() end)
  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  edit:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  edit:HookScript("OnKeyDown", function()
    if ns.Compat and not ns.Compat.OnScreenKeyboardOpen() and ns.Compat.NotifyInputActivity then
      ns.Compat.NotifyInputActivity(false)
    end
  end)
  edit:HookScript("OnEditFocusGained", function()
    if type(bg.SetBackdropBorderColor) == "function" then bg:SetBackdropBorderColor(1, 0.85, 0.30, 1) end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:HookScript("OnEditFocusLost", function()
    if type(bg.SetBackdropBorderColor) == "function" then bg:SetBackdropBorderColor(unpack(COLOR.pillBd)) end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  return bg, edit
end

local function makePillButton(parent, height)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(height or 20)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(btn, "rowBg", "rowBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
    end
  end
  btn.pmHideFocusGlyph = true
  btn.label = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.label:SetPoint("LEFT", 6, 0)
  btn.label:SetPoint("RIGHT", -6, 0)
  btn.label:SetJustifyH("CENTER")
  btn.label:SetWordWrap(false)
  if type(btn.label.SetMaxLines) == "function" then btn.label:SetMaxLines(1) end
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function paintPillButton(btn, active)
  if not btn then return end
  if type(btn.SetBackdropColor) == "function" then
    if active then
      btn.pmBaseBg, btn.pmBaseBd = COLOR.hotBg, COLOR.hotBd
    else
      btn.pmBaseBg, btn.pmBaseBd = COLOR.rowBg, COLOR.rowBd
    end
    btn:SetBackdropColor(unpack(btn.pmBaseBg))
    btn:SetBackdropBorderColor(unpack(btn.pmBaseBd))
  end
  if btn.label then
    if active then btn.label:SetTextColor(1, 0.89, 0.48)
    else btn.label:SetTextColor(0.78, 0.73, 0.62) end
  end
end

local function buildRuleEditor(hostFrame, anchorParent, view)
  local popName = ((hostFrame and type(hostFrame.GetName) == "function" and hostFrame:GetName()) or "PadMail") .. "RuleEditor"
  local okP, pop = pcall(CreateFrame, "Frame", popName, UIParent, "BackdropTemplate")
  if not okP or type(pop) ~= "table" then pop = CreateFrame("Frame", popName, UIParent) end
  pop:SetFrameStrata("DIALOG")
  pop:SetFrameLevel(100)
  pop:SetSize(RULE_EDITOR_W, RULE_EDITOR_H_CUSTOM)
  pop:SetPoint("CENTER", hostFrame or UIParent, "CENTER", 0, 0)
  pop:EnableMouse(true)
  if type(pop.SetBackdrop) == "function" then
    pop:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    pop:SetBackdropColor(unpack(COLOR.popBg))
    pop:SetBackdropBorderColor(unpack(COLOR.popBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(pop, "popBg", "popBd")
    end
  end
  registerSpecialFrame(popName)
  pop.deleteArmed = false
  pop:SetScript("OnHide", function()
    pop:ClearEditFocus()
    pop.deleteArmed = false
    if hostFrame and hostFrame.pmPopup == pop then hostFrame.pmPopup = nil end
    view.ruleDraft = nil
  end)

  local editBoxes = {}
  local function addEdit(edit) editBoxes[#editBoxes + 1] = edit; return edit end

  local function newCaption(text)
    local fs = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
    fs:SetTextColor(0.80, 0.74, 0.64)
    fs:SetText(text or "")
    fs:SetWordWrap(false)
    if type(fs.SetMaxLines) == "function" then fs:SetMaxLines(1) end
    return fs
  end

  -- Header
  local closeBtn = ns.Compat.CreateCloseButton(pop, 20, function() view:CloseRuleEditor() end)
  closeBtn:SetPoint("TOPRIGHT", -3, -3)
  closeBtn.pmSkipPad = true
  closeBtn.pmPadFocus = false
  pop.closeBtn = closeBtn
  local headIcon = pop:CreateTexture(nil, "ARTWORK")
  headIcon:SetSize(18, 18)
  headIcon:SetPoint("TOPLEFT", 8, -4)
  headIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local title = setShadow(ns.Fonts:String(pop, "OVERLAY", "Normal"))
  title:SetPoint("LEFT", headIcon, "RIGHT", 6, 0)
  title:SetWidth(300)
  title:SetJustifyH("LEFT")
  title:SetTextColor(1, 0.83, 0.30)
  title:SetWordWrap(false)
  if type(title.SetMaxLines) == "function" then title:SetMaxLines(1) end
  local tag = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
  tag:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
  tag:SetJustifyH("RIGHT")
  tag:SetTextColor(0.86, 0.68, 0.34)
  tag:SetWordWrap(false)

  -- Top: label + icon preview
  local lblLabel = newCaption("")
  lblLabel:SetPoint("TOPLEFT", 12, -30)
  local lblIcon = newCaption("")
  lblIcon:SetPoint("TOPLEFT", 374, -30)

  local labelBg, labelEdit = makeRuleInput(pop, 18)
  labelBg:SetSize(350, 22)
  labelBg:SetPoint("TOPLEFT", 12, -42)
  addEdit(labelEdit)

  local roBg = newBackdropFrame(pop)
  roBg:SetSize(350, 22)
  roBg:SetPoint("TOPLEFT", 12, -42)
  if type(roBg.SetBackdrop) == "function" then
    roBg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    roBg:SetBackdropColor(unpack(COLOR.insetBg))
    roBg:SetBackdropBorderColor(unpack(COLOR.insetBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(roBg, "insetBg", "insetBd")
    end
  end
  local roText = setShadow(ns.Fonts:String(roBg, "OVERLAY", "HighlightSmall"))
  roText:SetPoint("LEFT", 7, 0)
  roText:SetPoint("RIGHT", -7, 0)
  roText:SetJustifyH("LEFT")
  roText:SetTextColor(0.86, 0.80, 0.68)
  roText:SetWordWrap(false)

  local iconPrev = newBackdropFrame(pop)
  iconPrev:SetSize(66, 22)
  iconPrev:SetPoint("TOPLEFT", 374, -42)
  if type(iconPrev.SetBackdrop) == "function" then
    iconPrev:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    iconPrev:SetBackdropColor(unpack(COLOR.pillBg))
    iconPrev:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(iconPrev, "pillBg", "pillBd")
    end
  end
  local iconPrevTex = iconPrev:CreateTexture(nil, "ARTWORK")
  iconPrevTex:SetSize(18, 18)
  iconPrevTex:SetPoint("CENTER", 0, 0)
  iconPrevTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  -- Custom-only: icon palette row (12 presets, single row)
  local paletteBtns = {}
  for i = 1, #ns.SEND_RULE_ICONS do
    local ic = ns.SEND_RULE_ICONS[i]
    local b = makePillButton(pop, 22)
    b:SetSize(22, 22)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 26, -68)
    b.label:Hide()
    b.ico = b:CreateTexture(nil, "ARTWORK")
    b.ico:SetSize(16, 16)
    b.ico:SetPoint("CENTER", 0, 0)
    b.ico:SetTexture(ic)
    b.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.pmIcon = ic
    b:HookScript("OnClick", function()
      local d = view.ruleDraft
      if not d or d.builtin then return end
      d.icon = ic
      pop:RefreshPalette()
      pop:ClearError()
      ns.Compat.PlaySound("click")
    end)
    paletteBtns[i] = b
  end

  -- Custom-only: MATCH ITEMS section
  local function newSectionHead(y, text)
    local fs = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
    fs:SetPoint("TOPLEFT", 12, y)
    fs:SetTextColor(0.84, 0.69, 0.36)
    fs:SetText(text or "")
    fs:SetWordWrap(false)
    return fs
  end
  local lblMatch = newSectionHead(-97, "")
  local lblMatchB = newSectionHead(-72, "")

  local kwSide = newCaption("")
  kwSide:SetPoint("TOPLEFT", 12, -117)
  kwSide:SetWidth(98)
  kwSide:SetTextColor(0.93, 0.86, 0.74)
  local kwBg, kwEdit = makeRuleInput(pop, 96)
  kwBg:SetSize(324, 22)
  kwBg:SetPoint("TOPLEFT", 116, -112)
  addEdit(kwEdit)
  kwEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local kwHint = setShadow(ns.Fonts:String(pop, "OVERLAY", "HighlightSmall"))
  kwHint:SetPoint("TOPLEFT", 116, -136)
  kwHint:SetSize(324, 26)
  kwHint:SetJustifyH("LEFT")
  kwHint:SetJustifyV("TOP")
  kwHint:SetWordWrap(true)
  kwHint:SetTextColor(0.66, 0.62, 0.54)
  if type(kwHint.SetMaxLines) == "function" then kwHint:SetMaxLines(2) end

  local chipSide = newCaption("")
  chipSide:SetPoint("TOPLEFT", 12, -166)
  chipSide:SetWidth(98)
  chipSide:SetTextColor(0.93, 0.86, 0.74)
  local chipBtns = {}
  for i = 1, #RULE_CHIP_DEFS do
    local def = RULE_CHIP_DEFS[i]
    local b = makePillButton(pop, 20)
    b.pmChip = def
    b:HookScript("OnClick", function()
      local d = view.ruleDraft
      if not d or d.builtin then return end
      if def.id == "any" then
        d.classes = {}
      else
        local allOn = true
        for _, c in ipairs(def.classes) do
          local found = false
          for _, cur in ipairs(d.classes) do if cur == c then found = true; break end end
          if not found then allOn = false; break end
        end
        if allOn then
          local remove = {}
          for _, c in ipairs(def.classes) do remove[c] = true end
          local kept = {}
          for _, cur in ipairs(d.classes) do if not remove[cur] then kept[#kept + 1] = cur end end
          d.classes = kept
        else
          for _, c in ipairs(def.classes) do
            local has = false
            for _, cur in ipairs(d.classes) do if cur == c then has = true; break end end
            if not has then d.classes[#d.classes + 1] = c end
          end
          table.sort(d.classes)
        end
      end
      pop:RefreshChips()
      pop:ClearError()
      pop:SchedulePreview()
      ns.Compat.PlaySound("click")
    end)
    chipBtns[i] = b
  end

  local qSide = newCaption("")
  qSide:SetPoint("TOPLEFT", 12, -211)
  qSide:SetWidth(98)
  qSide:SetTextColor(0.93, 0.86, 0.74)
  local qPrev = makePillButton(pop, 20)
  qPrev:SetSize(22, 20)
  qPrev:SetPoint("TOPLEFT", 116, -209)
  qPrev.label:SetText("‹")
  qPrev.pmSkipPad = true
  qPrev.pmPadFocus = false
  local qVal = makePillButton(pop, 20)
  qVal:SetSize(94, 20)
  qVal:SetPoint("TOPLEFT", 140, -209)
  local qNext = makePillButton(pop, 20)
  qNext:SetSize(22, 20)
  qNext:SetPoint("TOPLEFT", 236, -209)
  qNext.label:SetText("›")
  qNext.pmSkipPad = true
  qNext.pmPadFocus = false
  local function updateQualityArrows(q)
    q = tonumber(q) or 0
    qPrev:SetEnabled(q > 0)
    qPrev:SetAlpha(q > 0 and 1.0 or 0.45)
    qNext:SetEnabled(q < 4)
    qNext:SetAlpha(q < 4 and 1.0 or 0.45)
  end
  local function stepQuality(dir)
    local d = view.ruleDraft
    if not d or d.builtin then return end
    d.minQuality = math.max(0, math.min(4, (tonumber(d.minQuality) or 0) + dir))
    qVal.label:SetText(ruleQualityLabel(d.minQuality))
    updateQualityArrows(d.minQuality)
    pop:ClearError()
    pop:SchedulePreview()
    ns.Compat.PlaySound("click")
  end
  qPrev:SetScript("OnClick", function() stepQuality(-1) end)
  qNext:SetScript("OnClick", function() stepQuality(1) end)
  qVal:SetScript("OnClick", function() stepQuality(1) end)
  qVal.pmStepChoice = stepQuality
  paintPillButton(qPrev, false); paintPillButton(qNext, false); paintPillButton(qVal, true)

  local function makePreviewBox(y)
    local bg = newBackdropFrame(pop)
    bg:SetSize(432, 38)
    bg:SetPoint("TOPLEFT", 12, y)
    if type(bg.SetBackdrop) == "function" then
      bg:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      bg:SetBackdropColor(unpack(COLOR.insetBg))
      bg:SetBackdropBorderColor(unpack(COLOR.insetBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(bg, "insetBg", "insetBd")
      end
    end
    local head = setShadow(ns.Fonts:String(bg, "OVERLAY", "DisableSmall"))
    head:SetPoint("TOPLEFT", 6, -4)
    head:SetTextColor(0.76, 0.63, 0.36)
    local text = setShadow(ns.Fonts:String(bg, "OVERLAY", "HighlightSmall"))
    text:SetPoint("TOPLEFT", 6, -17)
    text:SetPoint("RIGHT", -6, 0)
    text:SetHeight(18)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    if type(text.SetMaxLines) == "function" then text:SetMaxLines(1) end
    return bg, head, text
  end
  local pvCustomBg, pvCustomHead, pvCustomText = makePreviewBox(-233)
  local pvBuiltinBg, pvBuiltinHead, pvBuiltinText = makePreviewBox(-149)

  -- Built-in-only: smart preset box (replaces custom match controls)
  local smartBox = newBackdropFrame(pop)
  smartBox:SetSize(432, 58)
  smartBox:SetPoint("TOPLEFT", 12, -87)
  if type(smartBox.SetBackdrop) == "function" then
    smartBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    smartBox:SetBackdropColor(unpack(COLOR.insetBg))
    smartBox:SetBackdropBorderColor(unpack(COLOR.insetBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(smartBox, "insetBg", "insetBd")
    end
  end
  local smartTitle = setShadow(ns.Fonts:String(smartBox, "OVERLAY", "HighlightSmall"))
  smartTitle:SetPoint("TOPLEFT", 7, -4)
  smartTitle:SetPoint("RIGHT", -7, 0)
  smartTitle:SetJustifyH("LEFT")
  smartTitle:SetTextColor(0.96, 0.86, 0.54)
  smartTitle:SetWordWrap(false)
  local smartDesc = setShadow(ns.Fonts:String(smartBox, "OVERLAY", "HighlightSmall"))
  smartDesc:SetPoint("TOPLEFT", 7, -17)
  smartDesc:SetPoint("BOTTOMRIGHT", -7, 4)
  smartDesc:SetJustifyH("LEFT")
  smartDesc:SetJustifyV("TOP")
  smartDesc:SetWordWrap(true)
  smartDesc:SetTextColor(0.72, 0.68, 0.59)
  if type(smartDesc.SetMaxLines) == "function" then smartDesc:SetMaxLines(3) end

  -- Shared lower block (recipient routing + subject + error), repositioned per editor mode
  local shared = CreateFrame("Frame", nil, pop)
  shared:SetSize(456, 140)
  shared:SetPoint("TOPLEFT", pop, "TOPLEFT", 0, -192)

  local recHead = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  recHead:SetPoint("TOPLEFT", 12, 0)
  recHead:SetTextColor(0.84, 0.69, 0.36)

  local segDefs = {
    { mode = "none", key = "qaRouteNone" },
    { mode = "auto", key = "qaRouteAuto" },
    { mode = "specific", key = "qaRouteSpecific" },
  }
  local segBtns = {}
  for i, sdef in ipairs(segDefs) do
    local b = makePillButton(shared, 20)
    b:SetSize(142, 20)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 145, -13)
    b.pmMode = sdef.mode
    b.pmKey = sdef.key
    b:SetScript("OnClick", function()
      local d = view.ruleDraft
      if not d then return end
      d.route = d.route or { mode = "none" }
      d.route.mode = sdef.mode
      if sdef.mode == "auto" then
        local valid = false
        for _, tname in ipairs(RULE_AUTO_TARGETS) do if tname == d.route.auto then valid = true; break end end
        if not valid then d.route.auto = d.builtin and "rogue" or "inscription" end
      elseif sdef.mode == "specific" then
        if type(d.route.specific) ~= "string" or d.route.specific == "" then
          local names = pop:GetSpecificNames()
          d.route.specific = names[1] or ""
        end
      end
      pop:RefreshRouteUI()
      pop:ClearError()
      ns.Compat.PlaySound("click")
    end)
    segBtns[i] = b
  end

  local routeIcon = newBackdropFrame(shared)
  routeIcon:SetSize(24, 22)
  routeIcon:SetPoint("TOPLEFT", 12, -37)
  if type(routeIcon.SetBackdrop) == "function" then
    routeIcon:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    routeIcon:SetBackdropColor(unpack(COLOR.pillBg))
    routeIcon:SetBackdropBorderColor(unpack(COLOR.pillBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(routeIcon, "pillBg", "pillBd")
    end
  end
  local routeIconTex = routeIcon:CreateTexture(nil, "ARTWORK")
  routeIconTex:SetSize(18, 18)
  routeIconTex:SetPoint("CENTER", 0, 0)
  routeIconTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)

  local routePickBtn = makePillButton(shared, 22)
  routePickBtn:SetSize(162, 22)
  routePickBtn:SetPoint("TOPLEFT", 40, -37)
  routePickBtn.label:SetJustifyH("LEFT")
  paintPillButton(routePickBtn, true)
  local resChip = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  resChip:SetPoint("LEFT", routePickBtn, "RIGHT", 8, 0)
  resChip:SetPoint("RIGHT", shared, "RIGHT", -12, 0)
  resChip:SetJustifyH("LEFT")
  resChip:SetWordWrap(false)
  if type(resChip.SetMaxLines) == "function" then resChip:SetMaxLines(1) end

  local routeNoneText = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  routeNoneText:SetPoint("TOPLEFT", 12, -39)
  routeNoneText:SetSize(432, 18)
  routeNoneText:SetJustifyH("LEFT")
  routeNoneText:SetTextColor(0.78, 0.74, 0.64)
  routeNoneText:SetWordWrap(false)
  if type(routeNoneText.SetMaxLines) == "function" then routeNoneText:SetMaxLines(1) end

  local routeHint = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  routeHint:SetPoint("TOPLEFT", 12, -61)
  routeHint:SetSize(432, 26)
  routeHint:SetJustifyH("LEFT")
  routeHint:SetJustifyV("TOP")
  routeHint:SetWordWrap(true)
  routeHint:SetTextColor(0.66, 0.62, 0.54)
  if type(routeHint.SetMaxLines) == "function" then routeHint:SetMaxLines(2) end

  local subjSide = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  subjSide:SetPoint("TOPLEFT", 12, -91)
  subjSide:SetWidth(100)
  subjSide:SetJustifyH("LEFT")
  subjSide:SetTextColor(0.93, 0.86, 0.74)
  subjSide:SetWordWrap(false)
  if type(subjSide.SetMaxLines) == "function" then subjSide:SetMaxLines(1) end
  local subjBg, subjEdit = makeRuleInput(shared, 60)
  subjBg:SetSize(324, 22)
  subjBg:SetPoint("TOPLEFT", 116, -87)
  addEdit(subjEdit)
  subjEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  local errText = setShadow(ns.Fonts:String(shared, "OVERLAY", "HighlightSmall"))
  errText:SetPoint("TOPLEFT", 12, -112)
  errText:SetSize(432, 26)
  errText:SetJustifyH("LEFT")
  errText:SetJustifyV("TOP")
  errText:SetWordWrap(true)
  errText:SetTextColor(1, 0.70, 0.64)
  if type(errText.SetMaxLines) == "function" then errText:SetMaxLines(2) end
  errText:SetText("")

  -- Footer
  local foot = CreateFrame("Frame", nil, pop)
  foot:SetPoint("BOTTOMLEFT", 0, 0)
  foot:SetPoint("BOTTOMRIGHT", 0, 0)
  foot:SetHeight(32)
  local deleteBtn = makeWoWButton(foot, 176, 22, ns.L("qaBtnDelete"), function() pop:OnFooterPrimary() end)
  deleteBtn:SetPoint("LEFT", 10, 0)
  local resetBtn = makeWoWButton(foot, 170, 22, ns.L("qaBtnResetRule"), function() pop:OnFooterPrimary() end)
  resetBtn:SetPoint("LEFT", 10, 0)
  local noteText = setShadow(ns.Fonts:String(foot, "OVERLAY", "HighlightSmall"))
  noteText:SetPoint("LEFT", 12, 0)
  noteText:SetTextColor(0.62, 0.58, 0.52)
  local saveBtn = makeWoWButton(foot, 140, 22, ns.L("qaBtnSave"), function() pop:SaveDraft() end)
  saveBtn:SetPoint("RIGHT", -8, 0)
  local cancelBtn = makeWoWButton(foot, 80, 22, ns.L("qaBtnCancel"), function() view:CloseRuleEditor() end)
  cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)

  -- Contextual draft helpers
  function pop:GetSpecificNames()
    local names = {}
    local seen = {}
    local function add(n)
      if type(n) ~= "string" or n == "" or ns.IsSelfName(n) then return end
      local low = ns.Compat.LowerUTF8(n)
      if not seen[low] then seen[low] = true; names[#names + 1] = n end
    end
    local contacts = ns.GetContacts()
    for _, c in ipairs(contacts or {}) do add(c.name) end
    local d = view.ruleDraft
    if d and d.route and d.route.mode == "specific" then add(d.route.specific) end
    return names
  end

  function pop:ClearEditFocus()
    for _, eb in ipairs(editBoxes) do
      if eb and type(eb.HasFocus) == "function" and eb:HasFocus() and type(eb.ClearFocus) == "function" then
        pcall(eb.ClearFocus, eb)
      end
    end
  end

  function pop:ClearError()
    if view.ruleDraft then view.ruleDraft.errorKey = nil end
    errText:SetText("")
  end

  function pop:ShowError(text)
    errText:SetText(tostring(text or ""))
  end

  function pop:RefreshPalette()
    local d = view.ruleDraft
    if not d then return end
    for _, b in ipairs(paletteBtns) do
      paintPillButton(b, b.pmIcon == d.icon)
    end
    iconPrevTex:SetTexture(d.icon ~= "" and d.icon or RULE_FALLBACK_ICON)
    headIcon:SetTexture(d.icon ~= "" and d.icon or RULE_FALLBACK_ICON)
  end

  function pop:RefreshChips()
    local d = view.ruleDraft
    if not d then return end
    local classes = d.classes or {}
    for _, b in ipairs(chipBtns) do
      local def = b.pmChip
      local active
      if def.id == "any" then
        active = #classes == 0
      else
        active = true
        for _, c in ipairs(def.classes) do
          local found = false
          for _, cur in ipairs(classes) do if cur == c then found = true; break end end
          if not found then active = false; break end
        end
      end
      paintPillButton(b, active)
    end
  end

  local function layoutChips()
    local x, y = 116, -162
    local maxX = 440
    local rows = 1
    for _, b in ipairs(chipBtns) do
      local w = math.ceil((b.label:GetStringWidth() or 40) + 14)
      if x > 116 and x + w > maxX then
        x = 116
        y = y - 23
        rows = rows + 1
      end
      b:ClearAllPoints()
      b:SetSize(w, 20)
      b:SetPoint("TOPLEFT", pop, "TOPLEFT", x, y)
      x = x + w + 3
    end
    -- Longer locales can wrap the 9 chips onto 3 rows; push quality/preview/shared down to match.
    local shift = math.max(0, rows - 2) * 23
    pop.customShift = shift
    local qy = -209 - shift
    qSide:ClearAllPoints(); qSide:SetPoint("TOPLEFT", 12, -211 - shift)
    qPrev:ClearAllPoints(); qPrev:SetPoint("TOPLEFT", 116, qy)
    qVal:ClearAllPoints(); qVal:SetPoint("TOPLEFT", 140, qy)
    qNext:ClearAllPoints(); qNext:SetPoint("TOPLEFT", 236, qy)
    pvCustomBg:ClearAllPoints(); pvCustomBg:SetPoint("TOPLEFT", 12, -233 - shift)
    return rows
  end

  local function getAutoTargetLabel(target)
    if target == "rogue" then return ns.L("qaRouteRogue") end
    local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[target]
    if prof then return ns.L("qaProfAltOption", ns.L(prof.labelKey)) end
    return tostring(target)
  end

  local function cycleAutoTarget(d)
    local cur = d.route.auto or "rogue"
    local idx = 1
    for i, tname in ipairs(RULE_AUTO_TARGETS) do if tname == cur then idx = i; break end end
    local step = (d._cycleDir == -1) and -1 or 1
    if not d._cycleDir then step = 1 end
    idx = ((idx - 1 + step) % #RULE_AUTO_TARGETS) + 1
    d.route.auto = RULE_AUTO_TARGETS[idx]
    d._cycleDir = nil
  end

  local function cycleSpecificTarget(d, dir)
    local names = pop:GetSpecificNames()
    if #names == 0 then d.route.specific = ""; return end
    local cur = d.route.specific or ""
    local idx = 0
    local low = ns.Compat.LowerUTF8(cur)
    for i, n in ipairs(names) do
      if ns.Compat.LowerUTF8(n) == low then idx = i; break end
    end
    dir = dir or 1
    if idx == 0 then idx = (dir < 0) and 1 or 0 end
    idx = ((idx - 1 + dir) % #names) + 1
    d.route.specific = names[idx]
  end

  local function cycleRouteTarget(dir)
    local d = view.ruleDraft
    if not d then return end
    d._cycleDir = dir
    if d.route.mode == "auto" then
      cycleAutoTarget(d)
    elseif d.route.mode == "specific" then
      cycleSpecificTarget(d, dir)
    end
    d._cycleDir = nil
    pop:RefreshRouteUI()
    pop:ClearError()
    ns.Compat.PlaySound("click")
  end
  routePickBtn:SetScript("OnClick", function() cycleRouteTarget(1) end)
  routePickBtn.pmStepChoice = function(dir) cycleRouteTarget(dir or 1) end

  function pop:RefreshRouteUI()
    local d = view.ruleDraft
    if not d then return end
    d.route = d.route or { mode = "none" }
    local mode = d.route.mode or "none"
    for _, b in ipairs(segBtns) do
      paintPillButton(b, b.pmMode == mode)
    end
    local res = ns.ResolveSendRuleRecipient(d.route)
    if mode == "none" then
      routeIcon:Hide()
      routePickBtn:Hide()
      resChip:Hide()
      routeNoneText:SetText(ns.L("qaRouteNoneDesc"))
      routeNoneText:Show()
      routeHint:SetText(ns.L("qaRouteNoneHint"))
      return
    end
    routeNoneText:Hide()
    routeIcon:Show()
    routePickBtn:Show()
    resChip:Show()
    if mode == "auto" then
      local cur = d.route.auto or "rogue"
      local valid = false
      for _, tname in ipairs(RULE_AUTO_TARGETS) do if tname == cur then valid = true; break end end
      if not valid then cur = "rogue"; d.route.auto = cur end
      routePickBtn.label:SetText(getAutoTargetLabel(cur))
      routePickBtn:Enable()
      local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[cur]
      routeIconTex:SetTexture(cur == "rogue" and "Interface\\Icons\\Ability_Stealth" or (prof and prof.icon) or RULE_FALLBACK_ICON)
      routeIconTex:Show()
      if not res.ok then
        routeHint:SetText(ns.L("qaRouteHintUnresolved"))
      elseif cur == "rogue" then
        routeHint:SetText(ns.L("qaRouteHintRogue"))
      else
        routeHint:SetText(ns.L("qaRouteHintAuto"))
      end
    else
      local names = pop:GetSpecificNames()
      if type(d.route.specific) ~= "string" or d.route.specific == "" then
        d.route.specific = names[1] or ""
      end
      local hasSpecific = type(d.route.specific) == "string" and d.route.specific ~= ""
      if hasSpecific then
        res = ns.ResolveSendRuleRecipient({ mode = "specific", specific = d.route.specific })
      else
        res = {
          ok = false, mode = "specific", recipient = nil, class = nil, rank = nil,
          sourceLabel = ns.L("qaAltWord"), detail = ns.L("qaAltWord"), rankText = ns.L("qaAltWord"),
          unresolved = ns.L("qaErrNoSpecific"), noAltName = ns.L("qaAltWord"),
        }
      end
      routePickBtn.label:SetText(hasSpecific and d.route.specific or "—")
      if #names > 1 then routePickBtn:Enable() else routePickBtn:Disable() end
      routeIconTex:SetTexture("Interface\\Icons\\INV_Letter_17")
      routeIconTex:Show()
      routeHint:SetText(res.ok and ns.L("qaRouteHintSpecific") or ns.L("qaRouteHintUnresolved"))
    end
    if res.ok then
      local hex = res.class and ns.Compat.ClassColorHex(res.class) or "f4ead5"
      resChip:SetText("|cff" .. hex .. res.recipient .. "|r |cffc8bca6· " .. (res.rankText or res.detail or "") .. "|r")
    else
      resChip:SetText("|cffffb44a" .. (res.unresolved or "") .. "|r")
    end
  end

  function pop:UpdatePreview()
    local d = view.ruleDraft
    if not d then return end
    local builtin = d.builtin == true
    local pvText = builtin and pvBuiltinText or pvCustomText
    local temp
    if builtin then
      temp = { id = "lockboxes", kind = "lockbox" }
    else
      local kws = ns.ParseSendRuleKeywords(kwEdit:GetText() or "")
      if #kws == 0 and #(d.classes or {}) == 0 then
        pvText:SetText(ns.L("qaPvNoCriteria"))
        pvText:SetTextColor(0.68, 0.64, 0.56)
        return
      end
      temp = { id = "draft", kind = "custom", keywords = kws, classes = d.classes or {}, minQuality = tonumber(d.minQuality) or 0 }
    end
    local matches, capped = ns.Send:GetRuleMatchSummary(temp, 12)
    if #matches == 0 then
      pvText:SetText(ns.L("qaPvNoItems"))
      pvText:SetTextColor(0.68, 0.64, 0.56)
      return
    end
    local parts = {}
    for i = 1, math.min(3, #matches) do
      local ic = matches[i].icon
      if type(ic) == "string" and ic ~= "" then
        parts[#parts + 1] = "|T" .. ic .. ":16:16:0:0:64:64:5:59:5:59|t"
      end
    end
    local names = {}
    for i = 1, math.min(2, #matches) do
      local m = matches[i]
      local nm = m.name or ""
      if (m.stackCount or 1) > 1 then nm = nm .. " ×" .. tostring(m.stackCount) end
      names[#names + 1] = nm
    end
    local text = ""
    if #parts > 0 then text = table.concat(parts, " ") .. " " end
    text = text .. ns.L("qaPvItems", #matches) .. (capped and "+" or "")
    text = text .. " · " .. table.concat(names, ", ")
    if #matches > 2 then text = text .. ", " .. ns.L("qaPvMore", #matches - 2) end
    pvText:SetText(text)
    pvText:SetTextColor(0.96, 0.92, 0.84)
  end

  function pop:SchedulePreview()
    if not pop:IsShown() then return end
    local gen = view.ruleDraft
    ns.ScheduleOnce("rule_preview_" .. popName, 0.12, function()
      if pop:IsShown() and view.ruleDraft == gen then
        pop:UpdatePreview()
      end
    end)
  end

  -- Edit box events
  labelEdit:HookScript("OnTextChanged", function() pop:ClearError() end)
  subjEdit:HookScript("OnTextChanged", function() pop:ClearError() end)
  kwEdit:HookScript("OnTextChanged", function()
    pop:ClearError()
    pop:SchedulePreview()
  end)

  function pop:OnFooterPrimary()
    local d = view.ruleDraft
    if not d then return end
    if d.builtin then
      local names = nil
      d.route = { mode = "auto", auto = "rogue" }
      d.subject = ns.L("qaBuiltinLockboxes")
      subjEdit:SetText(d.subject)
      pop:RefreshRouteUI()
      pop:ClearError()
      pop:UpdatePreview()
      ns.Compat.PlaySound("click")
      return
    end
    if d.isNew then return end
    if not pop.deleteArmed then
      pop.deleteArmed = true
      deleteBtn:SetText(ns.L("qaBtnDeleteArmed"))
      ns.Compat.PlaySound("warn")
      ns.ScheduleOnce("rule_delete_" .. popName, 3.0, function()
        if pop.deleteArmed then
          pop.deleteArmed = false
          if pop:IsShown() then deleteBtn:SetText(ns.L("qaBtnDelete")) end
        end
      end)
      return
    end
    pop.deleteArmed = false
    local id = d.id
    view:CloseRuleEditor()
    ns.DeleteCustomSendRule(id)
    if hostFrame and ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(hostFrame)
      if nodes[1] then ns.Gamepad:SelectNode(hostFrame, nodes[1]) end
    end
    ns.Compat.PlaySound("done")
  end

  function pop:SaveDraft()
    local d = view.ruleDraft
    if not d then return end
    local subj = subjEdit:GetText() or ""
    local rawRoute = d.route or { mode = "none" }
    if rawRoute.mode == "specific" then
      local cleanTarget = type(rawRoute.specific) == "string" and ns.TrimSendRuleText(rawRoute.specific) or ""
      if cleanTarget == "" then
        pop:ShowError(ns.L("qaErrNoSpecific"))
        ns.Compat.PlaySound("warn")
        return
      end
      if ns.IsSelfName and ns.IsSelfName(cleanTarget) then
        pop:ShowError(ns.L("pickerSelfWarn", cleanTarget))
        ns.Compat.PlaySound("warn")
        return
      end
    end
    if d.builtin then
      local route = ns.CopySendRoute(rawRoute)
      ns.SetLockboxesRule(route, subj)
      view:CloseRuleEditor()
      ns.Compat.PlaySound("done")
      return
    end
    local input = {
      id = d.isNew and nil or d.id,
      label = labelEdit:GetText() or "",
      icon = d.icon,
      keywords = ns.ParseSendRuleKeywords(kwEdit:GetText() or ""),
      classes = d.classes or {},
      minQuality = tonumber(d.minQuality) or 0,
      route = rawRoute,
      subject = subj,
    }
    local errKey = ns.ValidateCustomSendRule(input, d.isNew)
    if errKey then
      local text = ns.L(errKey)
      -- SendSelfError needs the offending name interpolated when self is selected
      if errKey == "sendSelfError" and rawRoute.mode == "specific" then
        text = ns.L("pickerSelfWarn", ns.TrimSendRuleText(rawRoute.specific))
      end
      pop:ShowError(text)
      ns.Compat.PlaySound("warn")
      return
    end
    input.route = ns.CopySendRoute(rawRoute)
    local saved = ns.SaveCustomSendRule(input)
    if not saved then
      pop:ShowError(ns.L("qaErrMaxRules"))
      ns.Compat.PlaySound("warn")
      return
    end
    ns.Compat.PlaySound("done")
    view:CloseRuleEditor()
  end

  function pop:LoadDraft(draft)
    if not draft then return end
    pop.deleteArmed = false
    local builtin = draft.builtin == true
    local newRule = draft.isNew == true

    -- Header / captions
    headIcon:SetTexture(draft.icon ~= "" and draft.icon or RULE_FALLBACK_ICON)
    iconPrevTex:SetTexture(draft.icon ~= "" and draft.icon or RULE_FALLBACK_ICON)
    title:SetText(builtin and ns.L("qaEditBuiltinTitle") or (newRule and ns.L("qaNewTitle") or ns.L("qaEditTitle")))
    if builtin then
      tag:SetText(ns.L("qaBuiltinTag"))
      tag:Show()
    elseif newRule then
      tag:SetText("")
      tag:Hide()
    else
      tag:SetText(ns.L("qaTagCustom"))
      tag:Show()
    end
    lblLabel:SetText(ns.L("qaLabelButton"))
    lblIcon:SetText(ns.L("qaLabelIcon"))
    kwSide:SetText(ns.L("qaNameContains"))
    kwHint:SetText(ns.L("qaNameHint"))
    chipSide:SetText(ns.L("qaItemType"))
    qSide:SetText(ns.L("qaMinQuality"))
    lblMatch:SetText(ns.L("qaSecMatch"))
    lblMatchB:SetText(ns.L("qaSecMatch"))
    smartTitle:SetText(ns.L("qaSmartTitle"))
    smartDesc:SetText(ns.L("qaSmartDesc"))
    pvCustomHead:SetText(ns.L("qaPvHead"))
    pvBuiltinHead:SetText(ns.L("qaPvHead"))
    recHead:SetText(ns.L("qaSecRecipient"))
    subjSide:SetText(ns.L("qaSubjectIfEmpty"))
    for _, b in ipairs(segBtns) do b.label:SetText(ns.L(b.pmKey)) end
    deleteBtn:SetText(ns.L("qaBtnDelete"))
    resetBtn:SetText(ns.L("qaBtnResetRule"))
    noteText:SetText(ns.L("qaCustomNote"))
    saveBtn:SetText(ns.L("qaBtnSave"))
    cancelBtn:SetText(ns.L("qaBtnCancel"))

    -- Show/hide custom vs built-in controls
    local function showCustom(show)
      for _, b in ipairs(paletteBtns) do b:SetShown(show) end
      lblMatch:SetShown(show)
      kwSide:SetShown(show); kwBg:SetShown(show)
      kwHint:SetShown(show)
      chipSide:SetShown(show)
      for _, b in ipairs(chipBtns) do b:SetShown(show) end
      qSide:SetShown(show); qPrev:SetShown(show); qVal:SetShown(show); qNext:SetShown(show)
      pvCustomBg:SetShown(show)
    end
    showCustom(not builtin)
    labelBg:SetShown(not builtin)
    roBg:SetShown(builtin)
    lblMatchB:SetShown(builtin)
    smartBox:SetShown(builtin)
    pvBuiltinBg:SetShown(builtin)

    -- Draft values first (chip wrapping determines custom popup height)
    if not builtin then
      labelEdit:SetText(draft.label or "")
      kwEdit:SetText(draft.keywordText or "")
      for i, b in ipairs(chipBtns) do
        b.label:SetText(ns.L(b.pmChip.msgKey))
      end
      layoutChips()
      pop:RefreshChips()
      qVal.label:SetText(ruleQualityLabel(draft.minQuality))
      updateQualityArrows(draft.minQuality)
    end

    -- Mode layout: move the shared block and resize the popup
    if builtin then
      roText:SetText(draft.label or "")
      pop:SetHeight(RULE_EDITOR_H_BUILTIN)
      shared:ClearAllPoints()
      shared:SetPoint("TOPLEFT", pop, "TOPLEFT", 0, -192)
    else
      local shift = pop.customShift or 0
      pop:SetHeight(RULE_EDITOR_H_CUSTOM + shift)
      shared:ClearAllPoints()
      shared:SetPoint("TOPLEFT", pop, "TOPLEFT", 0, -(278 + shift))
    end
    subjEdit:SetText(draft.subject or "")
    pop:RefreshPalette()
    pop:RefreshRouteUI()
    pop:ClearError()
    pop:UpdatePreview()

    -- Footer buttons per mode
    if builtin then
      deleteBtn:Hide(); resetBtn:Show(); noteText:Hide()
    elseif newRule then
      deleteBtn:Hide(); resetBtn:Hide(); noteText:Show()
    else
      deleteBtn:Show(); resetBtn:Hide(); noteText:Hide()
    end
    foot:ClearAllPoints()
    foot:SetPoint("BOTTOMLEFT", 0, 0)
    foot:SetPoint("BOTTOMRIGHT", 0, 0)
    raisePopupTree(pop, "DIALOG", 100, 0)
  end

  pop.labelEdit, pop.kwEdit, pop.subjEdit = labelEdit, kwEdit, subjEdit
  pop.roText = roText
  pop.paletteBtns, pop.chipBtns, pop.segBtns = paletteBtns, chipBtns, segBtns
  pop.qPrev, pop.qVal, pop.qNext = qPrev, qVal, qNext
  pop.routePickBtn, pop.routeIcon, pop.resChip, pop.routeHint = routePickBtn, routeIcon, resChip, routeHint
  pop.saveBtn, pop.cancelBtn, pop.deleteBtn, pop.resetBtn = saveBtn, cancelBtn, deleteBtn, resetBtn
  pop.errText = errText
  pop:ClearEditFocus()
  pop:Hide()
  return pop
end

------------------------------------------------------------------------
-- Shared Dual-Pane Settings Builder (100% DRY: Tab 3 & Standalone /pm)
------------------------------------------------------------------------

function SettingsUI:BuildView(leftPane, rightPane, hostFrame)
  local view = {
    hostFrame = hostFrame,
    leftPane = leftPane,
    rightPane = rightPane,
    rows = {},
    profRows = {},
    picker = nil,
  }

  -- LEFT PANE: Collection & Safety (8 rows) + Interface & Language (8 rows) = 16 rows fitting cleanly in 390px (22px row pitch)
  local secCol = makeSection(leftPane, ns.L("setSecCollection"))
  secCol:SetHeight(13)
  secCol:SetPoint("TOPLEFT", 0, 0)
  secCol:SetPoint("TOPRIGHT", 0, 0)
  view.secCol = secCol

  local leftDefs = {
    { kind = "step", key = "setExpiringDays",
      step = function(d) ns.Set("expiringDays", math.max(1, math.min(29, (ns.db.expiringDays or 3) + d))) end,
      canStep = function(d)
        local cur = ns.db and ns.db.expiringDays or 3
        return (d < 0 and cur > 1) or (d > 0 and cur < 29)
      end,
      fmt  = function() return tostring(ns.db and ns.db.expiringDays or 3) .. ns.L("unitDays") end },
    { kind = "step", key = "setKeepFreeSlots",
      step = function(d) ns.Set("keepFreeSlots", math.max(0, math.min(16, (ns.db.keepFreeSlots or 0) + d))) end,
      canStep = function(d)
        local cur = ns.db and ns.db.keepFreeSlots or 0
        return (d < 0 and cur > 0) or (d > 0 and cur < 16)
      end,
      fmt  = function() return tostring(ns.db and ns.db.keepFreeSlots or 0) end },
    { kind = "step", key = "setLootSpeed",
      step = function(d)
        local v = math.floor(((ns.db.lootInterval or 0.25) + d * 0.05) * 100 + 0.5) / 100
        ns.Set("lootInterval", math.max(0.15, math.min(0.60, v)))
      end,
      canStep = function(d)
        local cur = ns.db and ns.db.lootInterval or 0.25
        return (d < 0 and cur > 0.155) or (d > 0 and cur < 0.595)
      end,
      fmt  = function() return string.format("%.2fs", ns.db and ns.db.lootInterval or 0.25) end },
    { kind = "toggle", key = "setReplaceBlizzard",
      get = function() return ns.db and ns.db.replaceBlizzard ~= false end,
      set = function(v) ns.Set("replaceBlizzard", v) end },
    { kind = "toggle", key = "setAutoOpenBags",
      get = function() return ns.db and ns.db.autoOpenBags ~= false end,
      set = function(v) ns.Set("autoOpenBags", v) end },
    { kind = "toggle", key = "setAutoCollectMoney",
      get = function() return ns.db and ns.db.autoCollectMoney == true end,
      set = function(v) ns.Set("autoCollectMoney", v) end },
    { kind = "toggle", key = "setMoneyWhenFull",
      get = function() return ns.db and ns.db.moneyWhenFull ~= false end,
      set = function(v) ns.Set("moneyWhenFull", v) end },
    { kind = "toggle", key = "setSkipUnreadClean",
      get = function() return ns.db and ns.db.skipUnreadClean ~= false end,
      set = function(v) ns.Set("skipUnreadClean", v) end },
  }

  local y = -15
  for _, d in ipairs(leftDefs) do
    local r = d.kind == "step"
      and makeStepperRow(leftPane, 20, d.key, d.step, d.fmt, d.canStep, d.pillW)
      or makeToggleRow(leftPane, 20, false, d.key, d.get, d.set)
    r:SetPoint("TOPLEFT", 0, y)
    r:SetPoint("TOPRIGHT", 0, y)
    y = y - 22
    view.rows[#view.rows + 1] = r
  end

  y = y - 4
  local secUI = makeSection(leftPane, ns.L("setSecAppearance"))
  secUI:SetHeight(13)
  secUI:SetPoint("TOPLEFT", 0, y)
  secUI:SetPoint("TOPRIGHT", 0, y)
  view.secUI = secUI
  y = y - 15

  local uiDefs = {
    { kind = "step", key = "setLanguage",
      step = function(d)
        local list = (ns.GetAvailableLocales and ns.GetAvailableLocales()) or ns.LOCALE_LIST or { { code = "auto" }, { code = "enUS", label = "English" } }
        local cur = ns.db and ns.db.language or "auto"
        local idx = 1
        for i, c in ipairs(list) do if c.code == cur then idx = i break end end
        idx = ((idx - 1 + d) % #list) + 1
        ns.Set("language", list[idx].code)
      end,
      fmt = function()
        local list = (ns.GetAvailableLocales and ns.GetAvailableLocales()) or ns.LOCALE_LIST or {}
        local cur = ns.db and ns.db.language or "auto"
        for _, c in ipairs(list) do
          if c.code == cur then
            return c.label or ns.L("langAuto")
          end
        end
        return ns.L("langAuto")
      end },
    { kind = "step", key = "setPanelScale",
      step = function(d) ns.Set("panelScale", math.max(75, math.min(135, (ns.db.panelScale or 100) + d * 5))) end,
      canStep = function(d)
        local cur = ns.db and ns.db.panelScale or 100
        return (d < 0 and cur > 75) or (d > 0 and cur < 135)
      end,
      fmt  = function() return tostring(ns.db and ns.db.panelScale or 100) .. "%" end },
    { kind = "step", key = "setFontScale",
      step = function(d) ns.Set("fontScale", math.max(75, math.min(150, (ns.db.fontScale or 100) + d * 5))) end,
      canStep = function(d)
        local cur = ns.db and ns.db.fontScale or 100
        return (d < 0 and cur > 75) or (d > 0 and cur < 150)
      end,
      fmt  = function() return tostring(ns.db and ns.db.fontScale or 100) .. "%" end },
    { kind = "step", key = "setTheme", pillW = 100,
      step = function(d)
        local order = (ns.Compat and ns.Compat.THEME_ORDER) or { "classic", "modern", "transparent", "midnight" }
        local cur = (ns.db and ns.db.theme) or "classic"
        local idx = 1
        for i, name in ipairs(order) do if name == cur then idx = i break end end
        idx = ((idx - 1 + d) % #order) + 1
        ns.Set("theme", order[idx])
      end,
      fmt  = function() return ns.L("theme_" .. ((ns.db and ns.db.theme) or "classic")) end },
    { kind = "slider", key = "setPanelAlpha", min = 15, max = 100, step = 5,
      get  = function() return (ns.db and ns.db.panelAlpha) or 94 end,
      set  = function(v) ns.Set("panelAlpha", v) end,
      fmt  = function(v) return tostring(v) .. "%" end },
    { kind = "step", key = "setUiAnimations", pillW = 92,
      step = function(d)
        local order = { "off", "subtle", "full" }
        local cur = (ns.db and ns.db.uiAnimations) or "subtle"
        local idx = 2
        for i, name in ipairs(order) do if name == cur then idx = i break end end
        idx = ((idx - 1 + d) % #order) + 1
        ns.Set("uiAnimations", order[idx])
      end,
      fmt  = function()
        local v = (ns.db and ns.db.uiAnimations) or "subtle"
        if v == "off" then return ns.L("animOff")
        elseif v == "full" then return ns.L("animFull")
        else return ns.L("animSubtle") end
      end },
    { kind = "toggle", key = "setAlwaysShowHints",
      get = function() return ns.db and ns.db.alwaysShowHints == true end,
      set = function(v) ns.Set("alwaysShowHints", v) end },
    { kind = "toggle", key = "setPlaySound",
      get = function() return ns.db and ns.db.playSound ~= false end,
      set = function(v) ns.Set("playSound", v) end },
  }

  for _, d in ipairs(uiDefs) do
    local r
    if d.kind == "slider" then
      r = makeSliderRow(leftPane, 20, d.key, d.min, d.max, d.step, d.get, d.set, d.fmt)
    elseif d.kind == "step" then
      r = makeStepperRow(leftPane, 20, d.key, d.step, d.fmt, d.canStep, d.pillW)
    else
      r = makeToggleRow(leftPane, 20, false, d.key, d.get, d.set)
    end
    r:SetPoint("TOPLEFT", 0, y)
    r:SetPoint("TOPRIGHT", 0, y)
    y = y - 22
    view.rows[#view.rows + 1] = r
  end

  -- RIGHT PANE: Mail Routing sub-tabs (Professions | Quick Attach rules)
  local secProf = makeSection(rightPane, ns.L("qaSecMailRouting"))
  secProf:SetHeight(14)
  secProf:SetPoint("TOPLEFT", 0, 0)
  secProf:SetPoint("TOPRIGHT", 0, 0)
  view.secProf = secProf
  view.subtab = "professions"

  local function makeSubtabButton(isRight, onClick)
    local ok, b = pcall(CreateFrame, "Button", nil, rightPane, "BackdropTemplate")
    if not ok or type(b) ~= "table" then b = CreateFrame("Button", nil, rightPane) end
    b:SetSize(158, 22)
    if type(b.SetBackdrop) == "function" then
      b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(b, "barBg", "barBd", { bgField = "pmBaseBg", bdField = "pmBaseBd" })
      end
    end
    b.pmHideFocusGlyph = true
    b.label = setShadow(ns.Fonts:String(b, "OVERLAY", "HighlightSmall"))
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    if type(b.label.SetMaxLines) == "function" then b.label:SetMaxLines(1) end
    if isRight then
      b:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", 0, -19)
    else
      b:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 0, -19)
    end
    b:SetScript("OnClick", onClick)
    b:HookScript("OnMouseDown", function()
      if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
    end)
    return b
  end
  view.subtabProf = makeSubtabButton(false, function() view:SetSubtab("professions") end)
  view.subtabQA = makeSubtabButton(true, function() view:SetSubtab("quickattach") end)

  local function paintSubtab(btn, active)
    if not btn then return end
    if type(btn.SetBackdropColor) == "function" then
      if active then
        btn.pmBaseBg, btn.pmBaseBd = COLOR.hotBg, COLOR.hotBd
      else
        btn.pmBaseBg, btn.pmBaseBd = COLOR.barBg, COLOR.barBd
      end
      btn:SetBackdropColor(unpack(btn.pmBaseBg))
      btn:SetBackdropBorderColor(unpack(btn.pmBaseBd))
    end
    if btn.label then
      if active then btn.label:SetTextColor(1, 0.89, 0.48)
      else btn.label:SetTextColor(0.72, 0.66, 0.56) end
    end
  end
  view.paintSubtab = paintSubtab

  -- Professions view (existing routing content, compressed to fit under the sub-tabs)
  local masterOvr = makeToggleRow(rightPane, 22, true, "optOverrideProfMails",
    function() return ns.db and ns.db.overrideProfessionMails == true end,
    function(v) ns.Set("overrideProfessionMails", v) end)
  masterOvr:SetPoint("TOPLEFT", 0, -46)
  masterOvr:SetPoint("TOPRIGHT", 0, -46)
  view.rows[#view.rows + 1] = masterOvr
  view.masterOvr = masterOvr

  view.picker = buildOverridePicker(hostFrame, rightPane, view)

  local py = -72
  for _, prof in ipairs(ns.PROFESSIONS) do
    local row
    row = makeRowButton(rightPane, 22, false, function()
      view:OpenPicker(prof.key, row)
    end)
    row:SetPoint("TOPLEFT", 0, py)
    row:SetPoint("TOPRIGHT", 0, py)
    py = py - 24

    local ico = row:CreateTexture(nil, "ARTWORK")
    ico:SetSize(16, 16)
    ico:SetPoint("LEFT", 4, 0)
    ico:SetTexture(prof.icon)
    ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.ico = ico

    row.profText = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.profText:SetPoint("LEFT", ico, "RIGHT", 4, 0)
    row.profText:SetWidth(100)
    row.profText:SetJustifyH("LEFT")
    row.profText:SetMaxLines(1)
    row.profText:SetWordWrap(false)
    row.profText:SetTextColor(unpack(COLOR.gold))

    local okV, valBox = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
    if not okV or type(valBox) ~= "table" then valBox = CreateFrame("Frame", nil, row) end
    valBox:SetPoint("LEFT", row.profText, "RIGHT", 3, 0)
    valBox:SetPoint("RIGHT", -4, 0)
    valBox:SetHeight(18)
    if type(valBox.SetBackdrop) == "function" then
      valBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      valBox:SetBackdropColor(unpack(COLOR.pillBg))
      valBox:SetBackdropBorderColor(unpack(COLOR.pillBd))
      if ns.Compat and ns.Compat.RegisterThemedBackdrop then
        ns.Compat.RegisterThemedBackdrop(valBox, "pillBg", "pillBd")
      end
    end
    valBox.arrow = ns.Compat.CreateDropdownArrowTexture(valBox, 16)
    valBox.arrow:SetPoint("RIGHT", valBox, "RIGHT", -1, 0)
    valBox.text = setShadow(ns.Fonts:String(valBox, "OVERLAY", "HighlightSmall"))
    valBox.text:SetPoint("LEFT", 5, 0)
    valBox.text:SetPoint("RIGHT", valBox.arrow, "LEFT", -2, 0)
    valBox.text:SetJustifyH("LEFT")
    valBox.text:SetMaxLines(1)
    valBox.text:SetWordWrap(false)
    row.valBox = valBox
    row.pmProfKey = prof.key

    view.profRows[#view.profRows + 1] = row
  end

  -- Quick Attach rules view: 9 reusable rows (4 built-in/editable + up to 5 custom rules)
  view.qaRows = {}
  for i = 1, 4 + (ns.MAX_CUSTOM_SEND_RULES or 5) do
    local row
    row = makeRowButton(rightPane, 25, false, function(selfBtn)
      local id = selfBtn and selfBtn.pmRuleId
      if id then view:OpenRuleEditor(id, false, selfBtn) end
    end)
    row:SetPoint("TOPLEFT", 0, -(45 + (i - 1) * 27))
    row:SetPoint("TOPRIGHT", 0, -(45 + (i - 1) * 27))

    row.ico = row:CreateTexture(nil, "ARTWORK")
    row.ico:SetSize(16, 16)
    row.ico:SetPoint("LEFT", 4, 0)
    row.ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.name = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.name:SetPoint("LEFT", row.ico, "RIGHT", 4, 0)
    row.name:SetWidth(104)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    if type(row.name.SetMaxLines) == "function" then row.name:SetMaxLines(1) end
    row.name:SetTextColor(1, 0.87, 0.48)

    row.arrow = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.arrow:SetPoint("RIGHT", -5, 0)
    row.arrow:SetWidth(8)
    row.arrow:SetJustifyH("RIGHT")
    row.arrow:SetText(">")
    row.arrow:SetTextColor(0.89, 0.73, 0.31)

    row.tag = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.tag:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
    row.tag:SetPoint("RIGHT", row.arrow, "LEFT", -4, 0)
    row.tag:SetJustifyH("RIGHT")
    row.tag:SetWordWrap(false)
    if type(row.tag.SetMaxLines) == "function" then row.tag:SetMaxLines(1) end

    row:Hide()
    view.qaRows[#view.qaRows + 1] = row
  end

  view.qaNewBtn = makeWoWButton(rightPane, 126, 22, "+ " .. ns.L("qaRuleNew"), function()
    view:OpenRuleEditor(nil, true, view.qaNewBtn)
  end)
  view.qaNewBtn:SetPoint("BOTTOMLEFT", rightPane, "BOTTOMLEFT", 0, 28)
  view.qaCountText = ns.Fonts:Ink(rightPane, "OVERLAY", "HighlightSmall")
  view.qaCountText:SetPoint("RIGHT", rightPane, "BOTTOMRIGHT", -2, 39)
  view.qaCountText:SetJustifyH("RIGHT")
  view.qaCountText:SetText("")

  view.ruleEditor = buildRuleEditor(hostFrame, rightPane, view)

  view.hintText = ns.Fonts:Ink(rightPane, "OVERLAY", "HighlightSmall")
  view.hintText:SetPoint("BOTTOMLEFT", 2, 2)
  view.hintText:SetPoint("BOTTOMRIGHT", -2, 2)
  view.hintText:SetJustifyH("LEFT")
  view.hintText:SetWordWrap(true)

  function view:RenderPickerPage()
    local pop = self.picker
    if not pop or not pop.profKey then return end
    local prof = ns.PROFESSION_BY_KEY[pop.profKey]
    if not prof then return end
    local list = pop.altsList or {}
    local totalPages = math.max(1, math.ceil(#list / PICKER_PAGE_SIZE))
    pop.page = math.max(1, math.min(totalPages, pop.page or 1))
    local startIdx = (pop.page - 1) * PICKER_PAGE_SIZE

    for i = 1, #pop.altBtns do
      local b = pop.altBtns[i]
      local c = list[startIdx + i]
      if c then
        local hex = c.class and ns.Compat.ClassColorHex(c.class) or "f4ead5"
        local rank = type(c.profs) == "table" and tonumber(c.profs[pop.profKey]) or nil
        b.left:SetText("|cff" .. hex .. c.name .. "|r")
        b.right:SetText(rank and (ns.L(prof.shortKey) .. " " .. rank) or "Alt")
        b.pmAltName = c.name
        b:Show()
      else
        b.pmAltName = nil
        b:Hide()
      end
    end

    local paged = totalPages > 1
    pop.prevBtn:SetShown(paged)
    pop.nextBtn:SetShown(paged)
    pop.pageText:SetShown(paged)
    if paged then
      pop.prevBtn:SetEnabled(pop.page > 1)
      pop.nextBtn:SetEnabled(pop.page < totalPages)
      pop.pageText:SetText(string.format("%d / %d", pop.page, totalPages))
    end
  end

  function view:StepPickerPage(delta)
    local pop = self.picker
    if not pop then return end
    local totalPages = math.max(1, math.ceil(#(pop.altsList or {}) / PICKER_PAGE_SIZE))
    local nextPage = math.max(1, math.min(totalPages, (pop.page or 1) + delta))
    if nextPage == pop.page then return end
    pop.page = nextPage
    ns.Compat.PlaySound("click")
    self:RenderPickerPage()
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(hostFrame)
      if nodes[1] then ns.Gamepad:SelectNode(hostFrame, nodes[1]) end
    end
  end

  function view:OpenPicker(profKey, anchorRow)
    local prof = ns.PROFESSION_BY_KEY[profKey]
    if not prof or not self.picker then return end
    if self.ruleEditor and self.ruleEditor:IsShown() then self:CloseRuleEditor() end
    local pop = self.picker
    self.pickerAnchorRow = anchorRow or self.pickerAnchorRow
    pop.profKey = profKey
    pop.page = 1
    pop.title:SetText(ns.Compat.IconMarkup(prof.icon, 14) .. " " .. ns.L(prof.labelKey))
    pop.autoBtn.text:SetText(ns.L("pickerAutoHighest"))
    pop.customLbl:SetText(ns.L("pickerCustomHint"))
    pop.saveBtn:SetText(ns.L("pickerSave"))
    pop.customEdit:SetText(ns.GetProfessionOverride(profKey) or "")

    local contacts = ns.GetContacts()
    local altsOnly = {}
    for _, c in ipairs(contacts) do
      if c.isAlt then altsOnly[#altsOnly + 1] = c end
    end
    table.sort(altsOnly, function(a, b)
      local ra = (type(a.profs) == "table" and tonumber(a.profs[profKey])) or 0
      local rb = (type(b.profs) == "table" and tonumber(b.profs[profKey])) or 0
      if ra ~= rb then return ra > rb end
      return ns.Compat.LowerUTF8(a.name) < ns.Compat.LowerUTF8(b.name)
    end)
    pop.altsList = altsOnly
    self:RenderPickerPage()

    if hostFrame and type(hostFrame.GetScale) == "function" then
      pcall(pop.SetScale, pop, hostFrame:GetScale() or 1)
    end
    syncPickerTreeLayers(pop, "DIALOG", 100)
    pop:Show()
    hostFrame.pmPopup = pop
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(hostFrame)
      if nodes[1] then ns.Gamepad:SelectNode(hostFrame, nodes[1]) end
    end
  end

  function view:ClosePicker()
    if self.picker and self.picker:IsShown() then
      if self.picker.customEdit and self.picker.customEdit:HasFocus() then
        self.picker.customEdit:ClearFocus()
      end
      self.picker:Hide()
    end
    if hostFrame.pmPopup == self.picker then
      hostFrame.pmPopup = nil
    end
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local target = (self.pickerAnchorRow and self.pickerAnchorRow:IsVisible()) and self.pickerAnchorRow or nil
      if not target then
        local nodes = ns.Gamepad:CollectNodes(hostFrame)
        target = nodes[1]
      end
      if target then ns.Gamepad:SelectNode(hostFrame, target) end
    end
  end

  function view:HasOpenPopup()
    return (self.picker and self.picker:IsShown()) or (self.ruleEditor and self.ruleEditor:IsShown()) or false
  end

  function view:ClosePopups()
    if self.picker and self.picker:IsShown() then self:ClosePicker() end
    if self.ruleEditor and self.ruleEditor:IsShown() then self:CloseRuleEditor() end
    if hostFrame and hostFrame.pmPopup and (hostFrame.pmPopup == self.picker or hostFrame.pmPopup == self.ruleEditor) then
      hostFrame.pmPopup = nil
    end
  end

  function view:SetSubtab(subtab)
    if subtab ~= "quickattach" then subtab = "professions" end
    if self:HasOpenPopup() then self:ClosePopups() end
    self.subtab = subtab
    self:Refresh()
    if hostFrame and ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(hostFrame)
      if nodes[1] then ns.Gamepad:SelectNode(hostFrame, nodes[1]) end
    end
  end

  function view:OpenRuleEditor(ruleId, isNew, anchorRow)
    local pop = self.ruleEditor
    if not pop then return end
    if isNew and #(ns.GetSendRules().custom or {}) >= (ns.MAX_CUSTOM_SEND_RULES or 5) then
      ns.Compat.PlaySound("warn")
      return
    end
    if self.picker and self.picker:IsShown() then self:ClosePicker() end
    local draft
    if isNew then
      draft = {
        isNew = true, builtin = false, id = nil, label = "",
        icon = "Interface\\Icons\\INV_Misc_QuestionMark", keywordText = "",
        classes = {}, minQuality = 0,
        route = { mode = "none", auto = "inscription", specific = "" },
        subject = "",
      }
    else
      local rule = ns.FindSendRule(ruleId)
      if not rule or rule.fixed then return end
      draft = {
        isNew = false, builtin = rule.builtin == true, id = rule.id,
        label = rule.label or "", icon = rule.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        keywordText = table.concat(rule.keywords or {}, ", "),
        classes = {}, minQuality = tonumber(rule.minQuality) or 0,
        route = ns.CopySendRoute(rule.route), subject = rule.subject or "",
      }
      for _, c in ipairs(rule.classes or {}) do
        draft.classes[#draft.classes + 1] = tonumber(c) or 0
      end
    end
    self.ruleDraft = draft
    self.ruleEditorAnchorRow = anchorRow or self.ruleEditorAnchorRow
    pop:LoadDraft(draft)
    if hostFrame and type(hostFrame.GetScale) == "function" then
      pcall(pop.SetScale, pop, hostFrame:GetScale() or 1)
    end
    raisePopupTree(pop, "DIALOG", 100, 0)
    pop:Show()
    hostFrame.pmPopup = pop
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local nodes = ns.Gamepad:CollectNodes(hostFrame)
      if nodes[1] then ns.Gamepad:SelectNode(hostFrame, nodes[1]) end
    end
  end

  function view:CloseRuleEditor()
    local pop = self.ruleEditor
    if not pop then return end
    if pop:IsShown() then
      pop:ClearEditFocus()
      pop:Hide()
    end
    if hostFrame and hostFrame.pmPopup == pop then hostFrame.pmPopup = nil end
    self.ruleDraft = nil
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      local anchor = self.ruleEditorAnchorRow
      local anchorUsable = anchor and anchor:IsVisible()
        and (type(anchor.IsEnabled) ~= "function" or anchor:IsEnabled())
      local target = anchorUsable and anchor or nil
      if not target then
        local nodes = ns.Gamepad:CollectNodes(hostFrame)
        target = nodes[1]
      end
      if target then ns.Gamepad:SelectNode(hostFrame, target) end
    end
  end

  local function getRuleRowTag(rule)
    if rule.fixed then
      return ns.L("qaBuiltinTag"), 0.78, 0.72, 0.60
    end
    local res = ns.ResolveSendRuleRecipient(rule.route)
    if res.mode == "none" then
      return ns.L("qaJustAttach"), 0.78, 0.72, 0.60
    elseif not res.ok then
      return ns.L("qaNoAltTag", res.noAltName or ""), 1.0, 0.68, 0.18
    end
    local hex = res.class and ns.Compat.ClassColorHex(res.class) or "f4ead5"
    return "|cffb7a98f" .. (res.sourceLabel or "") .. " · |r|cff" .. hex .. res.recipient .. "|r", 1, 1, 1
  end

  function view:RefreshQuickAttachRows(customCount)
    local list = ns.GetSendRuleList()
    for i, row in ipairs(self.qaRows or {}) do
      local rule = list[i]
      if rule then
        local editable = rule.editable == true
        row.pmRuleId = editable and rule.id or nil
        row.pmSkipPad = not editable
        row:SetEnabled(editable)
        if type(row.EnableMouse) == "function" then row:EnableMouse(editable) end
        row.ico:SetTexture(rule.icon or RULE_FALLBACK_ICON)
        row.name:SetText(rule.label or "")
        local tagText, tr, tg, tb = getRuleRowTag(rule)
        row.tag:SetText(tagText)
        row.tag:SetTextColor(tr or 1, tg or 1, tb or 1)
        row.arrow:SetShown(editable)
        row:SetAlpha(editable and 1.0 or 0.74)
        row:Show()
      else
        row.pmRuleId = nil
        row:Hide()
      end
    end
    local full = (customCount or 0) >= (ns.MAX_CUSTOM_SEND_RULES or 5)
    self.qaNewBtn:SetText("+ " .. ns.L("qaRuleNew"))
    self.qaNewBtn:SetEnabled(not full)
    self.qaNewBtn:SetAlpha(full and 0.5 or 1.0)
    self.qaCountText:SetText(ns.L("qaCustomCount", customCount or 0, ns.MAX_CUSTOM_SEND_RULES or 5))
  end

  function view:UpdateInputHints()
    if self.hintText then
      if self.subtab == "quickattach" then
        self.hintText:SetText(ns.L("qaRulesHint"))
      elseif ns.Compat.ShouldShowGamepadHints() then
        self.hintText:SetText(ns.L("optOverrideProfHintPad", ns.Compat.KeyGlyph("PAD1", 15)))
      else
        self.hintText:SetText(ns.L("optOverrideProfHintMKB"))
      end
    end
  end

  function view:Refresh()
    self.secCol.label:SetText(ns.L("setSecCollection"))
    self.secUI.label:SetText(ns.L("setSecAppearance"))
    self.secProf.label:SetText(ns.L("qaSecMailRouting"))
    for _, r in ipairs(self.rows) do
      if r.pmRefresh then r.pmRefresh() end
    end
    local isProf = (self.subtab ~= "quickattach")
    local customCount = #(ns.GetSendRules().custom or {})
    self.subtabProf.label:SetText(ns.L("qaSubtabProfessions"))
    self.subtabQA.label:SetText(ns.L("qaSubtabQuickAttach") .. (customCount > 0 and (" (" .. customCount .. ")") or ""))
    self.paintSubtab(self.subtabProf, isProf)
    self.paintSubtab(self.subtabQA, not isProf)
    self.masterOvr:SetShown(isProf)
    for _, r in ipairs(self.profRows) do r:SetShown(isProf) end
    self.qaNewBtn:SetShown(not isProf)
    self.qaCountText:SetShown(not isProf)
    if isProf then
      for _, r in ipairs(self.qaRows) do r:Hide() end
      self:UpdateInputHints()
      local ovrEnabled = ns.db and ns.db.overrideProfessionMails == true
      for _, r in ipairs(self.profRows) do
        local prof = ns.PROFESSION_BY_KEY[r.pmProfKey]
        if prof then
          r.profText:SetText(ns.L(prof.labelKey))
          local route = ns.ResolveProfessionRecipient(prof.key)
          local rawOvr = ns.GetProfessionOverride(prof.key)
          if ovrEnabled and rawOvr then
            local hex = (route.isSelfOverride or (ns.IsSelfName and ns.IsSelfName(rawOvr)))
              and "ffaa44"
              or (route.class and ns.Compat.ClassColorHex(route.class) or "ffd966")
            r.valBox.text:SetText("|cff" .. hex .. rawOvr .. "|r")
          elseif route.recipient then
            local hex = route.class and ns.Compat.ClassColorHex(route.class) or "c8bca6"
            local lbl = route.rank
              and ns.L("profRouteAuto", "|cff" .. hex .. route.recipient .. "|r", route.rank)
              or ns.L("profRouteAutoShort", "|cff" .. hex .. route.recipient .. "|r")
            r.valBox.text:SetText("|cffc4baa6" .. lbl .. "|r")
          else
            r.valBox.text:SetText("|cff776e5e" .. ns.L("profRouteAutoNone") .. "|r")
          end
          r:SetAlpha(ovrEnabled and 1.0 or 0.86)
        end
      end
    else
      if self.picker and self.picker:IsShown() then self:ClosePicker() end
      self:UpdateInputHints()
      self:RefreshQuickAttachRows(customCount)
    end
  end

  self.views[#self.views + 1] = view
  view:Refresh()
  return view
end

function SettingsUI:IsResetArmed()
  return self.resetArmedUntil ~= nil and GetTime() < self.resetArmedUntil
end

function SettingsUI:DisarmReset()
  self.resetArmedUntil = 0
end

function SettingsUI:HandleResetClick()
  local now = GetTime()
  if self:IsResetArmed() then
    self:DisarmReset()
    ns.ResetDefaults()
    ns.Compat.PlaySound("done")
    return
  end
  self.resetArmedUntil = now + 5
  ns.Compat.PlaySound("warn")
  self:RefreshStandaloneChrome()
  if ns.Panel and ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
  if ns.ScheduleOnce then
    ns.ScheduleOnce("settings_reset_confirm", 5.05, function()
      SettingsUI:DisarmReset()
      SettingsUI:RefreshStandaloneChrome()
      if ns.Panel and ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
    end)
  end
end

function SettingsUI:ApplyStandaloneScale()
  local w = self.window
  if not w then return end
  local scale = math.max(0.75, math.min(1.35, (ns.db and ns.db.panelScale or 100) / 100))
  w:SetScale(scale)
  if ns.Compat and ns.Compat.ApplyWindowTheme then ns.Compat.ApplyWindowTheme(w) end
  if type(w.SetClampRectInsets) == "function" then
    w:SetClampRectInsets(0, 0, 0, 0)
  end
end

function SettingsUI:UpdateInputHints()
  for _, v in ipairs(self.views) do
    if v.UpdateInputHints then v:UpdateInputHints() end
  end
  if self.window and self.window:IsShown() then
    self:RefreshStandaloneChrome()
  end
end

function SettingsUI:Refresh()
  for _, v in ipairs(self.views) do
    v:Refresh()
  end
  self:ApplyStandaloneScale()
  if self.window and self.window:IsShown() then
    self:RefreshStandaloneChrome()
  end
end

function SettingsUI:Relocalize()
  self:Refresh()
  if self.optionsDesc then self.optionsDesc:SetText(ns.L("addonSummary")) end
  if self.optionsOpenBtn then self.optionsOpenBtn:SetText(ns.L("btnOpenSettings")) end
end

------------------------------------------------------------------------
-- Standalone /pm Window (when away from a mailbox — reuses BuildView!)
------------------------------------------------------------------------

local function makeParchment(parent)
  return ns.Compat.CreateParchmentPane(parent)
end

function SettingsUI:RefreshStandaloneChrome()
  local w = self.window
  if not w then return end
  if type(w.SetTitle) == "function" then w:SetTitle(ns.L("titleSettings"))
  elseif type(w.TitleText) == "table" then w.TitleText:SetText(ns.L("titleSettings")) end
  ns.Fonts:ApplyTitle(w)
  local contacts = ns.GetContacts()
  local altsCount = 0
  for _, c in ipairs(contacts) do if c.isAlt then altsCount = altsCount + 1 end end
  w.stripText:SetText(string.format("|cffffd200PadMail|r v%s   |cffc8bca6%s|r   |cff5ceb6b%s|r",
    ns.VERSION, ns.RealmKey(), ns.L("settingsAltsCount", altsCount)))
  local armed = self:IsResetArmed()
  w.resetBtn:SetText(armed and ns.L("resetArmedBtn") or ns.L("btnReset"))
  local trayHint = ns.Compat.ShouldShowGamepadHints() and ns.L("settingsTrayHint") or ns.L("settingsTrayHintMKB")
  w.trayText:SetText(armed and ("|cffff6655" .. ns.L("resetArmedMsg") .. "|r") or trayHint)
end

function SettingsUI:EnsureStandalone()
  if self.window then return self.window end
  if ns.Compat and ns.Compat.ApplyTheme then ns.Compat.ApplyTheme() end
  local ok, w = pcall(CreateFrame, "Frame", "PadMailSettingsWindow", UIParent, "ButtonFrameTemplate")
  if not ok or type(w) ~= "table" then w = CreateFrame("Frame", "PadMailSettingsWindow", UIParent) end
  w:SetSize(WIN_W, WIN_H)
  local pos = ns.db and ns.db.window
  if type(pos) == "table" and pos.point then
    w:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
  else
    w:SetPoint("CENTER")
  end
  w:SetFrameStrata("MEDIUM")
  w:SetClampedToScreen(true)
  w:SetMovable(true)
  w:EnableMouse(true)
  w:RegisterForDrag("LeftButton")
  w:SetScript("OnDragStart", function(selfFrame) selfFrame:StartMoving() end)
  w:SetScript("OnDragStop", function(selfFrame)
    selfFrame:StopMovingOrSizing()
    if ns.db and type(selfFrame.GetPoint) == "function" then
      local pt, _, relPt, x, y = selfFrame:GetPoint()
      if pt then ns.db.window = { point = pt, relPoint = relPt, x = x, y = y } end
    end
  end)
  if type(ButtonFrameTemplate_HideButtonBar) == "function" then pcall(ButtonFrameTemplate_HideButtonBar, w) end
  if type(w.Inset) == "table" and type(w.Inset.Hide) == "function" then w.Inset:Hide() end
  if ns.Compat and ns.Compat.RegisterThemedWindow then ns.Compat.RegisterThemedWindow(w) end
  if type(SetPortraitToTexture) == "function" and type(w.portrait) == "table" then
    pcall(SetPortraitToTexture, w.portrait, "Interface\\Icons\\INV_Misc_Gear_01")
  elseif type(w.PortraitContainer) == "table" and type(w.PortraitContainer.portrait) == "table" and type(SetPortraitToTexture) == "function" then
    pcall(SetPortraitToTexture, w.PortraitContainer.portrait, "Interface\\Icons\\INV_Misc_Gear_01")
  end
  if type(w.CloseButton) ~= "table" then
    w.CloseButton = ns.Compat.CreateCloseButton(w, nil, function() w:Hide() end)
    w.CloseButton:SetPoint("TOPRIGHT", w, "TOPRIGHT", -2, -2)
  else
    w.CloseButton:SetScript("OnClick", function() w:Hide() end)
  end
  w.CloseButton.pmSkipPad = true
  w.CloseButton.pmPadFocus = false

  w:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)

  local okS, strip = pcall(CreateFrame, "Frame", nil, w, "BackdropTemplate")
  if not okS or type(strip) ~= "table" then strip = CreateFrame("Frame", nil, w) end
  strip:SetPoint("TOPLEFT", 58, -28)
  strip:SetPoint("TOPRIGHT", -12, -28)
  strip:SetHeight(28)
  if type(strip.SetBackdrop) == "function" then
    strip:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    strip:SetBackdropColor(unpack(COLOR.barBg))
    strip:SetBackdropBorderColor(unpack(COLOR.barBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(strip, "barBg", "barBd")
    end
  end
  w.stripText = setShadow(ns.Fonts:String(strip, "OVERLAY", "HighlightSmall"))
  w.stripText:SetPoint("LEFT", 10, 0)

  local rightOuter = makeParchment(w)
  rightOuter:SetPoint("TOPRIGHT", -10, -64)
  rightOuter:SetPoint("BOTTOMRIGHT", -10, 44)
  rightOuter:SetWidth(RIGHT_W)

  local leftOuter = makeParchment(w)
  leftOuter:SetPoint("TOPLEFT", 10, -64)
  leftOuter:SetPoint("BOTTOMLEFT", 10, 44)
  leftOuter:SetPoint("RIGHT", rightOuter, "LEFT", -8, 0)

  local function makeInner(outer)
    local c = CreateFrame("Frame", nil, outer)
    c:SetPoint("TOPLEFT", 7, -7)
    c:SetPoint("BOTTOMRIGHT", -7, 7)
    local nsLvl = (type(outer.NineSlice) == "table" and type(outer.NineSlice.GetFrameLevel) == "function")
      and (outer.NineSlice:GetFrameLevel() or 12) or 0
    c:SetFrameLevel(math.max((outer:GetFrameLevel() or 11) + 2, nsLvl + 1))
    if type(c.SetClipsChildren) == "function" then c:SetClipsChildren(true) end
    return c
  end

  local leftInner = makeInner(leftOuter)
  local rightInner = makeInner(rightOuter)

  local okT, tray = pcall(CreateFrame, "Frame", nil, w, "BackdropTemplate")
  if not okT or type(tray) ~= "table" then tray = CreateFrame("Frame", nil, w) end
  tray:SetPoint("BOTTOMLEFT", 10, 8)
  tray:SetPoint("BOTTOMRIGHT", -10, 8)
  tray:SetHeight(30)
  if type(tray.SetBackdrop) == "function" then
    tray:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tray:SetBackdropColor(unpack(COLOR.barBg))
    tray:SetBackdropBorderColor(unpack(COLOR.barBd))
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(tray, "barBg", "barBd")
    end
  end

  w.resetBtn = makeWoWButton(tray, 110, 22, ns.L("btnReset"), function()
    SettingsUI:HandleResetClick()
  end)
  w.resetBtn:SetPoint("RIGHT", -5, 0)

  w.trayText = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  w.trayText:SetPoint("LEFT", 10, 0)
  w.trayText:SetPoint("RIGHT", w.resetBtn, "LEFT", -8, 0)
  w.trayText:SetJustifyH("LEFT")

  -- Register the window in UISpecialFrames before BuildView so any popup registered while
  -- building views (override picker, rule editor) sits later in the list; WoW walks the list
  -- from the end, so Esc closes an open popup first and only then the standalone window.
  registerSpecialFrame("PadMailSettingsWindow")
  w.view = self:BuildView(leftInner, rightInner, w)

  w:SetScript("OnShow", function()
    w.pmPadActive = true
    SettingsUI:ApplyStandaloneScale()
    SettingsUI:Refresh()
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      ns.Gamepad:SyncBridge()
      local nodes = ns.Gamepad:CollectNodes(w)
      if nodes[1] then ns.Gamepad:SelectNode(w, nodes[1]) end
    end
  end)
  w:SetScript("OnHide", function()
    w.pmPadActive = false
    SettingsUI:DisarmReset()
    if w.view then w.view:ClosePopups() end
    ns.Gamepad:SyncBridge()
  end)

  ns.Gamepad:Attach(w, function(_, key)
    if key == "PAD2" then
      if w.pmPopup and w.view and w.view:HasOpenPopup() then w.view:ClosePopups() else w:Hide() end
      return true
    end
    return ns.Gamepad:Navigate(w, key)
  end)

  w:Hide()
  self.window = w
  self:ApplyStandaloneScale()
  return w
end

function SettingsUI:OpenQuickAttach(fromPanel)
  if ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then
    if ns.Panel.settingsView then ns.Panel.settingsView:SetSubtab("quickattach") end
    ns.Panel:SelectTab("settings")
    return
  end
  local w = self:EnsureStandalone()
  if w.view then w.view:SetSubtab("quickattach") end
  w:Show()
end

function SettingsUI:Open()
  if ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then
    ns.Panel:SelectTab("settings")
    return
  end
  local w = self:EnsureStandalone()
  w:Show()
end

function SettingsUI:Toggle()
  if ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then
    ns.Panel:SelectTab(ns.Panel.activeTab == "settings" and "inbox" or "settings")
    return
  end
  local w = self:EnsureStandalone()
  if w:IsShown() then w:Hide() else w:Show() end
end

function SettingsUI:OnCombatChanged(inCombat)
  if not inCombat then return end
  local focus = type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() or nil
  for _, v in ipairs(self.views or {}) do
    if v then
      if v.picker and focus and v.picker.customEdit and focus == v.picker.customEdit then
        if type(focus.ClearFocus) == "function" then pcall(focus.ClearFocus, focus) end
      end
      if v.ruleEditor then
        if v.ruleEditor.ClearEditFocus then v.ruleEditor:ClearEditFocus() end
      end
      if v.HasOpenPopup and v:HasOpenPopup() and type(v.ClosePopups) == "function" then
        v:ClosePopups()
      end
    end
  end
end

------------------------------------------------------------------------
-- Blizzard Options > AddOns Launcher
------------------------------------------------------------------------

function SettingsUI:RegisterOptionsLauncher()
  if self.optionsRegistered then return end
  self.optionsRegistered = true

  local panel = CreateFrame("Frame")
  panel.name = "PadMail"

  local title = ns.Fonts:String(panel, "OVERLAY", "NormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("PadMail  v" .. ns.VERSION)

  local desc = ns.Fonts:String(panel, "OVERLAY", "Highlight")
  desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
  desc:SetWidth(520)
  desc:SetJustifyH("LEFT")
  desc:SetWordWrap(true)
  desc:SetText(ns.L("addonSummary"))
  self.optionsDesc = desc

  local openBtn = makeWoWButton(panel, 170, 26, ns.L("btnOpenSettings"), function()
    if HideUIPanel and SettingsPanel and SettingsPanel:IsShown() then
      pcall(HideUIPanel, SettingsPanel)
    elseif HideUIPanel and InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then
      pcall(HideUIPanel, InterfaceOptionsFrame)
    end
    SettingsUI:Open()
  end)
  openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  self.optionsOpenBtn = openBtn

  local blizzSettings = _G.Settings
  if type(blizzSettings) == "table" and type(blizzSettings.RegisterCanvasLayoutCategory) == "function" then
    local okCat, cat = pcall(blizzSettings.RegisterCanvasLayoutCategory, panel, panel.name)
    if okCat and cat and type(blizzSettings.RegisterAddOnCategory) == "function" then
      pcall(blizzSettings.RegisterAddOnCategory, cat)
    end
  elseif type(InterfaceOptions_AddCategory) == "function" then
    pcall(InterfaceOptions_AddCategory, panel)
  end
end
