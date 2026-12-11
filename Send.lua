-- PadMail: Send Mail engine — direct WoW C Mail APIs for recipient, 12 live attachments,
-- gold/C.O.D. mode, batch category attach (non-bound only), and taint-free SendMail hook.
local _, ns = ...

local Send = {
  codMode = false, -- false = Send Money, true = C.O.D.
  moneyCopper = 0,
  pendingRecipient = nil,
  lastProfKey = nil,
  confirmSendUntil = 0,
  confirmSendKey = nil,
}
ns.Send = Send

local ATTACH_MAX = ATTACHMENTS_MAX_SEND or 12

-- Hidden scanner tooltip for Classic/Forever soulbound vs Warbound/BoA detection (never touches GameTooltip).
local scanTip
local function ensureScanTip()
  if scanTip then return scanTip end
  scanTip = CreateFrame("GameTooltip", "PadMailScanTooltip", nil, "GameTooltipTemplate")
  scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
  return scanTip
end

local SOULBOUND_STRINGS = {}
local WARBOUND_STRINGS = {}
local boundStringsReady = false
local function initBoundStrings()
  if boundStringsReady then return end
  boundStringsReady = true
  for _, g in ipairs({
    "ITEM_SOULBOUND",
    "ITEM_BIND_ON_PICKUP",
    "ITEM_BIND_QUEST",
  }) do
    local s = _G[g]
    if type(s) == "string" and s ~= "" then
      SOULBOUND_STRINGS[s] = true
    end
  end
  for _, g in ipairs({
    "ITEM_ACCOUNTBOUND",
    "ITEM_BNETACCOUNTBOUND",
    "ITEM_BIND_TO_ACCOUNT",
    "ITEM_BIND_TO_BNETACCOUNT",
    "ITEM_ACCOUNTBOUND_UNTIL_EQUIP",
    "ITEM_BIND_TO_ACCOUNT_UNTIL_EQUIP",
  }) do
    local s = _G[g]
    if type(s) == "string" and s ~= "" then
      WARBOUND_STRINGS[s] = true
    end
  end
end

local function isBagItemBound(bag, slot, isBoundFlag)
  local loc = nil
  if type(ItemLocation) == "table" and type(ItemLocation.CreateFromBagAndSlot) == "function" then
    local okLoc, l = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if okLoc and l then loc = l end
  end
  -- Warbound-until-Equipped items are explicitly mailable to alts.
  if loc and type(C_Item) == "table" and type(C_Item.IsBoundToAccountUntilEquip) == "function" then
    local okW, isWuE = pcall(C_Item.IsBoundToAccountUntilEquip, loc)
    if okW and isWuE == true then return false end
  end

  initBoundStrings()
  local tip = ensureScanTip()
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:ClearLines()
  local ok = pcall(tip.SetBagItem, tip, bag, slot)
  if ok then
    local lines = tip:NumLines() or 0
    for i = 2, math.min(lines, 8) do
      local left = _G["PadMailScanTooltipTextLeft" .. i]
      local text = left and left:GetText()
      if type(text) == "string" then
        if WARBOUND_STRINGS[text] then return false end
        if SOULBOUND_STRINGS[text] then return true end
      end
    end
  end

  if isBoundFlag == true then return true end
  if loc and type(C_Item) == "table" and type(C_Item.IsBound) == "function" then
    local okB, bound = pcall(C_Item.IsBound, loc)
    if okB and bound == true then return true end
  end
  return false
end

function Send:GetAttachment(slot)
  if type(GetSendMailItem) ~= "function" then return nil end
  local name, itemID, texture, count, quality = GetSendMailItem(slot)
  local hasName = type(name) == "string" and name ~= ""
  local hasID = type(itemID) == "number" and itemID > 0
  local hasTex = (type(texture) == "number" and texture > 0) or (type(texture) == "string" and texture ~= "")
  if not (hasName or hasID or hasTex) then return nil end
  return {
    slot = slot,
    name = name or "",
    itemID = itemID,
    texture = texture,
    count = tonumber(count) or 1,
    quality = tonumber(quality) or 1,
  }
