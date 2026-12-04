-- PadMail: Unified native WoW-styled Mailbox window replacing Blizzard's MailFrame (taint-free).
-- Single focus on gamepad & mouse: dual-pane Inbox (Incoming Mail list + inline Reader | Quick Collect)
-- and dual-pane Send Mail (Compose + 12 live Attachment slots | Alts, Quick Attach & Quick Gold).
local _, ns = ...

local Panel = {
  frame = nil,
  activeTab = "inbox", -- "inbox" | "send"
  inboxPageNum = 1,
  cleanArmedUntil = 0,
  sendFeedback = nil,
  hoverTip = nil,
  showingBlizzard = false,
  blizzardSuppressed = false,
  mailHooksDone = false,
}
ns.Panel = Panel

local WHITE = "Interface\\Buttons\\WHITE8X8"
local WIN_WIDTH = 714
local WIN_HEIGHT = 474
local RIGHT_PANE_W = 276
local MAILS_PER_PAGE = 5

local COLOR = {
  gold    = { 1.00, 0.85, 0.30, 1.00 },
  cream   = { 0.96, 0.92, 0.84, 1.00 },
  muted   = { 0.68, 0.63, 0.54, 1.00 },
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
  ink     = { 0.24, 0.14, 0.04, 1.00 },
  inkRule = { 0.30, 0.19, 0.08, 0.55 },
}

local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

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
  btn:HookScript("OnEnter", function(self)
    if self.pmTip then
      Panel.hoverTip = self.pmTip
      Panel:UpdateTrayText()
    end
  end)
  btn:HookScript("OnLeave", function(self)
    if Panel.hoverTip == self.pmTip then
      Panel.hoverTip = nil
      Panel:UpdateTrayText()
    end
  end)
  return btn
end

local function makeParchmentPane(parent)
  local okTpl, pane = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okTpl or type(pane) ~= "table" then pane = CreateFrame("Frame", nil, parent) end
  if type(pane.SetBackdrop) == "function" then
    pane:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
    pane:SetBackdropBorderColor(0.30, 0.22, 0.12, 1)
  end
  local bg = pane:CreateTexture(nil, "BACKGROUND", nil, 1)
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  local okAtlas = type(bg.SetAtlas) == "function" and pcall(bg.SetAtlas, bg, "QuestBG-Parchment")
  if not okAtlas then
    bg:SetTexture("Interface\\QuestFrame\\QuestBG")
    bg:SetTexCoord(0.02, 0.62, 0.02, 0.72)
  end
  bg:SetVertexColor(0.95, 0.90, 0.78, 1.0)
  pane.parchment = bg
  return pane
end

