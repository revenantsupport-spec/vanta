--[[
  features/loadout.lua
  Player Loadout Bar IIFE, exposed as init/update/hide/targetName/destroy
]]
return function(ctx)
  local settings        = ctx.settings
  local Players         = ctx.Players
  local LocalPlayer     = ctx.LocalPlayer
  local COLORS          = ctx.COLORS
  local roleColor       = ctx.roleColor
  local registerCleanup = ctx.registerCleanup

  local loadout = (function()
    local loadoutGui, loadoutBar, loadoutHud, loadoutNameLabel, loadoutBoxes = nil, nil, nil, nil, nil
    local loadoutSig, loadoutTargetPlayer, lastLoadoutAt = nil, nil, 0
    local lootModuleLoaded, weaponConfigLoaded = nil, nil

    local function getLootModule()
      if lootModuleLoaded == nil then
        local ok, mod = pcall(function()
          return require(game:GetService("ReplicatedStorage"):FindFirstChild("RobRushCharacter"):FindFirstChild("Loot"))
        end)
        lootModuleLoaded = (ok and type(mod) == "table") and mod or false
      end
      return lootModuleLoaded or nil
    end

    local function getWeaponConfig()
      if weaponConfigLoaded == nil then
        local ok, mod = pcall(function()
          return require(game:GetService("ReplicatedStorage"):FindFirstChild("RobRushWeapons"):FindFirstChild("Config"))
        end)
        weaponConfigLoaded = (ok and type(mod) == "table") and mod or false
      end
      return weaponConfigLoaded or nil
    end

    local function formatNumber(n)
      local s = tostring(math.floor(tonumber(n) or 0))
      while true do
        local replaced
        s, replaced = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if replaced == 0 then break end
      end
      return s
    end

    local function parseSlots(str, maxSlots)
      local out = {}
      if type(str) ~= "string" or str == "" then return out end
      for part in string.gmatch(str, "([^,]*)") do
        if #out >= (maxSlots or 64) then break end
        local id, cnt = string.match(part, "^([%w_]+)%*(%d+)$")
        if id then
          out[#out + 1] = { id = id, count = tonumber(cnt) or 1 }
        else
          local bare = string.match(part, "^([%w_]+)$")
          out[#out + 1] = bare and { id = bare, count = 1 } or false
        end
      end
      return out
    end

    local function itemDisplayName(id)
      local Loot = getLootModule()
      local def = Loot and Loot.ITEMS and Loot.ITEMS[id]
      if def and def.name then return def.name end
      local CFG = getWeaponConfig()
      local w = CFG and CFG[id]
      if type(w) == "table" and w.name then return w.name end
      return tostring(id or "?")
    end

    local function createItemIcon(parent, id, sizePx)
      local Loot = getLootModule()
      local def = Loot and Loot.ITEMS and Loot.ITEMS[id]
      if not def or not def.rect then return nil end
      local img = Instance.new("ImageLabel")
      img.Name = "Icon_" .. tostring(id)
      img.BackgroundTransparency = 1
      img.Image = def.sheet or Loot.ICONS
      img.ImageRectOffset = Vector2.new(def.rect[1], def.rect[2])
      img.ImageRectSize = Vector2.new(def.rect[3], def.rect[4])
      img.ScaleType = Enum.ScaleType.Fit
      img.Size = UDim2.fromOffset(sizePx, sizePx)
      img.Parent = parent
      return img
    end

    local function ensureLoadoutBar()
      if loadoutGui then return end
      local sg = Instance.new("ScreenGui")
      sg.Name = "SimpleESP_Loadout"
      sg.ResetOnSpawn = false
      sg.IgnoreGuiInset = true
      sg.DisplayOrder = 60
      sg.Parent = game:GetService("CoreGui")
      loadoutGui = sg

      local hud = Instance.new("Frame")
      hud.Name = "PlayerBar"
      hud.AnchorPoint = Vector2.new(0.5, 0)
      hud.Position = UDim2.new(0.5, 0, 0, 30)
      hud.Size = UDim2.fromOffset(420, 24)
      hud.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
      hud.BackgroundTransparency = 0.2
      hud.BorderSizePixel = 0
      hud.Visible = false
      hud.Parent = sg
      local hudCorner = Instance.new("UICorner")
      hudCorner.CornerRadius = UDim.new(0, 6)
      hudCorner.Parent = hud
      local hudStroke = Instance.new("UIStroke")
      hudStroke.Thickness = 1
      hudStroke.Color = Color3.fromRGB(255, 255, 255)
      hudStroke.Transparency = 0.6
      hudStroke.Parent = hud
      loadoutHud = hud

      local nl = Instance.new("TextLabel")
      nl.Name = "NameText"
      nl.BackgroundTransparency = 1
      nl.Size = UDim2.fromOffset(420, 24)
      nl.Font = Enum.Font.GothamBold
      nl.TextSize = 13
      nl.TextColor3 = Color3.fromRGB(255, 255, 255)
      nl.Text = ""
      nl.Parent = hud
      loadoutNameLabel = nl

      local bar = Instance.new("Frame")
      bar.Name = "Boxes"
      bar.AnchorPoint = Vector2.new(0.5, 0)
      bar.Position = UDim2.new(0.5, 0, 0, 58)
      bar.Size = UDim2.fromOffset(4 * 76 + 3 * 6 + 16, 100)
      bar.BackgroundTransparency = 1
      bar.Visible = false
      bar.Parent = sg
      loadoutBar = bar
      loadoutBoxes = {}

      local labels = { "PRIMARY", "SECONDARY", "POCKETS 1-2", "POCKETS 3-4" }
      for i = 1, 4 do
        local box = Instance.new("Frame")
        box.Name = "Slot" .. i
        box.Position = UDim2.fromOffset(8 + (i - 1) * (76 + 6), 8)
        box.Size = UDim2.fromOffset(76, 86)
        box.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
        box.BackgroundTransparency = 0.25
        box.BorderSizePixel = 0
        box.Parent = bar
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = box
        local stroke = Instance.new("UIStroke")
        stroke.Thickness = 1
        stroke.Color = COLORS.player
        stroke.Transparency = 0.25
        stroke.Parent = box

        local tag = Instance.new("TextLabel")
        tag.Name = "Tag"
        tag.BackgroundTransparency = 1
        tag.Position = UDim2.fromOffset(0, 3)
        tag.Size = UDim2.fromOffset(76, 12)
        tag.Font = Enum.Font.GothamMedium
        tag.TextSize = 9
        tag.TextColor3 = Color3.fromRGB(170, 170, 180)
        tag.Text = labels[i]
        tag.Parent = box

        loadoutBoxes[i] = { box = box, stroke = stroke }
      end
    end

    local function clearBoxChildren(boxEntry)
      for _, child in ipairs(boxEntry.box:GetChildren()) do
        if child.Name ~= "Tag" and not child:IsA("UICorner") and not child:IsA("UIStroke") then
          child:Destroy()
        end
      end
    end

    local function fillWeaponBox(boxEntry, weaponId)
      clearBoxChildren(boxEntry)
      if not weaponId or weaponId == "" or weaponId == "Fists" then
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromOffset(76, 58)
        t.Position = UDim2.fromOffset(0, 18)
        t.Font = Enum.Font.GothamMedium
        t.TextSize = 10
        t.TextColor3 = Color3.fromRGB(200, 200, 200)
        t.Text = weaponId == "Fists" and "Fists" or "none"
        t.Parent = boxEntry.box
        return
      end
      local icon = createItemIcon(boxEntry.box, weaponId, 44)
      if icon then
        icon.Position = UDim2.fromOffset(16, 18)
      else
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.fromOffset(76, 44)
        t.Position = UDim2.fromOffset(0, 20)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 11
        t.TextColor3 = Color3.fromRGB(230, 230, 230)
        t.Text = weaponId
        t.Parent = boxEntry.box
      end
      local nm = Instance.new("TextLabel")
      nm.BackgroundTransparency = 1
      nm.Position = UDim2.fromOffset(2, 64)
      nm.Size = UDim2.fromOffset(72, 20)
      nm.Font = Enum.Font.GothamMedium
      nm.TextSize = 9
      nm.TextColor3 = Color3.fromRGB(235, 235, 240)
      nm.TextWrapped = true
      nm.Text = itemDisplayName(weaponId)
      nm.Parent = boxEntry.box
    end

    local function fillPocketBox(boxEntry, slots)
      clearBoxChildren(boxEntry)
      for i = 1, 2 do
        local slot = slots[i]
        local baseX = 8 + (i - 1) * 34
        if slot and slot.id then
          local icon = createItemIcon(boxEntry.box, slot.id, 28)
          if icon then icon.Position = UDim2.fromOffset(baseX, 18) end
          local cnt = Instance.new("TextLabel")
          cnt.BackgroundTransparency = 1
          cnt.Position = UDim2.fromOffset(baseX - 2, 48)
          cnt.Size = UDim2.fromOffset(32, 14)
          cnt.Font = Enum.Font.GothamBold
          cnt.TextSize = 9
          cnt.TextColor3 = Color3.fromRGB(240, 240, 240)
          cnt.Text = "x" .. tostring(slot.count or 1)
          cnt.Parent = boxEntry.box
        else
          local t = Instance.new("TextLabel")
          t.BackgroundTransparency = 1
          t.Position = UDim2.fromOffset(baseX, 20)
          t.Size = UDim2.fromOffset(28, 28)
          t.Font = Enum.Font.GothamMedium
          t.TextSize = 14
          t.TextColor3 = Color3.fromRGB(90, 90, 100)
          t.Text = "-"
          t.Parent = boxEntry.box
        end
      end
    end

    local function resolveLoadout(plr)
      local primary = plr:GetAttribute("RREq_weapon_0")
      local secondary = plr:GetAttribute("RREq_weapon_1")
      local char = plr.Character
      if (not primary or primary == "") and char then
        local held = char:GetAttribute("Weapon")
        if held and held ~= "" then primary = held end
      end
      if not secondary or secondary == "" then
        local Loot = getLootModule()
        local invItems = parseSlots(plr:GetAttribute("RRInv"), 90)
        for _, entry in ipairs(invItems) do
          if entry and entry.id ~= primary then
            local def = Loot and Loot.ITEMS and Loot.ITEMS[entry.id]
            if def and def.kind == "weapon" then
              secondary = entry.id
              break
            end
          end
        end
      end
      return {
        role      = plr:GetAttribute("RRRole") or "",
        cash      = plr:GetAttribute("RRCash") or 0,
        dirty     = plr:GetAttribute("RRDirtyCash") or 0,
        primary   = primary,
        secondary = secondary,
        pockets   = parseSlots(plr:GetAttribute("RRPockets"), 4),
      }
    end

    local function renderLoadoutContents(plr, data)
      local roleCol = roleColor(data.role)
      local cashText = "$" .. formatNumber(data.cash)
      if (tonumber(data.dirty) or 0) > 0 then
        cashText = cashText .. " (+$" .. formatNumber(data.dirty) .. " dirty)"
      end
      loadoutNameLabel.Text = ("%s  [%s]  %s"):format(plr.Name, data.role ~= "" and data.role or "?", cashText)
      loadoutNameLabel.TextColor3 = roleCol
      for i = 1, 4 do
        loadoutBoxes[i].stroke.Color = roleCol
      end
      fillWeaponBox(loadoutBoxes[1], data.primary)
      fillWeaponBox(loadoutBoxes[2], data.secondary)
      fillPocketBox(loadoutBoxes[3], { data.pockets[1], data.pockets[2] })
      fillPocketBox(loadoutBoxes[4], { data.pockets[3], data.pockets[4] })
    end

    local function hideLoadoutBar()
      if loadoutBar then loadoutBar.Visible = false end
      if loadoutHud then loadoutHud.Visible = false end
      loadoutSig = nil
    end

    local function updateLoadoutBar(cam)
      if not settings.loadoutEsp then
        if loadoutBar and loadoutBar.Visible then hideLoadoutBar() end
        return
      end
      ensureLoadoutBar()
      if os.clock() - lastLoadoutAt < 0.1 then return end
      lastLoadoutAt = os.clock()

      local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
      local best, bestPx = nil, 120
      for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
          local char = plr.Character
          local root = char and char:FindFirstChild("HumanoidRootPart")
          local hum = char and char:FindFirstChildOfClass("Humanoid")
          if root and hum and hum.Health > 0 then
            local sp = cam:WorldToViewportPoint(root.Position)
            if sp.Z > 0 and (root.Position - cam.CFrame.Position).Magnitude <= settings.espRange then
              local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
              if d < bestPx then
                bestPx = d
                best = plr
              end
            end
          end
        end
      end
      if not best then
        hideLoadoutBar()
        loadoutTargetPlayer = nil
        return
      end

      local data = resolveLoadout(best)
      local sig = table.concat({
        best.Name, data.role, tostring(data.cash), tostring(data.dirty),
        tostring(data.primary), tostring(data.secondary),
        tostring(best:GetAttribute("RRPockets")),
      }, "|")
      loadoutTargetPlayer = best
      if sig ~= loadoutSig then
        loadoutSig = sig
        renderLoadoutContents(best, data)
      end
      loadoutBar.Visible = true
      loadoutHud.Visible = true
    end

    return {
      init       = ensureLoadoutBar,
      update     = updateLoadoutBar,
      hide       = hideLoadoutBar,
      targetName = function()
        return loadoutTargetPlayer and loadoutTargetPlayer.Name or nil
      end,
      destroy    = function()
        if loadoutGui then
          pcall(function() loadoutGui:Destroy() end)
        end
        loadoutGui, loadoutBar, loadoutHud, loadoutNameLabel, loadoutBoxes = nil, nil, nil, nil, nil
        loadoutSig, loadoutTargetPlayer = nil, nil
      end,
    }
  end)()

  ctx.loadout = loadout
  registerCleanup(loadout.destroy)
end