end

function Send:CountAttachments()
  local used = 0
  for i = 1, ATTACH_MAX do
    if self:GetAttachment(i) then used = used + 1 end
  end
  return used
end

function Send:FirstAttachmentName()
  for i = 1, ATTACH_MAX do
    local a = self:GetAttachment(i)
    if a and a.name ~= "" then
      return a.count > 1 and (a.name .. " (" .. a.count .. ")") or a.name
    end
  end
  return nil
end

function Send:GetPostage()
  if type(GetSendMailPrice) == "function" then
    return tonumber(GetSendMailPrice()) or 30
  end
  return 30
end

local BLIZZ_SEND_EDITS = {
  "SendMailNameEditBox",
  "SendMailSubjectEditBox",
  "SendMailBodyEditBox",
  "SendMailMoneyGold",
  "SendMailMoneySilver",
  "SendMailMoneyCopper",
}

local function clearHiddenBlizzMailFocus()
  for _, name in ipairs(BLIZZ_SEND_EDITS) do
    local eb = _G[name]
    if type(eb) == "table" and type(eb.HasFocus) == "function" and eb:HasFocus() then
      pcall(eb.ClearFocus, eb)
    end
  end
end

function Send:HookHiddenBlizzEdits()
  self.hookedBlizzEdits = self.hookedBlizzEdits or {}
  for _, name in ipairs(BLIZZ_SEND_EDITS) do
    local eb = _G[name]
    if type(eb) == "table" and type(eb.HookScript) == "function" and not self.hookedBlizzEdits[name] then
      self.hookedBlizzEdits[name] = true
      eb:HookScript("OnEditFocusGained", function(selfEdit)
        if ns.Panel and ns.Panel.blizzardSuppressed and type(selfEdit.ClearFocus) == "function" then
          pcall(selfEdit.ClearFocus, selfEdit)
        end
      end)
    end
  end
end

-- Ensures Blizzard's hidden SendMailFrame is shown in the background when on our Send tab
-- so right-clicking items in bags automatically attaches them to the 12 send slots.
function Send:SyncHiddenSendFrame(active)
  if not (_G.MailFrame and _G.MailFrame:IsShown()) then return end
  self:HookHiddenBlizzEdits()
  if active then
    if _G.InboxFrame and _G.InboxFrame:IsShown() then _G.InboxFrame:Hide() end
    if _G.OpenMailFrame and _G.OpenMailFrame:IsShown() then _G.OpenMailFrame:Hide() end
    if _G.SendMailFrame and not _G.SendMailFrame:IsShown() then _G.SendMailFrame:Show() end
    -- Clear Blizzard's hidden SendMail editboxes immediately so they never steal keyboard/pad focus!
    clearHiddenBlizzMailFocus()
  else
    if _G.SendMailFrame and _G.SendMailFrame:IsShown() then _G.SendMailFrame:Hide() end
    if _G.InboxFrame and not _G.InboxFrame:IsShown() then _G.InboxFrame:Show() end
  end
end

function Send:ApplyMoneyToAPI()
  local amt = math.max(0, math.floor(tonumber(self.moneyCopper) or 0))
  self.moneyCopper = amt
  if self.codMode then
    if type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, 0) end
    if type(SetSendMailCOD) == "function" then pcall(SetSendMailCOD, amt) end
  else
    if type(SetSendMailCOD) == "function" then pcall(SetSendMailCOD, 0) end
    if type(SetSendMailMoney) == "function" then pcall(SetSendMailMoney, amt) end
  end
end

function Send:DisarmConfirm()
  self.confirmSendUntil = 0
  self.confirmSendKey = nil
end

function Send:IsConfirmArmed()
  return (self.confirmSendUntil or 0) > GetTime() and (self.moneyCopper or 0) > 0
end

function Send:ToggleCODMode()
  self.codMode = not self.codMode
  self:DisarmConfirm()
  self:ApplyMoneyToAPI()
  ns.Compat.PlaySound("click")
end

