--// Spider-Man Web-Swinging & Wall-Climbing Script (Delta & Xeno Ready)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

--// ==========================================
--// CONFIGURATION (Tweak these to your liking)
--// ==========================================
local Config = {
    MaxWebDistance = 280,     -- How far your web can reach (studs)
    SwingSpeed = 95,          -- Forward momentum speed while swinging
    SwingLift = 28,           -- Upward arc lift so you don't drag on the floor
    ReleaseBoost = 1.25,      -- Speed multiplier when letting go of a web
    ZipPower = 145,           -- Pull speed for [Web Zip] onto rooftops
    ClimbSpeed = 42,          -- Vertical climbing speed up walls
    WallDetectDist = 4.2,     -- How close to a wall before climbing activates
    
    -- Optional PC Keybinds (for Xeno)
    SwingKey = Enum.KeyCode.E,
    ZipKey = Enum.KeyCode.Q,
    ClimbToggleKey = Enum.KeyCode.C,
}

--// Clean up any old GUI if re-executed
local function GetSafeGuiParent()
    local ok, hui = pcall(function()
        return gethui and gethui()
    end)
    if ok and hui then return hui end
    local okCore = pcall(function()
        local _ = CoreGui.Name
    end)
    if okCore then return CoreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local GuiParent = GetSafeGuiParent()
if GuiParent:FindFirstChild("SpideyMovementHUD") then
    GuiParent.SpideyMovementHUD:Destroy()
end

--// State Variables
local isSwinging = false
local isZipping = false
local wallClimbEnabled = true
local isClimbing = false
local swingAnchor = nil
local currentBeam = nil
local attachStart = nil
local attachEnd = nil
local anchorPart = nil
local activeConnections = {}

--// ==========================================
--// MOBILE TOUCH + PC HUD CREATION
--// ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SpideyMovementHUD"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = GuiParent

local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 210, 0, 175)
MainFrame.Position = UDim2.new(1, -225, 0.5, -85)
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(210, 35, 45)
MainStroke.Thickness = 1.8
MainStroke.Parent = MainFrame

-- Title Bar
local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -36, 0, 28)
TitleLabel.Position = UDim2.new(0, 10, 0, 2)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Text = "SPIDEY MOVEMENT"
TitleLabel.TextColor3 = Color3.fromRGB(240, 240, 245)
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 13
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Parent = MainFrame

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 24, 0, 24)
MinBtn.Position = UDim2.new(1, -28, 0, 4)
MinBtn.BackgroundColor3 = Color3.fromRGB(35, 35, 42)
MinBtn.Text = "-"
MinBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 14
MinBtn.Parent = MainFrame
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local ContentFrame = Instance.new("Frame")
ContentFrame.Size = UDim2.new(1, -16, 1, -36)
ContentFrame.Position = UDim2.new(0, 8, 0, 32)
ContentFrame.BackgroundTransparency = 1
ContentFrame.Parent = MainFrame

local function CreateActionButton(text, pos, size, bgColor)
    local btn = Instance.new("TextButton")
    btn.Size = size
    btn.Position = pos
    btn.BackgroundColor3 = bgColor
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.AutoButtonColor = true
    btn.Parent = ContentFrame
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    return btn
end

local SwingBtn = CreateActionButton(
    "HOLD: WEB SWING",
    UDim2.new(0, 0, 0, 0),
    UDim2.new(1, 0, 0, 48),
    Color3.fromRGB(200, 30, 40)
)

local ZipBtn = CreateActionButton(
    "WEB ZIP (ROOF)",
    UDim2.new(0, 0, 0, 54),
    UDim2.new(1, 0, 0, 38),
    Color3.fromRGB(35, 95, 195)
)

local ClimbBtn = CreateActionButton(
    "WALL CLIMB: ON",
    UDim2.new(0, 0, 0, 98),
    UDim2.new(1, 0, 0, 34),
    Color3.fromRGB(40, 145, 75)
)

-- Minimize Toggle
local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    ContentFrame.Visible = not minimized
    MainFrame.Size = minimized and UDim2.new(0, 210, 0, 32) or UDim2.new(0, 210, 0, 175)
    MinBtn.Text = minimized and "+" or "-"
end)

--// ==========================================
--// WEB VISUALS & PHYSICS HELPERS
--// ==========================================
local function ClearWebVisuals()
    if currentBeam then currentBeam:Destroy() currentBeam = nil end
    if attachStart then attachStart:Destroy() attachStart = nil end
    if attachEnd then attachEnd:Destroy() attachEnd = nil end
    if anchorPart then anchorPart:Destroy() anchorPart = nil end
end

