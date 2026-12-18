-- PadMail: Inbox scanner and safe throttled batch collection engine.
-- Modes: "all", "money", "expiring", "ah", "clean".
local _, ns = ...

local Engine = {
  running = false,
  mode = nil,
  waitingRefresh = false,
  refreshUntil = 0,
  lastActionTime = 0,
  stepPending = false,
  stepSentAt = 0,
  targetCount = 0,
  doneCount = 0,
  itemsTaken = 0,
  mailsDeleted = 0,
  startMoney = 0,
  bagsHitLimit = false,
  skipped = {},
  retries = {},
  lastSummary = nil,
  statusText = nil,
  stats = {
    numItems = 0,
    totalItems = 0,
    totalMoney = 0,
    totalAttachments = 0,
    allEligible = 0,
    moneyEligible = 0,
    expiring = 0,
    ahEligible = 0,
    cleanEligible = 0,
    codCount = 0,
    freeSlots = 0,
  },
}
ns.Engine = Engine

local ATTACH_MAX = ATTACHMENTS_MAX_RECEIVE or 12
local STEP_TIMEOUT = 1.6
local REFRESH_COOLDOWN = 62 -- Blizzard CheckInbox server throttle window (seconds)

------------------------------------------------------------------------
-- Localized Auction House subject patterns
------------------------------------------------------------------------

local ahPatterns = nil