function Send:AddGold(goldDelta)
  self:DisarmConfirm()
  if goldDelta == 0 then
    self.moneyCopper = 0
    self:ApplyMoneyToAPI()
    ns.Compat.PlaySound("click")
    return
  end
  local deltaCopper = goldDelta * 10000
  local target = (self.moneyCopper or 0) + deltaCopper
  if not self.codMode then
    local playerMoney = (type(GetMoney) == "function" and GetMoney()) or 0
    local maxSend = math.max(0, playerMoney - self:GetPostage())
    target = math.min(maxSend, target)
  end
  self.moneyCopper = math.max(0, target)
  self:ApplyMoneyToAPI()
  ns.Compat.PlaySound("click")
end

function Send:ClickSlot(slot)
  if type(ClickSendMailItemButton) ~= "function" then return end
  self:DisarmConfirm()
  local hasItem = self:GetAttachment(slot) ~= nil
  if hasItem and not (type(CursorHasItem) == "function" and CursorHasItem()) then
    pcall(ClickSendMailItemButton, slot, true)
  else
    pcall(ClickSendMailItemButton, slot)
  end
  ns.Compat.PlaySound("click")
end

function Send:ClearAttachments()
  local cleared = 0
  self:DisarmConfirm()
  self.lastProfKey = nil
  if type(ClickSendMailItemButton) == "function" then
    for i = 1, ATTACH_MAX do
      if self:GetAttachment(i) then
        pcall(ClickSendMailItemButton, i, true)
        cleared = cleared + 1
      end
    end
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  ns.Compat.PlaySound("click")
  return cleared
end

local function itemMatchesCategory(category, classID, subClassID, quality, bindType)
  if category == "trade" then
    return classID == 7
  elseif category == "boe" then
    local isEquip = (classID == 2 or classID == 4)
    local isGoodQuality = (tonumber(quality) or 0) >= 2
    local isBoE = (bindType == 2)
    return isEquip and isGoodQuality and isBoE
  elseif category == "consumable" then
    return classID == 0
  end
  return false
end

local function itemMatchesProfession(prof, classID, subClassID)
  if type(prof) ~= "table" then return false end
  if classID == 7 and type(prof.tradeSub) == "table" and prof.tradeSub[subClassID] then
    return true
  end
  if classID == 9 and prof.recipeSub and subClassID == prof.recipeSub then
    return true
  end
  if type(prof.itemClasses) == "table" and prof.itemClasses[classID] then
    return true
  end
  return false
end

-- Shared DRY bag scanner for both Quick Attach categories and Profession Auto-Mail.
local function attachMatching(self, predicate, emptyMsg)
  if not ns.mailOpen then return 0, ns.L("chatNeedMailbox") end
  local used = self:CountAttachments()
  if used >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return 0, ns.L("sendSlotsFull")
  end

  if type(ClearCursor) == "function" then pcall(ClearCursor) end

  local added = 0
  local maxBag = ns.Compat.GetMaxSendBagIndex()
  for bag = 0, maxBag do
    local numSlots = ns.Compat.GetBagNumSlots(bag)
    for slot = 1, numSlots do
      if used >= ATTACH_MAX then break end
      local itemID, link, _, locked, isBound, bagQuality = ns.Compat.GetBagItemInfo(bag, slot)
      if itemID and not locked then
        local _, _, infoQuality, _, _, _, _, _, _, _, _, classID, subClassID, bindType = ns.Compat.GetItemInfo(link or itemID)
        if classID == nil then
          local _, _, _, _, _, instClassID, instSubClassID = ns.Compat.GetItemInfoInstant(link or itemID)
          classID, subClassID = instClassID, instSubClassID
        end
        local quality = infoQuality or bagQuality or 1
        if classID ~= nil and predicate(classID, subClassID or 0, quality, bindType) and not isBagItemBound(bag, slot, isBound) then
          ns.Compat.PickupBagItem(bag, slot)
          if type(CursorHasItem) ~= "function" or CursorHasItem() then
            if type(ClickSendMailItemButton) == "function" then
              local before = self:CountAttachments()
              pcall(ClickSendMailItemButton)
              local after = self:CountAttachments()
              if after > before then
                added = added + (after - before)
                used = after
              end
            end
          end
          if type(ClearCursor) == "function" and type(CursorHasItem) == "function" and CursorHasItem() then
            pcall(ClearCursor)
          end
        end
      end
    end
    if used >= ATTACH_MAX then break end
  end

  if added > 0 then
    ns.Compat.PlaySound("click")
    return added, ns.L("sendAttachedMsg", added)
  end
  return 0, emptyMsg or ns.L("sendNothingAttach")