local function CreateWebVisual(character, hitPosition)
    ClearWebVisuals()
    local hand = character:FindFirstChild("RightHand") 
        or character:FindFirstChild("Right Arm") 
        or character:FindFirstChild("HumanoidRootPart")
    if not hand then return end

    anchorPart = Instance.new("Part")
    anchorPart.Name = "WebAnchorNode"
    anchorPart.Size = Vector3.new(0.2, 0.2, 0.2)
    anchorPart.Position = hitPosition
    anchorPart.Anchored = true
    anchorPart.CanCollide = false
    anchorPart.Transparency = 1
    anchorPart.Parent = workspace

    attachStart = Instance.new("Attachment")
    attachStart.Parent = hand

    attachEnd = Instance.new("Attachment")
    attachEnd.Parent = anchorPart

    currentBeam = Instance.new("Beam")
    currentBeam.Attachment0 = attachStart
    currentBeam.Attachment1 = attachEnd
    currentBeam.Color = ColorSequence.new(Color3.fromRGB(245, 245, 255))
    currentBeam.Width0 = 0.14
    currentBeam.Width1 = 0.08
    currentBeam.FaceCamera = true
    currentBeam.LightEmission = 0.35
    currentBeam.Segments = 1
    currentBeam.Parent = hand
end

local function FindWebAnchor(character)
    local hrp = character:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {character}

    -- Cast forward & slightly upward from camera direction for natural building grabs
    local camLook = Camera.CFrame.LookVector
    local aimDir = (camLook + Vector3.new(0, 0.38, 0)).Unit
    local result = workspace:Raycast(hrp.Position + Vector3.new(0, 2, 0), aimDir * Config.MaxWebDistance, params)

    if result and result.Instance and result.Instance.CanCollide then
        return result.Position
    end

    -- Fallback: try straight camera look direction
    local directResult = workspace:Raycast(Camera.CFrame.Position, camLook * Config.MaxWebDistance, params)
    if directResult and directResult.Instance and directResult.Instance.CanCollide then
        return directResult.Position
    end

    return nil
end

local function GetOrCreatePhysics(hrp)
    local bv = hrp:FindFirstChild("SpideyVelocity")
    if not bv then
        bv = Instance.new("BodyVelocity")
        bv.Name = "SpideyVelocity"
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.P = 4500
        bv.Parent = hrp
    end

    local bg = hrp:FindFirstChild("SpideyGyro")
    if not bg then
        bg = Instance.new("BodyGyro")
        bg.Name = "SpideyGyro"
        bg.MaxTorque = Vector3.new(4e4, 4e4, 4e4)
        bg.P = 3000
        bg.D = 300
        bg.Parent = hrp
    end
    return bv, bg
end

local function ClearPhysics(hrp)
    if not hrp then return end
    local bv = hrp:FindFirstChild("SpideyVelocity")
    if bv then bv:Destroy() end
    local bg = hrp:FindFirstChild("SpideyGyro")
    if bg then bg:Destroy() end
end

--// ==========================================
--// CORE ACTIONS (SWING, ZIP, CLIMB)
--// ==========================================
local function StartSwing()
    local character = LocalPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end

    local anchor = FindWebAnchor(character)
    if not anchor then return end

    isSwinging = true
    isZipping = false
    swingAnchor = anchor
    SwingBtn.Text = "SWINGING..."
    SwingBtn.BackgroundColor3 = Color3.fromRGB(245, 70, 50)
    CreateWebVisual(character, anchor)
end

local function StopSwing()
    if not isSwinging then return end
    isSwinging = false
    swingAnchor = nil
    SwingBtn.Text = "HOLD: WEB SWING"
    SwingBtn.BackgroundColor3 = Color3.fromRGB(200, 30, 40)
    ClearWebVisuals()

    local character = LocalPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    if hrp then
        local currentVel = hrp.AssemblyLinearVelocity
        ClearPhysics(hrp)
        -- Preserve and slightly boost launch arc momentum
        hrp.AssemblyLinearVelocity = Vector3.new(
            currentVel.X * Config.ReleaseBoost,
            math.max(currentVel.Y * 1.15, 38),
            currentVel.Z * Config.ReleaseBoost
        )
    end
end

local function TriggerWebZip()
    local character = LocalPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 or isZipping then return end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {character}

    local result = workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * Config.MaxWebDistance, params)
    if not result or not result.Instance or not result.Instance.CanCollide then return end

    isSwinging = false
    isZipping = true
    local targetPos = result.Position + Vector3.new(0, 3.5, 0)
    CreateWebVisual(character, result.Position)

    local bv, bg = GetOrCreatePhysics(hrp)
    local startTime = tick()

    task.spawn(function()
        while isZipping and hrp and hrp.Parent and (tick() - startTime) < 0.75 do
            local offset = targetPos - hrp.Position
            local dist = offset.Magnitude
            if dist < 6 then
                break
            end
            local dir = offset.Unit
            bv.Velocity = dir * Config.ZipPower
            bg.CFrame = CFrame.lookAt(hrp.Position, targetPos)
            RunService.Heartbeat:Wait()
        end

        isZipping = false
        ClearWebVisuals()
        if hrp and hrp.Parent then
            ClearPhysics(hrp)
            -- Small upward hop so you land cleanly on top of the ledge
            hrp.AssemblyLinearVelocity = Vector3.new(0, 26, 0)
        end
    end)