local function makeSection(parent, text)
  local row = CreateFrame("Frame", nil, parent)
  row:SetHeight(16)
  row.label = ns.Fonts:String(row, "OVERLAY", "NormalSmall")
  row.label:SetPoint("LEFT", 0, 0)
  row.label:SetText(text)
  row.label:SetTextColor(unpack(COLOR.ink))
  if type(row.label.SetShadowOffset) == "function" then
    row.label:SetShadowOffset(0, -1)
    row.label:SetShadowColor(1, 0.92, 0.72, 0.35)
  end
  row.rule = row:CreateTexture(nil, "ARTWORK")
  row.rule:SetColorTexture(unpack(COLOR.inkRule))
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
      box:SetBackdropColor(0.95, 0.90, 0.76, 0.42)
      box:SetBackdropBorderColor(0.32, 0.21, 0.09, 0.72)
    else
      box:SetBackdropColor(0.09, 0.07, 0.05, 0.96)
      box:SetBackdropBorderColor(0.42, 0.32, 0.18, 1)
    end
  end

  local edit = CreateFrame("EditBox", nil, box)
  edit:SetPoint("TOPLEFT", 7, multiLine and -6 or -2)
  edit:SetPoint("BOTTOMRIGHT", -7, multiLine and 6 or 2)
  edit:SetAutoFocus(false)
  if multiLine then
    edit:SetMultiLine(true)
    edit:SetMaxLetters(500)
    edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
    edit:SetTextColor(0.16, 0.09, 0.03)
  else
    edit:SetMaxLetters(64)
    edit:SetFontObject(ns.Fonts.object.HighlightSmall or GameFontHighlightSmall)
    edit:SetTextColor(0.96, 0.92, 0.84)
  end
  edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  if not multiLine then
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  end
  edit:SetScript("OnEditFocusGained", function()
    if type(box.SetBackdropBorderColor) == "function" then
      box:SetBackdropBorderColor(1, 0.85, 0.30, 1)
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  edit:SetScript("OnEditFocusLost", function()
    if type(box.SetBackdropBorderColor) == "function" then
      if multiLine then box:SetBackdropBorderColor(0.32, 0.21, 0.09, 0.72)
      else box:SetBackdropBorderColor(0.42, 0.32, 0.18, 1) end
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then ns.Gamepad:SyncBridge() end
  end)
  box.edit = edit
  return box, edit
end

local function makeSlotFrame(parent, size)
  local okS, slot = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
  if not okS or type(slot) ~= "table" then slot = CreateFrame("Frame", nil, parent) end
  slot:SetSize(size, size)
  if type(slot.SetBackdrop) == "function" then
    slot:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    slot:SetBackdropColor(unpack(COLOR.slotBg))
    slot:SetBackdropBorderColor(unpack(COLOR.slotBd))
  end
  slot.icon = slot:CreateTexture(nil, "ARTWORK")
  slot.icon:SetPoint("TOPLEFT", 2, -2)
  slot.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  slot.count = setShadow(ns.Fonts:String(slot, "OVERLAY", "HighlightSmall"))
  slot.count:SetPoint("BOTTOMRIGHT", -2, 1)
  return slot
end

local function makeSolidRow(parent, height, slotSize, iconPath, shortcutKey, onClick)
  local okTpl, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okTpl or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetHeight(height)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    btn:SetBackdropColor(unpack(COLOR.rowBg))
    btn:SetBackdropBorderColor(unpack(COLOR.rowBd))
  end

  local slot = makeSlotFrame(btn, slotSize)
  slot:SetPoint("LEFT", 7, 0)
  if iconPath then slot.icon:SetTexture(iconPath) end
  btn.slot = slot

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
  btn.title:SetTextColor(1, 0.88, 0.42)

  btn.sub = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.sub:SetPoint("BOTTOMLEFT", slot, "BOTTOMRIGHT", 9, 1)
  btn.sub:SetPoint("RIGHT", btn.botRight, "LEFT", -6, 0)
  btn.sub:SetJustifyH("LEFT")
  btn.sub:SetTextColor(unpack(COLOR.cream))

  btn.pmHideFocusGlyph = true
  btn.pmShowArrow = true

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
        local ok = pcall(GameTooltip.SetInboxItem, GameTooltip, self.pmMailIndex, 1)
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
  end
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn.nameText = setShadow(ns.Fonts:String(btn, "OVERLAY", "HighlightSmall"))
  btn.nameText:SetPoint("LEFT", 9, 0)
  btn.nameText:SetJustifyH("LEFT")
  btn.tag = setShadow(ns.Fonts:String(btn, "OVERLAY", "DisableSmall"))
  btn.tag:SetPoint("RIGHT", -9, 0)
  btn.nameText:SetPoint("RIGHT", btn.tag, "LEFT", -6, 0)
  btn.pmHideFocusGlyph = true
  btn.pmShowArrow = true

  btn:SetScript("OnEnter", function(self)
    if not self.pmContactName then return end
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
    if not self.pmContactName then return end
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
  return btn
end

local function makeBottomTab(parent, text, width, onClick)
  local okTpl, btn = pcall(CreateFrame, "Button", nil, parent, "BackdropTemplate")
  if not okTpl or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(width, 28)
  if type(btn.SetBackdrop) == "function" then
    btn:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  end
  btn.label = setShadow(ns.Fonts:String(btn, "OVERLAY", "Normal"))
  btn.label:SetPoint("CENTER", 0, 0)
  btn.label:SetText(text or "")
  btn.pmPadFocus = false
  btn:SetScript("OnClick", onClick)
  return btn
end

------------------------------------------------------------------------
-- Taint-free Blizzard MailFrame suppression & restoration
------------------------------------------------------------------------

local returnToPadMailBtn

local function showReturnButton(shown)
  if not shown then
    if returnToPadMailBtn then returnToPadMailBtn:Hide() end
    return
  end
  if not returnToPadMailBtn and _G.MailFrame then
    returnToPadMailBtn = makeWoWButton(UIParent, 94, 24, "PadMail", function()
      Panel.showingBlizzard = false
      showReturnButton(false)
      Panel:ShowForMailbox()
    end)
    returnToPadMailBtn:SetFrameStrata("DIALOG")
    returnToPadMailBtn:SetPoint("BOTTOMRIGHT", _G.MailFrame, "TOPRIGHT", 0, 4)
  end
  if returnToPadMailBtn then returnToPadMailBtn:Show() end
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

function Panel:SuppressBlizzardMail(suppress)
  local mail = _G.MailFrame
  local openMail = _G.OpenMailFrame
  if suppress then
    self.blizzardSuppressed = true
    if type(mail) == "table" then
      mail:SetAlpha(0)
      if not ns.Compat.InCombat() and type(mail.EnableMouse) == "function" then
        pcall(mail.EnableMouse, mail, false)
      end
    end
    if type(openMail) == "table" then
      openMail:SetAlpha(0)
      if not ns.Compat.InCombat() and type(openMail.EnableMouse) == "function" then
        pcall(openMail.EnableMouse, openMail, false)
      end
    end
    hideMailFrameTooltip()
  elseif self.blizzardSuppressed then
    self.blizzardSuppressed = false
    if type(mail) == "table" then
      mail:SetAlpha(1)
      if not ns.Compat.InCombat() and type(mail.EnableMouse) == "function" then
        pcall(mail.EnableMouse, mail, true)
      end
    end
    if type(openMail) == "table" then
      openMail:SetAlpha(1)
      if not ns.Compat.InCombat() and type(openMail.EnableMouse) == "function" then
        pcall(openMail.EnableMouse, openMail, true)
      end
    end
  end
end

function Panel:SwitchToBlizzardUI()
  self.showingBlizzard = true
  self:Hide()
  self:SuppressBlizzardMail(false)
  if ns.mailOpen then showReturnButton(true) end
end

function Panel:CloseMailbox()
  if type(CloseMail) == "function" then pcall(CloseMail) end
  self:OnMailClosed()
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
  local p = ns.db and ns.db.panelPos
  if type(p) == "table" and VALID_POINTS[p.point] and type(p.x) == "number" and type(p.y) == "number" then
    f:SetPoint(p.point, UIParent, VALID_POINTS[p.relPoint] and p.relPoint or p.point, p.x, p.y)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 36)
  end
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

function Panel:OnReaderToggled(open)
  if self.inboxListBox then self.inboxListBox:SetShown(not open) end
  if self.frame then
    ns.Gamepad:ClearSelection()
    local nodes = ns.Gamepad:CollectNodes(self.frame)
    if nodes[1] then ns.Gamepad:SelectNode(self.frame, nodes[1]) end
  end
  self:UpdatePromptBar()
end

function Panel:OpenComposeWith(recipient, subject)
  self:SelectTab("send")
  if self.sendUI and self.sendUI.toEdit then
    self.sendUI.toEdit:SetText(recipient or "")
  end
  if self.sendUI and self.sendUI.subjEdit then
    self.sendUI.subjEdit:SetText(subject or "")
  end
  self.sendFeedback = ns.L("sendRecipientSet", recipient or "")
  self:UpdateTrayText()
end

function Panel:SubmitSendMail()
  if not self.sendUI then return end
  local target = self.sendUI.toEdit:GetText()
  local subj = self.sendUI.subjEdit:GetText()
  local body = self.sendUI.bodyEdit:GetText()
  local ok, msg = ns.Send:Submit(target, subj, body)
  self.sendFeedback = msg
  self:UpdateTrayText()
  return ok
end

function Panel:OnSendSuccess()
  if self.sendUI then
    self.sendUI.subjEdit:SetText("")
    self.sendUI.bodyEdit:SetText("")
  end
  self.sendFeedback = ns.L("sendSentOk")
  self:Refresh()
end

function Panel:HandleCleanClick()
  if ns.Engine:IsRunning() and ns.Engine.mode == "clean" then
    ns.Engine:Stop(true)
    return
  end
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
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    C_Timer.After(4.1, function()
      if Panel.cleanArmedUntil > 0 and GetTime() >= Panel.cleanArmedUntil then
        Panel.cleanArmedUntil = 0
        Panel:Refresh()
      end
    end)
  end
end

function Panel:SelectTab(tab)
  if tab ~= "inbox" and tab ~= "send" then tab = "inbox" end
  self.activeTab = tab
  self.cleanArmedUntil = 0
  if tab ~= "inbox" and ns.Reader and ns.Reader:IsOpen() then
    ns.Reader:Close()
  end
  ns.Send:SyncHiddenSendFrame(tab == "send")
  if self.inboxLeft then self.inboxLeft:SetShown(tab == "inbox") end
  if self.inboxRight then self.inboxRight:SetShown(tab == "inbox") end
  if self.sendLeft then self.sendLeft:SetShown(tab == "send") end
  if self.sendRight then self.sendRight:SetShown(tab == "send") end
  if self.frame then
    ns.Gamepad:ClearSelection()
    if ns.Compat.IsGamepadMode() then
      local nodes = ns.Gamepad:CollectNodes(self.frame)
      if nodes[1] then ns.Gamepad:SelectNode(self.frame, nodes[1]) end
    end
  end
  self:LayoutPanes()
  self:Refresh()
end

------------------------------------------------------------------------
-- Direct Gamepad Input Handler (Single Focus — Zero Switching!)
------------------------------------------------------------------------

function Panel:OnPadButton(key)
  if key == "PAD2" then
    if ns.Engine:IsRunning() then
      ns.Engine:Stop(true)
    elseif self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen() then
      ns.Reader:Close()
    else
      self:CloseMailbox()
    end
    return true
  elseif key == "PADLSHOULDER" or key == "PADRSHOULDER" then
    self:SelectTab(self.activeTab == "inbox" and "send" or "inbox")
    ns.Compat.PlaySound("click")
    return true
  elseif key == "PADLTRIGGER" then
    if self.activeTab == "inbox" and not (ns.Reader and ns.Reader:IsOpen()) then
      self:PageStep(-1)
      return true
    end
  elseif key == "PADRTRIGGER" then
    if self.activeTab == "inbox" and not (ns.Reader and ns.Reader:IsOpen()) then
      self:PageStep(1)
      return true
    end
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
      self:SubmitSendMail()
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
      if sel and sel.pmContactName then
        ns.ToggleFavoriteRecipient(sel.pmContactName)
        ns.Compat.PlaySound("click")
        return true
      end
    end
  end
  return ns.Gamepad:Navigate(self.frame, key)
end

------------------------------------------------------------------------
-- Pane Builders
------------------------------------------------------------------------

local function buildInboxPanes(leftPane, rightPane)
  -- LEFT: Incoming Mail List + Pager (swaps with inline Reader when a mail is opened)
  local listBox = CreateFrame("Frame", nil, leftPane)
  listBox:SetAllPoints(leftPane)
  Panel.inboxListBox = listBox

  listBox.head = makeSection(listBox, ns.L("secIncoming"))
  listBox.head:SetPoint("TOPLEFT", 0, 0)
  listBox.head:SetPoint("TOPRIGHT", 0, 0)

  listBox.rows = {}
  for i = 1, MAILS_PER_PAGE do
    local row = makeSolidRow(listBox, 52, 36, "Interface\\Icons\\INV_Letter_15", nil, function(selfBtn)
      if selfBtn.pmMailIndex then
        ns.Reader:Open(selfBtn.pmMailIndex)
        ns.Compat.PlaySound("click")
      end
    end)
    listBox.rows[i] = row
  end

  local pager = CreateFrame("Frame", nil, listBox)
  pager:SetHeight(24)
  pager:SetPoint("BOTTOMLEFT", 0, 0)
  pager:SetPoint("BOTTOMRIGHT", 0, 0)
  pager.prevBtn = makeWoWButton(pager, 78, 22, ns.L("btnPrev"), function() Panel:PageStep(-1) end)
  pager.prevBtn:SetPoint("LEFT", 0, 0)
  pager.nextBtn = makeWoWButton(pager, 78, 22, ns.L("btnNext"), function() Panel:PageStep(1) end)
  pager.nextBtn:SetPoint("RIGHT", 0, 0)
  pager.label = ns.Fonts:String(pager, "OVERLAY", "NormalSmall")
  pager.label:SetPoint("CENTER", 0, 0)
  pager.label:SetTextColor(unpack(COLOR.ink))
  listBox.pager = pager

  -- Inline Mail Reader inside the exact same Left Pane
  ns.Reader:Create(leftPane)

  -- RIGHT: Quick Collect 5 Solid Action Rows
  rightPane.head = makeSection(rightPane, ns.L("secQuickCollect"))
  rightPane.head:SetPoint("TOPLEFT", 0, 0)
  rightPane.head:SetPoint("TOPRIGHT", 0, 0)

  rightPane.tiles = {}
  local defs = {
    { key = "all",      icon = "Interface\\Icons\\INV_Misc_Bag_08",         shortcut = "PAD3", fn = function() ns.Engine:Start("all") end },
    { key = "money",    icon = "Interface\\Icons\\INV_Misc_Coin_02",        shortcut = "PAD4", fn = function() ns.Engine:Start("money") end },
    { key = "expiring", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", shortcut = nil,    fn = function() ns.Engine:Start("expiring") end },
    { key = "ah",       icon = "Interface\\Icons\\INV_Hammer_04",           shortcut = nil,    fn = function() ns.Engine:Start("ah") end },
    { key = "clean",    icon = "Interface\\Icons\\INV_Misc_Note_01",        shortcut = nil,    fn = function() Panel:HandleCleanClick() end },
  }
  for _, d in ipairs(defs) do
    local t = makeSolidRow(rightPane, 56, 36, d.icon, d.shortcut, d.fn)
    t.pmKey = d.key
    rightPane.tiles[d.key] = t
    rightPane.tiles[#rightPane.tiles + 1] = t
  end
end

local function buildSendPanes(leftPane, rightPane)
  -- LEFT: Compose (To:, Subject:, Message:, 12 live Attachment slots, Gold/C.O.D. + Send Mail button)
  local ui = {}
  Panel.sendUI = ui

  local toLbl = ns.Fonts:String(leftPane, "OVERLAY", "NormalSmall")
  toLbl:SetPoint("TOPLEFT", 2, -6)
  toLbl:SetWidth(52)
  toLbl:SetJustifyH("RIGHT")
  toLbl:SetTextColor(unpack(COLOR.ink))
  ui.toLbl = toLbl

  local postageText = ns.Fonts:String(leftPane, "OVERLAY", "NormalSmall")
  postageText:SetPoint("TOPRIGHT", -2, -6)
  postageText:SetTextColor(unpack(COLOR.ink))
  ui.postageText = postageText

  local toBox, toEdit = makeEditBox(leftPane, 24, false)
  toBox:SetPoint("TOPLEFT", toLbl, "TOPRIGHT", 6, 4)
  toBox:SetPoint("RIGHT", postageText, "LEFT", -8, 0)
  ui.toEdit = toEdit

  local subjLbl = ns.Fonts:String(leftPane, "OVERLAY", "NormalSmall")
  subjLbl:SetPoint("TOPLEFT", 2, -35)
  subjLbl:SetWidth(52)
  subjLbl:SetJustifyH("RIGHT")
  subjLbl:SetTextColor(unpack(COLOR.ink))
  ui.subjLbl = subjLbl

  local subjBox, subjEdit = makeEditBox(leftPane, 24, false)
  subjBox:SetPoint("TOPLEFT", subjLbl, "TOPRIGHT", 6, 4)
  subjBox:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", 0, -31)
  ui.subjEdit = subjEdit

  local bodyBox, bodyEdit = makeEditBox(leftPane, 76, true)
  bodyBox:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 0, -60)
  bodyBox:SetPoint("TOPRIGHT", leftPane, "TOPRIGHT", 0, -60)
  ui.bodyEdit = bodyEdit

  ui.attHead = makeSection(leftPane, ns.L("secAttachments"))
  ui.attHead:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 0, -7)
  ui.attHead:SetPoint("TOPRIGHT", bodyBox, "BOTTOMRIGHT", 0, -7)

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
    s.count = setShadow(ns.Fonts:String(s, "OVERLAY", "HighlightSmall"))
    s.count:SetPoint("BOTTOMRIGHT", -3, 2)
    s.pmHideFocusGlyph = true
    s.pmSendSlot = i
    s:SetScript("OnClick", function(selfBtn)
      ns.Send:ClickSlot(selfBtn.pmSendSlot)
      Panel:Refresh()
    end)
    s:SetScript("OnEnter", function(selfBtn)
      if GameTooltip and ns.Send:GetAttachment(selfBtn.pmSendSlot) then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetSendMailItem, GameTooltip, selfBtn.pmSendSlot)
        GameTooltip:Show()
      end
    end)
    s:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    ui.attSlots[i] = s
  end

  -- Bottom Send Footer Bar (Gold/COD readout + Mode toggle + Send Mail button)
  local okFoot, foot = pcall(CreateFrame, "Frame", nil, leftPane, "BackdropTemplate")
  if not okFoot or type(foot) ~= "table" then foot = CreateFrame("Frame", nil, leftPane) end
  foot:SetHeight(32)
  foot:SetPoint("BOTTOMLEFT", 0, 0)
  foot:SetPoint("BOTTOMRIGHT", 0, 0)
  if type(foot.SetBackdrop) == "function" then
    foot:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    foot:SetBackdropColor(0.10, 0.08, 0.06, 0.96)
    foot:SetBackdropBorderColor(0.42, 0.32, 0.18, 1)
  end

  ui.sendBtn = makeWoWButton(foot, 108, 24, ns.L("sendSubmit"), function() Panel:SubmitSendMail() end)
  ui.sendBtn:SetPoint("RIGHT", -5, 0)

  ui.modeBtn = makeWoWButton(foot, 92, 24, ns.L("sendModeGold"), function()
    ns.Send:ToggleCODMode()
    Panel:Refresh()
  end)
  ui.modeBtn:SetPoint("RIGHT", ui.sendBtn, "LEFT", -5, 0)

  ui.goldDisplay = setShadow(ns.Fonts:String(foot, "OVERLAY", "HighlightSmall"))
  ui.goldDisplay:SetPoint("LEFT", 8, 0)
  ui.goldDisplay:SetPoint("RIGHT", ui.modeBtn, "LEFT", -6, 0)
  ui.goldDisplay:SetJustifyH("LEFT")

  -- RIGHT: Alts & Contacts + Quick Attach + Quick Gold
  rightPane.altsHead = makeSection(rightPane, ns.L("sendAltsHeader"))
  rightPane.altsHead:SetPoint("TOPLEFT", 0, 0)
  rightPane.altsHead:SetPoint("TOPRIGHT", 0, 0)

  rightPane.contactButtons = {}
  for i = 1, 5 do
    rightPane.contactButtons[i] = makeAltRow(rightPane, function(selfBtn, mouseBtn)
      if not selfBtn.pmContactName then return end
      if mouseBtn == "RightButton" then
        ns.ToggleFavoriteRecipient(selfBtn.pmContactName)
        ns.Compat.PlaySound("click")
      else
        ui.toEdit:SetText(selfBtn.pmContactName)
        ns.Compat.PlaySound("click")
        Panel.sendFeedback = ns.L("sendRecipientSet", selfBtn.pmContactName)
        Panel:UpdateTrayText()
      end
    end)
  end

  rightPane.emptyText = setShadow(ns.Fonts:String(rightPane, "OVERLAY", "HighlightSmall"))
  rightPane.emptyText:SetJustifyH("CENTER")
  rightPane.emptyText:SetWordWrap(true)
  rightPane.emptyText:Hide()

  rightPane.goldHead = makeSection(rightPane, ns.L("sendGoldHeader"))
  rightPane.goldBtns = {}
  local coinG = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:0:0|t"
  local goldDefs = {
    { label = "+1" .. coinG,  delta = 1 },
    { label = "+10" .. coinG, delta = 10 },
    { label = "+50" .. coinG, delta = 50 },
    { label = "0" .. coinG,   delta = 0 },
  }
  for i, d in ipairs(goldDefs) do
    rightPane.goldBtns[i] = makeWoWButton(rightPane, 60, 24, d.label, function()
      ns.Send:AddGold(d.delta)
      Panel:Refresh()
    end)
  end

  rightPane.attachHead = makeSection(rightPane, ns.L("sendAttachHeader"))
  local attachDefs = {
    { labelKey = "sendAttachTrade",  tipKey = "sendAttachTradeTip",
      fn = function()
        local _, m = ns.Send:AttachCategory("trade")
        if ui.subjEdit:GetText() == "" then
          local first = ns.Send:FirstAttachmentName()
          if first then ui.subjEdit:SetText(first) end
        end
        Panel.sendFeedback = m
        Panel:Refresh()
      end },
    { labelKey = "sendAttachBoE",    tipKey = "sendAttachBoETip",
      fn = function()
        local _, m = ns.Send:AttachCategory("boe")
        if ui.subjEdit:GetText() == "" then
          local first = ns.Send:FirstAttachmentName()
          if first then ui.subjEdit:SetText(first) end
        end
        Panel.sendFeedback = m
        Panel:Refresh()
      end },
    { labelKey = "sendAttachConsum", tipKey = "sendAttachConsumTip",
      fn = function()
        local _, m = ns.Send:AttachCategory("consumable")
        if ui.subjEdit:GetText() == "" then
          local first = ns.Send:FirstAttachmentName()
          if first then ui.subjEdit:SetText(first) end
        end
        Panel.sendFeedback = m
        Panel:Refresh()
      end },
    { labelKey = "sendAttachClear",  tipKey = "sendAttachClearTip",
      fn = function()
        ns.Send:ClearAttachments()
        Panel.sendFeedback = ns.L("sendClearedMsg")
        Panel:Refresh()
      end },
  }
  rightPane.attachBtns = {}
  for i, d in ipairs(attachDefs) do
    local b = makeWoWButton(rightPane, 126, 26, ns.L(d.labelKey), d.fn)
    b.pmLabelKey = d.labelKey
    b.pmTipKey = d.tipKey
    rightPane.attachBtns[i] = b
  end
