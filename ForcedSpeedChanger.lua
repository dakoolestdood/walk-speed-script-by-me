--[[
    Forced Speed Changer + Custom Mobile Joystick
    Client-side script for Roblox mobile.

    Features:
      - Horizontal BodyVelocity speed force (default speed 16)
      - Custom mobile joystick with one-finger ownership
      - Invisible square activation region that moves with the joystick
      - Drag handle moves the complete joystick
      - Hides Roblox thumbstick controls while custom joystick is enabled
      - Floating WS icon toggles the main panel
      - Close button fully cleans up this script's connections and UI

    Note: Roblox/server movement validation may override client-side physics.
]]

-- Clean up a previous copy if the script is executed again.
if _G.__ForcedSpeedChangerCleanup then
    pcall(_G.__ForcedSpeedChangerCleanup)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")

local DEFAULT_SPEED = 16
local MAX_SPEED = 500
local JOYSTICK_SIZE = 150
local ACTIVATION_PADDING = 10

local speed = DEFAULT_SPEED
local speedEnabled = false
local joystickEnabled = false
local destroyed = false
local activeTouch = nil
local dragInput = nil
local dragStart = nil
local joystickStartPosition = nil
local joystickVector = Vector2.zero
local bodyVelocity = nil
local characterConnections = {}
local connections = {}
local hiddenThumbsticks = {}

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function disconnectAll(list)
    for _, connection in ipairs(list) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(list)
end

local function getCharacterParts()
    local character = Player.Character
    if not character then return nil, nil, nil end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    return character, humanoid, root
end

local function removeForce()
    if bodyVelocity then
        bodyVelocity:Destroy()
        bodyVelocity = nil
    end
end

local function ensureForce(root)
    if bodyVelocity and bodyVelocity.Parent == root then
        return
    end

    removeForce()

    bodyVelocity = Instance.new("BodyVelocity")
    bodyVelocity.Name = "ForcedSpeedVelocity"
    bodyVelocity.MaxForce = Vector3.new(100000, 0, 100000)
    bodyVelocity.P = 12500
    bodyVelocity.Velocity = Vector3.zero
    bodyVelocity.Parent = root
end

-- GUI root
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ForcedSpeedChanger"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 999
screenGui.Parent = PlayerGui

local function corner(instance, radius)
    local item = Instance.new("UICorner")
    item.CornerRadius = UDim.new(0, radius or 8)
    item.Parent = instance
    return item
end

local function makeLabel(parent, text, size, position)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = Color3.fromRGB(245, 245, 250)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.Size = size
    label.Position = position
    label.Parent = parent
    return label
end

-- Main panel
local panel = Instance.new("Frame")
panel.Name = "MainPanel"
panel.Size = UDim2.fromOffset(235, 190)
panel.Position = UDim2.new(0.5, -117, 0.5, -95)
panel.BackgroundColor3 = Color3.fromRGB(25, 27, 38)
panel.BorderSizePixel = 0
panel.Parent = screenGui
corner(panel, 11)

local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(1, 0, 0, 36)
topBar.BackgroundColor3 = Color3.fromRGB(36, 39, 55)
topBar.BorderSizePixel = 0
topBar.Parent = panel
corner(topBar, 11)

makeLabel(topBar, "FORCED SPEED", UDim2.new(1, -48, 1, 0), UDim2.fromOffset(12, 0)).TextXAlignment = Enum.TextXAlignment.Left

local closeButton = Instance.new("TextButton")
closeButton.Size = UDim2.fromOffset(29, 27)
closeButton.Position = UDim2.new(1, -33, 0, 4)
closeButton.BackgroundColor3 = Color3.fromRGB(170, 55, 62)
closeButton.Text = "X"
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 13
closeButton.Parent = topBar
corner(closeButton, 6)

makeLabel(panel, "Movement speed", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 43)).TextXAlignment = Enum.TextXAlignment.Left

local speedInput = Instance.new("TextBox")
speedInput.Name = "SpeedInput"
speedInput.Size = UDim2.new(1, -20, 0, 32)
speedInput.Position = UDim2.fromOffset(10, 65)
speedInput.BackgroundColor3 = Color3.fromRGB(43, 46, 63)
speedInput.TextColor3 = Color3.new(1, 1, 1)
speedInput.PlaceholderText = "Enter speed"
speedInput.Text = tostring(DEFAULT_SPEED)
speedInput.ClearTextOnFocus = false
speedInput.Font = Enum.Font.Gotham
speedInput.TextSize = 14
speedInput.Parent = panel
corner(speedInput, 7)

