-- PadSuite Shared Ultra-Low-CPU UI Animation Module (ns.Anim)
-- Shipped identically in PadBag, PadBank, and PadMail.
-- Architecture inspired by UsefulPlatesAndTooltips BarFX & SmoothAnimatedBars:
--   * Single shared 60 FPS capped OnUpdate driver that calls Hide() (0 CPU, 0 GC) when idle.
--   * Native C++ CreateAnimationGroup() for all deterministic fades, pulses, sweeps & popups (0 Lua CPU/frame).
--   * Dirty-check alpha/pixel thresholds + preallocated 12-cell Slot FX pool (0 runtime allocations).
--   * Strictly combat-taint-safe: never moves/scales protected ContainerFrameItemButtonTemplate frames.
local ADDON, ns = ...

local Anim = {}
ns.Anim = Anim

local abs, exp, min, max, floor = math.abs, math.exp, math.min, math.max, math.floor
local FX_DIR = "Interface\\AddOns\\" .. tostring(ADDON or "PadBag") .. "\\Media\\FX\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local FPS_CAP = 60
local FRAME_STEP = 1 / FPS_CAP
local MAX_DT = 0.05
local ALPHA_STEP = 0.5 / 255
local ALPHA_CUTOFF = 0.01

local function inCombat()
  if ns.Compat and type(ns.Compat.InCombat) == "function" then
    return ns.Compat.InCombat() == true
  end
  return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function disableSnap(tex)
  if ns.Compat and type(ns.Compat.DisablePixelSnap) == "function" then
    ns.Compat.DisablePixelSnap(tex)
  elseif type(tex) == "table" and type(tex.SetSnapToPixelGrid) == "function" then
    pcall(tex.SetSnapToPixelGrid, tex, false)
    pcall(tex.SetTexelSnappingBias, tex, 0)
  end
end

local function setScaleAnim(anim, fromX, fromY, toX, toY)
  if type(anim.SetScaleFrom) == "function" and type(anim.SetScaleTo) == "function" then
    anim:SetScaleFrom(fromX, fromY)
    anim:SetScaleTo(toX, toY)
  elseif type(anim.SetScale) == "function" then
    anim:SetScale(toX / (fromX ~= 0 and fromX or 1), toY / (fromY ~= 0 and fromY or 1))
  end
end

local function safeSmoothing(anim, mode)
  if type(anim.SetSmoothing) == "function" then
    pcall(anim.SetSmoothing, anim, mode)
  end
end

local function safeVisible(frame)
  if type(frame) ~= "table" or type(frame.IsVisible) ~= "function" then return false end
  local ok, vis = pcall(frame.IsVisible, frame)
  if not ok or not vis then return false end
  if type(frame.GetEffectiveAlpha) == "function" then
    local okA, a = pcall(frame.GetEffectiveAlpha, frame)
    if okA and type(a) == "number" and a < ALPHA_CUTOFF then return false end
  end
  return true
end

------------------------------------------------------------------------
-- Settings Level Helper
------------------------------------------------------------------------

function Anim:Level()
  local v = ns.db and ns.db.uiAnimations
  if v == "off" or v == "subtle" or v == "full" then return v end
  return "subtle"
end

function Anim:IsEnabled()
  return self:Level() ~= "off"
end

function Anim:IsFull()
  return self:Level() == "full"
end

function Anim:Texture(name)
  return FX_DIR .. tostring(name)
end

function Anim:StepExp(cur, target, speed, dt)
  local k = 1 - exp(-(speed or 20) * (dt or 0.016))
  return cur + (target - cur) * k
end

function Anim:SetAlphaDirty(region, a)
  if type(region) ~= "table" or type(region.SetAlpha) ~= "function" then return end
  if a < 0 then a = 0 elseif a > 1 then a = 1 end
  local prev = region._paAlpha
  if not prev or abs(a - prev) > ALPHA_STEP then
    region._paAlpha = a
    region:SetAlpha(a)
  end
end

------------------------------------------------------------------------
-- Single Shared 60 FPS Auto-Sleeping OnUpdate Driver (0 CPU when idle)
------------------------------------------------------------------------

local driver = CreateFrame("Frame")
driver:Hide()

local activeKeys = {}
local activeFns = {}
local activeIndex = {}
local activeCount = 0
local acc = 0

function Anim:Register(key, fn)
  if not key or type(fn) ~= "function" then return end
  local idx = activeIndex[key]
  if idx then
    activeFns[idx] = fn
  else
    activeCount = activeCount + 1
    activeKeys[activeCount] = key
    activeFns[activeCount] = fn
    activeIndex[key] = activeCount
  end
  if not driver:IsShown() then
    acc = 0
    driver:Show()
  end
end

function Anim:Unregister(key)
  local idx = key and activeIndex[key]
  if not idx then return end
  local last = activeCount
  if idx ~= last then
    local movedKey = activeKeys[last]
    activeKeys[idx] = movedKey
    activeFns[idx] = activeFns[last]
    activeIndex[movedKey] = idx
  end
  activeKeys[last] = nil
  activeFns[last] = nil
  activeIndex[key] = nil
  activeCount = last - 1
  if activeCount <= 0 then
    activeCount = 0
    driver:Hide()
  end
end

function Anim:IsActive(key)
  return key ~= nil and activeIndex[key] ~= nil
end

