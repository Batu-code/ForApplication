local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local remoteEvents = ReplicatedStorage:WaitForChild("RemoteEvents")
local hitBalloon = remoteEvents:WaitForChild("HitBalloon")

local MISS_COOLDOWN = 3    -- seconds of cooldown if you swing and miss
local HIT_RANGE = 16       -- must match Hit_Range in BalloonHandler
local CHARGE_THRESHOLD = 0.2  -- hold shorter than this = instant full-power hit
local MAX_CHARGE_TIME = 1.5   -- hold this long to reach 100% charge

local swingActive = false
local onCooldown = false
local chargeStart = 0
local charging = false

-- Build the M1 slot UI
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("M1UI")
if old then
	old:Destroy()
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "M1UI"
screenGui.ResetOnSpawn = false
screenGui.Parent = playerGui

local slot = Instance.new("Frame")
slot.Size = UDim2.fromOffset(80, 80)
slot.Position = UDim2.new(0.5, 5, 1, -110)
slot.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
slot.BorderSizePixel = 0
slot.Parent = screenGui

local slotCorner = Instance.new("UICorner")
slotCorner.CornerRadius = UDim.new(0, 10)
slotCorner.Parent = slot

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.fromScale(1, 0.6)
statusLabel.Position = UDim2.fromScale(0, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "READY"
statusLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
statusLabel.TextScaled = true
statusLabel.Font = Enum.Font.GothamBold
statusLabel.Parent = slot

local keyLabel = Instance.new("TextLabel")
keyLabel.Size = UDim2.fromScale(1, 0.4)
keyLabel.Position = UDim2.fromScale(0, 0.6)
keyLabel.BackgroundTransparency = 1
keyLabel.Text = "M1"
keyLabel.TextColor3 = Color3.fromRGB(160, 160, 160)
keyLabel.TextScaled = true
keyLabel.Font = Enum.Font.Gotham
keyLabel.Parent = slot

-- Charge bar sits to the right of the M1 slot, fills bottom-to-top while holding
local chargeContainer = Instance.new("Frame")
chargeContainer.Size = UDim2.fromOffset(20, 90)
chargeContainer.Position = UDim2.new(0.5, 95, 1, -200)
chargeContainer.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
chargeContainer.BorderSizePixel = 0
chargeContainer.Visible = false
chargeContainer.Parent = screenGui

local containerCorner = Instance.new("UICorner")
containerCorner.CornerRadius = UDim.new(0, 6)
containerCorner.Parent = chargeContainer

local chargeFill = Instance.new("Frame")
chargeFill.Size = UDim2.fromScale(1, 0)
chargeFill.Position = UDim2.fromScale(0, 1)
chargeFill.AnchorPoint = Vector2.new(0, 1) -- anchored to bottom so it grows upward
chargeFill.BackgroundColor3 = Color3.fromRGB(50, 200, 80)
chargeFill.BorderSizePixel = 0
chargeFill.Parent = chargeContainer

local fillCorner = Instance.new("UICorner")
fillCorner.CornerRadius = UDim.new(0, 6)
fillCorner.Parent = chargeFill

local function setUI(color, text)
	slot.BackgroundColor3 = color
	statusLabel.Text = text
end

-- Checks if the balloon is within range and fires the server event if so.
-- Polls for up to 0.3s after release to give a small forgiveness window.
local function doHit(chargeRatio)
	local character = player.Character
	if not character then return false end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then return false end

	local deadline = tick() + 0.3
	while tick() < deadline do
		local balloon = workspace:FindFirstChild("Balloon")
		if balloon then
			local distance = (balloon.Position - rootPart.Position).Magnitude
			if distance <= HIT_RANGE then
				local lookVector = workspace.CurrentCamera.CFrame.LookVector
				hitBalloon:FireServer(lookVector, chargeRatio)
				return true
			end
		end
		task.wait(0.05)
	end
	return false
end

mouse.Button1Down:Connect(function()
	if onCooldown then return end
	if swingActive then return end

	swingActive = true
	chargeStart = tick()
	charging = false

	-- Wait for the threshold before showing the charge bar.
	-- If the player releases before this, it counts as a quick tap.
	task.spawn(function()
		task.wait(CHARGE_THRESHOLD)
		if not swingActive then return end

		charging = true
		local chargeBegin = tick()
		chargeContainer.Visible = true
		chargeFill.Size = UDim2.fromScale(1, 0)
		setUI(Color3.fromRGB(80, 80, 200), "CHARGE")

		while charging do
			local ratio = math.min((tick() - chargeBegin) / MAX_CHARGE_TIME, 1)
			chargeFill.Size = UDim2.fromScale(1, ratio)

			-- Color shifts green → yellow → red as the bar fills up
			if ratio < 0.5 then
				chargeFill.BackgroundColor3 = Color3.fromRGB(50, 200, 80)
			elseif ratio < 0.85 then
				chargeFill.BackgroundColor3 = Color3.fromRGB(220, 180, 0)
			else
				chargeFill.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
			end

			task.wait(0.05)
		end
	end)
end)

mouse.Button1Up:Connect(function()
	if not swingActive then return end

	local holdTime = tick() - chargeStart
	charging = false
	swingActive = false
	chargeContainer.Visible = false

	-- Quick tap gets full power; longer hold scales between 0% and 100% charge
	local chargeRatio
	if holdTime < CHARGE_THRESHOLD then
		chargeRatio = 1
	else
		chargeRatio = math.min((holdTime - CHARGE_THRESHOLD) / MAX_CHARGE_TIME, 1)
	end

	local hit = doHit(chargeRatio)

	if hit then
		setUI(Color3.fromRGB(0, 200, 80), "HIT!")
		task.wait(0.4)
		setUI(Color3.fromRGB(40, 40, 40), "READY")
	else
		-- Missed: lock the player out for MISS_COOLDOWN seconds
		onCooldown = true
		for i = MISS_COOLDOWN, 1, -1 do
			setUI(Color3.fromRGB(180, 30, 30), tostring(i))
			task.wait(1)
		end
		onCooldown = false
		setUI(Color3.fromRGB(40, 40, 40), "READY")
	end
end)
