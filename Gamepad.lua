-- PadMail: 100% taint-free dual-layer gamepad capture & rectangle-edge 2D navigation for WoW Forever (16001)+.
--   Layer 1a: PadMailPadCatcher (TOOLTIP strata, EnableGamePadButton) intercepts D-Pad, Stick-buttons,
--             Face, Shoulder & Trigger presses BEFORE Blizzard's SmartNavigation.
--   Layer 1b: PadMailStickBlocker (TOOLTIP strata, EnableGamePadStick, permanent SetPropagateKeyboardInput(false))
--             blocks Left Stick movement from reaching Blizzard's hidden MailFrame SmartNavigation and turns
--             Left Stick deflections into snappy PadMail 2D navigation.
--   Layer 2:  PadMailPadBridge (SecureHandlerShowHideTemplate priority SetBindingClick) overrides Blizzard's
--             InputBindingManager bindings and reclaims them after InputBindingManager / RefreshFrameFocus.
-- Yields cleanly to combat, PadMail's own EditBoxes (never Blizzard's hidden SendMailNameEditBox!),
-- ClassicConsoleGamepadUIKeyboard, and ConsolePort.
local _, ns = ...

local Gamepad = {
  frames = {},
  consolePortReg = {},
  selectedNode = nil,
  selectedHost = nil,
  catcher = nil,
  stickBlocker = nil,
  bridge = nil,
  bridgeBtn = nil,
  watchingIMB = false,
  reboundAt = 0,
  rebindQueued = false,
  kbHooked = false,
  lastKey = nil,
  lastKeyTime = 0,
  stickNextAt = 0,
}
ns.Gamepad = Gamepad

local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROUND_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local ROUND_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local REBIND_GAP = 0.08
local STICK_REPEAT = 0.22

local TOKEN_TO_KEY = {
  up = "PADDUP",
  down = "PADDDOWN",
  left = "PADDLEFT",
  right = "PADDRIGHT",
  lup = "PADDUP",
  ldown = "PADDDOWN",
  lleft = "PADDLEFT",
  lright = "PADDRIGHT",
  a = "PAD1",
  b = "PAD2",
  x = "PAD3",
  y = "PAD4",
  lb = "PADLSHOULDER",
  rb = "PADRSHOULDER",
  lt = "PADLTRIGGER",
  rt = "PADRTRIGGER",
  l3 = "PADLSTICK",
  r3 = "PADRSTICK",
}

local HANDLED_KEYS = {
  PADDUP = "PADDUP",
  PADDDOWN = "PADDDOWN",
  PADDLEFT = "PADDLEFT",
  PADDRIGHT = "PADDRIGHT",
  PADLSTICKUP = "PADDUP",
  PADLSTICKDOWN = "PADDDOWN",
  PADLSTICKLEFT = "PADDLEFT",
  PADLSTICKRIGHT = "PADDRIGHT",
  PAD1 = "PAD1",
  PAD2 = "PAD2",
  PAD3 = "PAD3",
  PAD4 = "PAD4",
  PADLSHOULDER = "PADLSHOULDER",
  PADRSHOULDER = "PADRSHOULDER",
  PADLTRIGGER = "PADLTRIGGER",
  PADRTRIGGER = "PADRTRIGGER",
  PADLSTICK = "PADLSTICK",
  PADRSTICK = "PADRSTICK",
  PADRSTICKLEFT = "PADRSTICKLEFT",
  PADRSTICKRIGHT = "PADRSTICKRIGHT",
  PADRSTICKUP = "PADRSTICKUP",
  PADRSTICKDOWN = "PADRSTICKDOWN",
}

local KEY_TO_TOKEN = {
  [GAMEPAD_DPAD_TOP or "PADDUP"] = "up",
  [GAMEPAD_DPAD_BOTTOM or "PADDDOWN"] = "down",
  [GAMEPAD_DPAD_LEFT or "PADDLEFT"] = "left",
  [GAMEPAD_DPAD_RIGHT or "PADDRIGHT"] = "right",
  PADLSTICKUP = "lup",
  PADLSTICKDOWN = "ldown",
  PADLSTICKLEFT = "lleft",
  PADLSTICKRIGHT = "lright",
  [GAMEPAD_FACE_BOTTOM or "PAD1"] = "a",
  [GAMEPAD_FACE_RIGHT or "PAD2"] = "b",
  [GAMEPAD_FACE_LEFT or "PAD3"] = "x",
  [GAMEPAD_FACE_TOP or "PAD4"] = "y",
  [GAMEPAD_SHOULDER_LEFT or "PADLSHOULDER"] = "lb",
  [GAMEPAD_SHOULDER_RIGHT or "PADRSHOULDER"] = "rb",
  [GAMEPAD_TRIGGER_LEFT or "PADLTRIGGER"] = "lt",
  [GAMEPAD_TRIGGER_RIGHT or "PADRTRIGGER"] = "rt",
  PADLSTICK = "l3",
  PADRSTICK = "r3",
}

local PAD_BIND = [[
  self:ClearBindings()
  for i = 1, self:GetAttribute("keycount") do
    self:SetBindingClick(true, self:GetAttribute("key" .. i), self:GetAttribute("button"), self:GetAttribute("token" .. i))
  end
]]

local PAD_CLICK = [[
  self:SetAttribute("type", nil)
  if not down or control:GetAttribute("state-combat") == "1" then return false end
  control:SetAttribute("padtoken", button)
  control:SetAttribute("padcount", (control:GetAttribute("padcount") or 0) + 1)
  return false
]]

local function isVisible(frame)
  return type(frame) == "table" and ((frame.IsVisible and frame:IsVisible()) or (not frame.IsVisible and frame:IsShown())) == true
end

local function isDescendantOf(frame, ancestor)
  if type(frame) ~= "table" or type(ancestor) ~= "table" then return false end
  local cur = frame
  while cur do
    if cur == ancestor then return true end
    cur = type(cur.GetParent) == "function" and cur:GetParent() or nil
  end
  return false