driver:SetScript("OnUpdate", function(selfDrv, elapsed)
  if activeCount <= 0 then
    selfDrv:Hide()
    return
  end
  acc = acc + (elapsed or 0)
  if acc < FRAME_STEP then return end
  local dt = acc
  if dt > MAX_DT then dt = MAX_DT end
  acc = 0
  local i = 1
  while i <= activeCount do
    local k = activeKeys[i]
    local fn = activeFns[i]
    local keep = false
    if type(fn) == "function" then
      keep = (fn(dt) == true)
    end
    if not keep then
      -- Only unregister if fn didn't already unregister itself
      if activeIndex[k] == i then
        Anim:Unregister(k)
      end
    else
      i = i + 1
    end
  end
end)

------------------------------------------------------------------------
-- Tracked C++ Breathing Loops (sync cleanly on live uiAnimations toggle)
------------------------------------------------------------------------

local trackedLoops = {}

local function registerLoop(ag, frame, minLevel)
  trackedLoops[ag] = { frame = frame, minLevel = minLevel or "subtle", active = false }
end

function Anim:SyncLoops()
  local lvl = self:Level()
  for ag, meta in pairs(trackedLoops) do
    local visible = meta.frame and (
      (type(meta.frame.IsVisible) == "function" and meta.frame:IsVisible())
      or (type(meta.frame.IsShown) == "function" and meta.frame:IsShown())
    )
    local want = false
    if meta.active == true and visible then
      if meta.minLevel == "full" then
        want = (lvl == "full")
      else
        want = (lvl ~= "off")
      end
    end
    if want then
      if type(ag.IsPlaying) == "function" and not ag:IsPlaying() then
        ag:Play()
      end
    else
      if type(ag.IsPlaying) == "function" and ag:IsPlaying() then
        ag:Stop()
      end
      if meta.frame then
        if meta.minLevel == "full" and meta.frame._paStarTex then
          meta.frame._paStarTex:SetAlpha(0)
        elseif meta.frame._paRestAlpha then
          meta.frame:SetAlpha(meta.frame._paRestAlpha)
        end
      end
    end
  end
end

function Anim:StopAll(keepKey)
  local i = 1
  while i <= activeCount do
    local k = activeKeys[i]
    if k ~= keepKey then
      self:Unregister(k)
    else
      i = i + 1
    end
  end
  self:SyncLoops()
end

------------------------------------------------------------------------
-- 1. Native C++ Slot Hover Fade (+ optional "full" sheen breathe)
------------------------------------------------------------------------

function Anim:AttachHoverFade(hoverFrame, sheenTex)
  if type(hoverFrame) ~= "table" or type(hoverFrame.CreateAnimationGroup) ~= "function" then
    return function() hoverFrame:Show() end, function() hoverFrame:Hide() end
  end

  local agIn = hoverFrame:CreateAnimationGroup()
  local aIn = agIn:CreateAnimation("Alpha")
  aIn:SetFromAlpha(0)
  aIn:SetToAlpha(1)
  aIn:SetDuration(0.075)
  safeSmoothing(aIn, "OUT")
  agIn:SetScript("OnFinished", function() hoverFrame:SetAlpha(1) end)

  local agOut = hoverFrame:CreateAnimationGroup()
  local aOut = agOut:CreateAnimation("Alpha")
  aOut:SetFromAlpha(1)
  aOut:SetToAlpha(0)
  aOut:SetDuration(0.055)
  safeSmoothing(aOut, "IN")
  agOut:SetScript("OnFinished", function()
    hoverFrame:Hide()
    hoverFrame:SetAlpha(1)
  end)

  local agBreathe
  if sheenTex and type(sheenTex.CreateAnimationGroup) == "function" then
    agBreathe = sheenTex:CreateAnimationGroup()
    agBreathe:SetLooping("BOUNCE")
    local ab = agBreathe:CreateAnimation("Alpha")
    ab:SetFromAlpha(0.70)
    ab:SetToAlpha(1.00)
    ab:SetDuration(0.70)
    safeSmoothing(ab, "IN_OUT")
  end

  local function showHover()
    if agOut:IsPlaying() then agOut:Stop() end
    if not Anim:IsEnabled() then
      if agIn:IsPlaying() then agIn:Stop() end
      if agBreathe and agBreathe:IsPlaying() then agBreathe:Stop() end
      hoverFrame:SetAlpha(1)
      hoverFrame:Show()
      return
    end
    hoverFrame:SetAlpha(1)
    hoverFrame:Show()
    agIn:Stop()
    agIn:Play()
    if agBreathe then
      if Anim:IsFull() then
        if not agBreathe:IsPlaying() then agBreathe:Play() end
      elseif agBreathe:IsPlaying() then
        agBreathe:Stop()
      end
    end
  end

  local function hideHover(instant)
    if agIn:IsPlaying() then agIn:Stop() end
    if agBreathe and agBreathe:IsPlaying() then agBreathe:Stop() end
    if instant or (not Anim:IsEnabled()) or (not hoverFrame:IsShown()) then
      if agOut:IsPlaying() then agOut:Stop() end
      hoverFrame:Hide()
      hoverFrame:SetAlpha(1)
      return
    end
    agOut:Stop()
    agOut:Play()
  end

  hoverFrame._animShow = showHover
  hoverFrame._animHide = hideHover
  return showHover, hideHover
end

------------------------------------------------------------------------
-- 2. Native C++ Breathing Pulse Loop & Corner Star Glint
------------------------------------------------------------------------

