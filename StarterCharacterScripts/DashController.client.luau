local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local player = Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local rootPart = character:WaitForChild("HumanoidRootPart")

local Dash_Speed = 180    -- horizontal velocity applied during the dash
local Dash_Duration = 0.15 -- how long the dash lasts in seconds
local Dash_Cooldown = 3

local canDash = true

-- Build the dash slot UI
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("DashUI")
if old then
	old:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "DashUI"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local slot = Instance.new("Frame")
slot.Size = UDim2.fromOffset(80, 80)
slot.Position = UDim2.new(0.5, -90, 1, -110)
slot.BackgroundColor3 = Color3.fromRGB(30, 120, 220)
slot.BorderSizePixel = 0
slot.Parent = screenGui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = slot

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.fromScale(1, 0.6)
statusLabel.Position = UDim2.fromScale(0, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "DASH"
statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
statusLabel.TextScaled = true
statusLabel.Font = Enum.Font.GothamBold
statusLabel.Parent = slot

local keyLabel = Instance.new("TextLabel")
keyLabel.Size = UDim2.fromScale(1, 0.4)
keyLabel.Position = UDim2.fromScale(0, 0.6)
keyLabel.BackgroundTransparency = 1
keyLabel.Text = "Q"
keyLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
keyLabel.TextScaled = true
keyLabel.Font = Enum.Font.Gotham
keyLabel.Parent = slot

local function setUI(color, text)
	slot.BackgroundColor3 = color
	statusLabel.Text = text
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode ~= Enum.KeyCode.Q then return end
	if not canDash then return end

	canDash = false

	-- Build dash direction from which WASD keys are currently held.
	-- This is relative to the character's facing direction, not the camera.
	local charForward = Vector3.new(rootPart.CFrame.LookVector.X, 0, rootPart.CFrame.LookVector.Z).Unit
	local charRight = Vector3.new(rootPart.CFrame.RightVector.X, 0, rootPart.CFrame.RightVector.Z).Unit

	local dir = Vector3.zero
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then
		dir += charForward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then
		dir -= charForward
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then
		dir += charRight
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then
		dir -= charRight
	end

	local dashDir = dir.Magnitude > 0 and dir.Unit or charForward

	-- PlatformStand disables the Humanoid physics controller so ground friction
	-- doesn't fight against the velocity we're about to set
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = true
	end

	local curVel = rootPart.AssemblyLinearVelocity
	-- Keep Y velocity intact so jumps aren't affected, only replace horizontal
	-- When on the ground, add a small upward nudge to counteract gravity during PlatformStand
	local yVel = (humanoid and humanoid.FloorMaterial ~= Enum.Material.Air) and 15 or curVel.Y
	rootPart.AssemblyLinearVelocity = Vector3.new(
		dashDir.X * Dash_Speed,
		yVel,
		dashDir.Z * Dash_Speed
	)

	setUI(Color3.fromRGB(0, 220, 120), "GO!")
	task.wait(Dash_Duration)

	-- Stop horizontal momentum so the dash covers a consistent distance every time
	local vel = rootPart.AssemblyLinearVelocity
	rootPart.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)

	if humanoid then
		humanoid.PlatformStand = false
	end
	task.wait(0.15)

	for i = Dash_Cooldown, 1, -1 do
		setUI(Color3.fromRGB(60, 60, 60), tostring(i))
		task.wait(1)
	end

	canDash = true
	setUI(Color3.fromRGB(30, 120, 220), "DASH")
end)