local function buildAHPatterns()
  if ahPatterns then return ahPatterns end
  ahPatterns = {}
  local globals = {
    "AUCTION_EXPIRED_MAIL_SUBJECT",
    "AUCTION_SOLD_MAIL_SUBJECT",
    "AUCTION_WON_MAIL_SUBJECT",
    "AUCTION_OUTBID_MAIL_SUBJECT",
    "AUCTION_REMOVED_MAIL_SUBJECT",
    "AUCTION_INVOICE_MAIL_SUBJECT",
  }
  for _, name in ipairs(globals) do
    local fmt = _G[name]
    if type(fmt) == "string" and fmt ~= "" then
      local pat = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
      pat = pat:gsub("%%%%s", ".*"):gsub("%%%%d", "[0-9]+")
      ahPatterns[#ahPatterns + 1] = "^" .. pat .. "$"
    end
  end
  return ahPatterns
end

local function isAHMail(index, sender, subject)
  if type(GetInboxInvoiceInfo) == "function" then
    local ok, invType = pcall(GetInboxInvoiceInfo, index)
    if ok and type(invType) == "string" and invType ~= "" then
      return true, invType
    end
  end
  if type(subject) == "string" and subject ~= "" then
    for _, pat in ipairs(buildAHPatterns()) do
      if subject:match(pat) then return true, nil end
    end
  end
  if type(sender) == "string" and sender ~= "" then
    local low = ns.Compat.LowerUTF8(sender)
    if low:find("auction house", 1, true) or low:find("auktionshaus", 1, true)
        or low:find("dom aukcyjny", 1, true) or low:find("hôtel des ventes", 1, true)
        or low:find("casa de subastas", 1, true) or low:find("casa de leilões", 1, true)
        or low:find("casa d'aste", 1, true) or low:find("аукционный дом", 1, true)
        or low:find("경매장", 1, true) or low:find("拍卖行", 1, true)
        or low:find("拍賣場", 1, true) then
      return true, nil
    end
  end
  return false, nil
end

function Engine.IsExpiring(daysLeft)
  local limit = (ns.db and tonumber(ns.db.expiringDays)) or 3
  return math.floor(tonumber(daysLeft) or 30) <= limit
end

------------------------------------------------------------------------
-- Mail inspection & eligibility
------------------------------------------------------------------------

local scanScratch = {}

local function readMail(index, target)
  if type(GetInboxHeaderInfo) ~= "function" then return nil end
  local _, _, sender, subject, money, cod, daysLeft, hasItem, wasRead, wasReturned, textCreated, canReply, isGM = GetInboxHeaderInfo(index)
  if sender == nil and subject == nil and money == nil and hasItem == nil then return nil end
  money = tonumber(money) or 0
  cod = tonumber(cod) or 0
  daysLeft = tonumber(daysLeft) or 30
  hasItem = tonumber(hasItem) or 0
  local isAH, invType = isAHMail(index, sender, subject)
  local m = target or {}
  m.index = index
  m.sender = sender or ""
  m.subject = subject or ""
  m.money = money
  m.cod = cod
  m.daysLeft = daysLeft
  m.hasItem = hasItem
  m.wasRead = wasRead and true or false
  m.wasReturned = wasReturned and true or false
  m.textCreated = textCreated and true or false
  m.canReply = canReply and true or false
  m.isGM = isGM and true or false
  m.isAH = isAH
  m.invType = invType
  return m
end

local function mailFingerprint(m, attachSlot)
  return string.format("%s|%s|%d|%d|%d|%d",
    m.sender, m.subject, m.money, m.hasItem, math.floor(m.daysLeft * 100), attachSlot or 0)
end

local function isCleanable(m)
  if m.cod > 0 or m.money > 0 or m.hasItem > 0 then return false end
  if m.isGM or m.textCreated then return false end
  if m.invType == "seller_temp_invoice" then return false end
  if ns.db and ns.db.skipUnreadClean and not m.wasRead then return false end
  return true
end

local function matchesMode(m, mode)
  if mode == "clean" then
    return isCleanable(m)
  end
  if m.cod > 0 then return false end
  local hasLoot = (m.money > 0) or (m.hasItem > 0)
  if not hasLoot then return false end

  if mode == "all" then
    return true
  elseif mode == "money" then
    return m.money > 0
  elseif mode == "expiring" then
    return Engine.IsExpiring(m.daysLeft)
  elseif mode == "ah" then
    return m.isAH
  end
  return false
end

function Engine:RefreshBagSlots()
  if type(self.stats) == "table" then
    self.stats.freeSlots = ns.Compat.CountFreeBagSlots()
  end
end

function Engine:Scan()
  local numItems, totalItems = 0, 0
  if type(GetInboxNumItems) == "function" then
    local n, t = GetInboxNumItems()
    numItems = tonumber(n) or 0
    totalItems = tonumber(t) or numItems
  end
  local s = self.stats
  s.numItems = numItems
  s.totalItems = totalItems
  s.totalMoney = 0
  s.totalAttachments = 0
  s.allEligible = 0
  s.moneyEligible = 0
  s.expiring = 0
  s.ahEligible = 0
  s.cleanEligible = 0
  s.codCount = 0
  s.freeSlots = ns.Compat.CountFreeBagSlots()

  for i = 1, numItems do
    local m = readMail(i, scanScratch)
    if m then
      if m.cod > 0 then
        s.codCount = s.codCount + 1
      else
        if m.money > 0 then
          s.totalMoney = s.totalMoney + m.money
          s.moneyEligible = s.moneyEligible + 1
        end
        if m.hasItem > 0 then
          s.totalAttachments = s.totalAttachments + m.hasItem
        end
        if m.money > 0 or m.hasItem > 0 then
          s.allEligible = s.allEligible + 1
          if Engine.IsExpiring(m.daysLeft) then
            s.expiring = s.expiring + 1
          end
          if m.isAH then
            s.ahEligible = s.ahEligible + 1
          end
        end
        if isCleanable(m) then
          s.cleanEligible = s.cleanEligible + 1
        end
      end
    end
  end

  self.stats = s
  return s
end

------------------------------------------------------------------------
-- Collector state machine
------------------------------------------------------------------------

local tickerFrame = CreateFrame("Frame")
tickerFrame:Hide()

function Engine:IsRunning()
  return self.running == true
end

function Engine:GetProgress()
  if not self.running then return 0, 0, 0 end
  local total = math.max(1, self.targetCount)
  local pct = math.max(0, math.min(1, self.doneCount / total))
  return pct, self.doneCount, self.targetCount
end

local function formatRunSummary(mode, moneyDelta, itemsTaken, mailsDone, mailsDeleted)
  if mode == "clean" then
    return ns.L("statusDoneClean", mailsDeleted)
  elseif moneyDelta > 0 and itemsTaken > 0 then
    return ns.L("statusDone", ns.Compat.FormatMoney(moneyDelta), itemsTaken, mailsDone)
  elseif moneyDelta > 0 then
    return ns.L("statusDoneMoney", ns.Compat.FormatMoney(moneyDelta), mailsDone)
  elseif itemsTaken > 0 then
    return ns.L("statusDoneItems", itemsTaken, mailsDone)
  end
  return ns.L("statusNothingMatch")
end

function Engine:Finish(reason)
  local wasRunning = self.running
  local mode = self.mode
  local curMoney = (type(GetMoney) == "function" and GetMoney()) or self.startMoney
  local moneyDelta = math.max(0, curMoney - (self.startMoney or 0))
  local items = self.itemsTaken or 0
  local done = self.doneCount or 0
  local deleted = self.mailsDeleted or 0
  local hitLimit = self.bagsHitLimit

  self.running = false
  self.mode = nil
  self.waitingRefresh = false
  self.stepPending = false
  self.currentFP = nil
  self.currentAction = nil
  self.currentMailIndex = nil
  self.lastMoneyMailIndex = nil
  tickerFrame:Hide()

  self:Scan()

  if not wasRunning then
    if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
    return
  end

  local summary
  if reason == "stopped" then
    summary = ns.L("statusStopped")
    if moneyDelta > 0 or items > 0 or deleted > 0 then
      summary = summary .. " " .. formatRunSummary(mode, moneyDelta, items, done, deleted)
    end
  elseif reason == "more_skipped" then
    local behind = math.max(0, (self.stats.totalItems or 0) - (self.stats.numItems or 0))
    summary = ns.L("statusMoreSkipped", self.stats.numItems or 0, behind)
    if moneyDelta > 0 or items > 0 or deleted > 0 then
      summary = formatRunSummary(mode, moneyDelta, items, done, deleted) .. " " .. summary
    end
  elseif reason == "closed" then
    summary = nil
  else
    summary = formatRunSummary(mode, moneyDelta, items, done, deleted)
    if hitLimit and mode ~= "money" and mode ~= "clean" then
      summary = ns.L("statusBagsLimit", self.stats.freeSlots) .. " " .. summary
    end
  end

  if summary then
    self.lastSummary = summary
    self.statusText = summary
    if ns.db and ns.db.printSummary and reason ~= "closed" then
      ns.Print(summary)
    end
    if reason ~= "closed" then
      ns.Compat.PlaySound((hitLimit or reason == "more_skipped") and "warn" or "done")
    end
  end

  if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh()
  elseif ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
end

function Engine:Stop(notify)
  if not self.running then return end
  self:Finish(notify and "stopped" or "closed")
end

-- Picks the next eligible mail (scanning bottom-to-top so indices stay stable).
function Engine:FindNextAction()
  local numItems = (type(GetInboxNumItems) == "function" and GetInboxNumItems()) or 0
  local keepFree = (ns.db and tonumber(ns.db.keepFreeSlots)) or 0
  local moneyWhenFull = not ns.db or ns.db.moneyWhenFull ~= false
  local freeSlots = ns.Compat.CountFreeBagSlots()
  local canTakeItem = (not self.bagsHitLimit) and (freeSlots > keepFree)

  for i = numItems, 1, -1 do
    local m = readMail(i, scanScratch)
    if m and matchesMode(m, self.mode) then
      if self.mode == "clean" then
        local fp = mailFingerprint(m, 0)
        if not self.skipped[fp] then
          return { kind = "delete", index = i, fp = fp, mail = m }
        end
      elseif self.mode == "money" then
        local fp = mailFingerprint(m, 0)
        if m.money > 0 and not self.skipped[fp] then
          return { kind = "money", index = i, fp = fp, mail = m }
        end
      else
        -- Modes: all, expiring, ah
        -- 1. If mail has money and (no items, OR bags blocked with moneyWhenFull, OR keepFree > 0), take money cleanly first.
        if m.money > 0 and (m.hasItem == 0 or not canTakeItem or keepFree > 0 or self.useSlotBySlot) then
          if m.hasItem == 0 or canTakeItem or moneyWhenFull then
            local fp = mailFingerprint(m, 0)
            if not self.skipped[fp] then
              return { kind = "money", index = i, fp = fp, mail = m }
            end
          end
        end

        -- 2. Take items if bag space permits.
        if m.hasItem > 0 then
          if canTakeItem then
            if keepFree == 0 and not self.useSlotBySlot and type(AutoLootMailItem) == "function" then
              local fp = mailFingerprint(m, 0)
              if not self.skipped[fp] then
                return { kind = "autoloot", index = i, fp = fp, mail = m }
              end
            else
              -- Slot-by-slot loot for strict bag reserve enforcement or after a single-item failure.
              for slot = ATTACH_MAX, 1, -1 do
                local name = type(GetInboxItem) == "function" and GetInboxItem(i, slot) or nil
                if name then
                  local fp = mailFingerprint(m, slot)
                  if not self.skipped[fp] then
                    return { kind = "item", index = i, slot = slot, fp = fp, mail = m }
                  end
                end
              end
            end
          else
            self.bagsHitLimit = true
          end
        end
      end
    end
  end

  return nil
end

function Engine:Step()
  if not self.running or not ns.mailOpen then
    self:Finish("closed")
    return
  end

  local now = GetTime()

  -- Waiting for server CheckInbox batch refresh?
  if self.waitingRefresh then
    local left = math.ceil(math.max(0, self.refreshUntil - now))
    if now >= self.refreshUntil then
      self.waitingRefresh = false
      self.lastWaitLeft = nil
      self.awaitingRefreshResult = true
      self.preRefreshDone = self.doneCount
      self.preRefreshItems = self.itemsTaken
      self.preRefreshNum = self.stats.numItems
      if type(CheckInbox) == "function" then
        self.lastRefreshCall = now
        pcall(CheckInbox)
      end
      self.stepPending = true
      self.stepSentAt = now
      self.currentAction = "refresh"
      if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh() end
    elseif left ~= self.lastWaitLeft then
      self.lastWaitLeft = left
      self.statusText = ns.L("statusWaitingRefresh", left)
      if ns.Panel and ns.Panel.UpdateTrayText then ns.Panel:UpdateTrayText() end
    end
    return
  end

  -- Wait for in-flight mail action to complete or time out.
  if self.stepPending then
    if self.stepConfirmedAt and (now - self.stepConfirmedAt >= 0.30) then
      self.stepPending = false
      self.stepConfirmedAt = nil
    elseif now - self.stepSentAt < STEP_TIMEOUT then
      return
    else
      -- Timed out: bump retry counter or skip this mail.
      self.stepPending = false
      self.stepConfirmedAt = nil
      if self.currentFP then
        self.retries[self.currentFP] = (self.retries[self.currentFP] or 0) + 1
        if self.retries[self.currentFP] >= 2 then
          if self.currentAction == "autoloot" then
            -- Fall back to slot-by-slot so one unique item doesn't block other attachments.
            self.useSlotBySlot = true
          else
            self.skipped[self.currentFP] = true
          end
        end
      end
    end
  end

  local interval = (ns.db and tonumber(ns.db.lootInterval)) or 0.25
  if now - self.lastActionTime < interval then return end

  local action = self:FindNextAction()
  if not action then
    -- Check if more mails wait beyond the 50-mail inbox cap.
    self:Scan()
    if self.stats.totalItems > self.stats.numItems
        and (ns.db and ns.db.autoRefresh)
        and (not self.bagsHitLimit or (ns.db.moneyWhenFull and self.mode ~= "clean")) then
      -- Guard against infinite 62s loop: server CheckInbox cannot load mail #51 when all 50 visible slots
      -- remain occupied (e.g. Take Only Money leaving item mails, or 50 C.O.D./skipped mails), nor if a
      -- prior refresh yielded zero new eligible actions.
      local noProgressAfterRefresh = self.awaitingRefreshResult
        and self.doneCount == (self.preRefreshDone or 0)
        and self.itemsTaken == (self.preRefreshItems or 0)
      if self.stats.numItems >= 50 or noProgressAfterRefresh then
        self.awaitingRefreshResult = false
        self:Finish("more_skipped")
        return
      end

      local lastRef = self.lastRefreshCall or 0
      if now - lastRef >= REFRESH_COOLDOWN and type(CheckInbox) == "function" then
        self.lastRefreshCall = now
        self.waitingRefresh = false
        self.awaitingRefreshResult = true
        self.preRefreshDone = self.doneCount
        self.preRefreshItems = self.itemsTaken
        self.preRefreshNum = self.stats.numItems
        self.stepPending = true
        self.stepSentAt = now
        self.currentAction = "refresh"
        pcall(CheckInbox)
        self.statusText = ns.L("statusWaitingRefresh", 1)
        if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
        return
      else
        self.waitingRefresh = true
        self.preRefreshNum = self.stats.numItems
        self.refreshUntil = math.max(now + 2, lastRef + REFRESH_COOLDOWN)
        self.statusText = ns.L("statusWaitingRefresh", math.ceil(self.refreshUntil - now))
        if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
        return
      end
    end
    self:Finish("done")
    return
  end

  self.awaitingRefreshResult = false

  self.lastActionTime = now
  self.stepPending = true
  self.stepConfirmedAt = nil
  self.stepSentAt = now
  self.currentFP = action.fp
  self.currentAction = action.kind
  self.currentMailIndex = action.index
  self.currentMailHadItems = action.mail.hasItem

  if action.kind == "delete" then
    self.statusText = ns.L("statusCleaning", self.doneCount + 1, math.max(self.targetCount, self.doneCount + 1))
    if type(DeleteInboxItem) == "function" then pcall(DeleteInboxItem, action.index) end
  elseif action.kind == "money" then
    self.statusText = ns.L("statusCollecting", self.doneCount + 1, math.max(self.targetCount, self.doneCount + 1))
    if type(TakeInboxMoney) == "function" then pcall(TakeInboxMoney, action.index) end
  elseif action.kind == "item" then
    self.statusText = ns.L("statusCollecting", self.doneCount + 1, math.max(self.targetCount, self.doneCount + 1))
    if type(TakeInboxItem) == "function" then pcall(TakeInboxItem, action.index, action.slot) end
  elseif action.kind == "autoloot" then
    self.statusText = ns.L("statusCollecting", self.doneCount + 1, math.max(self.targetCount, self.doneCount + 1))
    if type(AutoLootMailItem) == "function" then pcall(AutoLootMailItem, action.index) end
  end

  if ns.Panel and ns.Panel.RequestRefresh then ns.Panel:RequestRefresh()
  elseif ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
end

tickerFrame:SetScript("OnUpdate", function()
  if Engine.running then
    Engine:Step()
  else
    tickerFrame:Hide()
  end
end)

function Engine:Start(mode)
  if not ns.mailOpen then
    ns.Print(ns.L("chatNeedMailbox"))
    return false
  end
  if self.running then
    if self.mode == mode then
      self:Stop(true)
      return false
    end
    self:Stop(false)
  end

  self:Scan()
  local count = 0
  if mode == "all" then count = self.stats.allEligible
  elseif mode == "money" then count = self.stats.moneyEligible
  elseif mode == "expiring" then count = self.stats.expiring
  elseif mode == "ah" then count = self.stats.ahEligible
  elseif mode == "clean" then count = self.stats.cleanEligible
  end

  if count <= 0 then
    local msg = mode == "clean" and ns.L("statusNothingClean") or ns.L("statusNothingMatch")
    self.statusText = msg
    ns.Print(msg)
    if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
    return false
  end

  self.running = true
  self.mode = mode
  self.waitingRefresh = false
  self.awaitingRefreshResult = false
  self.preRefreshDone = 0
  self.preRefreshItems = 0
  self.preRefreshNum = 0
  self.stepPending = false
  self.useSlotBySlot = false
  self.bagsHitLimit = false
  self.skipped = {}
  self.retries = {}
  self.targetCount = count
  self.doneCount = 0
  self.itemsTaken = 0
  self.mailsDeleted = 0
  self.currentMailIndex = nil
  self.lastMoneyMailIndex = nil
  self.startMoney = (type(GetMoney) == "function" and GetMoney()) or 0
  self.lastActionTime = 0
  self.statusText = mode == "clean"
    and ns.L("statusCleaning", 0, count)
    or ns.L("statusCollecting", 0, count)

  tickerFrame:Show()
  self:Step()
  if ns.Panel and ns.Panel.Refresh then ns.Panel:Refresh() end
  return true
end

------------------------------------------------------------------------
-- Event callbacks from Core.lua
------------------------------------------------------------------------

function Engine:OnMailShow()
  self.lastRefreshCall = GetTime()
  self.statusText = nil
  self:Scan()
end

function Engine:OnMailClosed()
  if self.running then self:Finish("closed") end
end

function Engine:OnInboxUpdate()
  self:Scan()
  if self.running then
    if self.waitingRefresh and self.stats.numItems > (self.preRefreshNum or 0) then
      self.waitingRefresh = false
    end
    if self.stepPending then
      self.stepPending = false
      self.stepConfirmedAt = nil
      if self.currentAction == "delete" then
        self.mailsDeleted = self.mailsDeleted + 1
        self.doneCount = self.doneCount + 1
      elseif self.currentAction == "item" then
        self.itemsTaken = self.itemsTaken + 1
        if (self.currentMailHadItems or 0) <= 1 then
          if self.lastMoneyMailIndex ~= self.currentMailIndex then
            self.doneCount = self.doneCount + 1
          end
          self.lastMoneyMailIndex = nil
        end
      elseif self.currentAction == "autoloot" then
        self.itemsTaken = self.itemsTaken + (self.currentMailHadItems or 0)
        self.doneCount = self.doneCount + 1
      elseif self.currentAction == "money" then
        self.doneCount = self.doneCount + 1
        if (self.currentMailHadItems or 0) > 0 then
          self.lastMoneyMailIndex = self.currentMailIndex
        end
      end
      self.currentFP = nil
      self.currentAction = nil
      self.currentMailIndex = nil
    end
  end
end

function Engine:OnMailResult(success)
  if not self.running then return end
  if success then
    -- Let MAIL_INBOX_UPDATE advance immediately once inbox data refreshes; fallback after 0.30s if coalesced.
    if self.stepPending and not self.stepConfirmedAt then
      self.stepConfirmedAt = GetTime()
    end
  else
    self.stepPending = false
    self.stepConfirmedAt = nil
    if self.currentFP then
      if self.currentAction == "autoloot" then
        self.useSlotBySlot = true
      else
        self.skipped[self.currentFP] = true
      end
    end
  end
end

function Engine:OnUIError(_, message)
  if not self.running or type(message) ~= "string" then return end
  local invFull = _G.ERR_INV_FULL
  local maxCount = _G.ERR_ITEM_MAX_COUNT
  local unique = _G.ERR_ITEM_UNIQUE_EQUIPPABLE
  local tooMuchGold = _G.ERR_TOO_MUCH_GOLD
  local mailErr = _G.ERR_MAIL_DATABASE_ERROR

  if (invFull and message == invFull) or message:lower():find("inventory is full", 1, true) then
    self.bagsHitLimit = true
    self.stepPending = false
    if self.currentAction == "autoloot" then
      self.useSlotBySlot = true
    elseif self.currentFP then
      self.skipped[self.currentFP] = true
    end
  elseif (maxCount and message == maxCount) or (unique and message == unique)
      or (tooMuchGold and message == tooMuchGold) or (mailErr and message == mailErr) then
    self.stepPending = false
    if self.currentAction == "autoloot" then
      self.useSlotBySlot = true
    elseif self.currentFP then
      self.skipped[self.currentFP] = true
    end
  end
end