function Anim:AttachPulseLoop(frame, minA, maxA, halfDur, minLevel)
  if type(frame) ~= "table" or type(frame.CreateAnimationGroup) ~= "function" then return nil end
  if frame._paPulseAG then return frame._paPulseAG end
  local ag = frame:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(minA or 0.48)
  a:SetToAlpha(maxA or 1.0)
  a:SetDuration(halfDur or 0.85)
  safeSmoothing(a, "IN_OUT")
  frame._paPulseAG = ag
  frame._paRestAlpha = maxA or 1.0
  registerLoop(ag, frame, minLevel or "subtle")
  return ag
end

function Anim:SyncPulse(frame, active)
  if type(frame) ~= "table" or not frame._paPulseAG then return end
  local ag = frame._paPulseAG
  local meta = trackedLoops[ag]
  if meta then meta.active = (active == true) end
  local lvl = self:Level()
  local allow = false
  if active then
    if meta and meta.minLevel == "full" then
      allow = (lvl == "full")
    else
      allow = (lvl ~= "off")
    end
  end
  if allow then
    if not ag:IsPlaying() then ag:Play() end
  else
    if ag:IsPlaying() then ag:Stop() end
    frame:SetAlpha(frame._paRestAlpha or 1.0)
  end
end

function Anim:AttachStarGlint(parent, size)
  if type(parent) ~= "table" or type(parent.CreateTexture) ~= "function" then return nil end
  if parent._paStarAG then return parent._paStarAG end
  local star = parent:CreateTexture(nil, "OVERLAY", nil, 5)
  star:SetTexture(FX_DIR .. "Star.tga")
  star:SetBlendMode("ADD")
  star:SetSize(size or 12, size or 12)
  star:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 3, 3)
  star:SetAlpha(0)
  disableSnap(star)
  parent._paStarTex = star

  if type(star.CreateAnimationGroup) ~= "function" then return nil end
  local ag = star:CreateAnimationGroup()
  ag:SetLooping("REPEAT")
  local aIn = ag:CreateAnimation("Alpha")
  aIn:SetOrder(1)
  aIn:SetStartDelay(2.6)
  aIn:SetFromAlpha(0)
  aIn:SetToAlpha(0.92)
  aIn:SetDuration(0.20)
  safeSmoothing(aIn, "OUT")
  local aOut = ag:CreateAnimation("Alpha")
  aOut:SetOrder(2)
  aOut:SetFromAlpha(0.92)
  aOut:SetToAlpha(0)
  aOut:SetDuration(0.28)
  safeSmoothing(aOut, "IN")
  parent._paStarAG = ag
  registerLoop(ag, parent, "full")
  return ag
end

function Anim:SyncStarGlint(parent, active)
  if type(parent) ~= "table" or not parent._paStarAG then return end
  local ag = parent._paStarAG
  local meta = trackedLoops[ag]
  if meta then meta.active = (active == true) end
  if active and self:IsFull() then
    if not ag:IsPlaying() then ag:Play() end
  else
    if ag:IsPlaying() then ag:Stop() end
    if parent._paStarTex then parent._paStarTex:SetAlpha(0) end
  end
end

------------------------------------------------------------------------
-- 3. Native C++ Popup Enter / Exit (0 input-blocking on close)
------------------------------------------------------------------------

function Anim:AttachPopupAnim(popFrame, slideX, slideY)
  if type(popFrame) ~= "table" or type(popFrame.CreateAnimationGroup) ~= "function" then return end
  if popFrame._paPopAttached then return end
  popFrame._paPopAttached = true

  local sx = slideX or 0
  local sy = slideY or -8

  local agOpen = popFrame:CreateAnimationGroup()
  local oA = agOpen:CreateAnimation("Alpha")
  oA:SetFromAlpha(0)
  oA:SetToAlpha(1)
  oA:SetDuration(0.11)
  safeSmoothing(oA, "OUT")
  local oS = agOpen:CreateAnimation("Scale")
  setScaleAnim(oS, 0.96, 0.96, 1.0, 1.0)
  oS:SetDuration(0.11)
  safeSmoothing(oS, "OUT")
  agOpen:SetScript("OnFinished", function() popFrame:SetAlpha(1) end)

  local agClose = popFrame:CreateAnimationGroup()
  local cA = agClose:CreateAnimation("Alpha")
  cA:SetFromAlpha(1)
  cA:SetToAlpha(0)
  cA:SetDuration(0.075)
  safeSmoothing(cA, "IN")
  agClose:SetScript("OnFinished", function()
    popFrame._paClosing = nil
    popFrame:Hide()
    popFrame:SetAlpha(1)
    popFrame:EnableMouse(true)
  end)

  local slideKey = "popslide_" .. tostring(popFrame)

  function popFrame:_animOpen()
    if agClose:IsPlaying() then agClose:Stop() end
    Anim:Unregister(slideKey)
    self._paClosing = nil
    self:EnableMouse(true)
    self:SetAlpha(1)
    if (not Anim:IsEnabled()) or inCombat() then
      if agOpen:IsPlaying() then agOpen:Stop() end
      return
    end
    local full = Anim:IsFull()
    if full then
      setScaleAnim(oS, 0.96, 0.96, 1.0, 1.0)
    else
      setScaleAnim(oS, 1.0, 1.0, 1.0, 1.0)
    end
    agOpen:Stop()
    agOpen:Play()
    -- Zero-snap arrival slide on single-anchor popups (only when full and single point)
    if full and (sx ~= 0 or sy ~= 0) and type(self.GetNumPoints) == "function" and self:GetNumPoints() == 1 then
      local pt, relTo, relPt, baseX, baseY = self:GetPoint(1)
      if pt and type(baseX) == "number" and type(baseY) == "number" then
        local curOffX, curOffY = sx, sy
        self:ClearAllPoints()
        self:SetPoint(pt, relTo, relPt, baseX + curOffX, baseY + curOffY)
        Anim:Register(slideKey, function(dt)
          if inCombat() or (not safeVisible(popFrame)) or popFrame._paClosing then
            popFrame:ClearAllPoints()
            popFrame:SetPoint(pt, relTo, relPt, baseX, baseY)
            return false
          end
          curOffX = Anim:StepExp(curOffX, 0, 28, dt)
          curOffY = Anim:StepExp(curOffY, 0, 28, dt)
          if abs(curOffX) < 0.25 and abs(curOffY) < 0.25 then
            popFrame:ClearAllPoints()
            popFrame:SetPoint(pt, relTo, relPt, baseX, baseY)
            return false
          end
          popFrame:ClearAllPoints()
          popFrame:SetPoint(pt, relTo, relPt, baseX + curOffX, baseY + curOffY)
          return true
        end)
      end
    end
  end

  function popFrame:_animClose(instant)
    if agOpen:IsPlaying() then agOpen:Stop() end
    Anim:Unregister(slideKey)
    if instant or (not Anim:IsEnabled()) or inCombat() or (not self:IsShown()) then
      if agClose:IsPlaying() then agClose:Stop() end
      self._paClosing = nil
      self:Hide()
      self:SetAlpha(1)
      self:EnableMouse(true)
      return
    end
    self._paClosing = true
    self:EnableMouse(false)
    agClose:Stop()
    agClose:Play()
  end

  function popFrame:_animSnapHide()
    self:_animClose(true)
  end