end

function Panel:LayoutPanes()
  if not self.inboxLeft then return end

  -- 1. Inbox Left: 5 evenly spaced mail rows above the 24px pager
  local lw = tonumber(self.inboxLeft:GetWidth()) or 396
  local lh = tonumber(self.inboxLeft:GetHeight()) or 346
  local listAvail = math.max(200, lh - 18 - 30)
  local mGap = 5
  local mRowH = math.max(44, math.floor((listAvail - mGap * (MAILS_PER_PAGE - 1)) / MAILS_PER_PAGE))
  for i = 1, MAILS_PER_PAGE do
    local r = self.inboxListBox.rows[i]
    r:ClearAllPoints()
    r:SetHeight(mRowH)
    r:SetPoint("TOPLEFT", self.inboxListBox.head, "BOTTOMLEFT", 0, -(4 + (i - 1) * (mRowH + mGap)))
    r:SetPoint("TOPRIGHT", self.inboxListBox.head, "BOTTOMRIGHT", 0, -(4 + (i - 1) * (mRowH + mGap)))
  end

  -- 2. Inbox Right: 5 evenly spaced Quick Collect rows filling full column height
  local rh = tonumber(self.inboxRight:GetHeight()) or 346
  local actAvail = math.max(220, rh - 20)
  local aGap = 5
  local aRowH = math.max(48, math.floor((actAvail - aGap * 4) / 5))
  for i = 1, #self.inboxRight.tiles do
    local t = self.inboxRight.tiles[i]
    t:ClearAllPoints()
    t:SetHeight(aRowH)
    t:SetPoint("TOPLEFT", self.inboxRight.head, "BOTTOMLEFT", 0, -(4 + (i - 1) * (aRowH + aGap)))
    t:SetPoint("TOPRIGHT", self.inboxRight.head, "BOTTOMRIGHT", 0, -(4 + (i - 1) * (aRowH + aGap)))
  end

  -- 3. Send Left: 6x2 PERFECTLY SQUARE (1:1) Attachment slots evenly centered across lw
  local ui = self.sendUI
  if ui and ui.attSlots then
    local availH = math.max(96, lh - 160 - 44)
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

  -- 4. Send Right: symmetrical Quick Gold, Quick Attach, and 5 Alt slots
  local rw = tonumber(self.sendRight:GetWidth()) or (RIGHT_PANE_W - 14)
  local sr = self.sendRight
  local gGap = 5
  local qW = math.floor((rw - gGap * 3) / 4)
  local qRem = rw - (qW * 4 + gGap * 3)
  for i, b in ipairs(sr.goldBtns) do
    b:ClearAllPoints()
    b:SetSize(qW + (i == 4 and qRem or 0), 24)
    b:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", (i - 1) * (qW + gGap), 0)
  end
  sr.goldHead:ClearAllPoints()
  sr.goldHead:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", 0, 29)
  sr.goldHead:SetPoint("BOTTOMRIGHT", sr, "BOTTOMRIGHT", 0, 29)

  local aGapX, aGapY = 6, 5
  local hW = math.floor((rw - aGapX) / 2)
  local hRem = rw - (hW * 2 + aGapX)
  local attBaseY = 51
  for i, b in ipairs(sr.attachBtns) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    b:ClearAllPoints()
    b:SetSize(hW + (col == 1 and hRem or 0), 26)
    b:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", col * (hW + aGapX), attBaseY + (1 - row) * (26 + aGapY))
  end
  sr.attachHead:ClearAllPoints()
  sr.attachHead:SetPoint("BOTTOMLEFT", sr, "BOTTOMLEFT", 0, attBaseY + 52 + aGapY + 5)
  sr.attachHead:SetPoint("BOTTOMRIGHT", sr, "BOTTOMRIGHT", 0, attBaseY + 52 + aGapY + 5)

  local availAlt = math.max(120, rh - (attBaseY + 52 + aGapY + 30) - 20)
  local altGap = 4
  local altH = math.max(22, math.min(30, math.floor((availAlt - altGap * 4) / 5)))
  for i = 1, 5 do
    local r = sr.contactButtons[i]
    r:ClearAllPoints()
    r:SetHeight(altH)
    r:SetPoint("TOPLEFT", sr.altsHead, "BOTTOMLEFT", 0, -(4 + (i - 1) * (altH + altGap)))
    r:SetPoint("TOPRIGHT", sr.altsHead, "BOTTOMRIGHT", 0, -(4 + (i - 1) * (altH + altGap)))
  end
  sr.emptyText:ClearAllPoints()
  sr.emptyText:SetPoint("TOPLEFT", sr.altsHead, "BOTTOMLEFT", 8, -16)
  sr.emptyText:SetPoint("TOPRIGHT", sr.altsHead, "BOTTOMRIGHT", -8, -16)
