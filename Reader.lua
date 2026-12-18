-- PadMail: Inline Mail Reader pane (replaces Blizzard's OpenMailFrame inside PadMail's left pane).
-- Displays letter text, Auction House invoice breakdown, attached gold & up to 12 live item slots,
-- plus Take Mail [X], Reply [Y], Delete/Return (double-confirm), and Back [B].
local _, ns = ...

local Reader = {
  frame = nil,
  mailIndex = nil,
  currentCod = 0,
  codArmedSlot = nil,
  codArmedUntil = 0,
  confirmAction = nil,
  confirmUntil = 0,
}
ns.Reader = Reader

local WHITE = "Interface\\Buttons\\WHITE8X8"
local ATTACH_MAX = ATTACHMENTS_MAX_RECEIVE or 12

local function posDim(v, fallback)
  v = tonumber(v)
  return (v and v > 1) and v or fallback
end

local function setShadow(fs)
  if type(fs) == "table" and type(fs.SetShadowOffset) == "function" then
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.95)
  end
  return fs
end

local function attachSlotHover(btn)
  local hover = CreateFrame("Frame", nil, btn)
  hover:SetAllPoints(btn)
  hover:EnableMouse(false)
  if type(hover.SetFrameStrata) == "function" and type(btn.GetFrameStrata) == "function" then
    pcall(hover.SetFrameStrata, hover, btn:GetFrameStrata() or "MEDIUM")
  end
  if type(hover.SetFrameLevel) == "function" and type(btn.GetFrameLevel) == "function" then
    pcall(hover.SetFrameLevel, hover, (btn:GetFrameLevel() or 1) + 1)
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

  hover:Hide()
  btn:HookScript("OnEnter", function() hover:Show() end)
  btn:HookScript("OnLeave", function() hover:Hide() end)
  btn:HookScript("OnHide", function() hover:Hide() end)
  return hover
end

local function makeBtn(parent, width, height, text, onClick)
  local ok, btn = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
  if not ok or type(btn) ~= "table" then btn = CreateFrame("Button", nil, parent) end
  btn:SetSize(width, height)
  if type(btn.SetText) == "function" then btn:SetText(text or "") end
  ns.Fonts:Button(btn, true)
  btn.pmHideFocusGlyph = true
  btn:SetScript("OnClick", onClick)
  btn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  return btn
end

