--[[
  features/chams.lua
  chamObjects, chamParts, ensureCham/destroyCham, clearAllChams, updateChams
]]
return function(ctx)
  local settings        = ctx.settings
  local COLORS          = ctx.COLORS
  local Players         = ctx.Players
  local registerCleanup = ctx.registerCleanup

  ctx.chamObjects = {}
  ctx.chamParts   = {}

  function ctx.destroyCham(char)
    local e = ctx.chamObjects[char]
    if e then
      pcall(function() e.highlight:Destroy() end)
      ctx.chamObjects[char] = nil
    end
    local saved = ctx.chamParts[char]
    if saved then
      for part, orig in pairs(saved) do
        if part.Parent then
          pcall(function()
            part.Color = orig.Color
            part.Material = orig.Material
          end)
        end
      end
      ctx.chamParts[char] = nil
    end
  end

  function ctx.ensureCham(char, group, color)
    if settings.chamsMode == "Material" then
      local saved = ctx.chamParts[char]
      if not saved then
        saved = {}
        ctx.chamParts[char] = saved
      end
      for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("BasePart") and not saved[d] then
          saved[d] = { Color = d.Color, Material = d.Material }
        end
      end
      for part in pairs(saved) do
        if part.Parent then
          part.Color = color
          part.Material = Enum.Material.ForceField
        end
      end
      return
    end

    local e = ctx.chamObjects[char]
    if not e then
      local hl = Instance.new("Highlight")
      hl.Name = "SimpleESP_Cham"
      hl.FillColor = color
      hl.OutlineColor = Color3.fromRGB(255, 255, 255)
      hl.FillTransparency = settings.chamsFillTransparency
      hl.OutlineTransparency = settings.chamsOutlineTransparency
      hl.DepthMode = settings.chamsThroughWalls
        and Enum.HighlightDepthMode.AlwaysOnTop
        or Enum.HighlightDepthMode.Occluded
      hl.Adornee = char
      hl.Parent = char
      ctx.chamObjects[char] = { highlight = hl, group = group }
    else
      e.highlight.FillColor = color
      e.highlight.FillTransparency = settings.chamsFillTransparency
      e.highlight.OutlineTransparency = settings.chamsOutlineTransparency
      e.highlight.DepthMode = settings.chamsThroughWalls
        and Enum.HighlightDepthMode.AlwaysOnTop
        or Enum.HighlightDepthMode.Occluded
    end
  end

  function ctx.clearAllChams()
    local chars = {}
    for char in pairs(ctx.chamObjects) do chars[#chars + 1] = char end
    for char in pairs(ctx.chamParts) do chars[#chars + 1] = char end
    for _, char in ipairs(chars) do
      ctx.destroyCham(char)
    end
  end

  function ctx.updateChams(cam, targets)
    if not settings.chams then
      if next(ctx.chamObjects) ~= nil or next(ctx.chamParts) ~= nil then
        ctx.clearAllChams()
      end
      return
    end

    local camPos = cam.CFrame.Position
    for char, info in pairs(targets) do
      local rootC = char:FindFirstChild("HumanoidRootPart")
      local inRange = rootC and (rootC.Position - camPos).Magnitude <= settings.chamsRange
      if inRange then
        local color
        if settings.rainbowEsp then
          local idx = 0
          for i, plr in ipairs(Players:GetPlayers()) do
            if plr.Character == char then idx = i break end
          end
          color = ctx.rainbowColor(os.clock(), idx * 0.11)
        elseif info.group == "player" then
          color = ctx.roleColor(info.role)
        else
          color = COLORS.npc
        end
        ctx.ensureCham(char, info.group, color)
      else
        ctx.destroyCham(char)
      end
    end

    local stale = {}
    for char in pairs(ctx.chamObjects) do
      if not targets[char] then stale[#stale + 1] = char end
    end
    for char in pairs(ctx.chamParts) do
      if not targets[char] then stale[#stale + 1] = char end
    end
    for _, char in ipairs(stale) do
      ctx.destroyCham(char)
    end
  end

  registerCleanup(ctx.clearAllChams)
end