local speedButton = Instance.new("TextButton")
speedButton.Name = "SpeedToggle"
speedButton.Size = UDim2.new(1, -20, 0, 32)
speedButton.Position = UDim2.fromOffset(10, 105)
speedButton.BackgroundColor3 = Color3.fromRGB(155, 57, 62)
speedButton.Text = "Speed: OFF"
speedButton.TextColor3 = Color3.new(1, 1, 1)
speedButton.Font = Enum.Font.GothamBold
speedButton.TextSize = 13
speedButton.Parent = panel
corner(speedButton, 7)

local joystickButton = Instance.new("TextButton")
joystickButton.Name = "JoystickToggle"
joystickButton.Size = UDim2.new(1, -20, 0, 32)
joystickButton.Position = UDim2.fromOffset(10, 145)
joystickButton.BackgroundColor3 = Color3.fromRGB(65, 90, 155)
joystickButton.Text = "Custom Joystick: OFF"
joystickButton.TextColor3 = Color3.new(1, 1, 1)
joystickButton.Font = Enum.Font.GothamBold
joystickButton.TextSize = 12
joystickButton.Parent = panel
corner(joystickButton, 7)

-- Separate floating icon; drag it beside the executor's movable icon if desired.
local floatingIcon = Instance.new("TextButton")
floatingIcon.Name = "FloatingToggle"
floatingIcon.Size = UDim2.fromOffset(43, 43)
floatingIcon.Position = UDim2.new(0.82, 0, 0.68, 0)
floatingIcon.BackgroundColor3 = Color3.fromRGB(80, 91, 190)
floatingIcon.Text = "WS"
floatingIcon.TextColor3 = Color3.new(1, 1, 1)
floatingIcon.Font = Enum.Font.GothamBold
floatingIcon.TextSize = 14
floatingIcon.Parent = screenGui
corner(floatingIcon, 22)

