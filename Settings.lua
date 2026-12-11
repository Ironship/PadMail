-- PadMail: Shared DRY Settings UI (embedded as 3rd mailbox tab AND standalone /pm window),
-- plus Profession Mail Routing override picker (dropdown of alts + optional manual nick)
-- and Blizzard Options > AddOns launcher.
local _, ns = ...

local Settings = {
  views = {},
  window = nil,
  optionsRegistered = false,
}
ns.Settings = Settings

local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIN_W = 724
local WIN_H = 474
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
  ink     = { 0.14, 0.08, 0.02, 1.00 },
  inkRule = { 0.24, 0.15, 0.05, 0.60 },
}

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

  chk = ns.Compat.CreateCheckButton(row, 24)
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
    row.label:SetText(ns.L(labelKey))
    if type(chk.SetChecked) == "function" then
      chk:SetChecked(getVal() == true)
    end
  end
  return row
end

local function makeStepperRow(parent, height, labelKey, stepFn, formatFn, canStepFn)
  local row = makeRowButton(parent, height, false, function(_, mouseBtn)
    stepFn(mouseBtn == "RightButton" and -1 or 1)
    ns.Compat.PlaySound("click")
  end)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  local nextBtn = ns.Compat.CreateArrowButton(row, "right", 20, function()
    stepFn(1)
    ns.Compat.PlaySound("click")
  end)
  nextBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  nextBtn.pmSkipPad = true
  nextBtn.pmPadFocus = false

  local okP, pill = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
  if not okP or type(pill) ~= "table" then pill = CreateFrame("Frame", nil, row) end
  pill:SetSize(74, 18)
  pill:SetPoint("RIGHT", nextBtn, "LEFT", -2, 0)
  if type(pill.SetBackdrop) == "function" then
    pill:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    pill:SetBackdropColor(0.09, 0.07, 0.05, 1)
    pill:SetBackdropBorderColor(0.55, 0.43, 0.24, 1)
  end
  pill.text = setShadow(ns.Fonts:String(pill, "OVERLAY", "HighlightSmall"))
  pill.text:SetPoint("LEFT", 3, 0)
  pill.text:SetPoint("RIGHT", -3, 0)
  pill.text:SetJustifyH("CENTER")
  pill.text:SetMaxLines(1)
  pill.text:SetWordWrap(false)
  pill.text:SetTextColor(unpack(COLOR.gold))
  row.pill = pill

  local prevBtn = ns.Compat.CreateArrowButton(row, "left", 20, function()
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
  pop:SetPoint("TOPRIGHT", anchorParent, "TOPRIGHT", -2, -20)
  pop:EnableMouse(true)
  pop:EnableMouseWheel(true)
  if type(pop.SetBackdrop) == "function" then
    pop:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    pop:SetBackdropColor(0.10, 0.08, 0.05, 0.98)
    pop:SetBackdropBorderColor(0.84, 0.66, 0.28, 1)
  end
  pop:SetScript("OnHide", function()
    if hostFrame and hostFrame.pmPopup == pop then hostFrame.pmPopup = nil end
  end)
  registerSpecialFrame(popName)
  pop:Hide()
  pop.altsList = {}
  pop.page = 1

  local clickWatcher = CreateFrame("Frame", nil, UIParent)
  pcall(clickWatcher.RegisterEvent, clickWatcher, "GLOBAL_MOUSE_DOWN")
  clickWatcher:SetScript("OnEvent", function()
    if not pop:IsShown() then return end
    if pop:IsMouseOver() then return end
    if view.pickerAnchorRow and type(view.pickerAnchorRow.IsMouseOver) == "function" and view.pickerAnchorRow:IsMouseOver() then return end
    view:ClosePicker()
  end)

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
    editBg:SetBackdropColor(0.06, 0.05, 0.04, 1)
    editBg:SetBackdropBorderColor(0.58, 0.46, 0.25, 1)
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
      pop.customLbl:SetText("|cffffaa44" .. ns.L("pickerSelfWarn") .. "|r")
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
-- Shared Dual-Pane Settings Builder (100% DRY: Tab 3 & Standalone /pm)
------------------------------------------------------------------------

function Settings:BuildView(leftPane, rightPane, hostFrame)
  local view = {
    hostFrame = hostFrame,
    leftPane = leftPane,
    rightPane = rightPane,
    rows = {},
    profRows = {},
    picker = nil,
  }

  -- LEFT PANE: Collection & Safety (8 rows) + Interface & Language (4 rows) = 12 rows fitting cleanly in 351px
  local secCol = makeSection(leftPane, ns.L("setSecCollection"))
  secCol:SetHeight(14)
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

  local y = -16
  for _, d in ipairs(leftDefs) do
    local r = d.kind == "step"
      and makeStepperRow(leftPane, 24, d.key, d.step, d.fmt, d.canStep)
      or makeToggleRow(leftPane, 24, false, d.key, d.get, d.set)
    r:SetPoint("TOPLEFT", 0, y)
    r:SetPoint("TOPRIGHT", 0, y)
    y = y - 26
    view.rows[#view.rows + 1] = r
  end

  y = y - 3
  local secUI = makeSection(leftPane, ns.L("setSecAppearance"))
  secUI:SetHeight(14)
  secUI:SetPoint("TOPLEFT", 0, y)
  secUI:SetPoint("TOPRIGHT", 0, y)
  view.secUI = secUI
  y = y - 16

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
    { kind = "toggle", key = "setAlwaysShowHints",
      get = function() return ns.db and ns.db.alwaysShowHints == true end,
      set = function(v) ns.Set("alwaysShowHints", v) end },
    { kind = "toggle", key = "setPlaySound",
      get = function() return ns.db and ns.db.playSound ~= false end,
      set = function(v) ns.Set("playSound", v) end },
  }

  for _, d in ipairs(uiDefs) do
    local r = d.kind == "step"
      and makeStepperRow(leftPane, 24, d.key, d.step, d.fmt, d.canStep)
      or makeToggleRow(leftPane, 24, false, d.key, d.get, d.set)
    r:SetPoint("TOPLEFT", 0, y)
    r:SetPoint("TOPRIGHT", 0, y)
    y = y - 26
    view.rows[#view.rows + 1] = r
  end

  -- RIGHT PANE: Profession Mail Routing + Override Profession Mails (9 rows @ 25px, 27px step -> 64px footer room)
  local secProf = makeSection(rightPane, ns.L("secProfRouting"))
  secProf:SetHeight(14)
  secProf:SetPoint("TOPLEFT", 0, 0)
  secProf:SetPoint("TOPRIGHT", 0, 0)
  view.secProf = secProf

  local masterOvr = makeToggleRow(rightPane, 25, true, "optOverrideProfMails",
    function() return ns.db and ns.db.overrideProfessionMails == true end,
    function(v) ns.Set("overrideProfessionMails", v) end)
  masterOvr:SetPoint("TOPLEFT", 0, -17)
  masterOvr:SetPoint("TOPRIGHT", 0, -17)
  view.rows[#view.rows + 1] = masterOvr

  view.picker = buildOverridePicker(hostFrame, rightPane, view)

  local py = -46
  for _, prof in ipairs(ns.PROFESSIONS) do
    local row
    row = makeRowButton(rightPane, 25, false, function()
      view:OpenPicker(prof.key, row)
    end)
    row:SetPoint("TOPLEFT", 0, py)
    row:SetPoint("TOPRIGHT", 0, py)
    py = py - 27

    local ico = row:CreateTexture(nil, "ARTWORK")
    ico:SetSize(16, 16)
    ico:SetPoint("LEFT", 4, 0)
    ico:SetTexture(prof.icon)
    ico:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.ico = ico

    row.profText = setShadow(ns.Fonts:String(row, "OVERLAY", "HighlightSmall"))
    row.profText:SetPoint("LEFT", ico, "RIGHT", 4, 0)
    row.profText:SetWidth(94)
    row.profText:SetJustifyH("LEFT")
    row.profText:SetMaxLines(1)
    row.profText:SetWordWrap(false)
    row.profText:SetTextColor(unpack(COLOR.gold))

    local okV, valBox = pcall(CreateFrame, "Frame", nil, row, "BackdropTemplate")
    if not okV or type(valBox) ~= "table" then valBox = CreateFrame("Frame", nil, row) end
    valBox:SetPoint("LEFT", row.profText, "RIGHT", 3, 0)
    valBox:SetPoint("RIGHT", -4, 0)
    valBox:SetHeight(19)
    if type(valBox.SetBackdrop) == "function" then
      valBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
      valBox:SetBackdropColor(0.08, 0.06, 0.04, 1)
      valBox:SetBackdropBorderColor(0.45, 0.35, 0.20, 1)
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

  function view:UpdateInputHints()
    if self.hintText then
      if ns.Compat.ShouldShowGamepadHints() then
        self.hintText:SetText(ns.L("optOverrideProfHintPad", ns.Compat.KeyGlyph("PAD1", 15)))
      else
        self.hintText:SetText(ns.L("optOverrideProfHintMKB"))
      end
    end
  end

  function view:Refresh()
    self.secCol.label:SetText(ns.L("setSecCollection"))
    self.secUI.label:SetText(ns.L("setSecAppearance"))
    self.secProf.label:SetText(ns.L("secProfRouting"))
    self:UpdateInputHints()
    for _, r in ipairs(self.rows) do
      if r.pmRefresh then r.pmRefresh() end
    end
    local ovrEnabled = ns.db and ns.db.overrideProfessionMails == true
    for _, r in ipairs(self.profRows) do
      local prof = ns.PROFESSION_BY_KEY[r.pmProfKey]
      if prof then
        r.profText:SetText(ns.L(prof.labelKey))
        local route = ns.ResolveProfessionRecipient(prof.key)
        local rawOvr = ns.GetProfessionOverride(prof.key)
        if ovrEnabled and rawOvr then
          local hex = (route.selfOverride or (ns.IsSelfName and ns.IsSelfName(rawOvr)))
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
  end

  self.views[#self.views + 1] = view
  view:Refresh()
  return view
end

function Settings:IsResetArmed()
  return self.resetArmedUntil ~= nil and GetTime() < self.resetArmedUntil
end

function Settings:DisarmReset()
  self.resetArmedUntil = 0
end

function Settings:HandleResetClick()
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
      Settings:DisarmReset()
      Settings:RefreshStandaloneChrome()
      if ns.Panel and ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
    end)
  end
end

function Settings:ApplyStandaloneScale()
  local w = self.window
  if not w then return end
  local scale = math.max(0.75, math.min(1.35, (ns.db and ns.db.panelScale or 100) / 100))
  w:SetScale(scale)
  if type(w.SetClampRectInsets) == "function" then
    w:SetClampRectInsets(0, 0, 0, 0)
  end
end

function Settings:UpdateInputHints()
  for _, v in ipairs(self.views) do
    if v.UpdateInputHints then v:UpdateInputHints() end
  end
  if self.window and self.window:IsShown() then
    self:RefreshStandaloneChrome()
  end
end

function Settings:Refresh()
  for _, v in ipairs(self.views) do
    v:Refresh()
  end
  self:ApplyStandaloneScale()
  if self.window and self.window:IsShown() then
    self:RefreshStandaloneChrome()
  end
end

function Settings:Relocalize()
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

function Settings:RefreshStandaloneChrome()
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

function Settings:EnsureStandalone()
  if self.window then return self.window end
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
    strip:SetBackdropColor(0.08, 0.06, 0.04, 0.94)
    strip:SetBackdropBorderColor(0.36, 0.28, 0.18, 0.95)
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
    tray:SetBackdropColor(0.07, 0.05, 0.04, 0.94)
    tray:SetBackdropBorderColor(0.36, 0.28, 0.18, 0.95)
  end

  w.resetBtn = makeWoWButton(tray, 110, 22, ns.L("btnReset"), function()
    Settings:HandleResetClick()
  end)
  w.resetBtn:SetPoint("RIGHT", -5, 0)

  w.trayText = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  w.trayText:SetPoint("LEFT", 10, 0)
  w.trayText:SetPoint("RIGHT", w.resetBtn, "LEFT", -8, 0)
  w.trayText:SetJustifyH("LEFT")

  w.view = self:BuildView(leftInner, rightInner, w)

  -- Register in UISpecialFrames so Esc closes PadMailSettingsWindow cleanly even in combat
  -- without ever calling EnableKeyboard(true) or swallowing WASD / action keys.
  registerSpecialFrame("PadMailSettingsWindow")

  w:SetScript("OnShow", function()
    w.pmPadActive = true
    Settings:ApplyStandaloneScale()
    Settings:Refresh()
    if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
      ns.Gamepad:SyncBridge()
      local nodes = ns.Gamepad:CollectNodes(w)
      if nodes[1] then ns.Gamepad:SelectNode(w, nodes[1]) end
    end
  end)
  w:SetScript("OnHide", function()
    w.pmPadActive = false
    Settings:DisarmReset()
    if w.view then w.view:ClosePicker() end
    ns.Gamepad:SyncBridge()
  end)

  ns.Gamepad:Attach(w, function(_, key)
    if key == "PAD2" then
      if w.pmPopup and w.view then w.view:ClosePicker() else w:Hide() end
      return true
    end
    return ns.Gamepad:Navigate(w, key)
  end)

  w:Hide()
  self.window = w
  self:ApplyStandaloneScale()
  return w
end

function Settings:Open()
  if ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then
    ns.Panel:SelectTab("settings")
    return
  end
  local w = self:EnsureStandalone()
  w:Show()
end

function Settings:Toggle()
  if ns.mailOpen and ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() then
    ns.Panel:SelectTab(ns.Panel.activeTab == "settings" and "inbox" or "settings")
    return
  end
  local w = self:EnsureStandalone()
  if w:IsShown() then w:Hide() else w:Show() end
end

function Settings:OnCombatChanged(inCombat)
  if not inCombat then return end
  local focus = type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() or nil
  for _, v in ipairs(self.views or {}) do
    if v and v.picker then
      if focus and v.picker.customEdit and focus == v.picker.customEdit then
        if type(focus.ClearFocus) == "function" then pcall(focus.ClearFocus, focus) end
      end
      if v.picker:IsShown() and type(v.ClosePicker) == "function" then
        v:ClosePicker()
      end
    end
  end
end

------------------------------------------------------------------------
-- Blizzard Options > AddOns Launcher
------------------------------------------------------------------------

function Settings:RegisterOptionsLauncher()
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
    Settings:Open()
  end)
  openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
  self.optionsOpenBtn = openBtn

  if type(Settings) == "table" and _G.Settings and type(_G.Settings.RegisterCanvasLayoutCategory) == "function" then
    local okCat, cat = pcall(_G.Settings.RegisterCanvasLayoutCategory, panel, panel.name)
    if okCat and cat and type(_G.Settings.RegisterAddOnCategory) == "function" then
      pcall(_G.Settings.RegisterAddOnCategory, cat)
    end
  elseif type(InterfaceOptions_AddCategory) == "function" then
    pcall(InterfaceOptions_AddCategory, panel)
  end
end