end

------------------------------------------------------------------------
-- Window Construction
------------------------------------------------------------------------

function Panel:Create()
  if self.frame then return self.frame end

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
  else
    if type(ButtonFrameTemplate_ShowPortrait) == "function" then pcall(ButtonFrameTemplate_ShowPortrait, f) end
    if type(ButtonFrameTemplate_HideButtonBar) == "function" then pcall(ButtonFrameTemplate_HideButtonBar, f) end
    if type(f.Inset) == "table" then f.Inset:Hide() end
    local portrait = (type(f.PortraitContainer) == "table" and f.PortraitContainer.portrait) or f.portrait
    if type(portrait) == "table" then
      if type(SetPortraitToTexture) == "function" then
        pcall(SetPortraitToTexture, portrait, "Interface\\MailFrame\\Mail-Icon")
      elseif type(portrait.SetTexture) == "function" then
        portrait:SetTexture("Interface\\MailFrame\\Mail-Icon")
      end
    end
    if type(f.CloseButton) == "table" then
      f.CloseButton.pmSkipPad = true
      f.CloseButton:SetScript("OnClick", function() Panel:CloseMailbox() end)
    end
  end

  f:SetSize(WIN_WIDTH, WIN_HEIGHT)
  f:SetFrameStrata("DIALOG")
  f:SetFrameLevel(45)
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(selfFrame)
    if type(selfFrame.StopMovingOrSizing) == "function" then selfFrame:StopMovingOrSizing() end
    Panel:SavePosition()
  end)
  f:Hide()
  self.frame = f

  -- Subtle golden active border in Gamepad Mode
  local okGlow, glow = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okGlow or type(glow) ~= "table" then glow = CreateFrame("Frame", nil, f) end
  glow:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
  glow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
  glow:SetFrameLevel((f:GetFrameLevel() or 45) + 12)
  glow:EnableMouse(false)
  if type(glow.SetBackdrop) == "function" then
    glow:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
    glow:SetBackdropBorderColor(0.95, 0.78, 0.28, 0.90)
  end
  self.focusGlow = glow

  -- Top single-line dark-leather summary strip
  local okSum, sumBar = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okSum or type(sumBar) ~= "table" then sumBar = CreateFrame("Frame", nil, f) end
  sumBar:SetPoint("TOPLEFT", f, "TOPLEFT", 58, -29)
  sumBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -29)
  sumBar:SetHeight(30)
  if type(sumBar.SetBackdrop) == "function" then
    sumBar:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    sumBar:SetBackdropColor(0.07, 0.05, 0.04, 0.94)
    sumBar:SetBackdropBorderColor(0.36, 0.28, 0.18, 0.95)
  end
  sumBar.left = setShadow(ns.Fonts:String(sumBar, "OVERLAY", "HighlightSmall"))
  sumBar.left:SetPoint("LEFT", 10, 0)
  sumBar.right = setShadow(ns.Fonts:String(sumBar, "OVERLAY", "HighlightSmall"))
  sumBar.right:SetPoint("RIGHT", -10, 0)
  self.sumBar = sumBar

  -- Two warm parchment panes side-by-side
  local leftOuter = makeParchmentPane(f)
  leftOuter:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -65)
  leftOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(10 + RIGHT_PANE_W + 10), 44)
  self.leftOuter = leftOuter

  local rightOuter = makeParchmentPane(f)
  rightOuter:SetPoint("TOPLEFT", leftOuter, "TOPRIGHT", 10, 0)
  rightOuter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 44)
  self.rightOuter = rightOuter

  local inboxLeft = CreateFrame("Frame", nil, leftOuter)
  inboxLeft:SetPoint("TOPLEFT", 7, -7)
  inboxLeft:SetPoint("BOTTOMRIGHT", -7, 7)
  self.inboxLeft = inboxLeft

  local inboxRight = CreateFrame("Frame", nil, rightOuter)
  inboxRight:SetPoint("TOPLEFT", 7, -7)
  inboxRight:SetPoint("BOTTOMRIGHT", -7, 7)
  self.inboxRight = inboxRight

  local sendLeft = CreateFrame("Frame", nil, leftOuter)
  sendLeft:SetPoint("TOPLEFT", 7, -7)
  sendLeft:SetPoint("BOTTOMRIGHT", -7, 7)
  sendLeft:Hide()
  self.sendLeft = sendLeft

  local sendRight = CreateFrame("Frame", nil, rightOuter)
  sendRight:SetPoint("TOPLEFT", 7, -7)
  sendRight:SetPoint("BOTTOMRIGHT", -7, 7)
  sendRight:Hide()
  self.sendRight = sendRight

  buildInboxPanes(inboxLeft, inboxRight)
  buildSendPanes(sendLeft, sendRight)

  -- Bottom dark leather status / progress tray
  local okTray, tray = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okTray or type(tray) ~= "table" then tray = CreateFrame("Frame", nil, f) end
  tray:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 8)
  tray:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
  tray:SetHeight(30)
  if type(tray.SetBackdrop) == "function" then
    tray:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    tray:SetBackdropColor(0.07, 0.05, 0.04, 0.94)
    tray:SetBackdropBorderColor(0.36, 0.28, 0.18, 0.95)
  end
  self.tray = tray

  tray.settingsBtn = makeWoWButton(tray, 82, 22, ns.L("actSettings"), function()
    if ns.Settings and ns.Settings.Toggle then ns.Settings:Toggle() end
  end)
  tray.settingsBtn:SetPoint("RIGHT", -5, 0)
  tray.settingsBtn.pmTip = ns.L("openSettingsTip")

  tray.blizzBtn = makeWoWButton(tray, 88, 22, ns.L("btnBlizzardUI"), function()
    Panel:SwitchToBlizzardUI()
  end)
  tray.blizzBtn:SetPoint("RIGHT", tray.settingsBtn, "LEFT", -6, 0)

  tray.status = setShadow(ns.Fonts:String(tray, "OVERLAY", "HighlightSmall"))
  tray.status:SetPoint("LEFT", 10, 0)
  tray.status:SetPoint("RIGHT", tray.blizzBtn, "LEFT", -8, 0)
  tray.status:SetJustifyH("LEFT")

  local bar = CreateFrame("StatusBar", nil, tray)
  bar:SetPoint("TOPLEFT", 4, -4)
  bar:SetPoint("BOTTOMRIGHT", -82, 4)
  bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  bar:SetStatusBarColor(0.86, 0.66, 0.14, 0.96)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  bar.bg:SetColorTexture(0.05, 0.04, 0.03, 0.95)
  bar.text = setShadow(ns.Fonts:String(bar, "OVERLAY", "HighlightSmall"))
  bar.text:SetPoint("CENTER", 0, 0)
  bar:Hide()
  tray.bar = bar

  tray.stopBtn = makeWoWButton(tray, 72, 22, ns.L("actStop"), function() ns.Engine:Stop(true) end)
  tray.stopBtn:SetPoint("RIGHT", -5, 0)
  tray.stopBtn:Hide()

  -- Bottom native tabs with BIG 26px LB/RB glyphs
  local lbGlyph = setShadow(ns.Fonts:String(f, "OVERLAY", "Normal"))
  lbGlyph:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 6, -2)
  self.lbGlyph = lbGlyph

  local tabInbox = makeBottomTab(f, ns.L("tabInbox"), 96, function() Panel:SelectTab("inbox") end)
  tabInbox:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 36, 1)
  self.tabInbox = tabInbox

  local tabSend = makeBottomTab(f, ns.L("tabSend"), 106, function() Panel:SelectTab("send") end)
  tabSend:SetPoint("LEFT", tabInbox, "RIGHT", 4, 0)
  self.tabSend = tabSend

  local rbGlyph = setShadow(ns.Fonts:String(f, "OVERLAY", "Normal"))
  rbGlyph:SetPoint("LEFT", tabSend, "RIGHT", 5, 0)
  self.rbGlyph = rbGlyph

  -- Unified 36px floating gamepad prompt bar with BIG 24px native controller icons
  local okPrompt, prompt = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okPrompt or type(prompt) ~= "table" then prompt = CreateFrame("Frame", nil, f) end
  prompt:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -34)
  prompt:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -34)
  prompt:SetHeight(36)
  if type(prompt.SetBackdrop) == "function" then
    prompt:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 12,
      insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    prompt:SetBackdropColor(0.06, 0.05, 0.04, 0.94)
    prompt:SetBackdropBorderColor(0.45, 0.36, 0.22, 0.96)
  end
  prompt.text = setShadow(ns.Fonts:String(prompt, "OVERLAY", "Highlight"))
  prompt.text:SetPoint("CENTER", 0, 0)
  self.promptBar = prompt

  -- Out-of-combat Escape key handler (closes Reader or calls CloseMail cleanly)
  if type(f.EnableKeyboard) == "function" then
    f:SetScript("OnKeyDown", function(selfFrame, key)
      if ns.Compat.InCombat() then return end
      if key == "ESCAPE" then
        if type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() then
          if type(selfFrame.SetPropagateKeyboardInput) == "function" then pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, true) end
          return
        end
        if type(selfFrame.SetPropagateKeyboardInput) == "function" then pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, false) end
        if ns.Engine:IsRunning() then
          ns.Engine:Stop(true)
        elseif ns.Reader and ns.Reader:IsOpen() then
          ns.Reader:Close()
        else
          Panel:CloseMailbox()
        end
      elseif type(selfFrame.SetPropagateKeyboardInput) == "function" then
        pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, true)
      end
    end)
  end

  -- Auto-hide watchdog + Secure Pad Bridge sync (reclaims after Blizzard InputBindingManager & yields to OSK)
  local watchAcc = 0
  f:SetScript("OnUpdate", function(_, elapsed)
    watchAcc = watchAcc + (elapsed or 0)
    if watchAcc < 0.12 then return end
    watchAcc = 0
    local mail = _G.MailFrame
    if not ns.mailOpen or (type(mail) == "table" and not mail:IsShown()) then
      Panel:OnMailClosed()
      return
    end
    if ns.Gamepad and ns.Gamepad.SyncBridge then
      ns.Gamepad:SyncBridge()
    end
    if Panel.blizzardSuppressed then hideMailFrameTooltip() end
  end)

  f:SetScript("OnShow", function()
    f.pmPadActive = true
    if not ns.Compat.InCombat() and type(f.EnableKeyboard) == "function" then
      pcall(f.EnableKeyboard, f, true)
      if type(f.SetPropagateKeyboardInput) == "function" then pcall(f.SetPropagateKeyboardInput, f, true) end
    end
    Panel:ApplySettings()
    Panel:ApplyPosition()
    Panel:LayoutPanes()
    Panel:Refresh()
    ns.Gamepad:SyncFramePad(f)
  end)
  f:SetScript("OnHide", function()
    f.pmPadActive = false
    if not ns.Compat.InCombat() and type(f.EnableKeyboard) == "function" then
      pcall(f.EnableKeyboard, f, false)
    end
    if ns.Gamepad.selectedHost == f then ns.Gamepad:ClearSelection() end
    ns.Gamepad:SyncFramePad(f)
  end)

  ns.Gamepad:Attach(f, function(_, key) return Panel:OnPadButton(key) end)

  self:ApplySettings()
  return f