end

function Send:AttachCategory(category)
  self.lastProfKey = nil
  return attachMatching(self, function(classID, subClassID, quality, bindType)
    return itemMatchesCategory(category, classID, subClassID, quality, bindType)
  end, ns.L("sendNothingAttach"))
end

function Send:AttachBagSlot(bag, slot)
  if not ns.mailOpen or ns.Compat.InCombat() then return false end
  if self:CountAttachments() >= ATTACH_MAX then
    ns.Compat.PlaySound("warn")
    return false
  end
  local itemID, _, _, locked, isBound = ns.Compat.GetBagItemInfo(bag, slot)
  if not itemID or locked or isBagItemBound(bag, slot, isBound) then
    return false
  end
  if ns.Panel and ns.Panel.frame and ns.Panel.frame:IsShown() and ns.Panel.activeTab ~= "send" then
    ns.Panel:SelectTab("send")
  else
    self:SyncHiddenSendFrame(true)
  end
  if type(ClearCursor) == "function" then pcall(ClearCursor) end
  ns.Compat.PickupBagItem(bag, slot)
  local attached = false
  if (type(CursorHasItem) ~= "function" or CursorHasItem()) and type(ClickSendMailItemButton) == "function" then
    local before = self:CountAttachments()
    pcall(ClickSendMailItemButton)
    local after = self:CountAttachments()
    attached = (after > before)
  end
  if type(ClearCursor) == "function" and type(CursorHasItem) == "function" and CursorHasItem() then
    pcall(ClearCursor)
  end
  if attached then
    if ns.Panel and ns.Panel.sendUI and ns.Panel.sendUI.subjEdit and ns.Panel.sendUI.subjEdit:GetText() == "" then
      local first = self:FirstAttachmentName()
      if first then ns.Panel.sendUI.subjEdit:SetText(first) end
    end
    if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh()
    elseif ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
    ns.Compat.PlaySound("click")
  end
  return attached
end

function Send:AttachProfession(profKey)
  local prof = ns.PROFESSION_BY_KEY and ns.PROFESSION_BY_KEY[profKey]
  if not prof then return 0, ns.L("sendNothingAttach") end
  if self.lastProfKey and self.lastProfKey ~= profKey and self:CountAttachments() > 0 then
    self:ClearAttachments()
  end
  self.lastProfKey = profKey
  local added, msg = attachMatching(self, function(classID, subClassID)
    return itemMatchesProfession(prof, classID, subClassID)
  end, ns.L("profNoItemsMsg", ns.L(prof.labelKey)))
  return added, msg
end

function Send:CapturePendingAttachments()
  local list = {}
  for i = 1, ATTACH_MAX do
    local att = self:GetAttachment(i)
    if att then
      local link = type(GetSendMailItemLink) == "function" and GetSendMailItemLink(i) or nil
      local id = att.itemID or (type(link) == "string" and tonumber(link:match("item:(%d+)"))) or nil
      local infoName, _, infoQual, _, _, _, _, _, _, infoTex = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
      if (link or id) and ns.Compat and ns.Compat.GetItemInfo then
        infoName, _, infoQual, _, _, _, _, _, _, infoTex = ns.Compat.GetItemInfo(link or id)
      end
      list[#list + 1] = {
        id = id,
        name = (type(att.name) == "string" and att.name ~= "" and att.name) or infoName or (type(link) == "string" and link:match("%[(.-)%]")) or ("Item #" .. tostring(id or 0)),
        icon = att.texture or infoTex or "Interface\\Icons\\INV_Misc_QuestionMark",
        link = link,
        quality = tonumber(att.quality) or tonumber(infoQual) or 1,
        count = math.max(1, tonumber(att.count) or 1),
      }
    end
  end
  return list