end

-- Returns the currently focused EditBox if it belongs to our active PadMail frame.
local function focusedPadMailEditBox()
  if ns.Compat.InCombat() or ns.Compat.ConsolePortActive() or ns.Compat.OnScreenKeyboardOpen() then
    return nil
  end
  if type(GetCurrentKeyBoardFocus) ~= "function" then return nil end
  local focus = GetCurrentKeyBoardFocus()
  if not focus then return nil end
  local target = Gamepad:ActiveTarget()
  if target and (isDescendantOf(focus, target)
      or (type(target.pmPopup) == "table" and isDescendantOf(focus, target.pmPopup))) then
    return focus
  end
  return nil
end

-- Never let Blizzard's hidden SendMailNameEditBox steal keyboard focus and disable PadMail's controller!
local function hasRealKeyboardFocus()
  if type(GetCurrentKeyBoardFocus) ~= "function" then return false end
  local focus = GetCurrentKeyBoardFocus()
  if not focus then return false end
  if ns.Panel and ns.Panel.blizzardSuppressed and isDescendantOf(focus, _G.MailFrame) then
    if type(focus.ClearFocus) == "function" then pcall(focus.ClearFocus, focus) end
    return false
  end
  return true
end

local BLOCKING_OVERLAYS = {
  "LootFrame",
  "GamepadLootFrame",
  "StackSplitFrame",
  "GameMenuFrame",
  "StaticPopup1",
  "StaticPopup2",
  "StaticPopup3",
  "StaticPopup4",
  "CinematicFrame",
  "MovieFrame",
}

local function hasBlockingOverlay()
  for _, name in ipairs(BLOCKING_OVERLAYS) do
    local f = _G[name]
    if type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() == true then
      return true
    end
  end
  return false
end

local function shouldYieldPad()
  if ns.Compat.InCombat() then return true end
  if ns.Compat.ConsolePortActive() then return true end
  if ns.Compat.OnScreenKeyboardOpen() then return true end
  if hasBlockingOverlay() then return true end
  if hasRealKeyboardFocus() then return true end
  return false
end

function Gamepad:RecordDiag(source, key)
  if not ns.db then return end
  local d = ns.db._padDiag
  if type(d) ~= "table" then d = { log = {} }; ns.db._padDiag = d end
  local kbf = type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() or nil
  d.gamepad = ns.Compat.IsGamepadMode()
  d.catcher = self.catcher and self.catcher:IsShown() or false
  d.stick = self.stickBlocker and self.stickBlocker:IsShown() or false
  d.bridge = self.bridge and self.bridge:IsShown() or false
  d.kbf = kbf and (kbf.GetName and kbf:GetName() or "anon") or "none"
  d.rebinds = self.rebindCount or 0
  if type(GetBindingAction) == "function" then
    d.bindUp = tostring(GetBindingAction("PADDUP", true))
    d.bindDown = tostring(GetBindingAction("PADDDOWN", true))
    d.bindLUp = tostring(GetBindingAction("PADLSTICKUP", true))
    d.bindA = tostring(GetBindingAction("PAD1", true))
  end
  if source then
    local log = d.log or {}
    log[#log + 1] = string.format("%.2f %s:%s", GetTime(), tostring(source), tostring(key))
    while #log > 15 do table.remove(log, 1) end
    d.log = log
  end
end

function Gamepad:ActiveTarget()
  if ns.Settings and ns.Settings.window and isVisible(ns.Settings.window) and ns.Settings.window.pmPadActive then
    return ns.Settings.window, self.frames[ns.Settings.window]
  end
  if ns.Panel and ns.Panel.frame and isVisible(ns.Panel.frame) and ns.Panel.frame.pmPadActive then
    return ns.Panel.frame, self.frames[ns.Panel.frame]
  end
  for frame, handler in pairs(self.frames) do
    if isVisible(frame) and frame.pmPadActive then
      return frame, handler
    end
  end
  return nil, nil
end

function Gamepad:DispatchKey(key, source)
  if shouldYieldPad() then return false end
  if ns.Compat and ns.Compat.NotifyInputActivity then
    ns.Compat.NotifyInputActivity(true)
  end
  local canonical = HANDLED_KEYS[key] or key
  local now = GetTime()
  if self.lastKey == canonical and (now - (self.lastKeyTime or 0)) < 0.03 then
    return true
  end
  local frame, handler = self:ActiveTarget()
  if frame and type(handler) == "function" then
    self.lastKey = canonical
    self.lastKeyTime = now
    return handler(frame, canonical) == true
  end
  return false
end

------------------------------------------------------------------------
-- Layer 1a: Button Catcher (TOOLTIP strata, EnableGamePadButton)
-- Layer 1b: Stick Blocker (TOOLTIP strata, permanent SetPropagateKeyboardInput(false))
------------------------------------------------------------------------

function Gamepad:EnsureCatcher()
  if not self.catcher then
    local c = CreateFrame("Frame", "PadMailPadCatcher", UIParent)
    c:SetSize(1, 1)
    c:SetPoint("CENTER")
    c:SetFrameStrata("TOOLTIP")
    c:SetFrameLevel(9998)
    c:EnableMouse(false)
    c:Hide()

    if type(c.EnableGamePadButton) == "function" then
      c:SetScript("OnGamePadButtonDown", function(selfFrame, key)
        if ns.Compat.InCombat() then return end
        if ns.Compat and ns.Compat.NotifyInputActivity then
          ns.Compat.NotifyInputActivity(true)
        end
        local handled = false
        local editFocus = focusedPadMailEditBox()
        if editFocus then
          -- Only intercept [B] (PAD2) to escape a focused PadMail EditBox without soft-locking gamepad users.
          if key == "PAD2" then
            if type(editFocus.ClearFocus) == "function" then pcall(editFocus.ClearFocus, editFocus) end
            Gamepad.escapedEditAt = GetTime()
            Gamepad:SyncBridge()
            handled = true
          end
        elseif not shouldYieldPad() and HANDLED_KEYS[key] then
          handled = Gamepad:DispatchKey(key, "catcher") or true
        end
        if type(selfFrame.SetPropagateKeyboardInput) == "function" then
          pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, not handled)
        end
      end)
      c:SetScript("OnGamePadButtonUp", function(selfFrame, key)
        if ns.Compat.InCombat() then return end
        local swallow = false
        if key == "PAD2" and Gamepad.escapedEditAt and (GetTime() - Gamepad.escapedEditAt) < 0.35 then
          swallow = true
        elseif (not shouldYieldPad()) and (HANDLED_KEYS[key] ~= nil) then
          swallow = true
        end
        if type(selfFrame.SetPropagateKeyboardInput) == "function" then
          pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, not swallow)
        end
      end)
    end
    self.catcher = c
  end

  if not self.stickBlocker then
    local sb = CreateFrame("Frame", "PadMailStickBlocker", UIParent)
    sb:SetSize(1, 1)
    sb:SetPoint("CENTER")
    sb:SetFrameStrata("TOOLTIP")
    sb:SetFrameLevel(9999)
    sb:EnableMouse(false)
    sb:Hide()
    if type(sb.SetPropagateKeyboardInput) == "function" and not ns.Compat.InCombat() then
      pcall(sb.SetPropagateKeyboardInput, sb, false)
    end
    if type(sb.EnableGamePadStick) == "function" then
      sb:SetScript("OnGamePadStick", function(_, stick, x, y, len)
        if ns.Compat.InCombat() or shouldYieldPad() then return end
        len = tonumber(len) or 0
        x, y = tonumber(x) or 0, tonumber(y) or 0
        if len >= 0.60 and ns.Compat and ns.Compat.NotifyInputActivity then
          ns.Compat.NotifyInputActivity(true)
        end
        if stick == "Right" or stick == "Camera" then
          if len < 0.30 then Gamepad.rStickNextAt = 0; return end
          if len < 0.60 then return end
          local now = GetTime()
          if now < (Gamepad.rStickNextAt or 0) then return end
          if math.abs(x) >= math.abs(y) then
            Gamepad.rStickNextAt = now + 0.24
            Gamepad:DispatchKey(x > 0 and "PADRSTICKRIGHT" or "PADRSTICKLEFT", "stick")
          else
            Gamepad.rStickNextAt = now + 0.16
            Gamepad:DispatchKey(y > 0 and "PADRSTICKUP" or "PADRSTICKDOWN", "stick")
          end
          return
        end
        if stick ~= "Left" and stick ~= "Movement" then return end
        if len < 0.30 then
          Gamepad.stickNextAt = 0
          return
        end
        if len < 0.62 then return end
        local now = GetTime()
        if now < (Gamepad.stickNextAt or 0) then return end
        Gamepad.stickNextAt = now + STICK_REPEAT
        if math.abs(x) > math.abs(y) then
          Gamepad:DispatchKey(x > 0 and "PADDRIGHT" or "PADDLEFT", "stick")
        else
          Gamepad:DispatchKey(y > 0 and "PADDUP" or "PADDDOWN", "stick")
        end
      end)
    end
    self.stickBlocker = sb
  end

  return self.catcher
