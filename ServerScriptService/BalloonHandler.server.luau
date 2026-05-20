local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")

-- Balloon group doesn't collide with Players group, but still hits walls and floor
PhysicsService:RegisterCollisionGroup("Balloon")
PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:CollisionGroupSetCollidable("Balloon", "Players", false)

local Ballon_Spawn_Height = 30
local Hit_Upward_Force = 28
local Hit_Horizontal_Force = 115
local Gravity_Scale = 0.08  -- lower = floatier balloon
local Hit_Range = 16        -- must match HIT_RANGE in PlayerController

local remoteEvents = ReplicatedStorage:WaitForChild("RemoteEvents")
local hitBalloon = remoteEvents:WaitForChild("HitBalloon")     -- client fires this when they swing
local updateTarget = remoteEvents:WaitForChild("UpdateTarget") -- server broadcasts who the new target is
local roundState = remoteEvents:WaitForChild("RoundState")     -- signals round start/end to clients

local Damping_K = 2.2 -- air resistance coefficient: higher = balloon stops faster

local balloon = nil        -- reference to the active balloon part
local dampingConn = nil    -- holds the Heartbeat connection so we can disconnect it later
local currentTarget = nil
local roundActive = false

-- Picks a random player as the next target, excluding whoever just hit the balloon
local function pickNewTarget(excludePlayer)
	local playerList = Players:GetPlayers()

	-- Only one player in the server, just target them directly
	if #playerList == 1 then
		currentTarget = playerList[1]
		updateTarget:FireAllClients(currentTarget)
		return
	end

	local eligible = {}
	for _, p in ipairs(playerList) do
		if p ~= excludePlayer then
			table.insert(eligible, p)
		end
	end

	currentTarget = eligible[math.random(1, #eligible)]
	updateTarget:FireAllClients(currentTarget)
end

local function spawnBalloon()
	-- Clean up the previous balloon and its physics loop before spawning a new one
	if balloon then
		balloon:Destroy()
	end
	if dampingConn then
		dampingConn:Disconnect()
		dampingConn = nil
	end

	local part = Instance.new("Part")
	part.Name = "Balloon"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(4, 4, 4)
	part.BrickColor = BrickColor.new("White")
	part.Material = Enum.Material.SmoothPlastic
	part.Position = Vector3.new(0, Ballon_Spawn_Height, 0)

	part.CustomPhysicalProperties = PhysicalProperties.new(
		0.3,  -- density (light)
		0.1,  -- friction (slides easily off surfaces)
		0.4,  -- elasticity (bounces off walls, but not too aggressively)
		0,
		1
	)

	part.CollisionGroup = "Balloon"
	part.Parent = workspace

	-- BodyForce cancels out most of gravity so the balloon floats slowly
	local bodyForce = Instance.new("BodyForce")
	bodyForce.Force = Vector3.new(0, workspace.Gravity * part:GetMass() * (1 - Gravity_Scale), 0)
	bodyForce.Parent = part

	-- Each balloon gets a random starting phase so they wobble in different directions
	local wobbleTime = 0
	local wobblePhaseX = math.random() * math.pi * 2
	local Wobble_Force = 12
	local Wobble_Speed = 1.2

	-- Runs every physics frame to apply air drag and the floating wobble effect
	dampingConn = RunService.Heartbeat:Connect(function(dt)
		if not part.Parent then
			dampingConn:Disconnect()
			dampingConn = nil
			return
		end

		wobbleTime += dt

		local vel = part.AssemblyLinearVelocity
		local horizontalSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude

		-- Air resistance: force opposite to velocity, proportional to speed (F = -k * v * m)
		part:ApplyImpulse(Vector3.new(
			-vel.X * Damping_K * part:GetMass() * dt,
			0,
			-vel.Z * Damping_K * part:GetMass() * dt
		))

		-- As the balloon slows down, the side-to-side drift kicks in more strongly
		local wobbleRatio = math.max(0, 1 - horizontalSpeed / 8)
		if wobbleRatio > 0 then
			part:ApplyImpulse(Vector3.new(
				math.sin(wobbleTime * Wobble_Speed + wobblePhaseX) * Wobble_Force * wobbleRatio * part:GetMass() * dt,
				0,
				math.cos(wobbleTime * Wobble_Speed * 0.8) * Wobble_Force * wobbleRatio * part:GetMass() * dt
			))
		end
	end)

	-- Launch the balloon upward when it first spawns
	part.AssemblyLinearVelocity = Vector3.new(0, 40, 0)

	balloon = part

	-- Only a part named "DeadPart" triggers the round end — everything else just bounces
	part.Touched:Connect(function(hit)
		if not roundActive then return end
		if hit.Name ~= "DeadPart" then return end

		roundActive = false

		-- Kill the current target since they let the balloon hit the ground
		if currentTarget and currentTarget.Character then
			local humanoid = currentTarget.Character:FindFirstChild("Humanoid")
			if humanoid then
				humanoid.Health = 0
			end
		end

		roundState:FireAllClients("ended", currentTarget)

		-- Spawn a particle burst at the balloon's position before destroying it
		local popPosition = balloon.Position
		balloon:Destroy()
		balloon = nil

		local popPart = Instance.new("Part")
		popPart.Size = Vector3.new(1, 1, 1)
		popPart.Position = popPosition
		popPart.Anchored = true
		popPart.CanCollide = false
		popPart.Transparency = 1
		popPart.Parent = workspace

		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 50, 50)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 200, 200)),
		})
		emitter.Size = NumberSequence.new(0.4)
		emitter.Speed = NumberRange.new(15, 25)
		emitter.Lifetime = NumberRange.new(0.5, 1.2)
		emitter.Rate = 0
		emitter.Parent = popPart
		emitter:Emit(40)

		game:GetService("Debris"):AddItem(popPart, 2)

		task.wait(3)
		spawnBalloon()
		pickNewTarget(nil)
		roundActive = true
	end)
end

spawnBalloon()

-- Server validates the hit before applying any force to the balloon
hitBalloon.OnServerEvent:Connect(function(player, lookVector, chargeRatio)
	if player ~= currentTarget then return end  -- only the target can hit it
	if not balloon then return end

	local character = player.Character
	if not character then return end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then return end

	-- Double-check distance on the server so clients can't fake hits from far away
	local distance = (balloon.Position - rootPart.Position).Magnitude
	if distance > Hit_Range then return end

	-- chargeRatio of 0 gives 25% power, 1 gives full 100% power
	local ratio = math.clamp(chargeRatio or 0, 0, 1)
	local multiplier = 0.25 + ratio * 0.75

	local horizontalDir = Vector3.new(lookVector.X, 0, lookVector.Z).Unit
	local velocity = (horizontalDir * Hit_Horizontal_Force * multiplier)
		+ Vector3.new(0, Hit_Upward_Force * multiplier, 0)
	balloon.AssemblyLinearVelocity = velocity

	pickNewTarget(player)
end)

-- Puts all character parts into the Players collision group so the balloon passes through them
local function applyPlayerCollisionGroup(character)
	for _, part in ipairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	-- Also catches accessories and gear that load after the character
	character.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			desc.CollisionGroup = "Players"
		end
	end)
end

Players.PlayerAdded:Connect(function(newPlayer)
	newPlayer.CharacterAdded:Connect(function(character)
		-- Wait a moment for accessories and catalog items to finish loading
		task.wait(0.5)
		applyPlayerCollisionGroup(character)
	end)

	task.wait(2)
	roundActive = true
	pickNewTarget(nil)
end)
