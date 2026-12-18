--[[
  features/esp.lua
  Player & NPC ESP, skeleton, tracers, bounding box projection, nearestCopDistance
]]
return function(ctx)
  local settings        = ctx.settings
  local Players         = ctx.Players
  local LocalPlayer     = ctx.LocalPlayer
  local COLORS          = ctx.COLORS
  local registerCleanup = ctx.registerCleanup

  ctx.objects     = {}
  ctx.npcCache    = {}
  ctx.lastNpcScan = 0

  ctx.SKELETON_R15 = {
    { "Head", "UpperTorso" },
    { "UpperTorso", "LowerTorso" },
    { "UpperTorso", "LeftUpperArm" },
    { "LeftUpperArm", "LeftLowerArm" },
    { "LeftLowerArm", "LeftHand" },
    { "UpperTorso", "RightUpperArm" },
    { "RightUpperArm", "RightLowerArm" },
    { "RightLowerArm", "RightHand" },
    { "LowerTorso", "LeftUpperLeg" },
    { "LeftUpperLeg", "LeftLowerLeg" },
    { "LeftLowerLeg", "LeftFoot" },
    { "LowerTorso", "RightUpperLeg" },
    { "RightUpperLeg", "RightLowerLeg" },
    { "RightLowerLeg", "RightFoot" },
  }
  ctx.SKELETON_R6 = {
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
  }

  function ctx.destroyEntry(char)
    local e = ctx.objects[char]
    if not e then return end
    ctx.objects[char] = nil
    for _, drawing in ipairs({ e.name, e.tracer }) do
      pcall(function() drawing:Remove() end)
    end
    if e.skel then
      for _, line in ipairs(e.skel) do
        pcall(function() line:Remove() end)
      end
    end
  end

  function ctx.clearGroup(group)
    for char, e in pairs(ctx.objects) do
      if not group or e.group == group then
        ctx.destroyEntry(char)
      end
    end
  end

  local function isPlayerCharacter(model)
    for _, plr in ipairs(Players:GetPlayers()) do
      if plr.Character == model then return true end
    end
    return false
  end

  function ctx.scanNpcs()
    local found = {}
    local function consider(model)
      if model:IsA("Model") and not isPlayerCharacter(model) then
        local hum = model:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 and model:FindFirstChild("HumanoidRootPart") then
          found[model] = true
        end
      end
    end
    for _, child in ipairs(workspace:GetChildren()) do
      if child:IsA("Model") then consider(child) end
    end
    local folder = workspace:FindFirstChild("RRNpcs")
    if folder then
      for _, child in ipairs(folder:GetChildren()) do
        if child:IsA("Model") then consider(child) end
      end
    end
    ctx.npcCache = found
  end

  function ctx.nearestCopDistance()
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not root then return nil end
    local best = nil
    for _, plr in ipairs(Players:GetPlayers()) do
      if plr ~= LocalPlayer and plr:GetAttribute("RRRole") == "Police" then
        local croot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if croot then
          local d = (croot.Position - root.Position).Magnitude
          if not best or d < best then best = d end
        end
      end
    end
    return best
  end

  function ctx.ensureEntry(char, group)
    local e = ctx.objects[char]
    if e and e.group ~= group then
      ctx.destroyEntry(char)
      e = nil
    end
    if not e then
      e = {
        group  = group,
        skel   = {},
        name   = Drawing.new("Text"),
        tracer = Drawing.new("Line"),
      }
      e.name.Color       = COLORS[group] or COLORS.unknown
      e.name.Size        = 14
      e.name.Center      = true
      e.name.Outline     = true
      e.name.Visible     = false
      e.tracer.Color     = COLORS.tracer
      e.tracer.Thickness = 1
      e.tracer.Visible   = false
      ctx.objects[char] = e
    end
    return e
  end

  function ctx.hideEntry(e)
    e.name.Visible   = false
    e.tracer.Visible = false
    if e.skel then
      for _, line in ipairs(e.skel) do
        line.Visible = false
      end
    end
  end

  function ctx.renderSkeleton(e, char, cam, color, camPos)
    if not settings.skeleton then
      for _, line in ipairs(e.skel) do
        line.Visible = false
      end
      return
    end
    local root = char:FindFirstChild("HumanoidRootPart")
    if root and camPos and (root.Position - camPos).Magnitude > settings.espRange then
      for _, line in ipairs(e.skel) do
        line.Visible = false
      end
      return
    end
    local links = char:FindFirstChild("UpperTorso") and ctx.SKELETON_R15 or ctx.SKELETON_R6
    for i, link in ipairs(links) do
      local line = e.skel[i]
      if not line then
        line = Drawing.new("Line")
        line.Thickness = 1
        line.Visible = false
        e.skel[i] = line
      end
      local a = char:FindFirstChild(link[1])
      local b = char:FindFirstChild(link[2])
      if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
        local spa = cam:WorldToViewportPoint(a.Position)
        local spb = cam:WorldToViewportPoint(b.Position)
        if spa.Z > 0 and spb.Z > 0 then
          line.From    = Vector2.new(spa.X, spa.Y)
          line.To      = Vector2.new(spb.X, spb.Y)
          line.Color   = color
          line.Visible = true
        else
          line.Visible = false
        end
      else
        line.Visible = false
      end
    end
    for i = #links + 1, #e.skel do
      e.skel[i].Visible = false
    end
  end

  function ctx.renderTargets(cam, localRoot)
    local targets = {}
    if settings.players or settings.chams then
      for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
          local char = plr.Character
          if char and char:FindFirstChild("HumanoidRootPart") then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
              targets[char] = {
                group = "player",
                label = plr.Name,
                role  = plr:GetAttribute("RRRole") or "",
              }
            end
          end
        end
      end
    end
    if settings.npcs then
      for model in pairs(ctx.npcCache) do
        if model.Parent then
          local hum = model:FindFirstChildOfClass("Humanoid")
          if hum and hum.Health > 0 and model:FindFirstChild("HumanoidRootPart") then
            targets[model] = { group = "npc", label = model.Name }
          end
        end
      end
    end

    -- Only render 2D ESP entries for enabled groups
    local espTargets = {}
    for char, info in pairs(targets) do
      if (info.group == "player" and settings.players) or (info.group == "npc" and settings.npcs) then
        espTargets[char] = info
      end
    end

    for char in pairs(ctx.objects) do
      if not espTargets[char] then
        ctx.destroyEntry(char)
      end
    end

    if ctx.updateChams then
      ctx.updateChams(cam, targets)
    end

    local bottom = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y)
    local camPos = cam.CFrame.Position
    for char, info in pairs(espTargets) do
      local e = ctx.ensureEntry(char, info.group)
      local rc
      if settings.rainbowEsp then
        local idx = 0
        for i, plr in ipairs(Players:GetPlayers()) do
          if plr.Character == char then idx = i break end
        end
        rc = ctx.rainbowColor(os.clock(), idx * 0.11)
      elseif info.group == "player" then
        rc = ctx.roleColor(info.role)
      else
        rc = COLORS.npc
      end
      if e.lastColor ~= rc then
        e.lastColor  = rc
        e.name.Color = rc
      end

      local root = char:FindFirstChild("HumanoidRootPart")
      local hum = char:FindFirstChildOfClass("Humanoid")
      if root and hum and hum.Health > 0 and (root.Position - camPos).Magnitude <= settings.espRange then
        local rootSp = cam:WorldToViewportPoint(root.Position)
        if rootSp.Z > 0 then
          local parts = {}
          if settings.showName then table.insert(parts, info.label) end
          if settings.showRole and info.group == "player" and info.role ~= "" then
            table.insert(parts, "[" .. info.role .. "]")
          end
          if settings.showHealth then
            table.insert(parts, "[" .. math.floor(hum.Health) .. "]")
          end
          if settings.showDist and localRoot then
            table.insert(parts, math.floor((root.Position - localRoot.Position).Magnitude) .. "m")
          end
          if #parts > 0 then
            local head = char:FindFirstChild("Head")
            local topPos = (head and head:IsA("BasePart"))
              and (head.Position + Vector3.new(0, 1.2, 0))
              or (root.Position + Vector3.new(0, 3, 0))
            local nameSp = cam:WorldToViewportPoint(topPos)
            if nameSp.Z > 0 then
              e.name.Text     = table.concat(parts, " ")
              e.name.Position = Vector2.new(nameSp.X, nameSp.Y - 10)
              e.name.Visible  = true
            else
              e.name.Visible  = false
            end
          else
            e.name.Visible = false
          end

          e.tracer.From    = bottom
          e.tracer.To      = Vector2.new(rootSp.X, rootSp.Y)
          e.tracer.Visible = settings.tracers

          ctx.renderSkeleton(e, char, cam, rc, camPos)
        else
          ctx.hideEntry(e)
        end
      elseif root and hum and hum.Health > 0 then
        ctx.hideEntry(e)
      else
        ctx.destroyEntry(char)
      end
    end
  end

  registerCleanup(function()
    ctx.clearGroup(nil)
    ctx.npcCache = {}
  end)
end