end

------------------------------------------------------------------------
-- Settings, Chrome & Full Live Refresh
------------------------------------------------------------------------

function Panel:ApplySettings()
  local f = self.frame
  if not f or not ns.db then return end
  local scale = math.max(0.75, math.min(1.35, (tonumber(ns.db.panelScale) or 100) / 100))
  f:SetScale(scale)

  local alpha = math.max(0.5, math.min(1.0, (tonumber(ns.db.panelAlpha) or 94) / 100))
  if self.leftOuter and self.leftOuter.parchment then self.leftOuter.parchment:SetAlpha(math.max(0.80, alpha)) end
  if self.rightOuter and self.rightOuter.parchment then self.rightOuter.parchment:SetAlpha(math.max(0.80, alpha)) end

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
end

function Panel:UpdateChrome()
  if not self.frame then return end
  local showPad = ns.Compat.ShouldShowGamepadHints()
  local titleStr = self.activeTab == "send" and ns.L("titleSend") or ns.L("titleInbox")
  if type(self.frame.SetTitle) == "function" then self.frame:SetTitle(titleStr)
  elseif type(self.frame.TitleText) == "table" then self.frame.TitleText:SetText(titleStr) end

  if self.focusGlow then self.focusGlow:SetShown(showPad) end
  if type(self.frame.CloseButton) == "table" then
    self.frame.CloseButton:SetShown(not ns.Compat.IsGamepadMode())
  end

  if self.lbGlyph and self.rbGlyph then
    if showPad then
      self.lbGlyph:SetText(ns.Compat.KeyGlyph("PADLSHOULDER", 26))
      self.rbGlyph:SetText(ns.Compat.KeyGlyph("PADRSHOULDER", 26))
      self.lbGlyph:Show()
      self.rbGlyph:Show()
      self.tabInbox:ClearAllPoints()
      self.tabInbox:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 36, 1)
    else
      self.lbGlyph:Hide()
      self.rbGlyph:Hide()
      self.tabInbox:ClearAllPoints()
      self.tabInbox:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", 12, 1)
    end
  end

  local function paintTab(btn, active)
    if not btn or type(btn.SetBackdropColor) ~= "function" then return end
    if active then
      btn:SetBackdropColor(0.24, 0.19, 0.11, 0.98)
      btn:SetBackdropBorderColor(0.92, 0.74, 0.30, 1)
      btn.label:SetTextColor(1, 0.96, 0.86)
    else
      btn:SetBackdropColor(0.11, 0.09, 0.07, 0.95)
      btn:SetBackdropBorderColor(0.42, 0.34, 0.22, 0.95)
      btn.label:SetTextColor(0.86, 0.72, 0.40)
    end
  end
  paintTab(self.tabInbox, self.activeTab == "inbox")
  paintTab(self.tabSend, self.activeTab == "send")