end

------------------------------------------------------------------------
-- 4. Native C++ Non-Bag Pane Reveal & One-Shot Highlight Flash
------------------------------------------------------------------------

function Anim:PlayPaneReveal(pane, withScale)
  if type(pane) ~= "table" or not self:IsEnabled() then return end
  if type(pane.CreateAnimationGroup) ~= "function" then return end
  local ag = pane._paRevealAG
  if not ag then
    ag = pane:CreateAnimationGroup()
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0.24)
    a:SetToAlpha(1.0)
    a:SetDuration(0.11)
    safeSmoothing(a, "OUT")
    local s = ag:CreateAnimation("Scale")
    setScaleAnim(s, 1.0, 1.0, 1.0, 1.0)
    s:SetDuration(0.11)
    safeSmoothing(s, "OUT")
    ag._sc = s
    ag:SetScript("OnFinished", function() pane:SetAlpha(1) end)
    pane._paRevealAG = ag
  end
  if ag._sc then
    if self:IsFull() and (not inCombat()) and withScale ~= false then
      setScaleAnim(ag._sc, 0.985, 0.985, 1.0, 1.0)
    else
      setScaleAnim(ag._sc, 1.0, 1.0, 1.0, 1.0)
    end
  end
  pane:SetAlpha(1)
  ag:Stop()
  ag:Play()
end

function Anim:PlayFlash(region, peakAlpha, dur)
  if type(region) ~= "table" or not self:IsEnabled() then return end
  if type(region.CreateAnimationGroup) ~= "function" then return end
  local ag = region._paFlashAG
  if not ag then
    ag = region:CreateAnimationGroup()
    local a1 = ag:CreateAnimation("Alpha")
    a1:SetOrder(1)
    a1:SetFromAlpha(0)
    a1:SetToAlpha(peakAlpha or 0.55)
    a1:SetDuration(0.05)
    safeSmoothing(a1, "OUT")
    local a2 = ag:CreateAnimation("Alpha")
    a2:SetOrder(2)
    a2:SetFromAlpha(peakAlpha or 0.55)
    a2:SetToAlpha(0)
    a2:SetDuration(dur or 0.14)
    safeSmoothing(a2, "IN")
    ag:SetScript("OnFinished", function() region:Hide() end)
    region._paFlashAG = ag
  end
  region:Show()
  ag:Stop()
  ag:Play()
end

------------------------------------------------------------------------
-- 5. Smooth StatusBar Fill + Optional Golden Leading-Edge Crest
------------------------------------------------------------------------

function Anim:EnsureBarCrest(statusBar)
  if type(statusBar) ~= "table" or statusBar._paCrest then return statusBar and statusBar._paCrest end
  local fillTex = type(statusBar.GetStatusBarTexture) == "function" and statusBar:GetStatusBarTexture() or nil
  if not fillTex then return nil end
  local crest = statusBar:CreateTexture(nil, "OVERLAY", nil, 3)
  crest:SetTexture(FX_DIR .. "Rim.tga")
  crest:SetBlendMode("ADD")
  crest:SetVertexColor(1.0, 0.88, 0.42, 0.72)
  crest:SetWidth(12)
  crest:SetPoint("TOPRIGHT", fillTex, "TOPRIGHT", 3, 0)
  crest:SetPoint("BOTTOMRIGHT", fillTex, "BOTTOMRIGHT", 3, 0)
  disableSnap(crest)
  crest:Hide()
  statusBar._paCrest = crest
  return crest
end