end

function Gamepad:SyncCatcher(wantedButtons, wantedStick)
  if wantedStick == nil then wantedStick = wantedButtons end
  if ns.Compat.InCombat() then
    if self.catcher then
      if type(self.catcher.EnableGamePadButton) == "function" then pcall(self.catcher.EnableGamePadButton, self.catcher, false) end
      self.catcher:Hide()
    end
    if self.stickBlocker then
      if type(self.stickBlocker.EnableGamePadStick) == "function" then pcall(self.stickBlocker.EnableGamePadStick, self.stickBlocker, false) end
      self.stickBlocker:Hide()
    end
    return
  end

  if wantedButtons then
    self:EnsureCatcher()
    if not self.catcher:IsShown() then
      self.catcher:Show()
      if type(self.catcher.EnableGamePadButton) == "function" then pcall(self.catcher.EnableGamePadButton, self.catcher, true) end
      if type(self.catcher.SetPropagateKeyboardInput) == "function" then pcall(self.catcher.SetPropagateKeyboardInput, self.catcher, true) end
    end
  elseif self.catcher and self.catcher:IsShown() then
    if type(self.catcher.EnableGamePadButton) == "function" then pcall(self.catcher.EnableGamePadButton, self.catcher, false) end
    self.catcher:Hide()
  end

  if wantedStick then
    self:EnsureCatcher()
    if not self.stickBlocker:IsShown() then
      if type(self.stickBlocker.SetPropagateKeyboardInput) == "function" then pcall(self.stickBlocker.SetPropagateKeyboardInput, self.stickBlocker, false) end
      self.stickBlocker:Show()
      if type(self.stickBlocker.EnableGamePadStick) == "function" then pcall(self.stickBlocker.EnableGamePadStick, self.stickBlocker, true) end
    end
  elseif self.stickBlocker and self.stickBlocker:IsShown() then
    if type(self.stickBlocker.EnableGamePadStick) == "function" then pcall(self.stickBlocker.EnableGamePadStick, self.stickBlocker, false) end
    self.stickBlocker:Hide()
  end
end

------------------------------------------------------------------------
-- Layer 2: Secure Override-Binding Bridge (beats InputBindingManager)
------------------------------------------------------------------------