end

function Panel:UpdateTrayText()
  if not self.tray then return end
  local eng = ns.Engine
  local running = eng:IsRunning()
  self.tray.bar:SetShown(running)
  self.tray.stopBtn:SetShown(running)
  self.tray.status:SetShown(not running)
  self.tray.settingsBtn:SetShown(not running)
  self.tray.blizzBtn:SetShown(not running)

  if running then
    local pct = eng:GetProgress()
    self.tray.bar:SetValue(pct)
    self.tray.bar.text:SetText(eng.statusText or "")
    self.tray.stopBtn:SetText(ns.L("actStop"))
    return
  end

  self.tray.settingsBtn:SetText(ns.L("actSettings"))
  self.tray.blizzBtn:SetText(ns.L("btnBlizzardUI"))
  if self.hoverTip then
    self.tray.status:SetText(self.hoverTip)
    self.tray.status:SetTextColor(0.92, 0.88, 0.78)
  elseif self.activeTab == "send" then
    self.tray.status:SetText(self.sendFeedback or ns.L("sendFavTip"))
    self.tray.status:SetTextColor(0.75, 0.92, 0.78)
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
    self.tray.status:SetText(ns.L("statusReady"))
    self.tray.status:SetTextColor(unpack(COLOR.muted))
  end
end