function Anim:SetBarValue(statusBar, targetVal, instant)
  if type(statusBar) ~= "table" or type(statusBar.SetValue) ~= "function" then return end
  local val = max(0, min(1, tonumber(targetVal) or 0))
  local key = "bar_" .. tostring(statusBar)
  local crest = self:EnsureBarCrest(statusBar)
  if crest then
    crest:SetShown(self:IsEnabled() and val > 0.01 and val < 0.995)
  end

  if instant or (not self:IsEnabled()) then
    self:Unregister(key)
    statusBar._paCurVal = val
    statusBar:SetValue(val)
    return
  end

  -- Prefer WoW's native C++ StatusBarInterpolation on Forever/Retail (0 Lua CPU!)
  local interp = type(Enum) == "table" and type(Enum.StatusBarInterpolation) == "table"
    and Enum.StatusBarInterpolation.ExponentialEaseOut or nil
  if interp then
    self:Unregister(key)
    statusBar._paCurVal = val
    local ok = pcall(statusBar.SetValue, statusBar, val, interp)
    if ok then return end
  end

  -- Classic Era fallback: shared 60 FPS exp-decay driver
  statusBar._paTargetVal = val
  if statusBar._paCurVal == nil then
    statusBar._paCurVal = (type(statusBar.GetValue) == "function" and tonumber(statusBar:GetValue())) or val
  end
  self:Register(key, function(dt)
    if not safeVisible(statusBar) then
      statusBar:SetValue(statusBar._paTargetVal or 0)
      statusBar._paCurVal = statusBar._paTargetVal
      return false
    end
    local cur = statusBar._paCurVal or 0
    local tgt = statusBar._paTargetVal or 0
    local nxt = Anim:StepExp(cur, tgt, 16, dt)
    if abs(nxt - tgt) < 0.002 then
      statusBar._paCurVal = tgt
      statusBar:SetValue(tgt)
      return false
    end
    statusBar._paCurVal = nxt
    statusBar:SetValue(nxt)
    return true
  end)
end

------------------------------------------------------------------------
-- 6. Smooth Horizontal Glide Underline (Category Filter Bar)
------------------------------------------------------------------------

function Anim:GlideHorizontalBar(barTex, parent, targetBtn, instant)
  if type(barTex) ~= "table" or type(parent) ~= "table" or type(targetBtn) ~= "table" then return end
  local key = "hbar_" .. tostring(barTex)
  if instant or (not self:IsEnabled()) then
    self:Unregister(key)
    barTex:ClearAllPoints()
    barTex:SetPoint("BOTTOMLEFT", targetBtn, "BOTTOMLEFT", 2, 1)
    barTex:SetPoint("BOTTOMRIGHT", targetBtn, "BOTTOMRIGHT", -2, 1)
    barTex:Show()
    barTex._paCurX = nil
    return
  end
  local pLeft = type(parent.GetLeft) == "function" and parent:GetLeft()
  local pBottom = type(parent.GetBottom) == "function" and parent:GetBottom()
  local tLeft = type(targetBtn.GetLeft) == "function" and targetBtn:GetLeft()
  local tBottom = type(targetBtn.GetBottom) == "function" and targetBtn:GetBottom()
  local tW = type(targetBtn.GetWidth) == "function" and targetBtn:GetWidth()
  if not pLeft or not pBottom or not tLeft or not tBottom or not tW or tW <= 4 then
    self:Unregister(key)
    barTex:ClearAllPoints()
    barTex:SetPoint("BOTTOMLEFT", targetBtn, "BOTTOMLEFT", 2, 1)
    barTex:SetPoint("BOTTOMRIGHT", targetBtn, "BOTTOMRIGHT", -2, 1)
    barTex:Show()
    return
  end
  local tgtX = (tLeft - pLeft) + 2
  local tgtY = (tBottom - pBottom) + 1
  local tgtW = max(6, tW - 4)
  if not barTex._paCurX then
    local bLeft = type(barTex.GetLeft) == "function" and barTex:GetLeft()
    local bW = type(barTex.GetWidth) == "function" and barTex:GetWidth()
    if bLeft and bW and bW > 0 and barTex:IsShown() then
      barTex._paCurX = bLeft - pLeft
      barTex._paCurW = bW
    else
      barTex._paCurX = tgtX
      barTex._paCurW = tgtW
      barTex:ClearAllPoints()
      barTex:SetPoint("BOTTOMLEFT", targetBtn, "BOTTOMLEFT", 2, 1)
      barTex:SetPoint("BOTTOMRIGHT", targetBtn, "BOTTOMRIGHT", -2, 1)
      barTex:Show()
      return
    end
  end
  barTex._paTgtBtn = targetBtn
  barTex._paTgtX = tgtX
  barTex._paTgtY = tgtY
  barTex._paTgtW = tgtW
  barTex:Show()
  self:Register(key, function(dt)
    if not safeVisible(parent) or not safeVisible(barTex._paTgtBtn) then
      barTex._paCurX = nil
      return false
    end
    local cx = Anim:StepExp(barTex._paCurX, barTex._paTgtX, 28, dt)
    local cw = Anim:StepExp(barTex._paCurW, barTex._paTgtW, 28, dt)
    barTex._paCurX = cx
    barTex._paCurW = cw
    if abs(cx - barTex._paTgtX) < 0.35 and abs(cw - barTex._paTgtW) < 0.35 then
      barTex:ClearAllPoints()
      barTex:SetPoint("BOTTOMLEFT", barTex._paTgtBtn, "BOTTOMLEFT", 2, 1)
      barTex:SetPoint("BOTTOMRIGHT", barTex._paTgtBtn, "BOTTOMRIGHT", -2, 1)
      barTex._paCurX = barTex._paTgtX
      barTex._paCurW = barTex._paTgtW
      return false
    end
    local sx = floor(cx * 4 + 0.5) / 4
    local sw = floor(cw * 4 + 0.5) / 4
    barTex:ClearAllPoints()
    barTex:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", sx, barTex._paTgtY or 1)
    barTex:SetWidth(sw)
    return true
  end)