end

function Send:Submit(recipient, subject, body)
  recipient = tostring(recipient or ""):match("^%s*(.-)%s*$"):gsub("%s+", " ")
  subject = tostring(subject or ""):match("^%s*(.-)%s*$")
  body = tostring(body or "")

  if recipient == "" then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendNeedRecipient")
  end

  if ns.IsSelfName(recipient) then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendSelfError")
  end

  local attCount = self:CountAttachments()
  if subject == "" then
    local goldFallback = self.moneyCopper > 0 and string.format("%dg %ds %dc",
      math.floor(self.moneyCopper / 10000), math.floor((self.moneyCopper % 10000) / 100), self.moneyCopper % 100) or nil
    subject = self:FirstAttachmentName() or goldFallback or "Mail"
  end

  if self.codMode and attCount == 0 then
    self:DisarmConfirm()
    ns.Compat.PlaySound("warn")
    return false, ns.L("sendCodNeedItem")
  end

  -- Double-press confirmation guard whenever sending money or setting C.O.D.
  if (self.moneyCopper or 0) > 0 then
    local now = GetTime()
    local key = ns.Compat.LowerUTF8(recipient) .. "|" .. tostring(self.moneyCopper) .. "|" .. tostring(self.codMode)
    if self.confirmSendKey ~= key or now >= (self.confirmSendUntil or 0) then
      self.confirmSendKey = key
      self.confirmSendUntil = now + 4.0
      ns.Compat.PlaySound("warn")
      ns.ScheduleOnce("send_confirm", 4.1, function()
        if Send.confirmSendUntil and GetTime() >= Send.confirmSendUntil then
          Send:DisarmConfirm()
          if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
        end
      end)
      return false, ns.L("sendConfirmSub", ns.Compat.FormatMoney(self.moneyCopper))
    end
  end
  self:DisarmConfirm()

  self:ApplyMoneyToAPI()
  if type(SendMail) ~= "function" then return false, "SendMail API unavailable" end
  self.pendingRecipient = recipient
  self.pendingAttachments = self:CapturePendingAttachments()
  self._padMailSending = true
  pcall(SendMail, recipient, subject, body)
  self._padMailSending = false
  ns.Compat.PlaySound("click")
  return true, ns.L("sendSending", recipient)
end

-- Note: never call ClearSendMail() from MAIL_SEND_SUCCESS! In WoW, ClearSendMail() fires
-- MAIL_SEND_SUCCESS synchronously and would recurse infinitely into a C stack overflow.
function Send:ResetState()
  self.moneyCopper = 0
  self.codMode = false
  self.pendingRecipient = nil
  self.pendingAttachments = nil
  self.lastProfKey = nil
  self:DisarmConfirm()
end

function Send:OnSendSuccess()
  if self.pendingRecipient then
    ns.RecordRecentRecipient(self.pendingRecipient)
    if self.pendingAttachments and #self.pendingAttachments > 0 and ns.RecordOptimisticAltMail then
      ns.RecordOptimisticAltMail(self.pendingRecipient, self.pendingAttachments)
    end
  end
  self:ResetState()
  clearHiddenBlizzMailFocus()
end

function Send:OnMailClosed()
  self:ResetState()
end

function Send:OnUIError(_, errMsg)
  if not self.pendingRecipient then return end
  self.pendingRecipient = nil
  self.pendingAttachments = nil
  if type(errMsg) == "string" and errMsg ~= "" then
    ns.Compat.PlaySound("warn")
    if ns.Panel then
      ns.Panel.sendFeedback = ns.L("sendError", errMsg)
      if ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
    end
  end
end

function Send:InstallHooks()
  if self.hooked then return end
  self.hooked = true
  if type(hooksecurefunc) == "function" and type(SendMail) == "function" then
    hooksecurefunc("SendMail", function(target)
      if not Send._padMailSending and type(target) == "string" and target ~= "" then
        Send.pendingRecipient = target
        Send.pendingAttachments = Send:CapturePendingAttachments()
      end
    end)
  end
end
