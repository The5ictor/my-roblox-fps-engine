--!strict
--[[
	GreyboxBuilder.server.luau
	Auto-generates a clean greybox tactical ambush arena ("TacticalArena")
	in Workspace if no custom map exists yet, including:
	- Ground plane & perimeter walls
	- FS ambush spawn (central street/plaza with patrol cover)
	- IS surrounding cover & elevated rooftops
	- ROTA reinforcement approach spawn
	- Placeholder cutscene camera markers (Intro & ROTA Arrival)
	- 4 target dummy rigs at close (<50m) and far (>50m) ranges for solo testing
]]

local Workspace = game:GetService("Workspace")
local ServerRegistry = require(script.Parent.ServerRegistry)

local ARENA_NAME = "TacticalArena"

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Anchored: boolean?,
	CanCollide: boolean?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color or Color3.fromRGB(130, 134, 140)
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Anchored = if props.Anchored ~= nil then props.Anchored else true
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	part.Transparency = props.Transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function makeSpawnMarker(name: string, cf: CFrame, color: Color3, parent: Instance): Part
	local marker = makePart({
		Name = name,
		Size = Vector3.new(5, 0.5, 5),
		CFrame = cf,
		Color = color,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Transparency = 0.65,
		Parent = parent,
	})
	return marker
end

local function makeCameraMarker(name: string, cf: CFrame, parent: Instance): Part
	return makePart({
		Name = name,
		Size = Vector3.new(1, 1, 1),
		CFrame = cf,
		Color = Color3.fromRGB(255, 220, 60),
		CanCollide = false,
		Transparency = 1,
		Parent = parent,
	})
end