end

------------------------------------------------------------------------
-- 7. Reusable Gamepad Selection Cursor Spring-Glide (Gamepad.mark)
------------------------------------------------------------------------

function Anim:PositionGamepadMark(mark, parentFrame, targetRect, baseStrata, baseLvl, showArrow)
  if type(mark) ~= "table" or type(parentFrame) ~= "table" or type(targetRect) ~= "table" then return end
  local key = "padmark_" .. tostring(mark)

  -- Attach optional resting C++ breathe on mark.fill (once)
  if mark.fill and not mark._paMarkLoopInit then
    mark._paMarkLoopInit = true
    self:AttachPulseLoop(mark.fill, 0.55, 1.0, 0.72, "full")
    if mark.arrow and type(mark.arrow.CreateAnimationGroup) == "function" then
      local aag = mark.arrow:CreateAnimationGroup()
      aag:SetLooping("BOUNCE")
      local tr = aag:CreateAnimation("Translation")
      tr:SetOffset(2.5, 0)
      tr:SetDuration(0.45)
      safeSmoothing(tr, "IN_OUT")
      mark._paArrowAG = aag
      registerLoop(aag, mark.arrow, "full")
    end
  end

  local prevParent = mark._paParent
  local wasShown = mark:IsShown() == true
  local oldL = wasShown and type(mark.GetLeft) == "function" and mark:GetLeft()
  local oldB = wasShown and type(mark.GetBottom) == "function" and mark:GetBottom()
  local oldW = wasShown and type(mark.GetWidth) == "function" and mark:GetWidth()
  local oldH = wasShown and type(mark.GetHeight) == "function" and mark:GetHeight()

  mark:SetParent(parentFrame)
  mark:SetScale(1)
  mark:SetFrameStrata(baseStrata)
  mark:SetFrameLevel(baseLvl)
  mark._paParent = parentFrame
  if mark.arrow then
    mark.arrow:SetShown(showArrow == true)
    if mark._paArrowAG then
      local ameta = trackedLoops[mark._paArrowAG]
      if ameta then ameta.active = (showArrow == true) end
      if showArrow and self:IsFull() then
        if not mark._paArrowAG:IsPlaying() then mark._paArrowAG:Play() end
      elseif mark._paArrowAG:IsPlaying() then
        mark._paArrowAG:Stop()
      end
    end
  end
  if mark.fill then self:SyncPulse(mark.fill, true) end

  local function snapNative()
    self:Unregister(key)
    mark:ClearAllPoints()
    mark:SetPoint("TOPLEFT", targetRect, "TOPLEFT", -2, 2)
    mark:SetPoint("BOTTOMRIGHT", targetRect, "BOTTOMRIGHT", 2, -2)
    mark:Show()
  end

  if (not self:IsEnabled()) or inCombat() or (not wasShown) or prevParent ~= parentFrame
      or (not oldL) or (not oldB) or (not oldW) or (not oldH) then
    snapNative()
    return
  end

  local pL = type(parentFrame.GetLeft) == "function" and parentFrame:GetLeft()
  local pB = type(parentFrame.GetBottom) == "function" and parentFrame:GetBottom()
  local tL = type(targetRect.GetLeft) == "function" and targetRect:GetLeft()
  local tB = type(targetRect.GetBottom) == "function" and targetRect:GetBottom()
  local tW = type(targetRect.GetWidth) == "function" and targetRect:GetWidth()
  local tH = type(targetRect.GetHeight) == "function" and targetRect:GetHeight()
  if not pL or not pB or not tL or not tB or not tW or not tH or tW <= 0 or tH <= 0 then
    snapNative()
    return
  end

  local curX = oldL - pL
  local curY = oldB - pB
  local tgtX = (tL - pL) - 2
  local tgtY = (tB - pB) - 2
  local tgtW = tW + 4
  local tgtH = tH + 4
  local dx = tgtX - curX
  local dy = tgtY - curY
  if (dx * dx + dy * dy) > (460 * 460) or (abs(dx) < 0.5 and abs(dy) < 0.5 and abs(tgtW - oldW) < 0.5 and abs(tgtH - oldH) < 0.5) then
    snapNative()
    return
  end

  mark._paX, mark._paY, mark._paW, mark._paH = curX, curY, oldW, oldH
  mark._paTgtX, mark._paTgtY, mark._paTgtW, mark._paTgtH = tgtX, tgtY, tgtW, tgtH
  mark._paTgtRect = targetRect
  mark:Show()

  self:Register(key, function(dt)
    if inCombat() or (not safeVisible(parentFrame)) or (not safeVisible(mark._paTgtRect)) then
      return false
    end
    local nx = Anim:StepExp(mark._paX, mark._paTgtX, 28, dt)
    local ny = Anim:StepExp(mark._paY, mark._paTgtY, 28, dt)
    local nw = Anim:StepExp(mark._paW, mark._paTgtW, 28, dt)
    local nh = Anim:StepExp(mark._paH, mark._paTgtH, 28, dt)
    mark._paX, mark._paY, mark._paW, mark._paH = nx, ny, nw, nh

    if abs(nx - mark._paTgtX) < 0.35 and abs(ny - mark._paTgtY) < 0.35
        and abs(nw - mark._paTgtW) < 0.35 and abs(nh - mark._paTgtH) < 0.35 then
      mark:ClearAllPoints()
      mark:SetPoint("TOPLEFT", mark._paTgtRect, "TOPLEFT", -2, 2)
      mark:SetPoint("BOTTOMRIGHT", mark._paTgtRect, "BOTTOMRIGHT", 2, -2)
      return false
    end
    mark:ClearAllPoints()
    mark:SetPoint("BOTTOMLEFT", parentFrame, "BOTTOMLEFT", floor(nx * 4 + 0.5) / 4, floor(ny * 4 + 0.5) / 4)
    mark:SetSize(floor(nw * 4 + 0.5) / 4, floor(nh * 4 + 0.5) / 4)
    return true
  end)