function Gamepad:EnsureBridge()
  if self.bridge or self.bridgeUnsupported then return self.bridge end
  if type(SecureHandlerWrapScript) ~= "function" or type(RegisterStateDriver) ~= "function" then
    self.bridgeUnsupported = true
    return nil
  end
  local ok, pad = pcall(CreateFrame, "Frame", "PadMailPadBridge", UIParent,
    "SecureHandlerShowHideTemplate,SecureHandlerStateTemplate")
  if not ok or type(pad) ~= "table" then
    self.bridgeUnsupported = true
    return nil
  end
  pad:Hide()
  pad:SetAttribute("_onshow", PAD_BIND)
  pad:SetAttribute("_onhide", "self:ClearBindings()")
  pad:SetAttribute("_onstate-combat", [[if newstate == "1" then self:Hide() end]])
  RegisterStateDriver(pad, "combat", "[combat]1;0")

  local okBtn, btn = pcall(CreateFrame, "Button", "PadMailPadBridgeButton", pad, "SecureActionButtonTemplate")
  if not okBtn or type(btn) ~= "table" then
    self.bridgeUnsupported = true
    return nil
  end
  btn:SetSize(1, 1)
  btn:SetPoint("CENTER")
  btn:EnableMouse(false)
  btn:RegisterForClicks("AnyDown", "AnyUp")
  btn:SetAttribute("useOnKeyDown", true)
  SecureHandlerWrapScript(btn, "OnClick", pad, PAD_CLICK)

  local count = 0
  for key, token in pairs(KEY_TO_TOKEN) do
    for _, prefix in ipairs({ "", "SHIFT-", "CTRL-", "CTRL-SHIFT-" }) do
      count = count + 1
      pad:SetAttribute("key" .. count, prefix .. key)
      pad:SetAttribute("token" .. count, prefix == "" and token or "none")
    end
  end
  pad:SetAttribute("keycount", count)
  pad:SetAttribute("button", btn:GetName())
  pad:HookScript("OnAttributeChanged", function(_, attr)
    if attr == "padcount" then
      local tok = pad:GetAttribute("padtoken")
      local mappedKey = TOKEN_TO_KEY[tok]
      if mappedKey then
        Gamepad:DispatchKey(mappedKey, "bridge")
      end
    end
  end)

  self.bridge = pad
  self.bridgeBtn = btn
  self.expectedActions = {}
  local btnName = btn:GetName()
  for key, token in pairs(KEY_TO_TOKEN) do
    self.expectedActions[key] = "CLICK " .. btnName .. ":" .. token
  end
  self:WatchInputBindingManager()
  return pad
end

function Gamepad:BindingsLost()
  if not (type(GetBindingAction) == "function" and self.bridge and self.expectedActions) then return false end
  local unreadable = self.unreadable
  for key, expected in pairs(self.expectedActions) do
    if not (unreadable and unreadable[key]) then
      if GetBindingAction(key, true) ~= expected then return true end
    end
  end
  return false
end

function Gamepad:RebindBridge()
  if not (self.bridge and self.bridge:IsShown()) or ns.Compat.InCombat() or type(SecureHandlerExecute) ~= "function" then return end
  if shouldYieldPad() then
    self.bridge:Hide()
    return
  end
  local now = GetTime()
  if self.reboundAt and (now - self.reboundAt) < REBIND_GAP then return end
  if not self:BindingsLost() then return end
  self.reboundAt = now
  self.rebindCount = (self.rebindCount or 0) + 1
  pcall(SecureHandlerExecute, self.bridge, PAD_BIND)
  if type(GetBindingAction) == "function" and self.expectedActions then
    for key, expected in pairs(self.expectedActions) do
      if GetBindingAction(key, true) ~= expected then
        self.unreadable = self.unreadable or {}
        self.unreadable[key] = true
      end
    end
  end
end

function Gamepad:QueueReclaim()
  if self.rebindQueued or not (self.bridge and self.bridge:IsShown()) then return end
  if type(C_Timer) ~= "table" or type(C_Timer.After) ~= "function" then
    self:RebindBridge()
    return
  end
  local now = GetTime()
  local delay = (self.reboundAt and (now - self.reboundAt) < REBIND_GAP) and REBIND_GAP or 0
  self.rebindQueued = true
  C_Timer.After(delay, function()
    Gamepad.rebindQueued = false
    Gamepad:RebindBridge()
  end)
end

function Gamepad:WatchInputBindingManager()
  if self.watchingIMB then return end
  self.watchingIMB = true
  local shared = _G.GamepadSharedUtility
  local mgr = type(shared) == "table" and shared.InputBindingManager or nil
  if type(mgr) == "table" and type(hooksecurefunc) == "function" then
    for _, method in ipairs({ "AddBindingSet", "RemoveSet", "ClearBindings" }) do
      if type(mgr[method]) == "function" then
        hooksecurefunc(mgr, method, function()
          Gamepad:QueueReclaim()
        end)
      end
    end
  end
  if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
    pcall(EventRegistry.RegisterCallback, EventRegistry, "Gamepad.RefreshFrameFocus", function()
      Gamepad:QueueReclaim()
    end, self)
  end
  if type(_G.SmartNavigation) == "table" and type(_G.SmartNavigation.SelectButton) == "function" and type(hooksecurefunc) == "function" then
    hooksecurefunc(_G.SmartNavigation, "SelectButton", function()
      Gamepad:QueueReclaim()
    end)
  end
end

function Gamepad:HookOnScreenKeyboard()
  if self.kbHooked then return end
  local kb = _G.ClassicConsoleGamepadUIKeyboard
  if type(kb) == "table" and type(kb.HookScript) == "function" then
    self.kbHooked = true
    kb:HookScript("OnShow", function() Gamepad:SyncBridge() end)
    kb:HookScript("OnHide", function()
      if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(0.05, function() Gamepad:SyncBridge() end)
      else
        Gamepad:SyncBridge()
      end
    end)
  end
end

function Gamepad:HookBlockingOverlays()
  if self._allOverlaysHooked then return end
  self.hookedOverlays = self.hookedOverlays or {}
  local missing = false
  for _, name in ipairs(BLOCKING_OVERLAYS) do
    if not self.hookedOverlays[name] then
      local f = _G[name]
      if type(f) == "table" and type(f.HookScript) == "function" then
        self.hookedOverlays[name] = true
        f:HookScript("OnShow", function() Gamepad:SyncBridge() end)
        f:HookScript("OnHide", function()
          if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
            C_Timer.After(0.05, function() Gamepad:SyncBridge() end)
          else
            Gamepad:SyncBridge()
          end
        end)
      else
        missing = true
      end
    end
  end
  if not missing then
    self._allOverlaysHooked = true
  end
