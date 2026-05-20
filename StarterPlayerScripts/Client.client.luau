local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local remoteEvents = ReplicatedStorage:WaitForChild("RemoteEvents")
local updateTarget = remoteEvents:WaitForChild("UpdateTarget")

-- Whenever the server picks a new target, update the balloon's highlight color.
-- Red means you're the one who needs to hit it, gray means someone else is.
updateTarget.OnClientEvent:Connect(function(newTarget)
	local balloon = workspace:FindFirstChild("Balloon")
	if not balloon then return end

	local highlight = balloon:FindFirstChildOfClass("Highlight")
	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.OutlineTransparency = 0
		highlight.Parent = balloon
	end

	if newTarget == player then
		highlight.FillColor = Color3.fromRGB(255, 0, 0)     -- you're the target
	else
		highlight.FillColor = Color3.fromRGB(134, 134, 134) -- someone else is
	end
	highlight.FillTransparency = 0
end)