-- Manual drag for the main panel's title bar.
do
    local moving = false
    local moveInput, startInput, startPosition

    topBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            moving = true
            moveInput = input
            startInput = input.Position
            startPosition = panel.Position
        end
    end)

    connect(UserInputService.InputChanged, function(input)
        if moving and (input == moveInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
            local delta = input.Position - startInput
            panel.Position = UDim2.new(
                startPosition.X.Scale, startPosition.X.Offset + delta.X,
                startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
            )
        end
    end)

    connect(UserInputService.InputEnded, function(input)
        if input == moveInput
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
            moving = false
            moveInput = nil
        end
    end)
end

-- Drag the floating icon independently.
do
    local moving = false
    local moved = false
    local moveInput, startInput, startPosition

    floatingIcon.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            moving = true
            moved = false
            moveInput = input
            startInput = input.Position
            startPosition = floatingIcon.Position
        end
    end)

    connect(UserInputService.InputChanged, function(input)
        if moving and (input == moveInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
            local delta = input.Position - startInput
            if delta.Magnitude > 8 then
                moved = true
            end
            floatingIcon.Position = UDim2.new(
                startPosition.X.Scale, startPosition.X.Offset + delta.X,
                startPosition.Y.Scale, startPosition.Y.Offset + delta.Y
            )
        end
    end)

    connect(UserInputService.InputEnded, function(input)
        if input == moveInput
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
            if moving and not moved then
                panel.Visible = not panel.Visible
            end
            moving = false
            moveInput = nil
        end
    end)
end

-- Custom joystick visuals.
local joystick = Instance.new("Frame")
joystick.Name = "CustomJoystick"
joystick.Size = UDim2.fromOffset(JOYSTICK_SIZE, JOYSTICK_SIZE)
joystick.Position = UDim2.new(0, 35, 1, -205)
joystick.BackgroundColor3 = Color3.fromRGB(20, 23, 32)
joystick.BackgroundTransparency = 0.25
joystick.BorderSizePixel = 0
joystick.Visible = false
joystick.Parent = screenGui
corner(joystick, 75)

local joystickStroke = Instance.new("UIStroke")
joystickStroke.Color = Color3.fromRGB(190, 195, 220)
joystickStroke.Thickness = 2
joystickStroke.Transparency = 0.15
joystickStroke.Parent = joystick

local knob = Instance.new("Frame")
knob.Name = "Knob"
knob.AnchorPoint = Vector2.new(0.5, 0.5)
knob.Size = UDim2.fromOffset(54, 54)
knob.Position = UDim2.fromScale(0.5, 0.5)
knob.BackgroundColor3 = Color3.fromRGB(125, 137, 220)
knob.BackgroundTransparency = 0.08
knob.BorderSizePixel = 0
knob.Parent = joystick
corner(knob, 27)

-- Small handle at the lower-right corner. Dragging it moves the whole joystick.
local dragHandle = Instance.new("TextButton")
dragHandle.Name = "DragHandle"
dragHandle.AnchorPoint = Vector2.new(0.5, 0.5)
dragHandle.Size = UDim2.fromOffset(27, 27)
dragHandle.Position = UDim2.new(1, -2, 1, -2)
dragHandle.BackgroundColor3 = Color3.fromRGB(245, 190, 75)
dragHandle.Text = "↗"
dragHandle.TextColor3 = Color3.fromRGB(35, 35, 40)
dragHandle.Font = Enum.Font.GothamBold
dragHandle.TextSize = 16
dragHandle.Parent = joystick
corner(dragHandle, 14)

local function setKnobFromVector(vector)
    local radius = (JOYSTICK_SIZE - 54) / 2
    knob.Position = UDim2.new(0.5, vector.X * radius, 0.5, vector.Y * radius)
end

local function setJoystickVector(screenPosition)
    local center = joystick.AbsolutePosition + joystick.AbsoluteSize / 2
    local delta = Vector2.new(screenPosition.X, screenPosition.Y) - center
    local radius = (JOYSTICK_SIZE - 54) / 2
    if delta.Magnitude > radius then
        delta = delta.Unit * radius
    end

    joystickVector = Vector2.new(delta.X / radius, delta.Y / radius)
    if joystickVector.Magnitude < 0.08 then
        joystickVector = Vector2.zero
    end
    setKnobFromVector(joystickVector)
end

local function pointInsideActivationBox(position)
    local handlePosition = dragHandle.AbsolutePosition
    local handleSize = dragHandle.AbsoluteSize
    local onDragHandle =
        position.X >= handlePosition.X and position.X <= handlePosition.X + handleSize.X
        and position.Y >= handlePosition.Y and position.Y <= handlePosition.Y + handleSize.Y

    if onDragHandle then
        return false
    end

    local center = joystick.AbsolutePosition + joystick.AbsoluteSize / 2
    local half = JOYSTICK_SIZE / 2 + ACTIVATION_PADDING
    return math.abs(position.X - center.X) <= half
       and math.abs(position.Y - center.Y) <= half
end

-- The drag handle has priority and never activates movement.
dragHandle.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragInput = input
        dragStart = input.Position
        joystickStartPosition = joystick.Position
    end
end)