end

function Gamepad:SyncPassiveDetectors()
  local inCombat = ns.Compat.InCombat()
  local canDetect = (not inCombat) and (not ns.Compat.IsGamepadMode())
  for frame in pairs(self.frames) do
    if type(frame) == "table" and type(frame.EnableGamePadButton) == "function" then
      local want = canDetect and isVisible(frame)
      if frame._pmPassiveWant ~= want or self._lastPassiveCombat ~= inCombat then
        frame._pmPassiveWant = want
        pcall(frame.EnableGamePadButton, frame, want)
        if want and type(frame.SetPropagateKeyboardInput) == "function" then
          pcall(frame.SetPropagateKeyboardInput, frame, true)
        end
      end
    end
  end
  self._lastPassiveCombat = inCombat
end

function Gamepad:SyncBridge(force)
  self:HookOnScreenKeyboard()
  self:HookBlockingOverlays()
  local inCombat = ns.Compat.InCombat()
  if inCombat then
    if not force and self._syncCombat == true and not (self.catcher and self.catcher:IsShown())
        and not (self.stickBlocker and self.stickBlocker:IsShown()) then
      return
    end
    self._syncCombat = true
    self._syncWanted = false
    self._syncEscape = false
    self:SyncCatcher(false, false)
    self:SyncPassiveDetectors()
    return
  end
  local target = self:ActiveTarget()
  local padMode = ns.Compat.IsGamepadMode()
  if not padMode and self.selectedNode ~= nil then
    self:ClearSelection()
  end
  local isPad = (target ~= nil) and padMode
  local wanted = isPad and (not shouldYieldPad())
  local wantedEscapeOnly = isPad and (not wanted) and (focusedPadMailEditBox() ~= nil)
  local bridgeShown = (self.bridge and self.bridge:IsShown()) == true

  local unchanged = (not force)
    and self._syncCombat == false
    and self._syncTarget == target
    and self._syncPadMode == padMode
    and self._syncWanted == wanted
    and self._syncEscape == wantedEscapeOnly
    and (wanted == bridgeShown)

  if unchanged then
    if wanted and bridgeShown then
      local now = GetTime()
      if (now - (self._lastBindCheck or 0)) >= 0.9 then
        self._lastBindCheck = now
        if self:BindingsLost() then
          self:QueueReclaim()
        end
      end
    end
    return
  end

  self._syncCombat = false
  self._syncTarget = target
  self._syncPadMode = padMode
  self._syncWanted = wanted
  self._syncEscape = wantedEscapeOnly

  self:SyncCatcher(wanted or wantedEscapeOnly, wanted)
  self:SyncPassiveDetectors()
  if wanted then
    local pad = self:EnsureBridge()
    if pad then
      if not pad:IsShown() then
        pad:Show()
        self._lastBindCheck = GetTime()
      else
        local now = GetTime()
        if force or (now - (self._lastBindCheck or 0)) >= 0.9 then
          self._lastBindCheck = now
          if self:BindingsLost() then
            self:QueueReclaim()
          end
        end
      end
    end
  elseif self.bridge and self.bridge:IsShown() then
    self.bridge:Hide()
  end
end

function Gamepad:DebugPrint()
  local target = self:ActiveTarget()
  local kbf = type(GetCurrentKeyBoardFocus) == "function" and GetCurrentKeyBoardFocus() or nil
  ns.Print(string.format("gamepad=%s target=%s catcher=%s stick=%s bridge=%s kbf=%s osk=%s",
    tostring(ns.Compat.IsGamepadMode()),
    tostring(target and target:GetName() or "none"),
    tostring(self.catcher and self.catcher:IsShown() or false),
    tostring(self.stickBlocker and self.stickBlocker:IsShown() or false),
    tostring(self.bridge and self.bridge:IsShown() or false),
    tostring(kbf and kbf:GetName() or "none"),
    tostring(ns.Compat.OnScreenKeyboardOpen())))
  if type(GetBindingAction) == "function" then
    for _, k in ipairs({ "PADDUP", "PADDDOWN", "PADLSTICKUP", "PAD1", "PAD2", "PAD3", "PAD4" }) do
      ns.Print("  " .. k .. " -> " .. tostring(GetBindingAction(k, true)))
    end
  end
end

------------------------------------------------------------------------
-- Pixel-exact GPU-anchored rounded gold selection highlight + arrow
-- (Zero BackdropTemplate stale-size bugs; exact +2px hug on any widget!)
------------------------------------------------------------------------

local mark