local function formatInvoice(index)
  if type(GetInboxInvoiceInfo) ~= "function" then return nil end
  local invType, itemName, playerName, bid, buyout, deposit, consignment, moneyDelay, etaHour, etaMin, count = GetInboxInvoiceInfo(index)
  if type(invType) ~= "string" or invType == "" then return nil end
  local fmt = ns.Compat.FormatMoney
  local lbl = (ns.Compat and ns.Compat.IsDarkTheme and ns.Compat.IsDarkTheme()) and "ffd966" or "3a220a"
  local lines = {}
  local qtyStr = (tonumber(count) and count > 1) and (" (" .. count .. ")") or ""
  if invType == "seller" or invType == "seller_temp_invoice" then
    lines[#lines + 1] = "|cff" .. lbl .. "Item Sold:|r " .. tostring(itemName or "") .. qtyStr
    if playerName and playerName ~= "" then
      lines[#lines + 1] = "|cff" .. lbl .. "Purchased By:|r " .. tostring(playerName)
    end
    lines[#lines + 1] = ""
    if (tonumber(bid) or 0) > 0 then lines[#lines + 1] = "Sale Price: " .. fmt(bid) end
    if (tonumber(deposit) or 0) > 0 then lines[#lines + 1] = "Deposit: + " .. fmt(deposit) end
    if (tonumber(consignment) or 0) > 0 then lines[#lines + 1] = "AH Cut: - " .. fmt(consignment) end
    local net = math.max(0, (tonumber(bid) or 0) + (tonumber(deposit) or 0) - (tonumber(consignment) or 0))
    if invType == "seller_temp_invoice" then
      lines[#lines + 1] = ""
      lines[#lines + 1] = string.format("Payout pending (%02d:%02d)", tonumber(etaHour) or 0, tonumber(etaMin) or 0)
    else
      lines[#lines + 1] = "Amount Received: " .. fmt(net)
    end
  elseif invType == "buyer" then
    lines[#lines + 1] = "|cff" .. lbl .. "Item Won:|r " .. tostring(itemName or "") .. qtyStr
    if playerName and playerName ~= "" then
      lines[#lines + 1] = "|cff" .. lbl .. "Sold By:|r " .. tostring(playerName)
    end
    if (tonumber(bid) or 0) > 0 then lines[#lines + 1] = "Price Paid: " .. fmt(bid) end
  end
  return table.concat(lines, "\n")
end

local function qualityBorderColor(quality)
  if tonumber(quality) and quality >= 2 then
    local r, g, b = ns.Compat.GetItemQualityColor(quality)
    if r and g and b then return r, g, b, 1 end
  end
  local bd = ns.Panel and ns.Panel.COLOR and ns.Panel.COLOR.slotBd
  if type(bd) == "table" then return bd[1], bd[2], bd[3], bd[4] or 1 end
  return 0.58, 0.46, 0.26, 1
end

function Reader:Create(parent)
  if self.frame then return self.frame end

  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints(parent)
  f:Hide()
  self.frame = f
  if ns.Compat and ns.Compat.RegisterThemedCallback then
    ns.Compat.RegisterThemedCallback(function()
      if Reader.frame and Reader.frame:IsShown() and Reader.mailIndex and type(Reader.Refresh) == "function" then
        Reader:Refresh()
      end
    end)
  end

  -- Header: From + DaysLeft + Subject (compact for split-pane Reader)
  local daysText = setShadow(ns.Fonts:String(f, "OVERLAY", "HighlightSmall"))
  daysText:SetPoint("TOPRIGHT", -2, -2)
  self.daysText = daysText

  local fromText = setShadow(ns.Fonts:String(f, "OVERLAY", "Normal"))
  fromText:SetPoint("TOPLEFT", 2, -2)
  fromText:SetPoint("RIGHT", daysText, "LEFT", -6, 0)
  fromText:SetJustifyH("LEFT")
  fromText:SetWordWrap(false)
  if type(fromText.SetMaxLines) == "function" then fromText:SetMaxLines(1) end
  self.fromText = fromText

  local subjText = setShadow(ns.Fonts:String(f, "OVERLAY", "HighlightSmall"))
  subjText:SetPoint("TOPLEFT", 2, -20)
  subjText:SetPoint("TOPRIGHT", -2, -20)
  subjText:SetJustifyH("LEFT")
  subjText:SetWordWrap(false)
  if type(subjText.SetMaxLines) == "function" then subjText:SetMaxLines(1) end
  self.subjText = subjText

  -- Scrollable letter body box
  local okBody, bodyBox = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
  if not okBody or type(bodyBox) ~= "table" then bodyBox = CreateFrame("Frame", nil, f) end
  bodyBox:SetPoint("TOPLEFT", 0, -38)
  bodyBox:SetPoint("TOPRIGHT", 0, -38)
  bodyBox:SetHeight(110)
  if type(bodyBox.SetBackdrop) == "function" then
    bodyBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    local c = ns.Panel and ns.Panel.COLOR
    if type(c) == "table" and type(c.paperBg) == "table" then
      bodyBox:SetBackdropColor(unpack(c.paperBg))
      bodyBox:SetBackdropBorderColor(unpack(c.paperBd))
    else
      bodyBox:SetBackdropColor(0.95, 0.89, 0.74, 0.42)
      bodyBox:SetBackdropBorderColor(0.32, 0.21, 0.09, 0.70)
    end
    if ns.Compat and ns.Compat.RegisterThemedBackdrop then
      ns.Compat.RegisterThemedBackdrop(bodyBox, "paperBg", "paperBd")
    end
  end

  local scroll = CreateFrame("ScrollFrame", nil, bodyBox)
  scroll:SetPoint("TOPLEFT", 7, -6)
  scroll:SetPoint("BOTTOMRIGHT", -7, 6)
  scroll:EnableMouseWheel(true)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(360, 100)
  scroll:SetScrollChild(content)
  local bodyText = ns.Fonts:Ink(content, "OVERLAY", "HighlightSmall")
  bodyText:SetPoint("TOPLEFT", 0, 0)
  bodyText:SetPoint("RIGHT", 0, 0)
  bodyText:SetJustifyH("LEFT")
  bodyText:SetJustifyV("TOP")
  bodyText:SetWordWrap(true)

  local scrollUpBtn = ns.Compat.CreateScrollButton(bodyBox, "up", 20, function() Reader:ScrollBody(-48) end)
  scrollUpBtn:SetPoint("TOPRIGHT", bodyBox, "TOPRIGHT", -3, -3)
  scrollUpBtn.pmHideFocusGlyph = true
  scrollUpBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  scrollUpBtn:Hide()
  local scrollDownBtn = ns.Compat.CreateScrollButton(bodyBox, "down", 20, function() Reader:ScrollBody(48) end)
  scrollDownBtn:SetPoint("BOTTOMRIGHT", bodyBox, "BOTTOMRIGHT", -3, 3)
  scrollDownBtn.pmHideFocusGlyph = true
  scrollDownBtn:HookScript("OnMouseDown", function()
    if ns.Compat and ns.Compat.NotifyInputActivity then ns.Compat.NotifyInputActivity(false) end
  end)
  scrollDownBtn:Hide()

  scroll:SetScript("OnMouseWheel", function(_, delta)
    Reader:ScrollBody(-(delta or 0) * 24)
  end)
  self.bodyBox = bodyBox
  self.scroll = scroll
  self.bodyScroll = scroll
  self.scrollContent = content
  self.bodyText = bodyText
  self.scrollUpBtn = scrollUpBtn
  self.scrollDownBtn = scrollDownBtn

  -- COD warning / Money button row
  local moneyBtn = makeBtn(f, 180, 22, "", function()
    if Reader.mailIndex and type(TakeInboxMoney) == "function" then
      pcall(TakeInboxMoney, Reader.mailIndex)
      ns.Compat.PlaySound("click")
    end
  end)
  moneyBtn:HookScript("OnEnter", function(selfBtn)
    if ns.Panel and ns.Panel.SetActionCursor and ns.Compat and ns.Compat.ACTION_ICONS then
      ns.Panel:SetActionCursor(ns.Compat.ACTION_ICONS.money, selfBtn)
    end
  end)
  moneyBtn:HookScript("OnLeave", function(selfBtn)
    if ns.Panel and ns.Panel.SetActionCursor then
      if ns.Panel._hoveredSlot == selfBtn then ns.Panel._hoveredSlot = nil end
      ns.Panel:SetActionCursor(nil)
    end
  end)
  moneyBtn:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 0, -6)
  moneyBtn:Hide()
  self.moneyBtn = moneyBtn

  local codBanner = setShadow(ns.Fonts:String(f, "OVERLAY", "HighlightSmall"))
  codBanner:SetPoint("TOPLEFT", bodyBox, "BOTTOMLEFT", 2, -6)
  codBanner:SetPoint("TOPRIGHT", bodyBox, "BOTTOMRIGHT", -2, -6)
  codBanner:SetJustifyH("LEFT")
  codBanner:SetWordWrap(true)
  if type(codBanner.SetMaxLines) == "function" then codBanner:SetMaxLines(2) end
  codBanner:SetTextColor(1, 0.35, 0.32)
  codBanner:Hide()
  self.codBanner = codBanner

  -- Up to 12 live clickable item attachment slots (6 x 2)
  self.slots = {}
  for i = 1, ATTACH_MAX do
    local okS, s = pcall(CreateFrame, "Button", nil, f, "BackdropTemplate")
    if not okS or type(s) ~= "table" then s = CreateFrame("Button", nil, f) end
    s:SetSize(40, 40)
    if type(s.SetBackdrop) == "function" then
      s:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
      s:SetBackdropColor(0.10, 0.07, 0.04, 1)
      s:SetBackdropBorderColor(qualityBorderColor(nil))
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
    s.pmHideFocusGlyph = true
    s.pmSlotIdx = i
    s:SetScript("OnClick", function(selfBtn)
      if not (Reader.mailIndex and selfBtn.pmAttachSlot and type(TakeInboxItem) == "function") then return end
      if (Reader.currentCod or 0) > 0 then
        local now = GetTime()
        if Reader.codArmedSlot == selfBtn.pmAttachSlot and now < (Reader.codArmedUntil or 0) then
          Reader.codArmedSlot = nil
          Reader.codArmedUntil = 0
          pcall(TakeInboxItem, Reader.mailIndex, selfBtn.pmAttachSlot)
          ns.Compat.PlaySound("click")
          return
        end
        Reader.codArmedSlot = selfBtn.pmAttachSlot
        Reader.codArmedUntil = now + 4.0
        ns.Compat.PlaySound("warn")
        Reader:Refresh()
        ns.ScheduleOnce("reader_cod", 4.1, function()
          if Reader.codArmedSlot and GetTime() >= (Reader.codArmedUntil or 0) then
            Reader.codArmedSlot = nil
            Reader.codArmedUntil = 0
            if Reader:IsOpen() then Reader:Refresh() end
          end
        end)
        return
      end
      pcall(TakeInboxItem, Reader.mailIndex, selfBtn.pmAttachSlot)
      ns.Compat.PlaySound("click")
    end)
    s:SetScript("OnEnter", function(selfBtn)
      if ns.Panel and ns.Panel.SetActionCursor and ns.Compat and ns.Compat.ACTION_ICONS and Reader.mailIndex and selfBtn.pmAttachSlot then
        local ico = ((Reader.currentCod or 0) > 0) and ns.Compat.ACTION_ICONS.money or ns.Compat.ACTION_ICONS.take
        ns.Panel:SetActionCursor(ico, selfBtn)
      end
      if GameTooltip and Reader.mailIndex and selfBtn.pmAttachSlot then
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetInboxItem, GameTooltip, Reader.mailIndex, selfBtn.pmAttachSlot)
        GameTooltip:Show()
      end
    end)
    s:SetScript("OnLeave", function(selfBtn)
      if ns.Panel and ns.Panel.SetActionCursor then
        if ns.Panel._hoveredSlot == selfBtn then ns.Panel._hoveredSlot = nil end
        ns.Panel:SetActionCursor(nil)
      end
      if GameTooltip then GameTooltip:Hide() end
    end)
    s.pmHover = attachSlotHover(s)
    s:Hide()
    self.slots[i] = s
  end

  -- Bottom Reader 2-Row Action Bar:
  -- Row 1: Take Mail [X] | Reply [Y]
  -- Row 2: Delete/Return | Close [B]
  local takeBtn = makeBtn(f, 180, 24, ns.L("readerTakeMail"), function() Reader:TakeCurrentMail() end)
  self.takeBtn = takeBtn

  local replyBtn = makeBtn(f, 180, 24, ns.L("readerReply"), function() Reader:ReplyCurrentMail() end)
  self.replyBtn = replyBtn

  local delBtn = makeBtn(f, 180, 24, ns.L("readerDelete"), function() Reader:DeleteOrReturnCurrent() end)
  self.delBtn = delBtn

  local backBtn = makeBtn(f, 180, 24, ns.L("btnBackToList"), function() Reader:Close() end)
  self.backBtn = backBtn

  f:SetScript("OnSizeChanged", function()
    Reader:LayoutFooter()
  end)
  self:LayoutFooter()

  return f
end

function Reader:LayoutFooter()
  if not (self.frame and self.takeBtn and self.replyBtn and self.delBtn and self.backBtn) then return end
  local fw = math.max(220, posDim(self.frame.GetWidth and self.frame:GetWidth(), 376))
  local gapX = 6
  local btnW = math.floor((fw - gapX) / 2)
  local remW = fw - gapX - btnW

  self.takeBtn:ClearAllPoints()
  self.takeBtn:SetSize(btnW, 24)
  self.takeBtn:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, 28)

  self.replyBtn:ClearAllPoints()
  self.replyBtn:SetSize(remW, 24)
  self.replyBtn:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 0, 28)

  self.delBtn:ClearAllPoints()
  self.delBtn:SetSize(btnW, 24)
  self.delBtn:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", 0, 0)

  self.backBtn:ClearAllPoints()
  self.backBtn:SetSize(remW, 24)
  self.backBtn:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 0, 0)
end

function Reader:ScrollBody(delta)
  if not (self.scroll and self.scrollContent) then return end
  local cur = self.scroll:GetVerticalScroll() or 0
  local mx = math.max(0, (self.scrollContent:GetHeight() or 0) - (self.scroll:GetHeight() or 0))
  self.scroll:SetVerticalScroll(math.max(0, math.min(mx, cur + (delta or 0))))
  self:UpdateScrollButtons()
end

function Reader:ScrollBodyBy(delta)
  return self:ScrollBody(delta)
end

function Reader:UpdateScrollButtons()
  if not (self.scroll and self.scrollContent and self.scrollUpBtn and self.scrollDownBtn) then return end
  local mx = math.max(0, (self.scrollContent:GetHeight() or 0) - (self.scroll:GetHeight() or 0))
  if mx > 2 then
    local cur = self.scroll:GetVerticalScroll() or 0
    self.scrollUpBtn:Show()
    self.scrollDownBtn:Show()
    self.scrollUpBtn:SetEnabled(cur > 1)
    self.scrollDownBtn:SetEnabled(cur < mx - 1)
  else
    self.scrollUpBtn:Hide()
    self.scrollDownBtn:Hide()
  end
end

function Reader:GetPreferredFocusNode()
  if not self:IsOpen() then return nil end
  for i = 1, ATTACH_MAX do
    local s = self.slots and self.slots[i]
    if s and s:IsShown() then return s end
  end
  if self.moneyBtn and self.moneyBtn:IsShown() then return self.moneyBtn end
  if self.takeBtn and self.takeBtn:IsEnabled() then return self.takeBtn end
  if self.replyBtn and self.replyBtn:IsEnabled() then return self.replyBtn end
  if self.delBtn and self.delBtn:IsEnabled() then return self.delBtn end
  return self.backBtn
end

function Reader:IsOpen()
  return self.frame ~= nil and self.frame:IsShown() == true and self.mailIndex ~= nil
end

function Reader:Open(index)
  if not self.frame then return end
  local num = (type(GetInboxNumItems) == "function" and GetInboxNumItems()) or 0
  if not index or index < 1 or index > num then return end
  local wasOpen = self:IsOpen()
  self.mailIndex = index
  self.currentCod = 0
  self.codArmedSlot = nil
  self.codArmedUntil = 0
  self.confirmAction = nil
  self.confirmUntil = 0
  if self.scroll then self.scroll:SetVerticalScroll(0) end
  self.frame:Show()
  if ns.Panel then
    ns.Panel:OnReaderToggled(true, wasOpen)
  else
    self:Refresh()
  end
end

function Reader:Close()
  local prevMailIndex = self.mailIndex
  self.mailIndex = nil
  self.currentCod = 0
  self.codArmedSlot = nil
  self.codArmedUntil = 0
  self.confirmAction = nil
  self.confirmUntil = 0
  if self.frame then self.frame:Hide() end
  if ns.Panel then
    if ns.Panel.SetActionCursor then
      ns.Panel._hoveredSlot = nil
      ns.Panel:SetActionCursor(nil)
    end
    ns.Panel:OnReaderToggled(false, prevMailIndex)
  end
end

function Reader:TakeCurrentMail()
  if not self.mailIndex then return end
  local _, _, _, _, money, cod, _, hasItem = GetInboxHeaderInfo(self.mailIndex)
  if (tonumber(cod) or 0) > 0 then
    ns.Compat.PlaySound("warn")
    return
  end
  if (tonumber(hasItem) or 0) > 0 and type(AutoLootMailItem) == "function" then
    pcall(AutoLootMailItem, self.mailIndex)
    ns.Compat.PlaySound("click")
  elseif (tonumber(money) or 0) > 0 and type(TakeInboxMoney) == "function" then
    pcall(TakeInboxMoney, self.mailIndex)
    ns.Compat.PlaySound("click")
  end
end

function Reader:ReplyCurrentMail()
  if not self.mailIndex then return end
  local _, _, sender, subject, _, _, _, _, _, _, _, canReply = GetInboxHeaderInfo(self.mailIndex)
  if not canReply or not sender or sender == "" then return end
  local replySubj = tostring(subject or "")
  if not replySubj:lower():match("^re:") then
    replySubj = "Re: " .. replySubj
  end
  self:Close()
  if ns.Panel and ns.Panel.OpenComposeWith then
    ns.Panel:OpenComposeWith(sender, replySubj)
  end
end

function Reader:DeleteOrReturnCurrent()
  if not self.mailIndex then return end
  local canDel = (type(InboxItemCanDelete) == "function" and InboxItemCanDelete(self.mailIndex)) and true or false
  local action = canDel and "delete" or "return"
  local now = GetTime()
  if self.confirmAction == action and now < (self.confirmUntil or 0) then
    self.confirmAction = nil
    self.confirmUntil = 0
    if canDel and type(DeleteInboxItem) == "function" then
      pcall(DeleteInboxItem, self.mailIndex)
    elseif not canDel and type(ReturnInboxItem) == "function" then
      pcall(ReturnInboxItem, self.mailIndex)
    end
    ns.Compat.PlaySound("click")
    self:Close()
    return
  end
  self.confirmAction = action
  self.confirmUntil = now + 4.0
  ns.Compat.PlaySound("click")
  self:Refresh()
  ns.ScheduleOnce("reader_del", 4.1, function()
    if Reader.confirmAction and GetTime() >= (Reader.confirmUntil or 0) then
      Reader.confirmAction = nil
      Reader.confirmUntil = 0
      if Reader:IsOpen() then Reader:Refresh() end
    end
  end)
end

function Reader:Refresh()
  if not self:IsOpen() then return end
  local num = (type(GetInboxNumItems) == "function" and GetInboxNumItems()) or 0
  if self.mailIndex > num then
    self:Close()
    return
  end

  local _, _, sender, subject, money, cod, daysLeft, hasItem, _, _, _, canReply = GetInboxHeaderInfo(self.mailIndex)
  if sender == nil and subject == nil then
    self:Close()
    return
  end
  money = tonumber(money) or 0
  cod = tonumber(cod) or 0
  hasItem = tonumber(hasItem) or 0
  daysLeft = tonumber(daysLeft) or 30
  self.currentCod = cod
  if cod == 0 or (self.codArmedSlot and GetTime() >= (self.codArmedUntil or 0)) then
    self.codArmedSlot = nil
    self.codArmedUntil = 0
  end

  self.fromText:SetText("|cffffd200" .. ns.L("readerFrom") .. "|r " .. tostring(sender or ""))
  self.subjText:SetText("|cffffd200" .. ns.L("readerSubject") .. "|r " .. tostring(subject or ""))

  if daysLeft < 1 then
    self.daysText:SetText(string.format("%dh", math.max(1, math.floor(daysLeft * 24))))
    self.daysText:SetTextColor(1, 0.34, 0.32)
  elseif (ns.Engine and ns.Engine.IsExpiring and ns.Engine.IsExpiring(daysLeft))
      or daysLeft <= ((ns.db and ns.db.expiringDays) or 3) then
    self.daysText:SetText(string.format("%dd", math.floor(daysLeft)))
    self.daysText:SetTextColor(1, 0.68, 0.18)
  else
    self.daysText:SetText(string.format("%dd", math.floor(daysLeft)))
    self.daysText:SetTextColor(0.36, 0.92, 0.42)
  end

  -- Collect present attachment slots first so we can adapt layout cleanly for 13..16 Retail items.
  local present = {}
  for attachSlot = 1, ATTACH_MAX do
    local name, itemID, texture, count, quality = nil, nil, nil, nil, nil
    if type(GetInboxItem) == "function" then
      name, itemID, texture, count, quality = GetInboxItem(self.mailIndex, attachSlot)
    end
    local has = (type(name) == "string" and name ~= "") or (type(itemID) == "number" and itemID > 0) or (texture ~= nil)
    if has then
      present[#present + 1] = {
        slot = attachSlot,
        texture = texture,
        count = count,
        quality = quality,
      }
    end
  end

  local compact = #present > 12
  local boxH = compact and 94 or 110
  if self.bodyBox then self.bodyBox:SetHeight(boxH) end

  -- Body text or formatted AH invoice
  local invoice = formatInvoice(self.mailIndex)
  local body = nil
  if not invoice and type(GetInboxText) == "function" then
    local ok, text = pcall(GetInboxText, self.mailIndex)
    if ok and type(text) == "string" and text ~= "" then body = text end
  end
  local displayBody = invoice or body or ns.L("readerNoBody")
  local baseW = math.max(200, posDim(self.bodyBox and self.bodyBox:GetWidth(), 376) - 14)
  self.scrollContent:SetWidth(baseW)
  self.bodyText:SetWidth(baseW)
  self.bodyText:SetText(displayBody)
  local textH = (self.bodyText:GetStringHeight() or 80) + 12
  local needsScroll = textH > (boxH - 12) + 2
  self.scroll:ClearAllPoints()
  self.scroll:SetPoint("TOPLEFT", 7, -6)
  self.scroll:SetPoint("BOTTOMRIGHT", needsScroll and -26 or -7, 6)
  if needsScroll then
    local narrowW = math.max(180, baseW - 19)
    self.scrollContent:SetWidth(narrowW)
    self.bodyText:SetWidth(narrowW)
    textH = (self.bodyText:GetStringHeight() or 80) + 12
  end
  self.scrollContent:SetHeight(math.max(boxH - 12, textH))
  self:UpdateScrollButtons()

  -- Money or COD banner
  if cod > 0 then
    self.moneyBtn:Hide()
    if self.codArmedSlot then
      self.codBanner:SetText(ns.L("readerCodConfirmItem", ns.Compat.FormatMoney(cod)))
      self.codBanner:SetTextColor(1, 0.85, 0.25)
    else
      local codKey = ns.Compat.ShouldShowGamepadHints() and "readerCodWarnPad" or "readerCodWarn"
      self.codBanner:SetText(ns.L(codKey, ns.Compat.FormatMoney(cod)))
      self.codBanner:SetTextColor(1, 0.35, 0.32)
    end
    self.codBanner:Show()
  elseif money > 0 then
    self.codBanner:Hide()
    self.moneyBtn:SetText(ns.Compat.FormatMoney(money))
    self.moneyBtn:Show()
  else
    self.codBanner:Hide()
    self.moneyBtn:Hide()
  end

  -- Populate attached item slots (6x2 grid in split-pane Reader; 8x2 for 13..16 Retail items; 12x1 if full-width)
  local availW = posDim(self.frame and self.frame:GetWidth(), 376)
  local singleRow = (availW >= 540 and #present <= 12)
  local cols = singleRow and 12 or (compact and 8 or 6)
  local slotGap = compact and 4 or 6
  local maxSlot = singleRow and 44 or (compact and 36 or 40)
  local slotSize = math.max(28, math.min(maxSlot, math.floor((availW - slotGap * (cols - 1)) / cols)))
  local step = slotSize + slotGap
  local topY = (money > 0 or cod > 0) and (-(38 + boxH + 34)) or (-(38 + boxH + 6))
  for idx, item in ipairs(present) do
    local btn = self.slots[idx]
    if btn then
      local col = (idx - 1) % cols
      local row = math.floor((idx - 1) / cols)
      btn:SetSize(slotSize, slotSize)
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", self.frame, "TOPLEFT", col * step, topY - row * step)
      btn.icon:SetTexture(item.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
      btn.count:SetText((tonumber(item.count) and item.count > 1) and tostring(item.count) or "")
      if type(btn.SetBackdropBorderColor) == "function" then
        if cod > 0 and self.codArmedSlot == item.slot then
          btn:SetBackdropBorderColor(1, 0.25, 0.20, 1)
        else
          btn:SetBackdropBorderColor(qualityBorderColor(item.quality))
        end
      end
      btn.pmAttachSlot = item.slot
      btn:Show()
    end
  end
  for i = #present + 1, ATTACH_MAX do
    if self.slots[i] then
      self.slots[i].pmAttachSlot = nil
      self.slots[i]:Hide()
    end
  end

  -- 2-Row Compact Action Buttons
  local showPad = ns.Compat and ns.Compat.ShouldShowGamepadHints and ns.Compat.ShouldShowGamepadHints()
  local G = ns.Compat and ns.Compat.KeyGlyph
  local canTake = (cod == 0) and (money > 0 or hasItem > 0)
  self.takeBtn:SetText((showPad and canTake and G) and (G("PAD3", 15) .. " " .. ns.L("readerTakeMail")) or ns.L("readerTakeMail"))
  self.takeBtn:SetEnabled(canTake)
  self.takeBtn:SetAlpha(canTake and 1.0 or 0.45)

  local canReplyBool = (canReply and true or false)
  self.replyBtn:SetText((showPad and canReplyBool and G) and (G("PAD4", 15) .. " " .. ns.L("readerReply")) or ns.L("readerReply"))
  self.replyBtn:SetEnabled(canReplyBool)
  self.replyBtn:SetAlpha(canReplyBool and 1.0 or 0.45)

  local canDel = (type(InboxItemCanDelete) == "function" and InboxItemCanDelete(self.mailIndex)) and true or false
  local canAct = (not canDel) or (money == 0 and hasItem == 0 and cod == 0)
  local armed = self.confirmAction ~= nil and GetTime() < (self.confirmUntil or 0)
  if armed then
    self.delBtn:SetText(canDel and ns.L("readerConfirmDel") or ns.L("readerConfirmRet"))
  else
    self.delBtn:SetText(canDel and ns.L("readerDelete") or ns.L("readerReturn"))
  end
  self.delBtn:SetEnabled(canAct)
  self.delBtn:SetAlpha(canAct and 1.0 or 0.45)

  self.backBtn:SetText((showPad and G) and (G("PAD2", 15) .. " " .. ns.L("btnBackToList")) or ns.L("btnBackToList"))
  self:LayoutFooter()
end
