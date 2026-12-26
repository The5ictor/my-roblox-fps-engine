--!strict
--[[
	CutscenePlayer.client.luau
	Plays smooth camera tweens between placeholder camera points in
	Workspace.TacticalArena.Cutscenes for Intro Ambush and ROTA Arrival,
	accompanied by a clean tactical banner overlay.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local camera = Workspace.CurrentCamera

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local playCutsceneEvent = Remotes.GetEvent("PlayCutscene")

-- Build lightweight cutscene banner overlay
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "CutsceneOverlay"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.Enabled = false
screenGui.DisplayOrder = 25
screenGui.Parent = playerGui

local topBar = Instance.new("Frame")
topBar.Name = "TopLetterbox"
topBar.Size = UDim2.new(1, 0, 0, 64)
topBar.Position = UDim2.new(0, 0, 0, 0)
topBar.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
topBar.BorderSizePixel = 0
topBar.Parent = screenGui

local bottomBar = Instance.new("Frame")
bottomBar.Name = "BottomLetterbox"
bottomBar.Size = UDim2.new(1, 0, 0, 96)
bottomBar.Position = UDim2.new(0, 0, 1, -96)
bottomBar.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
bottomBar.BorderSizePixel = 0
bottomBar.Parent = screenGui

local accentLine = Instance.new("Frame")
accentLine.Size = UDim2.new(1, 0, 0, 2)
accentLine.Position = UDim2.new(0, 0, 0, 0)
accentLine.BackgroundColor3 = Color3.fromRGB(230, 185, 60)
accentLine.BorderSizePixel = 0
accentLine.Parent = bottomBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.Size = UDim2.new(1, -48, 0, 38)
titleLabel.Position = UDim2.new(0, 24, 0, 14)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.GothamBlack
titleLabel.TextSize = 26
titleLabel.TextColor3 = Color3.fromRGB(245, 245, 245)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Text = ""
titleLabel.Parent = bottomBar

local subtitleLabel = Instance.new("TextLabel")
subtitleLabel.Name = "Subtitle"
subtitleLabel.Size = UDim2.new(1, -48, 0, 26)
subtitleLabel.Position = UDim2.new(0, 24, 0, 54)
subtitleLabel.BackgroundTransparency = 1
subtitleLabel.Font = Enum.Font.GothamMedium
subtitleLabel.TextSize = 16
subtitleLabel.TextColor3 = Color3.fromRGB(190, 198, 210)
subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
subtitleLabel.Text = ""
subtitleLabel.Parent = bottomBar

local activeTween: Tween? = nil
local cutsceneToken = 0

local function getCutscenePoints(cutsceneType: string): (CFrame, CFrame)
	local arena = Workspace:FindFirstChild("TacticalArena")
	local cutscenes = if arena then arena:FindFirstChild("Cutscenes") else nil

	local startName = if cutsceneType == "RotaArrival" then "RotaStart" else "IntroStart"
	local endName = if cutsceneType == "RotaArrival" then "RotaEnd" else "IntroEnd"

	local startPart = if cutscenes then cutscenes:FindFirstChild(startName) else nil
	local endPart = if cutscenes then cutscenes:FindFirstChild(endName) else nil

	if startPart and startPart:IsA("BasePart") and endPart and endPart:IsA("BasePart") then
		return startPart.CFrame, endPart.CFrame
	end

	-- Fallback CFrames if custom map has no markers yet
	return CFrame.lookAt(Vector3.new(-35, 20, 35), Vector3.new(0, 4, -20)),
		CFrame.lookAt(Vector3.new(35, 16, 20), Vector3.new(0, 4, -30))
end

playCutsceneEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local cutsceneType = if typeof(payload.cutsceneType) == "string" then payload.cutsceneType else "Intro"
	local duration = if typeof(payload.duration) == "number" then payload.duration else 3
	local title = if typeof(payload.title) == "string" then payload.title else "TACTICAL OPERATION"
	local subtitle = if typeof(payload.subtitle) == "string" then payload.subtitle else ""

	cutsceneToken += 1
	local token = cutsceneToken

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	local startCF, endCF = getCutscenePoints(cutsceneType)

	localPlayer:SetAttribute("InCutscene", true)
	titleLabel.Text = title
	subtitleLabel.Text = subtitle
	accentLine.BackgroundColor3 = if cutsceneType == "RotaArrival"
		then Color3.fromRGB(230, 185, 60)
		else Color3.fromRGB(70, 145, 240)
	screenGui.Enabled = true

	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = startCF

	local tween = TweenService:Create(
		camera,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = endCF }
	)
	activeTween = tween
	tween:Play()

	task.delay(duration, function()
		if cutsceneToken ~= token then
			return
		end
		screenGui.Enabled = false
		camera.CameraType = Enum.CameraType.Custom
		localPlayer:SetAttribute("InCutscene", false)
		activeTween = nil
	end)
end)