local function makePixelTex(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetColorTexture(r, g, b, a)
  if type(t.SetSnapToPixelGrid) == "function" then pcall(t.SetSnapToPixelGrid, t, false) end
  if type(t.SetTexelSnappingBias) == "function" then pcall(t.SetTexelSnappingBias, t, 0) end
  return t
end

local function ensureMark()
  if mark then return mark end
  local f = CreateFrame("Frame", nil, UIParent)
  f:EnableMouse(false)

  local fill = makePixelTex(f, "BACKGROUND", 1.0, 0.85, 0.28, 0.14)
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  f.fill = fill

  -- Soft 1px outer amber glow
  local gTop = makePixelTex(f, "BORDER", 1.0, 0.78, 0.16, 0.42)
  gTop:SetHeight(1)
  gTop:SetPoint("TOPLEFT", f, "TOPLEFT", 3, 0)
  gTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, 0)

  local gBot = makePixelTex(f, "BORDER", 1.0, 0.78, 0.16, 0.42)
  gBot:SetHeight(1)
  gBot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, 0)
  gBot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 0)

  local gLeft = makePixelTex(f, "BORDER", 1.0, 0.78, 0.16, 0.42)
  gLeft:SetWidth(1)
  gLeft:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -3)
  gLeft:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 3)

  local gRight = makePixelTex(f, "BORDER", 1.0, 0.78, 0.16, 0.42)
  gRight:SetWidth(1)
  gRight:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -3)
  gRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 3)

  -- Crisp 2px bright gold rounded border edges
  local eTop = makePixelTex(f, "ARTWORK", 1.0, 0.88, 0.30, 1.0)
  eTop:SetHeight(2)
  eTop:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -1)
  eTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", -3, -1)

  local eBot = makePixelTex(f, "ARTWORK", 1.0, 0.88, 0.30, 1.0)
  eBot:SetHeight(2)
  eBot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, 1)
  eBot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 1)

  local eLeft = makePixelTex(f, "ARTWORK", 1.0, 0.88, 0.30, 1.0)
  eLeft:SetWidth(2)
  eLeft:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -3)
  eLeft:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 3)

  local eRight = makePixelTex(f, "ARTWORK", 1.0, 0.88, 0.30, 1.0)
  eRight:SetWidth(2)
  eRight:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -3)
  eRight:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 3)

  -- 4 smooth rounded corner bevels (2x2 core + 1x1 anti-alias pixels)
  local corners = {
    { "TOPLEFT",      2, -2,   1, -2,   2, -1 },
    { "TOPRIGHT",    -2, -2,  -1, -2,  -2, -1 },
    { "BOTTOMLEFT",   2,  2,   1,  2,   2,  1 },
    { "BOTTOMRIGHT", -2,  2,  -1,  2,  -2,  1 },
  }
  for _, c in ipairs(corners) do
    local core = makePixelTex(f, "ARTWORK", 1.0, 0.88, 0.30, 0.96)
    core:SetSize(2, 2)
    core:SetPoint(c[1], f, c[1], c[2], c[3])
    local aa1 = makePixelTex(f, "BORDER", 1.0, 0.82, 0.22, 0.50)
    aa1:SetSize(1, 1)
    aa1:SetPoint(c[1], f, c[1], c[4], c[5])
    local aa2 = makePixelTex(f, "BORDER", 1.0, 0.82, 0.22, 0.50)
    aa2:SetSize(1, 1)
    aa2:SetPoint(c[1], f, c[1], c[6], c[7])
  end

  f.arrow = f:CreateTexture(nil, "OVERLAY")
  f.arrow:SetSize(16, 16)
  f.arrow:SetPoint("LEFT", f, "LEFT", -7, 0)
  if type(f.arrow.SetAtlas) == "function" then
    local ok = pcall(f.arrow.SetAtlas, f.arrow, "common-icon-forwardarrow")
    if not ok then
      f.arrow:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    end
  else
    f.arrow:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
  end
  f.arrow:SetVertexColor(1, 0.88, 0.24, 1)

  f:Hide()
  mark = f
  Gamepad.mark = f
  return f
end

local function getHighlightTarget(node)
  if type(node) ~= "table" then return node end
  local hf = node.pmHighlightFrame
  if type(hf) == "table" and isVisible(hf) then return hf end
  return node
end

local function positionMark(host, node)
  local m = ensureMark()
  local parentFrame = (type(host.pmPopup) == "table" and isVisible(host.pmPopup)) and host.pmPopup or host
  local targetRect = getHighlightTarget(node)
  local baseStrata = parentFrame:GetFrameStrata() or "MEDIUM"
  local baseLvl = math.max(targetRect:GetFrameLevel() or 1, parentFrame:GetFrameLevel() or 10) + 12
  local showArrow = (node.pmShowArrow == true) and ((targetRect:GetWidth() or 0) >= 120)
  if ns.Anim and ns.Anim.PositionGamepadMark then
    ns.Anim:PositionGamepadMark(m, parentFrame, targetRect, baseStrata, baseLvl, showArrow)
  else
    m:SetParent(parentFrame)
    m:SetScale(1)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", targetRect, "TOPLEFT", -2, 2)
    m:SetPoint("BOTTOMRIGHT", targetRect, "BOTTOMRIGHT", 2, -2)
    m:SetFrameStrata(baseStrata)
    m:SetFrameLevel(baseLvl)
    m.arrow:SetShown(showArrow)
    m:Show()
  end
end

local function isSelectableNode(host, node)
  if not host or not node or not isVisible(host) or not isVisible(node) then return false end
  if node.pmSkipPad or node.pmDimmed or node.pmEmpty or node.pmPadFocus == false then return false end
  if type(node.IsEnabled) == "function" and not node:IsEnabled() then return false end
  local popup = (type(host.pmPopup) == "table" and isVisible(host.pmPopup)) and host.pmPopup or nil
  if popup and not isDescendantOf(node, popup) then return false end
  local targetRect = getHighlightTarget(node)
  if (targetRect:GetWidth() or 0) <= 0 or (targetRect:GetHeight() or 0) <= 0 then return false end
  return true
end

local function fireScript(node, name, ...)
  if type(node) ~= "table" or type(node.GetScript) ~= "function" then return end
  local fn = node:GetScript(name)
  if type(fn) == "function" then pcall(fn, node, ...) end
end

function Gamepad:ClearSelection()
  if self.selectedNode then
    fireScript(self.selectedNode, "OnLeave")
  end
  self.selectedNode = nil
  self.selectedHost = nil
  local m = self.mark or mark
  if m then
    if ns.Anim and ns.Anim.StopGamepadMark then
      ns.Anim:StopGamepadMark(m)
    end
    m:Hide()
  end
end

function Gamepad:SyncSelection()
  if not self.selectedNode then
    if mark and mark:IsShown() then mark:Hide() end
    return false
  end
  if not ns.Compat.IsGamepadMode() or ns.Compat.InCombat() then
    self:ClearSelection()
    return false
  end
  if not isSelectableNode(self.selectedHost, self.selectedNode) then
    self:ClearSelection()
    return false
  end
  positionMark(self.selectedHost, self.selectedNode)
  return true
end