connect(UserInputService.InputChanged, function(input)
    if dragInput and (input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
        local delta = input.Position - dragStart
        joystick.Position = UDim2.new(
            joystickStartPosition.X.Scale, joystickStartPosition.X.Offset + delta.X,
            joystickStartPosition.Y.Scale, joystickStartPosition.Y.Offset + delta.Y
        )
    elseif activeTouch and input == activeTouch then
        setJoystickVector(input.Position)
    end
end)

connect(UserInputService.InputBegan, function(input, processed)
    if not joystickEnabled or not joystick.Visible or activeTouch or dragInput then
        return
    end

    if input.UserInputType ~= Enum.UserInputType.Touch
    and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
        return
    end

    local position = input.Position
    if pointInsideActivationBox(position) then
        activeTouch = input
        setJoystickVector(position)
    end
end)

connect(UserInputService.InputEnded, function(input)
    if input == activeTouch
    or (activeTouch and input.UserInputType == Enum.UserInputType.MouseButton1) then
        activeTouch = nil
        joystickVector = Vector2.zero
        setKnobFromVector(joystickVector)
    end

    if input == dragInput
    or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragInput = nil
    end
end)

-- Hide only Roblox thumbstick widgets, leaving the jump button visible.
local function setDefaultThumbsticksHidden(hidden)
    local touchGui = PlayerGui:FindFirstChild("TouchGui")
    if not touchGui then return end

    for _, descendant in ipairs(touchGui:GetDescendants()) do
        local name = descendant.Name:lower()
        local isThumbstick = name:find("thumbstick", 1, true) ~= nil

        if isThumbstick and descendant:IsA("GuiObject") then
            if hidden then
                if hiddenThumbsticks[descendant] == nil then
                    hiddenThumbsticks[descendant] = descendant.Visible
                end
                descendant.Visible = false
            else
                local previous = hiddenThumbsticks[descendant]
                if previous ~= nil then
                    descendant.Visible = previous
                    hiddenThumbsticks[descendant] = nil
                end
            end
        end
    end
end

local function updateJoystickState()
    joystick.Visible = joystickEnabled
    joystickButton.Text = joystickEnabled and "Custom Joystick: ON" or "Custom Joystick: OFF"
    joystickButton.BackgroundColor3 = joystickEnabled
        and Color3.fromRGB(55, 145, 105)
        or Color3.fromRGB(65, 90, 155)

    if not joystickEnabled then
        activeTouch = nil
        joystickVector = Vector2.zero
        setKnobFromVector(joystickVector)
    end

    setDefaultThumbsticksHidden(joystickEnabled)
end

connect(PlayerGui.DescendantAdded, function(descendant)
    if joystickEnabled then
        task.defer(function()
            if not destroyed then
                setDefaultThumbsticksHidden(true)
            end
        end)
    end
end)

-- Convert joystick input to camera-relative world direction.
local function getMoveDirection(humanoid)
    if joystickEnabled then
        local camera = workspace.CurrentCamera
        if not camera then return Vector3.zero end

        local x = joystickVector.X
        local y = joystickVector.Y
        local forward = Vector3.new(camera.CFrame.LookVector.X, 0, camera.CFrame.LookVector.Z)
        local right = Vector3.new(camera.CFrame.RightVector.X, 0, camera.CFrame.RightVector.Z)

        if forward.Magnitude > 0 then forward = forward.Unit end
        if right.Magnitude > 0 then right = right.Unit end

        local direction = right * x + forward * -y
        if direction.Magnitude > 1 then
            direction = direction.Unit
        end
        return direction
    end

    return humanoid.MoveDirection
end

-- Main movement loop.
connect(RunService.Heartbeat, function()
    if destroyed then return end

    local _, humanoid, root = getCharacterParts()
    if not humanoid or not root then
        removeForce()
        return
    end

    local direction = getMoveDirection(humanoid)

    if joystickEnabled then
        humanoid:Move(direction, false)
    end

    if speedEnabled then
        ensureForce(root)
        if bodyVelocity then
            bodyVelocity.Velocity = Vector3.new(
                direction.X * speed,
                0,
                direction.Z * speed
            )
        end
    else
        removeForce()
    end
end)

connect(speedInput.FocusLost, function()
    local value = tonumber(speedInput.Text)
    if value and value >= 0 and value <= MAX_SPEED then
        speed = value
    else
        speedInput.Text = tostring(speed)
    end
end)

connect(speedButton.MouseButton1Click, function()
    speedEnabled = not speedEnabled
    speedButton.Text = speedEnabled and "Speed: ON" or "Speed: OFF"
    speedButton.BackgroundColor3 = speedEnabled
        and Color3.fromRGB(55, 145, 85)
        or Color3.fromRGB(155, 57, 62)
end)

connect(joystickButton.MouseButton1Click, function()
    joystickEnabled = not joystickEnabled
    updateJoystickState()
end)

local function cleanup()
    if destroyed then return end
    destroyed = true
    speedEnabled = false
    joystickEnabled = false
    removeForce()
    disconnectAll(connections)
    disconnectAll(characterConnections)

    for object, wasVisible in pairs(hiddenThumbsticks) do
        pcall(function()
            if object and object.Parent then
                object.Visible = wasVisible
            end
        end)
    end
    table.clear(hiddenThumbsticks)

    if screenGui then
        screenGui:Destroy()
    end

    if _G.__ForcedSpeedChangerCleanup then
        _G.__ForcedSpeedChangerCleanup = nil
    end
end

connect(closeButton.MouseButton1Click, cleanup)
_G.__ForcedSpeedChangerCleanup = cleanup

connect(Player.CharacterAdded, function()
    removeForce()
    task.wait(0.4)
    if destroyed then return end
    if joystickEnabled then
        setDefaultThumbsticksHidden(true)
    end
end)

print("[Forced Speed Changer] Loaded.")