end

function Anim:StopGamepadMark(mark)
  if type(mark) ~= "table" then return end
  self:Unregister("padmark_" .. tostring(mark))
  if mark.fill then self:SyncPulse(mark.fill, false) end
  if mark._paArrowAG then
    local ameta = trackedLoops[mark._paArrowAG]
    if ameta then ameta.active = false end
    if mark._paArrowAG:IsPlaying() then mark._paArrowAG:Stop() end
  end
end

------------------------------------------------------------------------
-- 8. Preallocated 12-Cell Slot FX Pool (Loot Arrival / Sort Swap / Expand)
-- Zero runtime CreateFrame/CreateTexture, 0 Lua CPU/frame, 100% combat-safe!
------------------------------------------------------------------------

function Anim:CreateSlotFXPool(parent, poolSize)
  local count = poolSize or 12
  local cells = {}
  local cursor = 0

  for i = 1, count do
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    if type(f.SetClipsChildren) == "function" then f:SetClipsChildren(true) end
    f:Hide()

    -- Soft radial/border glow (Glow.tga)
    local glow = f:CreateTexture(nil, "OVERLAY", nil, 2)
    glow:SetTexture(FX_DIR .. "Glow.tga")
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", -4, 4)
    glow:SetPoint("BOTTOMRIGHT", 4, -4)
    disableSnap(glow)
    f.glow = glow

    -- Crisp 2px inner flash border (WHITE)
    local rim = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    rim:EnableMouse(false)
    rim:SetAllPoints(f)
    if type(rim.SetBackdrop) == "function" then
      rim:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
    end
    f.rim = rim

    -- Diagonal light sweep (Fill_sweep.tga) — used in "full" mode
    local sweep = f:CreateTexture(nil, "OVERLAY", nil, 4)
    sweep:SetTexture(FX_DIR .. "Fill_sweep.tga")
    sweep:SetBlendMode("ADD")
    sweep:SetSize(22, 64)
    sweep:SetPoint("RIGHT", f, "LEFT", 0, 0)
    disableSnap(sweep)
    sweep:Hide()
    f.sweep = sweep

    -- 4-point corner glint (Star.tga) — used in "full" mode on loot
    local star = f:CreateTexture(nil, "OVERLAY", nil, 5)
    star:SetTexture(FX_DIR .. "Star.tga")
    star:SetBlendMode("ADD")
    star:SetSize(16, 16)
    star:SetPoint("TOPRIGHT", f, "TOPRIGHT", 3, 3)
    disableSnap(star)
    star:Hide()
    f.star = star

    if type(f.CreateAnimationGroup) == "function" then
      local ag = f:CreateAnimationGroup()
      local aIn = ag:CreateAnimation("Alpha")
      aIn:SetOrder(1)
      aIn:SetFromAlpha(0)
      aIn:SetToAlpha(0.95)
      aIn:SetDuration(0.065)
      safeSmoothing(aIn, "OUT")
      local aOut = ag:CreateAnimation("Alpha")
      aOut:SetOrder(2)
      aOut:SetFromAlpha(0.95)
      aOut:SetToAlpha(0)
      aOut:SetDuration(0.32)
      safeSmoothing(aOut, "IN")
      ag._aOut = aOut
      ag:SetScript("OnFinished", function()
        f:Hide()
        f._busy = nil
        sweep:Hide()
        star:Hide()
      end)
      f.ag = ag

      local sAg = sweep:CreateAnimationGroup()
      local sTr = sAg:CreateAnimation("Translation")
      sTr:SetOffset(68, 0)
      sTr:SetDuration(0.32)
      safeSmoothing(sTr, "OUT")
      local sA = sAg:CreateAnimation("Alpha")
      sA:SetFromAlpha(0.75)
      sA:SetToAlpha(0)
      sA:SetDuration(0.32)
      safeSmoothing(sA, "IN")
      sAg._tr = sTr
      f.sweepAg = sAg

      local stAg = star:CreateAnimationGroup()
      local stS = stAg:CreateAnimation("Scale")
      setScaleAnim(stS, 0.4, 0.4, 1.15, 1.15)
      stS:SetDuration(0.18)
      safeSmoothing(stS, "OUT")
      local stA = stAg:CreateAnimation("Alpha")
      stA:SetOrder(2)
      stA:SetFromAlpha(1)
      stA:SetToAlpha(0)
      stA:SetDuration(0.24)
      safeSmoothing(stA, "IN")
      f.starAg = stAg
    end

    cells[i] = f
  end

  local pool = {}

  function pool:Play(targetHost, r, g, b, kind)
    if not Anim:IsEnabled() or type(targetHost) ~= "table" then return end
    if (kind == "sort" or kind == "combine" or kind == "expand") and (not Anim:IsFull()) then return end
    local cell = nil
    for i = 1, count do
      if not cells[i]._busy then cell = cells[i]; break end
    end
    if not cell then
      cursor = (cursor % count) + 1
      cell = cells[cursor]
    end
    cell._busy = true
    cell:ClearAllPoints()
    cell:SetAllPoints(targetHost)
    if type(targetHost.GetFrameStrata) == "function" and type(cell.SetFrameStrata) == "function" then
      pcall(cell.SetFrameStrata, cell, targetHost:GetFrameStrata() or "MEDIUM")
    end
    if type(targetHost.GetFrameLevel) == "function" and type(cell.SetFrameLevel) == "function" then
      cell:SetFrameLevel((targetHost:GetFrameLevel() or 10) + 4)
    end

    r, g, b = r or 1.0, g or 0.85, b or 0.30
    cell.glow:SetVertexColor(r, g, b, kind == "loot" and 0.65 or 0.45)
    if type(cell.rim.SetBackdropBorderColor) == "function" then
      cell.rim:SetBackdropBorderColor(r, g, b, 0.95)
    end

    local dur = (kind == "loot") and 0.34 or 0.17
    if cell.ag and cell.ag._aOut then
      cell.ag._aOut:SetDuration(dur)
    end

    local full = Anim:IsFull()
    if full and (kind == "loot" or kind == "combine") and cell.sweepAg then
      local w = (type(targetHost.GetWidth) == "function" and targetHost:GetWidth()) or 38
      cell.sweep:SetVertexColor(r, g, b, 0.72)
      cell.sweep:Show()
      if cell.sweepAg._tr then cell.sweepAg._tr:SetOffset(w + 26, 0) end
      cell.sweepAg:Stop()
      cell.sweepAg:Play()
    else
      cell.sweep:Hide()
    end

    if full and kind == "loot" and cell.starAg then
      cell.star:SetVertexColor(1.0, 0.96, 0.82, 0.95)
      cell.star:Show()
      cell.starAg:Stop()
      cell.starAg:Play()
    else
      cell.star:Hide()
    end

    cell:Show()
    if cell.ag then
      cell.ag:Stop()
      cell.ag:Play()
    end
  end

  function pool:StopAll()
    for i = 1, count do
      local c = cells[i]
      if c.ag and c.ag:IsPlaying() then c.ag:Stop() end
      if c.sweepAg and c.sweepAg:IsPlaying() then c.sweepAg:Stop() end
      if c.starAg and c.starAg:IsPlaying() then c.starAg:Stop() end
      c._busy = nil
      c:Hide()
    end
  end

  return pool