local function scrollIntoView(node, host)
  if type(node.GetParent) ~= "function" then return end
  local scroll = node:GetParent()
  while scroll and scroll ~= host do
    if type(scroll.IsObjectType) == "function" and scroll:IsObjectType("ScrollFrame") then
      local top, bottom, high, low = node:GetTop(), node:GetBottom(), scroll:GetTop(), scroll:GetBottom()
      if top and bottom and high and low then
        local offset = (type(scroll.GetVerticalScroll) == "function" and scroll:GetVerticalScroll()) or 0
        local nsScale = (node.GetEffectiveScale and node:GetEffectiveScale()) or 1
        local scScale = (scroll.GetEffectiveScale and scroll:GetEffectiveScale()) or 1
        local ratio = scScale > 0 and (nsScale / scScale) or 1
        if top * ratio > high then
          offset = offset - (top * ratio - high) - 6
        elseif bottom * ratio < low then
          offset = offset + (low - bottom * ratio) + 6
        end
        local maxRange = (type(scroll.GetVerticalScrollRange) == "function" and scroll:GetVerticalScrollRange()) or 0
        if type(scroll.SetVerticalScroll) == "function" then
          scroll:SetVerticalScroll(math.max(0, math.min(maxRange, offset)))
        end
        if type(scroll.pmSyncScroll) == "function" then scroll.pmSyncScroll() end
      end
    end
    scroll = type(scroll.GetParent) == "function" and scroll:GetParent() or nil
  end
end

function Gamepad:SelectNode(host, node)
  if not host or not node or not isVisible(node) then
    self:ClearSelection()
    return
  end
  if self.selectedNode then
    fireScript(self.selectedNode, "OnLeave")
  end
  self.selectedHost = host
  self.selectedNode = node
  scrollIntoView(getHighlightTarget(node), host)
  positionMark(host, node)
  fireScript(node, "OnEnter")
end

local collectScratch = {}
local collectSortX = {}
local collectSortY = {}
local collectCount = 0

local function visitChildren(fn, ...)
  local n = select("#", ...)
  for i = 1, n do
    fn((select(i, ...)))
  end
end

local function visitCollectNode(frame)
  if not isVisible(frame) then return end
  if frame.pmSkipPad then return end
  local enabled = (type(frame.IsEnabled) ~= "function") or frame:IsEnabled()
  if frame.pmDimmed or frame.pmEmpty then enabled = false end
  local isSlider = type(frame.IsObjectType) == "function"
    and frame:IsObjectType("Slider") == true
    and (type(frame.GetOrientation) ~= "function" or frame:GetOrientation() == "HORIZONTAL")
  local isButton = type(frame.IsObjectType) == "function" and frame:IsObjectType("Button") == true
  local isEdit = type(frame.IsObjectType) == "function" and frame:IsObjectType("EditBox") == true
  local interactive = (isButton or isSlider or isEdit) and (frame.pmPadFocus ~= false)
  local targetRect = getHighlightTarget(frame)
  if enabled and interactive and (targetRect:GetWidth() or 0) > 0 and (targetRect:GetHeight() or 0) > 0
      and not (frame.IsProtected and frame:IsProtected()) then
    collectCount = collectCount + 1
    collectScratch[collectCount] = frame
    local cx, cy = targetRect:GetCenter()
    collectSortX[frame] = cx
    collectSortY[frame] = cy
  end
  if type(frame.GetChildren) == "function" then
    visitChildren(visitCollectNode, frame:GetChildren())
  end
end

local function nodeSortCmp(a, b)
  local ay = collectSortY[a]
  local by = collectSortY[b]
  local aValid = (ay ~= nil)
  local bValid = (by ~= nil)
  if aValid ~= bValid then return aValid end
  if not aValid then return false end
  local rowA = math.floor(ay / 10)
  local rowB = math.floor(by / 10)
  if rowA ~= rowB then return rowA > rowB end
  local ax = collectSortX[a] or 0
  local bx = collectSortX[b] or 0
  if ax ~= bx then return ax < bx end
  if ay ~= by then return ay > by end
  return false
end

function Gamepad:CollectNodes(host)
  local root = (type(host) == "table" and type(host.pmPopup) == "table" and isVisible(host.pmPopup)) and host.pmPopup or host
  local prevCount = #collectScratch
  collectCount = 0
  visitCollectNode(root)
  for i = collectCount + 1, prevCount do
    collectScratch[i] = nil
  end
  if collectCount > 1 then
    table.sort(collectScratch, nodeSortCmp)
  end
  for i = 1, collectCount do
    local f = collectScratch[i]
    collectSortX[f] = nil
    collectSortY[f] = nil
  end
  return collectScratch
end

local function nodeRect(frame)
  local target = getHighlightTarget(frame)
  local l = type(target.GetLeft) == "function" and target:GetLeft() or nil
  local r = type(target.GetRight) == "function" and target:GetRight() or nil
  local b = type(target.GetBottom) == "function" and target:GetBottom() or nil
  local t = type(target.GetTop) == "function" and target:GetTop() or nil
  if l and r and b and t then return l, r, b, t end
  local cx, cy = target:GetCenter()
  if not cx or not cy then return nil end
  local hw = (target:GetWidth() or 20) * 0.5
  local hh = (target:GetHeight() or 20) * 0.5
  return cx - hw, cx + hw, cy - hh, cy + hh
end

local function intervalGap(a1, a2, b1, b2)
  if a2 < b1 then return b1 - a2 end
  if b2 < a1 then return a1 - b2 end
  return 0
end