end

--// ==========================================
--// BUTTON & INPUT BINDINGS
--// ==========================================
SwingBtn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        StartSwing()
    end
end)

SwingBtn.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        StopSwing()
    end
end)

ZipBtn.MouseButton1Click:Connect(TriggerWebZip)

ClimbBtn.MouseButton1Click:Connect(function()
    wallClimbEnabled = not wallClimbEnabled
    ClimbBtn.Text = wallClimbEnabled and "WALL CLIMB: ON" or "WALL CLIMB: OFF"
    ClimbBtn.BackgroundColor3 = wallClimbEnabled and Color3.fromRGB(40, 145, 75) or Color3.fromRGB(90, 90, 100)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Config.SwingKey then
        StartSwing()
    elseif input.KeyCode == Config.ZipKey then
        TriggerWebZip()
    elseif input.KeyCode == Config.ClimbToggleKey then
        wallClimbEnabled = not wallClimbEnabled
        ClimbBtn.Text = wallClimbEnabled and "WALL CLIMB: ON" or "WALL CLIMB: OFF"
        ClimbBtn.BackgroundColor3 = wallClimbEnabled and Color3.fromRGB(40, 145, 75) or Color3.fromRGB(90, 90, 100)
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.KeyCode == Config.SwingKey then
        StopSwing()
    end
end)

--// ==========================================
--// MAIN PHYSICS LOOP (SWING + WALL CLIMB)
--// ==========================================
local heartbeatConn = RunService.Heartbeat:Connect(function()
    local character = LocalPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    local hum = character and character:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end

    -- Prevent ragdoll/falling state while swinging or climbing
    if isSwinging or isZipping or isClimbing then
        if hum:GetState() == Enum.HumanoidStateType.FallingDown or hum:GetState() == Enum.HumanoidStateType.Ragdoll then
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
        end
    end

    -- 1. Active Web Swinging Physics
    if isSwinging and swingAnchor then
        local bv, bg = GetOrCreatePhysics(hrp)
        local toAnchor = swingAnchor - hrp.Position
        local dist = toAnchor.Magnitude
        local toAnchorDir = toAnchor.Unit

        -- Blend camera forward direction with pendulum pull toward the anchor
        local camForward = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
        if camForward.Magnitude > 0.01 then
            camForward = camForward.Unit
        else
            camForward = hrp.CFrame.LookVector
        end

        -- Vertical pendulum lift: pulls up when below anchor, arcs smoothly
        local heightDiff = swingAnchor.Y - hrp.Position.Y
        local verticalForce = math.clamp(heightDiff * 0.45, -25, Config.SwingLift)
        if dist < 25 then
            verticalForce = Config.SwingLift * 1.15
        end

        local swingVel = (camForward * Config.SwingSpeed) + (toAnchorDir * (Config.SwingSpeed * 0.45)) + Vector3.new(0, verticalForce, 0)
        bv.Velocity = bv.Velocity:Lerp(swingVel, 0.22)
        bg.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + Vector3.new(swingVel.X, swingVel.Y * 0.35, swingVel.Z))
        return
    end

    -- 2. Wall Climbing Physics
    if wallClimbEnabled and not isZipping and hum.MoveDirection.Magnitude > 0.1 then
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {character}

        local wallRay = workspace:Raycast(hrp.Position, hrp.CFrame.LookVector * Config.WallDetectDist, params)
        if wallRay and wallRay.Instance and wallRay.Instance.CanCollide and math.abs(wallRay.Normal.Y) < 0.35 then
            isClimbing = true
            local bv, bg = GetOrCreatePhysics(hrp)
            -- Stick gently into wall while climbing straight up
            local stickIntoWall = -wallRay.Normal * 8
            bv.Velocity = Vector3.new(stickIntoWall.X, Config.ClimbSpeed, stickIntoWall.Z)
            bg.CFrame = CFrame.lookAt(hrp.Position, hrp.Position - wallRay.Normal)
            return
        end
    end

    -- Clean up physics when neither swinging, zipping, nor climbing
    if isClimbing then
        isClimbing = false
        ClearPhysics(hrp)
        -- Small vault boost at the top edge of a wall so you step right onto the roof
        hrp.AssemblyLinearVelocity = (hrp.CFrame.LookVector * 22) + Vector3.new(0, 24, 0)
    elseif not isSwinging and not isZipping then
        ClearPhysics(hrp)
    end
end)

table.insert(activeConnections, heartbeatConn)

-- Reset state cleanly on respawn
LocalPlayer.CharacterAdded:Connect(function()
    isSwinging = false
    isZipping = false
    isClimbing = false
    swingAnchor = nil
    ClearWebVisuals()
end)