local function createTargetDummy(name: string, position: Vector3, rangeLabel: string, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("Faction", "IS")
	model:SetAttribute("IsDummy", true)

	local hrp = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2, 2, 1),
		CFrame = CFrame.new(position + Vector3.new(0, 3, 0)),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		Parent = model,
	})

	local torso = makePart({
		Name = "Torso",
		Size = Vector3.new(2, 2, 1),
		CFrame = hrp.CFrame,
		Color = Color3.fromRGB(185, 68, 60),
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.3, 1.3, 1.3),
		CFrame = hrp.CFrame * CFrame.new(0, 1.75, 0),
		Color = Color3.fromRGB(224, 188, 154),
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.9, 2, 1),
		CFrame = hrp.CFrame * CFrame.new(-0.55, -2, 0),
		Color = Color3.fromRGB(58, 60, 66),
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.9, 2, 1),
		CFrame = hrp.CFrame * CFrame.new(0.55, -2, 0),
		Color = Color3.fromRGB(58, 60, 66),
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	makePart({
		Name = "LeftArm",
		Size = Vector3.new(0.85, 2, 0.9),
		CFrame = hrp.CFrame * CFrame.new(-1.45, 0, 0),
		Color = Color3.fromRGB(165, 60, 54),
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	makePart({
		Name = "RightArm",
		Size = Vector3.new(0.85, 2, 0.9),
		CFrame = hrp.CFrame * CFrame.new(1.45, 0, 0),
		Color = Color3.fromRGB(165, 60, 54),
		Anchored = true,
		CanCollide = true,
		Parent = model,
	})

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model

	-- Distance indicator billboard so solo testers can verify <50m vs >50m falloff
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "RangeTag"
	billboard.Size = UDim2.fromOffset(140, 32)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 350
	billboard.Adornee = head
	billboard.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = Color3.fromRGB(240, 240, 240)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = name .. " (" .. rangeLabel .. ")"
	label.Parent = billboard

	-- Visual feedback when dummy is eliminated
	humanoid.Died:Connect(function()
		torso.Color = Color3.fromRGB(70, 70, 75)
		head.Color = Color3.fromRGB(90, 90, 95)
		label.Text = name .. " [ELIMINATED]"
		label.TextColor3 = Color3.fromRGB(255, 110, 100)
	end)

	model.PrimaryPart = hrp
	model.Parent = parent
	return model
end

local DUMMY_SPECS = {
	{ Name = "Target_Close_A", Position = Vector3.new(-22, 0.5, -75), Label = "~21m" },
	{ Name = "Target_Close_B", Position = Vector3.new(28, 0.5, -125), Label = "~36m" },
	{ Name = "Target_Far_A", Position = Vector3.new(-35, 12.5, -210), Label = "~60m" },
	{ Name = "Target_Far_B", Position = Vector3.new(40, 12.5, -250), Label = "~72m" },
}

local function buildArena(): Folder
	local existing = Workspace:FindFirstChild(ARENA_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end

	local arena = Instance.new("Folder")
	arena.Name = ARENA_NAME
	arena.Parent = Workspace

	local geometry = Instance.new("Folder")
	geometry.Name = "Geometry"
	geometry.Parent = arena

	local spawns = Instance.new("Folder")
	spawns.Name = "Spawns"
	spawns.Parent = arena

	local cutscenes = Instance.new("Folder")
	cutscenes.Name = "Cutscenes"
	cutscenes.Parent = arena

	local dummies = Instance.new("Folder")
	dummies.Name = "TargetDummies"
	dummies.Parent = arena

	-- Ground floor (covers a 600x600 stud urban block)
	makePart({
		Name = "ArenaGround",
		Size = Vector3.new(600, 1, 600),
		CFrame = CFrame.new(0, 0, -90),
		Color = Color3.fromRGB(76, 80, 86),
		Material = Enum.Material.Concrete,
		Parent = geometry,
	})

	-- Main central asphalt road
	makePart({
		Name = "MainRoad",
		Size = Vector3.new(48, 0.2, 520),
		CFrame = CFrame.new(0, 0.55, -90),
		Color = Color3.fromRGB(52, 54, 58),
		Material = Enum.Material.Asphalt,
		Parent = geometry,
	})

	-- Perimeter boundary walls
	local wallColor = Color3.fromRGB(108, 112, 118)
	makePart({ Name = "WallNorth", Size = Vector3.new(600, 28, 4), CFrame = CFrame.new(0, 14, -390), Color = wallColor, Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "WallSouth", Size = Vector3.new(600, 28, 4), CFrame = CFrame.new(0, 14, 210), Color = wallColor, Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "WallEast", Size = Vector3.new(4, 28, 600), CFrame = CFrame.new(300, 14, -90), Color = wallColor, Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "WallWest", Size = Vector3.new(4, 28, 600), CFrame = CFrame.new(-300, 14, -90), Color = wallColor, Material = Enum.Material.Concrete, Parent = geometry })

	-- FS Ambush Zone cover (greybox patrol vehicles + concrete Jersey barriers near origin)
	local vehicleColor = Color3.fromRGB(62, 82, 112)
	makePart({
		Name = "PatrolVehicle_1",
		Size = Vector3.new(8, 5, 16),
		CFrame = CFrame.new(-10, 3, -14) * CFrame.Angles(0, math.rad(18), 0),
		Color = vehicleColor,
		Material = Enum.Material.Metal,
		Parent = geometry,
	})
	makePart({
		Name = "PatrolVehicle_2",
		Size = Vector3.new(8, 5, 16),
		CFrame = CFrame.new(12, 3, -20) * CFrame.Angles(0, math.rad(-25), 0),
		Color = vehicleColor,
		Material = Enum.Material.Metal,
		Parent = geometry,
	})
	makePart({
		Name = "FS_Barrier_Center",
		Size = Vector3.new(16, 4.2, 2.5),
		CFrame = CFrame.new(0, 2.6, -34),
		Color = Color3.fromRGB(145, 145, 142),
		Material = Enum.Material.Concrete,
		Parent = geometry,
	})
	makePart({
		Name = "FS_Barrier_Left",
		Size = Vector3.new(12, 4.2, 2.5),
		CFrame = CFrame.new(-26, 2.6, -24) * CFrame.Angles(0, math.rad(35), 0),
		Color = Color3.fromRGB(145, 145, 142),
		Material = Enum.Material.Concrete,
		Parent = geometry,
	})
	makePart({
		Name = "FS_Barrier_Right",
		Size = Vector3.new(12, 4.2, 2.5),
		CFrame = CFrame.new(28, 2.6, -24) * CFrame.Angles(0, math.rad(-35), 0),
		Color = Color3.fromRGB(145, 145, 142),
		Material = Enum.Material.Concrete,
		Parent = geometry,
	})

	-- Mid-street tactical cover blocks
	makePart({ Name = "MidCover_1", Size = Vector3.new(10, 4.5, 4), CFrame = CFrame.new(-14, 2.75, -70), Color = Color3.fromRGB(136, 128, 118), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "MidCover_2", Size = Vector3.new(12, 4.5, 4), CFrame = CFrame.new(18, 2.75, -100), Color = Color3.fromRGB(136, 128, 118), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "MidCover_3", Size = Vector3.new(14, 5, 5), CFrame = CFrame.new(-4, 3, -140), Color = Color3.fromRGB(136, 128, 118), Material = Enum.Material.Concrete, Parent = geometry })

	-- IS Surrounding Buildings & Elevated Rooftops (West, East, North overlooking the ambush)
	local bldgColor = Color3.fromRGB(122, 116, 110)
	-- West building + ramp
	makePart({ Name = "IS_Building_West", Size = Vector3.new(46, 12, 120), CFrame = CFrame.new(-60, 6.5, -150), Color = bldgColor, Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "IS_Parapet_West", Size = Vector3.new(2, 3.5, 120), CFrame = CFrame.new(-38, 14.25, -150), Color = Color3.fromRGB(100, 96, 92), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "IS_Ramp_West", Size = Vector3.new(10, 1.5, 36), CFrame = CFrame.new(-60, 6.5, -225) * CFrame.Angles(math.rad(-20), 0, 0), Color = Color3.fromRGB(102, 102, 102), Material = Enum.Material.Concrete, Parent = geometry })

	-- East building + ramp
	makePart({ Name = "IS_Building_East", Size = Vector3.new(46, 12, 120), CFrame = CFrame.new(60, 6.5, -170), Color = bldgColor, Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "IS_Parapet_East", Size = Vector3.new(2, 3.5, 120), CFrame = CFrame.new(38, 14.25, -170), Color = Color3.fromRGB(100, 96, 92), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "IS_Ramp_East", Size = Vector3.new(10, 1.5, 36), CFrame = CFrame.new(60, 6.5, -245) * CFrame.Angles(math.rad(-20), 0, 0), Color = Color3.fromRGB(102, 102, 102), Material = Enum.Material.Concrete, Parent = geometry })

	-- North overlook rooftop (far range >50m)
	makePart({ Name = "IS_Overlook_North", Size = Vector3.new(110, 12, 36), CFrame = CFrame.new(0, 6.5, -245), Color = Color3.fromRGB(115, 108, 102), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "IS_Parapet_North", Size = Vector3.new(110, 3.5, 2), CFrame = CFrame.new(0, 14.25, -228), Color = Color3.fromRGB(94, 90, 86), Material = Enum.Material.Concrete, Parent = geometry })

	-- ROTA Reinforcement Staging Cover (South approach)
	makePart({ Name = "ROTA_ArmoredTruck", Size = Vector3.new(10, 7, 22), CFrame = CFrame.new(0, 4, 92), Color = Color3.fromRGB(40, 44, 50), Material = Enum.Material.Metal, Parent = geometry })
	makePart({ Name = "ROTA_Cover_L", Size = Vector3.new(10, 4.5, 2.5), CFrame = CFrame.new(-16, 2.75, 76), Color = Color3.fromRGB(80, 84, 90), Material = Enum.Material.Concrete, Parent = geometry })
	makePart({ Name = "ROTA_Cover_R", Size = Vector3.new(10, 4.5, 2.5), CFrame = CFrame.new(16, 2.75, 76), Color = Color3.fromRGB(80, 84, 90), Material = Enum.Material.Concrete, Parent = geometry })

	-- Spawn folders
	local fsSpawns = Instance.new("Folder")
	fsSpawns.Name = "FS_Ambush"
	fsSpawns.Parent = spawns
	makeSpawnMarker("FS_Spawn_1", CFrame.new(0, 1, 0), Color3.fromRGB(52, 120, 214), fsSpawns)
	makeSpawnMarker("FS_Spawn_2", CFrame.new(-14, 1, 4), Color3.fromRGB(52, 120, 214), fsSpawns)
	makeSpawnMarker("FS_Spawn_3", CFrame.new(14, 1, 4), Color3.fromRGB(52, 120, 214), fsSpawns)
	makeSpawnMarker("FS_Spawn_4", CFrame.new(0, 1, 14), Color3.fromRGB(52, 120, 214), fsSpawns)

	local isSpawns = Instance.new("Folder")
	isSpawns.Name = "IS_Ambush"
	isSpawns.Parent = spawns
	makeSpawnMarker("IS_Spawn_1", CFrame.new(-52, 13, -140), Color3.fromRGB(205, 70, 58), isSpawns)
	makeSpawnMarker("IS_Spawn_2", CFrame.new(52, 13, -155), Color3.fromRGB(205, 70, 58), isSpawns)
	makeSpawnMarker("IS_Spawn_3", CFrame.new(0, 13, -242), Color3.fromRGB(205, 70, 58), isSpawns)
	makeSpawnMarker("IS_Spawn_4", CFrame.new(-20, 1, -185), Color3.fromRGB(205, 70, 58), isSpawns)

	local rotaSpawns = Instance.new("Folder")
	rotaSpawns.Name = "ROTA_Reinforce"
	rotaSpawns.Parent = spawns
	makeSpawnMarker("ROTA_Spawn_1", CFrame.new(-12, 1, 110), Color3.fromRGB(230, 185, 60), rotaSpawns)
	makeSpawnMarker("ROTA_Spawn_2", CFrame.new(12, 1, 110), Color3.fromRGB(230, 185, 60), rotaSpawns)
	makeSpawnMarker("ROTA_Spawn_3", CFrame.new(0, 1, 118), Color3.fromRGB(230, 185, 60), rotaSpawns)

	local lobbySpawns = Instance.new("Folder")
	lobbySpawns.Name = "Lobby"
	lobbySpawns.Parent = spawns
	makeSpawnMarker("Lobby_Spawn_1", CFrame.new(0, 1, 150), Color3.fromRGB(160, 160, 160), lobbySpawns)

	-- Default SpawnLocation so initial player join lands safely on the arena
	if not Workspace:FindFirstChildOfClass("SpawnLocation") then
		local spawnLoc = Instance.new("SpawnLocation")
		spawnLoc.Name = "DefaultArenaSpawn"
		spawnLoc.Size = Vector3.new(8, 1, 8)
		spawnLoc.CFrame = CFrame.new(0, 0.6, 150)
		spawnLoc.Anchored = true
		spawnLoc.Transparency = 0.8
		spawnLoc.CanCollide = false
		spawnLoc.Parent = arena
	end

	-- Cutscene camera markers
	makeCameraMarker("IntroStart", CFrame.lookAt(Vector3.new(-42, 22, 34), Vector3.new(0, 4, -22)), cutscenes)
	makeCameraMarker("IntroEnd", CFrame.lookAt(Vector3.new(36, 16, 20), Vector3.new(0, 4, -40)), cutscenes)
	makeCameraMarker("RotaStart", CFrame.lookAt(Vector3.new(-30, 14, 138), Vector3.new(0, 5, 92)), cutscenes)
	makeCameraMarker("RotaEnd", CFrame.lookAt(Vector3.new(26, 12, 120), Vector3.new(0, 4, 40)), cutscenes)

	-- Initial 4 target dummy rigs
	for _, spec in ipairs(DUMMY_SPECS) do
		createTargetDummy(spec.Name, spec.Position, spec.Label, dummies)
	end

	return arena
end

local arenaFolder = buildArena()

local GreyboxAPI = {}

function GreyboxAPI.GetArena(): Folder
	return arenaFolder
end

function GreyboxAPI.GetSpawnCFrames(groupName: string): { CFrame }
	local spawnsFolder = arenaFolder:FindFirstChild("Spawns")
	local group = if spawnsFolder then spawnsFolder:FindFirstChild(groupName) else nil
	local result: { CFrame } = {}
	if group then
		for _, child in ipairs(group:GetChildren()) do
			if child:IsA("BasePart") then
				table.insert(result, child.CFrame * CFrame.new(0, 3.5, 0))
			end
		end
	end
	if #result == 0 then
		table.insert(result, CFrame.new(0, 5, 0))
	end
	return result
end

function GreyboxAPI.ResetDummies(): ()
	local dummiesFolder = arenaFolder:FindFirstChild("TargetDummies")
	if not dummiesFolder then
		dummiesFolder = Instance.new("Folder")
		dummiesFolder.Name = "TargetDummies"
		dummiesFolder.Parent = arenaFolder
	end
	dummiesFolder:ClearAllChildren()
	for _, spec in ipairs(DUMMY_SPECS) do
		createTargetDummy(spec.Name, spec.Position, spec.Label, dummiesFolder)
	end
end

function GreyboxAPI.GetAliveDummyCount(): number
	local dummiesFolder = arenaFolder:FindFirstChild("TargetDummies")
	if not dummiesFolder then
		return 0
	end
	local count = 0
	for _, model in ipairs(dummiesFolder:GetChildren()) do
		if model:IsA("Model") then
			local hum = model:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then
				count += 1
			end
		end
	end
	return count
end

ServerRegistry.Register("GreyboxBuilder", GreyboxAPI)