local function findDirectional(nodes, current, key)
  local cL, cR, cB, cT = nodeRect(current)
  if not cL then return nil end
  local cCx, cCy = (cL + cR) * 0.5, (cB + cT) * 0.5
  local best, bestScore = nil, math.huge

  for _, n in ipairs(nodes) do
    if n ~= current then
      local nL, nR, nB, nT = nodeRect(n)
      if nL then
        local nCx, nCy = (nL + nR) * 0.5, (nB + nT) * 0.5
        local primary, perp, tie = nil, nil, 0
        if key == "PADDUP" and nB >= cT - 4 then
          primary = math.max(0, nB - cT)
          perp = intervalGap(cL, cR, nL, nR)
          tie = math.abs(nCx - cCx) * 0.05
        elseif key == "PADDDOWN" and nT <= cB + 4 then
          primary = math.max(0, cB - nT)
          perp = intervalGap(cL, cR, nL, nR)
          tie = math.abs(nCx - cCx) * 0.05
        elseif key == "PADDRIGHT" and nL >= cR - 4 then
          primary = math.max(0, nL - cR)
          perp = intervalGap(cB, cT, nB, nT)
          tie = math.abs(nCy - cCy) * 0.05
        elseif key == "PADDLEFT" and nR <= cL + 4 then
          primary = math.max(0, cL - nR)
          perp = intervalGap(cB, cT, nB, nT)
          tie = math.abs(nCy - cCy) * 0.05
        end
        if primary then
          local nonOverlap = (perp > 0) and 2000 or 0
          local score = nonOverlap + primary + perp * 3.0 + tie
          if score < bestScore then
            bestScore = score
            best = n
          end
        end
      end
    end
  end
  return best
end

local function findRowWrap(nodes, current, key)
  local cL, _, cB, cT = nodeRect(current)
  if not cL then return nil end
  local best, bestX = nil, (key == "PADDRIGHT") and math.huge or -math.huge
  for _, n in ipairs(nodes) do
    if n ~= current then
      local nL, nR, nB, nT = nodeRect(n)
      if nL and intervalGap(cB, cT, nB, nT) == 0 then
        local nCx = (nL + nR) * 0.5
        if key == "PADDRIGHT" and nCx < bestX then
          bestX = nCx
          best = n
        elseif key == "PADDLEFT" and nCx > bestX then
          bestX = nCx
          best = n
        end
      end
    end
  end
  return best
end

function Gamepad:Navigate(host, key)
  if shouldYieldPad() then return false end
  local isDir = (key == "PADDUP" or key == "PADDDOWN" or key == "PADDLEFT" or key == "PADDRIGHT")
  if not isDir and key ~= "PAD1" then return false end

  local nodes = self:CollectNodes(host)
  if #nodes == 0 then return false end

  local idx = nil
  for i, n in ipairs(nodes) do
    if n == self.selectedNode and self.selectedHost == host then
      idx = i
      break
    end
  end

  if not idx then
    self:SelectNode(host, nodes[1])
    return true
  end

  local node = nodes[idx]
  if isDir then
    local dir = (key == "PADDLEFT" or key == "PADDUP") and -1 or 1
    if type(node.pmStepChoice) == "function" and (key == "PADDLEFT" or key == "PADDRIGHT") then
      node.pmStepChoice(dir)
      return true
    elseif type(node.IsObjectType) == "function" and node:IsObjectType("Slider")
        and (key == "PADDLEFT" or key == "PADDRIGHT") then
      local low, high = node:GetMinMaxValues()
      local step = node:GetValueStep()
      if not step or step <= 0 then step = (high - low) / 20 end
      node:SetValue(math.max(low, math.min(high, (node:GetValue() or low) + dir * step)))
      return true
    end

    local spatial = findDirectional(nodes, node, key)
    if spatial then
      self:SelectNode(host, spatial)
      return true
    end

    if key == "PADDLEFT" or key == "PADDRIGHT" then
      local wrap = findRowWrap(nodes, node, key)
      if wrap then
        self:SelectNode(host, wrap)
      end
    elseif key == "PADDUP" or key == "PADDDOWN" then
      local nextIdx = idx + (key == "PADDUP" and -1 or 1)
      if nextIdx < 1 then nextIdx = #nodes elseif nextIdx > #nodes then nextIdx = 1 end
      self:SelectNode(host, nodes[nextIdx])
    end
    return true
  elseif key == "PAD1" then
    if type(node.pmStepChoice) == "function" then
      node.pmStepChoice(1)
    elseif type(node.IsObjectType) == "function" and node:IsObjectType("EditBox") then
      if node:HasFocus() then
        node:ClearFocus()
      else
        node:SetFocus()
        self:SyncBridge()
      end
    elseif type(node.IsObjectType) == "function" and node:IsObjectType("Slider") then
      return true
    elseif type(node.Click) == "function" then
      pcall(node.Click, node, "LeftButton")
    else
      fireScript(node, "OnClick", "LeftButton")
    end
    if self.selectedNode == node and not isVisible(node) then self:ClearSelection() end
    return true
  end
  return false
end

------------------------------------------------------------------------
-- ConsolePort optional registration & frame lifecycle hooks
------------------------------------------------------------------------

function Gamepad:RegisterConsolePort(frame)
  if self.consolePortReg[frame] or ns.Compat.InCombat() then return end
  if ConsolePort and type(ConsolePort.AddInterfaceCursorFrame) == "function" then
    local ok, res = pcall(ConsolePort.AddInterfaceCursorFrame, ConsolePort, frame)
    if ok and res then self.consolePortReg[frame] = true end
  end
end

function Gamepad:SyncFramePad()
  self:SyncBridge()
end

function Gamepad:Attach(frame, handler)
  self.frames[frame] = handler
  self:RegisterConsolePort(frame)
  if type(frame.EnableGamePadButton) == "function" and type(frame.HookScript) == "function" then
    frame:HookScript("OnGamePadButtonDown", function(selfFrame)
      if ns.Compat.InCombat() then return end
      if type(selfFrame.SetPropagateKeyboardInput) == "function" then
        pcall(selfFrame.SetPropagateKeyboardInput, selfFrame, true)
      end
      if ns.Compat and ns.Compat.NotifyInputActivity then
        ns.Compat.NotifyInputActivity(true)
      end
    end)
  end
  frame:HookScript("OnHide", function(f)
    if self.selectedHost == f then self:ClearSelection() end
    self:SyncBridge()
  end)
  frame:HookScript("OnShow", function()
    self:SyncBridge()
  end)
end

function Gamepad:OnCombatChanged(inCombat)
  if inCombat then self:ClearSelection() end
  self:SyncBridge()
end