end

------------------------------------------------------------------------
-- 9. Single Clipped Shimmer Wave (Sort / Restack / Batch Completion)
------------------------------------------------------------------------

function Anim:CreateSweepFX(parent)
  local host = CreateFrame("Frame", nil, parent)
  host:EnableMouse(false)
  host:SetAllPoints(parent)
  if type(host.SetClipsChildren) == "function" then host:SetClipsChildren(true) end
  host:Hide()

  local mover = CreateFrame("Frame", nil, host)
  mover:EnableMouse(false)
  mover:SetWidth(96)
  mover:SetPoint("TOPRIGHT", host, "TOPLEFT", 0, 0)
  mover:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", 0, 0)

  local band = mover:CreateTexture(nil, "OVERLAY", nil, 6)
  band:SetTexture(FX_DIR .. "Fill_sweep.tga")
  band:SetBlendMode("ADD")
  band:SetAllPoints(mover)
  disableSnap(band)

  local edge = mover:CreateTexture(nil, "OVERLAY", nil, 7)
  edge:SetTexture(FX_DIR .. "Rim.tga")
  edge:SetBlendMode("ADD")
  edge:SetWidth(20)
  edge:SetPoint("TOPRIGHT", mover, "TOPRIGHT", 6, 0)
  edge:SetPoint("BOTTOMRIGHT", mover, "BOTTOMRIGHT", 6, 0)
  disableSnap(edge)

  local agTr, agAlpha
  if type(mover.CreateAnimationGroup) == "function" and type(host.CreateAnimationGroup) == "function" then
    agTr = mover:CreateAnimationGroup()
    local tr = agTr:CreateAnimation("Translation")
    tr:SetOffset(600, 0)
    tr:SetDuration(0.30)
    safeSmoothing(tr, "OUT")
    agTr._tr = tr

    agAlpha = host:CreateAnimationGroup()
    local a1 = agAlpha:CreateAnimation("Alpha")
    a1:SetOrder(1)
    a1:SetFromAlpha(0)
    a1:SetToAlpha(0.28)
    a1:SetDuration(0.06)
    local a2 = agAlpha:CreateAnimation("Alpha")
    a2:SetOrder(2)
    a2:SetFromAlpha(0.28)
    a2:SetToAlpha(0)
    a2:SetDuration(0.24)
    safeSmoothing(a2, "IN")
    agAlpha:SetScript("OnFinished", function() host:Hide() end)
  end

  local fx = {}
  function fx:Play(r, g, b)
    if (not Anim:IsFull()) or inCombat() or (not safeVisible(parent)) then return end
    local w = (type(parent.GetWidth) == "function" and parent:GetWidth()) or 580
    if type(parent.GetFrameLevel) == "function" and type(host.SetFrameLevel) == "function" then
      host:SetFrameLevel((parent:GetFrameLevel() or 12) + 20)
    end
    band:SetVertexColor(r or 1.0, g or 0.86, b or 0.34, 1)
    edge:SetVertexColor(1.0, 0.96, 0.72, 0.85)
    if agTr and agTr._tr then agTr._tr:SetOffset(w + 116, 0) end
    host:Show()
    if agTr then agTr:Stop(); agTr:Play() end
    if agAlpha then agAlpha:Stop(); agAlpha:Play() end
  end
  return fx
end
