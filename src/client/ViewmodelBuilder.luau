--!strict
--[[
	ViewmodelBuilder.luau
	Constructs a clean procedural greybox FPS viewmodel ("Handle", "Muzzle" Attachment,
	"AimPart", plus class-specific body/barrel/mag/sight geometry) for each weapon class
	(AR, SM, SG, SR, HG).

	Swap-In Support:
	If a custom 3D Model named <WeaponId> exists under ReplicatedStorage.Shared.Assets.Weapons
	containing Handle (BasePart), Muzzle (Attachment), and AimPart (BasePart), it is cloned
	and used automatically with zero code changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local WeaponsConfig = require(Configs:WaitForChild("WeaponsConfig"))

export type BuiltViewmodel = {
	Model: Model,
	Handle: BasePart,
	AimPart: BasePart,
	Muzzle: Attachment,
	FlashLight: PointLight?,
}

type ClassDimensions = {
	BodySize: Vector3,
	BarrelSize: Vector3,
	BarrelOffset: Vector3,
	MagSize: Vector3,
	MagOffset: Vector3,
	StockSize: Vector3?,
	StockOffset: Vector3?,
	SightOffset: Vector3,
	BodyColor: Color3,
	AccentColor: Color3,
}

local CLASS_DIMS: { [WeaponsConfig.WeaponClass]: ClassDimensions } = {
	AR = {
		BodySize = Vector3.new(0.24, 0.32, 1.5),
		BarrelSize = Vector3.new(0.11, 0.11, 1.15),
		BarrelOffset = Vector3.new(0, 0.05, -1.25),
		MagSize = Vector3.new(0.16, 0.52, 0.24),
		MagOffset = Vector3.new(0, -0.34, -0.18),
		StockSize = Vector3.new(0.2, 0.34, 0.72),
		StockOffset = Vector3.new(0, -0.02, 1.05),
		SightOffset = Vector3.new(0, 0.28, -0.05),
		BodyColor = Color3.fromRGB(48, 50, 56),
		AccentColor = Color3.fromRGB(30, 32, 36),
	},
	SM = {
		BodySize = Vector3.new(0.22, 0.3, 1.05),
		BarrelSize = Vector3.new(0.1, 0.1, 0.65),
		BarrelOffset = Vector3.new(0, 0.04, -0.82),
		MagSize = Vector3.new(0.14, 0.56, 0.18),
		MagOffset = Vector3.new(0, -0.36, -0.2),
		StockSize = Vector3.new(0.16, 0.26, 0.55),
		StockOffset = Vector3.new(0, -0.02, 0.75),
		SightOffset = Vector3.new(0, 0.26, 0.0),
		BodyColor = Color3.fromRGB(44, 46, 52),
		AccentColor = Color3.fromRGB(64, 68, 76),
	},
	SG = {
		BodySize = Vector3.new(0.26, 0.32, 1.45),
		BarrelSize = Vector3.new(0.14, 0.14, 1.45),
		BarrelOffset = Vector3.new(0, 0.06, -1.35),
		MagSize = Vector3.new(0.13, 0.13, 1.15),
		MagOffset = Vector3.new(0, -0.08, -1.15),
		StockSize = Vector3.new(0.22, 0.36, 0.8),
		StockOffset = Vector3.new(0, -0.06, 1.08),
		SightOffset = Vector3.new(0, 0.26, -0.1),
		BodyColor = Color3.fromRGB(58, 52, 48),
		AccentColor = Color3.fromRGB(32, 32, 36),
	},
	SR = {
		BodySize = Vector3.new(0.24, 0.34, 1.75),
		BarrelSize = Vector3.new(0.11, 0.11, 1.75),
		BarrelOffset = Vector3.new(0, 0.06, -1.65),
		MagSize = Vector3.new(0.16, 0.36, 0.28),
		MagOffset = Vector3.new(0, -0.28, -0.15),
		StockSize = Vector3.new(0.2, 0.36, 0.85),
		StockOffset = Vector3.new(0, -0.04, 1.25),
		SightOffset = Vector3.new(0, 0.34, 0.05),
		BodyColor = Color3.fromRGB(54, 60, 52),
		AccentColor = Color3.fromRGB(28, 30, 32),
	},
	HG = {
		BodySize = Vector3.new(0.16, 0.22, 0.78),
		BarrelSize = Vector3.new(0.08, 0.08, 0.22),
		BarrelOffset = Vector3.new(0, 0.04, -0.46),
		MagSize = Vector3.new(0.14, 0.42, 0.2),
		MagOffset = Vector3.new(0, -0.26, 0.24),
		StockSize = nil,
		StockOffset = nil,
		SightOffset = Vector3.new(0, 0.19, 0.15),
		BodyColor = Color3.fromRGB(46, 48, 52),
		AccentColor = Color3.fromRGB(28, 28, 32),
	},
}

local function weldTo(parentPart: BasePart, childPart: BasePart): ()
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = parentPart
	weld.Part1 = childPart
	weld.Parent = childPart
end

local function makeSubPart(
	name: string,
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material,
	handle: BasePart,
	model: Model,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.CFrame = handle.CFrame * CFrame.new(offset)
	p.Parent = model
	weldTo(handle, p)
	return p
end

local function tryBuildCustomModel(weaponId: string): BuiltViewmodel?
	local assets = Shared:FindFirstChild("Assets")
	local weaponsFolder = if assets then assets:FindFirstChild("Weapons") else nil
	local template = if weaponsFolder then weaponsFolder:FindFirstChild(weaponId) else nil
	if not template or not template:IsA("Model") then
		return nil
	end

	local clone = template:Clone()
	local handle = clone:FindFirstChild("Handle", true)
	local aimPart = clone:FindFirstChild("AimPart", true)
	local muzzle = clone:FindFirstChild("Muzzle", true)

	if
		not handle
		or not handle:IsA("BasePart")
		or not aimPart
		or not aimPart:IsA("BasePart")
		or not muzzle
		or not muzzle:IsA("Attachment")
	then
		clone:Destroy()
		return nil
	end

	clone.PrimaryPart = handle
	for _, desc in ipairs(clone:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.Massless = true
			desc.CastShadow = false
			desc.Anchored = (desc == handle)
		end
	end

	local flashLight = muzzle:FindFirstChildOfClass("PointLight")
	if not flashLight then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 120)
		light.Range = 14
		light.Brightness = 0
		light.Parent = muzzle
		flashLight = light
	end

	return {
		Model = clone,
		Handle = handle,
		AimPart = aimPart,
		Muzzle = muzzle,
		FlashLight = flashLight,
	}
end

local ViewmodelBuilder = {}

function ViewmodelBuilder.Build(weapon: WeaponsConfig.WeaponData): BuiltViewmodel
	-- 1. Prefer custom 3D model if provided in ReplicatedStorage.Shared.Assets.Weapons
	local custom = tryBuildCustomModel(weapon.Id)
	if custom then
		return custom
	end

	-- 2. Procedural greybox weapon fallback
	local dims = CLASS_DIMS[weapon.Class] or CLASS_DIMS.AR

	local model = Instance.new("Model")
	model.Name = "VM_" .. weapon.Id

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = dims.BodySize
	handle.Color = dims.BodyColor
	handle.Material = Enum.Material.Metal
	handle.Anchored = true
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	handle.CastShadow = false
	handle.CFrame = CFrame.new(0, 0, 0)
	handle.Parent = model
	model.PrimaryPart = handle

	-- Barrel
	local barrel = makeSubPart(
		"Barrel",
		dims.BarrelSize,
		dims.BarrelOffset,
		dims.AccentColor,
		Enum.Material.Metal,
		handle,
		model
	)

	-- Magazine / Underbarrel Tube
	makeSubPart(
		"Magazine",
		dims.MagSize,
		dims.MagOffset,
		dims.AccentColor,
		Enum.Material.SmoothPlastic,
		handle,
		model
	)

	-- Optional Stock
	if dims.StockSize and dims.StockOffset then
		makeSubPart(
			"Stock",
			dims.StockSize,
			dims.StockOffset,
			dims.BodyColor,
			Enum.Material.SmoothPlastic,
			handle,
			model
		)
	end

	-- Front & Rear sight posts (or scope tube for SR)
	if weapon.Class == "SR" then
		makeSubPart(
			"ScopeTube",
			Vector3.new(0.16, 0.16, 0.95),
			dims.SightOffset,
			Color3.fromRGB(24, 24, 28),
			Enum.Material.Metal,
			handle,
			model
		)
	else
		makeSubPart(
			"RearSight",
			Vector3.new(0.12, 0.08, 0.08),
			dims.SightOffset + Vector3.new(0, -0.02, 0.25),
			Color3.fromRGB(22, 22, 26),
			Enum.Material.Metal,
			handle,
			model
		)
		makeSubPart(
			"FrontSight",
			Vector3.new(0.05, 0.1, 0.05),
			Vector3.new(0, dims.SightOffset.Y - 0.02, dims.BarrelOffset.Z - dims.BarrelSize.Z * 0.35),
			Color3.fromRGB(240, 120, 60),
			Enum.Material.Neon,
			handle,
			model
		)
	end

	-- Invisible AimPart aligned with sights for smooth ADS camera alignment
	local aimPart = makeSubPart(
		"AimPart",
		Vector3.new(0.08, 0.08, 0.08),
		dims.SightOffset + Vector3.new(0, 0.02, 0.55),
		Color3.fromRGB(0, 255, 180),
		Enum.Material.SmoothPlastic,
		handle,
		model,
		1
	)

	-- Muzzle Attachment at barrel tip
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, -dims.BarrelSize.Z * 0.52)
	muzzle.Parent = barrel

	local flashLight = Instance.new("PointLight")
	flashLight.Name = "MuzzleFlashLight"
	flashLight.Color = Color3.fromRGB(255, 205, 120)
	flashLight.Range = 14
	flashLight.Brightness = 0
	flashLight.Parent = muzzle

	return {
		Model = model,
		Handle = handle,
		AimPart = aimPart,
		Muzzle = muzzle,
		FlashLight = flashLight,
	}
end

return ViewmodelBuilder