function Panel:UpdatePromptBar()
  if not self.promptBar then return end
  if not ns.Compat.ShouldShowGamepadHints() then
    self.promptBar:Hide()
    return
  end
  self.promptBar:Show()
  local G = ns.Compat.KeyGlyph
  if self.activeTab == "inbox" and ns.Reader and ns.Reader:IsOpen() then
    self.promptBar.text:SetText(ns.L("hintUnifiedReader", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PAD2", 24)))
  elseif self.activeTab == "send" then
    self.promptBar.text:SetText(ns.L("hintUnifiedSend", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), G("PAD2", 24)))
  else
    self.promptBar.text:SetText(ns.L("hintUnifiedInbox", G("PAD1", 24), G("PAD3", 24), G("PAD4", 24), G("PADLSHOULDER", 24), G("PADRSHOULDER", 24), G("PAD2", 24)))
  end
end

function Panel:Refresh()
  if not self.frame then return end
  local s = ns.Engine.stats or {}
  local expDays = (ns.db and tonumber(ns.db.expiringDays)) or 3
  local showPad = ns.Compat.ShouldShowGamepadHints()

  self.tabInbox.label:SetText(ns.L("tabInbox"))
  self.tabSend.label:SetText(ns.L("tabSend"))

  -- Top summary strip
  local free = s.freeSlots or 0
  local keep = (ns.db and tonumber(ns.db.keepFreeSlots)) or 0
  local bagColor = free <= keep and COLOR.red or (free <= keep + 4 and COLOR.amber or COLOR.green)
  self.sumBar.right:SetText(free == 0 and ns.L("statusBagsFull") or ("Bags: " .. ns.L("statusBagsFree", free)))
  self.sumBar.right:SetTextColor(unpack(bagColor))

  if self.activeTab == "send" then
    local attCount = ns.Send:CountAttachments()
    local postage = ns.Compat.FormatMoney(ns.Send:GetPostage())
    local ownGold = ns.Compat.FormatMoneyCompact((type(GetMoney) == "function" and GetMoney()) or 0)
    self.sumBar.left:SetText(
      "|cffe2be68" .. ns.L("sendAttachStat", attCount) .. "|r    "
      .. ns.L("sendPostage", postage) .. "    "
      .. ns.L("sendYourGold", ownGold)
    )
  else
    local parts = {}
    if (s.totalItems or 0) > (s.numItems or 0) then
      parts[#parts + 1] = "|cffe2be68" .. ns.L("tabInbox") .. ":|r " .. ns.L("statusMailsMore", s.numItems or 0, s.totalItems or 0, (s.totalItems or 0) - (s.numItems or 0))
    else
      parts[#parts + 1] = "|cffe2be68" .. ns.L("tabInbox") .. ":|r " .. ns.L("statusMails", s.numItems or 0, s.totalItems or 0)
    end
    parts[#parts + 1] = "|cffe2be68" .. ns.L("statusGold") .. ":|r " .. ns.Compat.FormatMoney(s.totalMoney or 0)
    if (s.expiring or 0) > 0 then
      parts[#parts + 1] = "|cffffad2e" .. ns.L("statusExpiring", s.expiring, expDays) .. "|r"
    end
    if (s.codCount or 0) > 0 then
      parts[#parts + 1] = "|cffff5550" .. s.codCount .. " C.O.D.|r"
    end
    self.sumBar.left:SetText(table.concat(parts, "    "))
  end

  -- Inbox Left: Incoming Mail list + Pager
  local num = s.numItems or 0
  local maxPage = math.max(1, math.ceil(num / MAILS_PER_PAGE))
  if self.inboxPageNum > maxPage then self.inboxPageNum = maxPage end
  if self.inboxPageNum < 1 then self.inboxPageNum = 1 end

  self.inboxListBox.head.label:SetText(ns.L("secIncoming"))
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
        local _, _, tex, cnt = GetInboxItem(mailIdx, 1)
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

      if daysLeft < 1 then
        row.topRight:SetText(string.format("%dh", math.max(1, math.floor(daysLeft * 24))))
        row.topRight:SetTextColor(unpack(COLOR.red))
      elseif daysLeft <= expDays then
        row.topRight:SetText(string.format("%dd", math.floor(daysLeft)))
        row.topRight:SetTextColor(unpack(COLOR.amber))
      else
        row.topRight:SetText(string.format("%dd", math.floor(daysLeft)))
        row.topRight:SetTextColor(unpack(COLOR.green))
      end

      if cod > 0 then
        row.botRight:SetText(ns.L("mailCodTag", ns.Compat.FormatMoneyCompact(cod)))
        row.botRight:SetTextColor(unpack(COLOR.red))
        row.pmBaseBg, row.pmBaseBd = COLOR.codBg, COLOR.codBd
      elseif money > 0 then
        row.botRight:SetText(ns.Compat.FormatMoneyCompact(money))
        row.botRight:SetTextColor(unpack(COLOR.gold))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      elseif hasItem > 0 then
        row.botRight:SetText(ns.L("mailItemCount", hasItem))
        row.botRight:SetTextColor(unpack(COLOR.cream))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      else
        row.botRight:SetText(wasRead and ns.L("mailReadTag") or "")
        row.botRight:SetTextColor(unpack(COLOR.muted))
        row.pmBaseBg, row.pmBaseBd = COLOR.rowBg, COLOR.rowBd
      end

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
  local ltGlyph = showPad and (ns.Compat.KeyGlyph("PADLTRIGGER", 18) .. " ") or ""
  local rtGlyph = showPad and (" " .. ns.Compat.KeyGlyph("PADRTRIGGER", 18)) or ""
  pager.prevBtn:SetText(ltGlyph .. ns.L("btnPrev"))
  pager.nextBtn:SetText(ns.L("btnNext") .. rtGlyph)
  pager.prevBtn:SetEnabled(self.inboxPageNum > 1)
  pager.nextBtn:SetEnabled(self.inboxPageNum < maxPage)
  pager.label:SetText(ns.L("pageLabel", self.inboxPageNum, maxPage, num))

  if ns.Reader and ns.Reader:IsOpen() then
    ns.Reader:Refresh()
  end

  -- Inbox Right: 5 solid opaque Quick Collect rows
  self.inboxRight.head.label:SetText(ns.L("secQuickCollect"))
  local tiles = self.inboxRight.tiles
  local function setAction(key, title, sub, tip, valText, valColor, hot)
    local t = tiles[key]
    if not t then return end
    t.pmEmpty = false
    t.title:SetText(title)
    t.sub:SetText(sub)
    t.pmTip = tip
    t.topRight:SetText(valText)
    t.topRight:SetTextColor(unpack(valColor))
    t.botRight:SetText((showPad and t.pmShortcutKey) and ns.Compat.KeyGlyph(t.pmShortcutKey, 22) or "")
    local runningThis = ns.Engine:IsRunning() and ns.Engine.mode == key
    if runningThis then
      t.pmBaseBg, t.pmBaseBd = COLOR.rowHov, COLOR.gold
    elseif hot then
      t.pmBaseBg, t.pmBaseBd = COLOR.hotBg, COLOR.hotBd
    else
      t.pmBaseBg, t.pmBaseBd = COLOR.rowBg, COLOR.rowBd
    end
    if type(t.SetBackdropColor) == "function" then
      t:SetBackdropColor(unpack(t.pmBaseBg))
      t:SetBackdropBorderColor(unpack(t.pmBaseBd))
    end
    t:SetAlpha(1.0)
  end

  setAction("all", ns.L("actTakeAll"), ns.L("actTakeAllSub"), ns.L("actTakeAllTip"),
    tostring(s.allEligible or 0), (s.allEligible or 0) > 0 and COLOR.green or COLOR.muted, false)
  setAction("money", ns.L("actTakeMoney"), ns.L("actTakeMoneySub"), ns.L("actTakeMoneyTip"),
    ns.Compat.FormatMoneyCompact(s.totalMoney or 0), (s.totalMoney or 0) > 0 and COLOR.gold or COLOR.muted, false)
  setAction("expiring", ns.L("actTakeExpiring", expDays), ns.L("actTakeExpiringSub", expDays), ns.L("actTakeExpiringTip", expDays),
    tostring(s.expiring or 0), (s.expiring or 0) > 0 and COLOR.amber or COLOR.muted, (s.expiring or 0) > 0)
  setAction("ah", ns.L("actTakeAH"), ns.L("actTakeAHSub"), ns.L("actTakeAHTip"),
    tostring(s.ahEligible or 0), (s.ahEligible or 0) > 0 and COLOR.green or COLOR.muted, false)
  local armed = self.cleanArmedUntil and GetTime() < self.cleanArmedUntil
  setAction("clean",
    armed and ns.L("actConfirmClean", s.cleanEligible or 0) or ns.L("actCleanEmpty"),
    armed and ns.L("actConfirmCleanSub") or ns.L("actCleanEmptySub"),
    ns.L("actCleanEmptyTip"),
    tostring(s.cleanEligible or 0),
    armed and COLOR.red or ((s.cleanEligible or 0) > 0 and COLOR.cream or COLOR.muted), armed)

  -- Send Mail Left: Compose + 12 Live Attachment Slots
  local ui = self.sendUI
  ui.toLbl:SetText(ns.L("sendToLabel"))
  ui.subjLbl:SetText(ns.L("sendSubjectLabel"))
  ui.postageText:SetText(ns.L("sendPostage", ns.Compat.FormatMoney(ns.Send:GetPostage())))
  ui.attHead.label:SetText(ns.L("secAttachments"))

  for i = 1, 12 do
    local slotBtn = ui.attSlots[i]
    local item = ns.Send:GetAttachment(i)
    if item then
      slotBtn.icon:SetTexture(item.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
      slotBtn.icon:Show()
      slotBtn.count:SetText(item.count > 1 and tostring(item.count) or "")
      if type(slotBtn.SetBackdropColor) == "function" then
        slotBtn:SetBackdropColor(unpack(COLOR.slotBg))
        if type(GetItemQualityColor) == "function" and item.quality >= 2 then
          local r, g, b = GetItemQualityColor(item.quality)
          slotBtn:SetBackdropBorderColor(r or 0.6, g or 0.5, b or 0.3, 1)
        else
          slotBtn:SetBackdropBorderColor(unpack(COLOR.slotBd))
        end
      end
    else
      slotBtn.icon:SetTexture(nil)
      slotBtn.icon:Hide()
      slotBtn.count:SetText("")
      if type(slotBtn.SetBackdropColor) == "function" then
        slotBtn:SetBackdropColor(unpack(COLOR.emptyBg))
        slotBtn:SetBackdropBorderColor(unpack(COLOR.emptyBd))
      end
    end
  end

  local goldLbl = ns.Send.codMode and ns.L("sendCodLabel") or ns.L("sendGoldLabel")
  ui.goldDisplay:SetText("|cffe2be68" .. goldLbl .. "|r " .. ns.Compat.FormatMoney(ns.Send.moneyCopper or 0))
  ui.modeBtn:SetText(ns.Send.codMode and ns.L("sendModeCod") or ns.L("sendModeGold"))
  local sendPrefix = showPad and (ns.Compat.KeyGlyph("PAD3", 18) .. " ") or ""
  ui.sendBtn:SetText(sendPrefix .. ns.L("sendSubmit"))

  -- Send Mail Right: Alts & Quick Attach
  local sr = self.sendRight
  sr.altsHead.label:SetText(ns.L("sendAltsHeader"))
  sr.attachHead.label:SetText(ns.L("sendAttachHeader"))
  sr.goldHead.label:SetText(ns.L("sendGoldHeader"))
  sr.emptyText:SetText(ns.L("sendNoContacts"))

  local contacts = ns.GetContacts()
  sr.emptyText:SetShown(#contacts == 0)
  for i = 1, #sr.contactButtons do
    local row = sr.contactButtons[i]
    local c = contacts[i]
    if c then
      local hex = c.class and ns.Compat.ClassColorHex(c.class) or "f4ead5"
      local star = c.isFavorite and "|cffffd200* |r" or ""
      row.nameText:SetText(star .. "|cff" .. hex .. c.name .. "|r")
      row.tag:SetText(c.isAlt and "Alt" or "")
      row.pmContactName = c.name
      row.pmTip = ns.L("sendFavTip")
      row.pmPadFocus = true
      row:EnableMouse(true)
      if type(row.SetBackdropColor) == "function" then
        row:SetBackdropColor(unpack(COLOR.rowBg))
        row:SetBackdropBorderColor(unpack(COLOR.rowBd))
      end
      row:Show()
    else
      row.nameText:SetText("")
      row.tag:SetText("")
      row.pmContactName = nil
      row.pmTip = nil
      row.pmPadFocus = false
      row:EnableMouse(false)
      if type(row.SetBackdropColor) == "function" then
        row:SetBackdropColor(unpack(COLOR.emptyBg))
        row:SetBackdropBorderColor(unpack(COLOR.emptyBd))
      end
      row:SetShown(#contacts > 0)
    end
  end

  for _, b in ipairs(sr.attachBtns) do
    b:SetText(ns.L(b.pmLabelKey))
    b.pmTip = ns.L(b.pmTipKey)
  end

  self:UpdateChrome()
  self:UpdateTrayText()
  self:UpdatePromptBar()
end

function Panel:Relocalize()
  if not self.frame then return end
  if self.tray and self.tray.settingsBtn then
    self.tray.settingsBtn.pmTip = ns.L("openSettingsTip")
  end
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
      if ns.mailOpen and ns.db and ns.db.enabled and ns.db.replaceBlizzard ~= false and not Panel.showingBlizzard then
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
      if Panel.blizzardSuppressed then openMail:SetAlpha(0) end
    end)
  end
end

function Panel:ShowForMailbox()
  self:InstallMailHooks()
  if not self.frame then self:Create() end
  self.showingBlizzard = false
  showReturnButton(false)
  self.sendFeedback = nil
  self.cleanArmedUntil = 0
  self.inboxPageNum = 1
  if ns.Reader and ns.Reader:IsOpen() then ns.Reader:Close() end

  if ns.db and ns.db.replaceBlizzard ~= false then
    self:SuppressBlizzardMail(true)
  end

  self:SelectTab("inbox")
  self.frame:Show()
  self:ApplyPosition()
  self:LayoutPanes()
  self:Refresh()

  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    C_Timer.After(0.05, function()
      if ns.mailOpen and Panel.frame and Panel.frame:IsShown() then
        if ns.db and ns.db.replaceBlizzard ~= false and not Panel.showingBlizzard then
          Panel:SuppressBlizzardMail(true)
        end
        if ns.Compat.IsGamepadMode() and not ns.Compat.ConsolePortActive() then
          ns.Gamepad:SyncBridge()
          local nodes = ns.Gamepad:CollectNodes(Panel.frame)
          if nodes[1] then ns.Gamepad:SelectNode(Panel.frame, nodes[1]) end
        end
      end
    end)
  end
end

function Panel:OnMailClosed()
  ns.mailOpen = false
  self.showingBlizzard = false
  showReturnButton(false)
  if ns.Engine and ns.Engine:IsRunning() then ns.Engine:Stop(false) end
  if ns.Reader and ns.Reader:IsOpen() then ns.Reader:Close() end
  self:SuppressBlizzardMail(false)
  self:Hide()
end

function Panel:Hide()
  self.cleanArmedUntil = 0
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
