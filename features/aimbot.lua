--[[
  features/aimbot.lua
  FOV circles, silent aim, RMB aim, true silent aim, findAimTarget, aimStep
]]
return function(ctx)
  local settings             = ctx.settings
  local Players              = ctx.Players
  local LocalPlayer          = ctx.LocalPlayer
  local RunService           = ctx.RunService
  local COLORS               = ctx.COLORS
  local FILTER_TYPE          = ctx.FILTER_TYPE
  local VIS_MIN_TRANSPARENCY = ctx.VIS_MIN_TRANSPARENCY
  local VIS_MIN_HIT_DISTANCE = ctx.VIS_MIN_HIT_DISTANCE
  local registerCleanup      = ctx.registerCleanup

  ctx.fovCircle = Drawing.new("Circle")
  ctx.fovCircle.Thickness = 1
  ctx.fovCircle.Color     = COLORS.tracer
  ctx.fovCircle.Filled    = false
  ctx.fovCircle.NumSides  = 60
  ctx.fovCircle.Visible   = false

  ctx.silentFovCircle = Drawing.new("Circle")
  ctx.silentFovCircle.Thickness = 1
  ctx.silentFovCircle.Color     = Color3.fromRGB(0, 200, 255)
  ctx.silentFovCircle.Filled    = false
  ctx.silentFovCircle.NumSides  = 60
  ctx.silentFovCircle.Visible   = false

  ctx.rmbFovCircle = Drawing.new("Circle")
  ctx.rmbFovCircle.Thickness = 1
  ctx.rmbFovCircle.Color     = Color3.fromRGB(255, 170, 0)
  ctx.rmbFovCircle.Filled    = false
  ctx.rmbFovCircle.NumSides  = 60
  ctx.rmbFovCircle.Visible   = false

  ctx.silentLine = Drawing.new("Line")
  ctx.silentLine.Thickness = 2
  ctx.silentLine.Color     = Color3.fromRGB(255, 70, 70)
  ctx.silentLine.Visible   = false

  ctx.silentText = Drawing.new("Text")
  ctx.silentText.Size    = 16
  ctx.silentText.Center  = true
  ctx.silentText.Outline = true
  ctx.silentText.Color   = Color3.fromRGB(255, 90, 90)
  ctx.silentText.Visible = false

  ctx.aiming           = false
  ctx.aimRuns          = 0
  ctx.lastAimDot       = 0
  ctx.lastTargetName   = nil
  ctx.inputConnections = {}
  ctx.silentHeld       = false
  ctx.silentRmbHeld    = false
  ctx.trueFireHeld     = false
  ctx.lastTrueShot     = 0

  function ctx.vehicleModelOf(char)
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local seat = hum and hum.SeatPart
    if not seat then return nil end
    local model = seat:FindFirstAncestorOfClass("Model")
    if model then return model end
    return seat:FindFirstAncestorWhichIsA("Model")
  end

  function ctx.findAimTarget(cam, ignoreWalls, fovPx, hitbox, range, requireVisible)
    if not cam then return nil, nil end
    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
    local bestPos, bestChar = nil, nil
    local bestDist, bestCamDist = fovPx or settings.aimfov, math.huge
    local rangeLimit = range or settings.aimRange
    local cameraPos = cam.CFrame.Position
    local params = RaycastParams.new()
    params.FilterType = FILTER_TYPE
    params.IgnoreWater = true
    local localVehicle = ctx.vehicleModelOf(LocalPlayer.Character)

    local function isVisible(char, targetPos)
      local filters = { char }
      if LocalPlayer.Character then table.insert(filters, LocalPlayer.Character) end
      local carModel = ctx.vehicleModelOf(char)
      if carModel then table.insert(filters, carModel) end
      if localVehicle then table.insert(filters, localVehicle) end
      params.FilterDescendantsInstances = filters

      local points = {}
      local head = char:FindFirstChild("Head")
      if head and head:IsA("BasePart") then table.insert(points, head.Position) end
      local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
      if torso and torso:IsA("BasePart") then table.insert(points, torso.Position) end
      local root = char:FindFirstChild("HumanoidRootPart")
      if root and root:IsA("BasePart") then table.insert(points, root.Position) end
      if targetPos then table.insert(points, targetPos) end

      for _, pt in ipairs(points) do
        local hit = workspace:Raycast(cameraPos, pt - cameraPos, params)
        if not hit then return true end
        if hit.Distance < VIS_MIN_HIT_DISTANCE then return true end
        if hit.Instance.Transparency >= VIS_MIN_TRANSPARENCY then return true end
        if carModel and hit.Instance:IsDescendantOf(carModel) then return true end
      end
      return false
    end

    local function consider(char)
      if not char then return end
      local hum = char:FindFirstChildOfClass("Humanoid")
      if not hum or hum.Health <= 0 then return end
      local box = hitbox or settings.aimhitbox
      local part
      if box == "Head" then
        part = char:FindFirstChild("Head")
      else
        part = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
      end
      part = part or char:FindFirstChild("HumanoidRootPart")
      if not part then return end

      local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
      local myPos = myRoot and myRoot.Position or cameraPos
      if rangeLimit > 0 and (part.Position - myPos).Magnitude > rangeLimit then return end

      local sp = cam:WorldToViewportPoint(part.Position)
      if sp.Z <= 0 then return end

      local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
      if d >= bestDist then return end
      if (requireVisible or (settings.aimWallCheck and not ignoreWalls)) and not isVisible(char, part.Position) then
        return
      end

      local camDist = (part.Position - cameraPos).Magnitude
      if d < bestDist or (d == bestDist and camDist < bestCamDist) then
        bestDist    = d
        bestCamDist = camDist
        bestPos     = part.Position
        bestChar    = char
      end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
      if plr ~= LocalPlayer then
        consider(plr.Character)
      end
    end
    return bestPos, bestChar
  end

  function ctx.sendTrueSilentShot(targetPos, targetChar)
    if not targetChar then return false end
    local now = os.clock()
    if now - ctx.lastTrueShot < 0.095 then return false end

    local part
    if settings.silentHitbox == "Head" then
      part = targetChar:FindFirstChild("Head")
    else
      part = targetChar:FindFirstChild("UpperTorso") or targetChar:FindFirstChild("Torso")
    end
    part = part or targetChar:FindFirstChild("HumanoidRootPart")
    if not part then return false end

    local weapons = game:GetService("ReplicatedStorage"):FindFirstChild("RobRushWeapons")
    local combat = weapons and weapons:FindFirstChild("Combat")
    local myChar = LocalPlayer.Character
    local muzzle = myChar and (myChar:FindFirstChild("Head") or myChar:FindFirstChild("HumanoidRootPart"))
    if not (combat and muzzle) then return false end

    ctx.lastTrueShot = now
    local origin = muzzle.Position
    local ok = pcall(function()
      combat:FireServer("shoot", origin, part.Position, part)
    end)
    return ok
  end

  function ctx.aimSilentNow(targetPos, targetChar, rangeOverride, fovOverride)
    local cam = workspace.CurrentCamera
    if not cam then return end
    if not targetPos then
      targetPos, targetChar = ctx.findAimTarget(
        cam,
        settings.silentIgnoreWalls,
        fovOverride or settings.silentFov,
        settings.silentHitbox,
        rangeOverride or settings.silentRange
      )
    end
    if not targetPos then return end
    ctx.aimRuns = ctx.aimRuns + 1
    ctx.lastTargetName = targetChar and targetChar.Name or nil
    cam.CFrame = CFrame.lookAt(cam.CFrame.Position, targetPos)
    ctx.lastAimDot = cam.CFrame.LookVector:Dot((targetPos - cam.CFrame.Position).Unit)
  end

  function ctx.renderFovCircles(center)
    if settings.rainbowEsp then
      ctx.fovCircle.Color       = ctx.rainbowColor(os.clock(), 0)
      ctx.silentFovCircle.Color = ctx.rainbowColor(os.clock(), 0.33)
      ctx.rmbFovCircle.Color    = ctx.rainbowColor(os.clock(), 0.66)
    else
      ctx.fovCircle.Color       = Color3.fromRGB(255, 255, 255)
      ctx.silentFovCircle.Color = Color3.fromRGB(0, 200, 255)
      ctx.rmbFovCircle.Color    = Color3.fromRGB(255, 170, 0)
    end
    ctx.fovCircle.Position       = center
    ctx.fovCircle.Radius         = settings.aimfov
    ctx.fovCircle.Visible        = settings.aimbot
    ctx.silentFovCircle.Position = center
    ctx.silentFovCircle.Radius   = settings.silentFov
    ctx.silentFovCircle.Visible  = settings.silentAim
    ctx.rmbFovCircle.Position    = center
    ctx.rmbFovCircle.Radius      = settings.rmbFov
    ctx.rmbFovCircle.Visible     = settings.silentRmb or ctx.silentRmbHeld
  end

  function ctx.aimStep(dt)
    local cam = workspace.CurrentCamera
    if not cam then return end
    if math.abs(cam.FieldOfView - settings.cameraFov) > 0.05 then
      cam.FieldOfView = settings.cameraFov
    end

    local myChar = LocalPlayer.Character
    local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
    if ctx.resetDoubleJump then
      ctx.resetDoubleJump(myHum)
    end
    if ctx.spinStep then
      ctx.spinStep(dt, myChar, myHum)
    end

    local showPos, showChar
    if settings.silentAim and settings.trueSilentAim then
      showPos, showChar = ctx.findAimTarget(
        cam, settings.silentIgnoreWalls, settings.silentFov, settings.silentHitbox, settings.silentRange
      )
    end

    if settings.silentAim and settings.silentTargetShow then
      local linePos, lineChar = ctx.findAimTarget(
        cam, settings.silentIgnoreWalls, settings.silentFov, settings.silentHitbox, settings.silentRange
      )
      local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
      if linePos then
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        local dist = root and math.floor((linePos - root.Position).Magnitude) or 0
        local sp = cam:WorldToViewportPoint(linePos)
        if sp.Z > 0 then
          ctx.silentLine.From    = center
          ctx.silentLine.To      = Vector2.new(sp.X, sp.Y)
          ctx.silentLine.Visible = true
        else
          ctx.silentLine.Visible = false
        end
        ctx.silentText.Position = Vector2.new(center.X, center.Y - settings.silentFov - 18)
        ctx.silentText.Text     = ("SILENT: %s  %dm"):format(lineChar and lineChar.Name or "?", dist)
        ctx.silentText.Visible  = true
      else
        ctx.silentLine.Visible  = false
        ctx.silentText.Position = Vector2.new(center.X, center.Y - settings.silentFov - 18)
        ctx.silentText.Text     = "SILENT: no target"
        ctx.silentText.Visible  = true
      end
    else
      ctx.silentLine.Visible = false
      ctx.silentText.Visible = false
    end

    if settings.silentAim and settings.trueSilentAim then
      if ctx.trueFireHeld and showPos then
        ctx.sendTrueSilentShot(showPos, showChar)
      end
    end

    if ctx.silentHeld and (settings.silentAim or ctx.silentRmbHeld) then
      if ctx.silentRmbHeld then
        ctx.aimSilentNow(nil, nil, settings.rmbAimRange, settings.rmbFov)
      else
        ctx.aimSilentNow(nil, nil, settings.silentRange)
      end
      return
    end

    if not (settings.aimbot and ctx.aiming) then return end
    local targetPos, targetChar = ctx.findAimTarget(cam)
    if not targetPos then return end

    ctx.aimRuns = ctx.aimRuns + 1
    ctx.lastTargetName = targetChar and targetChar.Name or nil
    local camPos = cam.CFrame.Position
    local alpha = math.clamp(1 - settings.aimsmooth / 12, 0.05, 1)
    local dir = (targetPos - camPos).Unit
    local newDir = cam.CFrame.LookVector:Lerp(dir, alpha)
    cam.CFrame = CFrame.lookAt(camPos, camPos + newDir)
    ctx.lastAimDot = cam.CFrame.LookVector:Dot((targetPos - cam.CFrame.Position).Unit)
  end

  registerCleanup(function()
    pcall(function() RunService:UnbindFromRenderStep("SimpleESP_Aim") end)
    for _, conn in ipairs(ctx.inputConnections) do
      pcall(function() conn:Disconnect() end)
    end
    ctx.inputConnections = {}
    for _, d in ipairs({ ctx.fovCircle, ctx.silentFovCircle, ctx.rmbFovCircle, ctx.silentLine, ctx.silentText }) do
      if d then
        pcall(function()
          d.Visible = false
          d:Remove()
        end)
      end
    end
  end)
end
