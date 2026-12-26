--!strict
--[[
	WeaponsConfig.luau
	Data-driven weapon definitions for all 15 initial tactical weapons,
	with per-class default tactical stats and placeholder AnimationIds.
]]

export type FireMode = "Semi" | "Burst" | "Auto"
export type WeaponSlot = "Primary" | "Secondary"
export type FactionId = "FS" | "IS"
export type UnitType = "A" | "S" -- "A" = Regular/All units, "S" = Special Forces only (ROTA / COE)
export type WeaponClass = "AR" | "SM" | "SG" | "SR" | "HG"

export type AnimationIds = {
	Idle: string,
	Equip: string,
	Fire: string,
	Reload: string,
	ADSIdle: string,
}

export type ClassDefaults = {
	RPM: number,
	RecoilKick: Vector3, -- (pitch, yawJitter, zKickback)
	Spread: number, -- hipfire spread in degrees
	ADSSpread: number, -- ADS spread in degrees
	ReloadTime: number, -- seconds
	ADSZoom: number, -- target FOV when aiming down sights
	BurstCount: number,
	MaxRangeStuds: number,
	AnimationIds: AnimationIds,
}

export type WeaponData = {
	Id: string,
	DisplayName: string, -- NomeF (fictional UI/display name)
	Manufacturer: string,
	Slot: WeaponSlot,
	Level: number,
	Factions: { FactionId },
	Unit: UnitType,
	Class: WeaponClass,
	Caliber: string,
	ModeCode: number,
	FireModes: { FireMode },
	MagSize: number,
	Pellets: number,
	DmgClose: number, -- < 50m
	DmgFar: number, -- >= 50m
	-- Tactical stats (populated from ClassDefaults unless overridden)
	RPM: number,
	RecoilKick: Vector3,
	Spread: number,
	ADSSpread: number,
	ReloadTime: number,
	ADSZoom: number,
	BurstCount: number,
	MaxRangeStuds: number,
	AnimationIds: AnimationIds,
}

local FIRE_MODE_MAP: { [number]: { FireMode } } = {
	[1] = { "Semi" },
	[2] = { "Semi", "Auto" },
	[3] = { "Semi", "Burst", "Auto" },
}

local CLASS_DEFAULTS: { [WeaponClass]: ClassDefaults } = {
	AR = {
		RPM = 650,
		RecoilKick = Vector3.new(1.4, 0.35, 0.25),
		Spread = 2.2,
		ADSSpread = 0.25,
		ReloadTime = 2.4,
		ADSZoom = 52,
		BurstCount = 3,
		MaxRangeStuds = 1200,
		AnimationIds = {
			Idle = "rbxassetid://0",
			Equip = "rbxassetid://0",
			Fire = "rbxassetid://0",
			Reload = "rbxassetid://0",
			ADSIdle = "rbxassetid://0",
		},
	},
	SM = {
		RPM = 820,
		RecoilKick = Vector3.new(0.95, 0.4, 0.18),
		Spread = 2.5,
		ADSSpread = 0.45,
		ReloadTime = 2.0,
		ADSZoom = 56,
		BurstCount = 3,
		MaxRangeStuds = 700,
		AnimationIds = {
			Idle = "rbxassetid://0",
			Equip = "rbxassetid://0",
			Fire = "rbxassetid://0",
			Reload = "rbxassetid://0",
			ADSIdle = "rbxassetid://0",
		},
	},
	SG = {
		RPM = 85,
		RecoilKick = Vector3.new(3.6, 0.8, 0.55),
		Spread = 6.5,
		ADSSpread = 4.2,
		ReloadTime = 2.9,
		ADSZoom = 58,
		BurstCount = 1,
		MaxRangeStuds = 350,
		AnimationIds = {
			Idle = "rbxassetid://0",
			Equip = "rbxassetid://0",
			Fire = "rbxassetid://0",
			Reload = "rbxassetid://0",
			ADSIdle = "rbxassetid://0",
		},
	},
	SR = {
		RPM = 110,
		RecoilKick = Vector3.new(3.2, 0.3, 0.45),
		Spread = 3.5,
		ADSSpread = 0.05,
		ReloadTime = 2.8,
		ADSZoom = 28,
		BurstCount = 1,
		MaxRangeStuds = 2000,
		AnimationIds = {
			Idle = "rbxassetid://0",
			Equip = "rbxassetid://0",
			Fire = "rbxassetid://0",
			Reload = "rbxassetid://0",
			ADSIdle = "rbxassetid://0",
		},
	},
	HG = {
		RPM = 360,
		RecoilKick = Vector3.new(1.5, 0.3, 0.2),
		Spread = 2.0,
		ADSSpread = 0.4,
		ReloadTime = 1.7,
		ADSZoom = 60,
		BurstCount = 1,
		MaxRangeStuds = 500,
		AnimationIds = {
			Idle = "rbxassetid://0",
			Equip = "rbxassetid://0",
			Fire = "rbxassetid://0",
			Reload = "rbxassetid://0",
			ADSIdle = "rbxassetid://0",
		},
	},
}

type RawWeaponSpec = {
	Id: string,
	DisplayName: string,
	Manufacturer: string,
	Slot: WeaponSlot,
	Level: number,
	Factions: { FactionId },
	Unit: UnitType,
	Class: WeaponClass,
	Caliber: string,
	Modes: number,
	Mag: number,
	Pellets: number?,
	DmgClose: number,
	DmgFar: number,
}

local RAW_WEAPONS: { RawWeaponSpec } = {
	{
		Id = "BullsB4",
		DisplayName = "Bulls B4",
		Manufacturer = "Bulls",
		Slot = "Primary",
		Level = 0,
		Factions = { "FS" },
		Unit = "A",
		Class = "AR",
		Caliber = "556",
		Modes = 1,
		Mag = 30,
		Pellets = 1,
		DmgClose = 45,
		DmgFar = 30,
	},
	{
		Id = "B22Gen5",
		DisplayName = "B22 GEN 5",
		Manufacturer = "Block",
		Slot = "Secondary",
		Level = 0,
		Factions = { "FS" },
		Unit = "A",
		Class = "HG",
		Caliber = "40",
		Modes = 1,
		Mag = 15,
		Pellets = 1,
		DmgClose = 25,
		DmgFar = 20,
	},
	{
		Id = "SMB9",
		DisplayName = "SMB9",
		Manufacturer = "Bulls",
		Slot = "Primary",
		Level = 10,
		Factions = { "FS" },
		Unit = "A",
		Class = "SM",
		Caliber = "919",
		Modes = 3,
		Mag = 30,
		Pellets = 1,
		DmgClose = 35,
		DmgFar = 25,
	},
	{
		Id = "AB2",
		DisplayName = "AB2",
		Manufacturer = "IM Belic",
		Slot = "Primary",
		Level = 20,
		Factions = { "FS" },
		Unit = "A",
		Class = "AR",
		Caliber = "556",
		Modes = 1,
		Mag = 30,
		Pellets = 1,
		DmgClose = 45,
		DmgFar = 30,
	},
	{
		Id = "AC2",
		DisplayName = "AC2",
		Manufacturer = "IM Belic",
		Slot = "Primary",
		Level = 25,
		Factions = { "FS" },
		Unit = "A",
		Class = "AR",
		Caliber = "762",
		Modes = 1,
		Mag = 20,
		Pellets = 1,
		DmgClose = 50,
		DmgFar = 35,
	},
	{
		Id = "PARAFAL",
		DisplayName = "PARAFAL",
		Manufacturer = "IM Belic",
		Slot = "Primary",
		Level = 30,
		Factions = { "FS", "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "762",
		Modes = 2,
		Mag = 20,
		Pellets = 1,
		DmgClose = 50,
		DmgFar = 30,
	},
	{
		Id = "G500",
		DisplayName = "G500",
		Manufacturer = "Greenberg",
		Slot = "Primary",
		Level = 25,
		Factions = { "FS", "IS" },
		Unit = "A",
		Class = "SG",
		Caliber = "12",
		Modes = 1,
		Mag = 8,
		Pellets = 8,
		DmgClose = 15,
		DmgFar = 5,
	},
	{
		Id = "FHStainL",
		DisplayName = "FH STAIN L",
		Manufacturer = "FH",
		Slot = "Primary",
		Level = 30,
		Factions = { "FS" },
		Unit = "S",
		Class = "AR",
		Caliber = "556",
		Modes = 2,
		Mag = 30,
		Pellets = 1,
		DmgClose = 40,
		DmgFar = 30,
	},
	{
		Id = "HHM1",
		DisplayName = "HH M1",
		Manufacturer = "HH Arms",
		Slot = "Primary",
		Level = 35,
		Factions = { "FS" },
		Unit = "S",
		Class = "SR",
		Caliber = "308",
		Modes = 1,
		Mag = 10,
		Pellets = 1,
		DmgClose = 75,
		DmgFar = 55,
	},
	{
		Id = "AKM",
		DisplayName = "AKM",
		Manufacturer = "Kalashinikov",
		Slot = "Primary",
		Level = 20,
		Factions = { "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "762",
		Modes = 2,
		Mag = 30,
		Pellets = 1,
		DmgClose = 45,
		DmgFar = 30,
	},
	{
		Id = "AK47",
		DisplayName = "AK-47",
		Manufacturer = "Kalashinikov",
		Slot = "Primary",
		Level = 10,
		Factions = { "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "762",
		Modes = 2,
		Mag = 30,
		Pellets = 1,
		DmgClose = 45,
		DmgFar = 30,
	},
	{
		Id = "ARA4",
		DisplayName = "ARA4",
		Manufacturer = "Bolt",
		Slot = "Primary",
		Level = 0,
		Factions = { "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "556",
		Modes = 1,
		Mag = 30,
		Pellets = 1,
		DmgClose = 40,
		DmgFar = 30,
	},
	{
		Id = "FHFAL",
		DisplayName = "FH FAL",
		Manufacturer = "FH",
		Slot = "Primary",
		Level = 0,
		Factions = { "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "762",
		Modes = 1,
		Mag = 20,
		Pellets = 1,
		DmgClose = 45,
		DmgFar = 35,
	},
	{
		Id = "BoltB5",
		DisplayName = "Bolt B5",
		Manufacturer = "Bolt",
		Slot = "Primary",
		Level = 30,
		Factions = { "IS" },
		Unit = "A",
		Class = "AR",
		Caliber = "556",
		Modes = 2,
		Mag = 30,
		Pellets = 1,
		DmgClose = 40,
		DmgFar = 30,
	},
	{
		Id = "B38",
		DisplayName = "B38",
		Manufacturer = "Bulls",
		Slot = "Secondary",
		Level = 0,
		Factions = { "IS" },
		Unit = "A",
		Class = "HG",
		Caliber = "38",
		Modes = 1,
		Mag = 6,
		Pellets = 1,
		DmgClose = 35,
		DmgFar = 25,
	},
}

local Weapons: { [string]: WeaponData } = {}
local OrderedIds: { string } = {}

for _, raw in ipairs(RAW_WEAPONS) do
	local defaults = CLASS_DEFAULTS[raw.Class]
	local modes = FIRE_MODE_MAP[raw.Modes] or { "Semi" }

	-- Copy AnimationIds table so each weapon can be overridden independently later
	local animIds: AnimationIds = {
		Idle = defaults.AnimationIds.Idle,
		Equip = defaults.AnimationIds.Equip,
		Fire = defaults.AnimationIds.Fire,
		Reload = defaults.AnimationIds.Reload,
		ADSIdle = defaults.AnimationIds.ADSIdle,
	}

	local weapon: WeaponData = {
		Id = raw.Id,
		DisplayName = raw.DisplayName,
		Manufacturer = raw.Manufacturer,
		Slot = raw.Slot,
		Level = raw.Level,
		Factions = raw.Factions,
		Unit = raw.Unit,
		Class = raw.Class,
		Caliber = raw.Caliber,
		ModeCode = raw.Modes,
		FireModes = modes,
		MagSize = raw.Mag,
		Pellets = raw.Pellets or 1,
		DmgClose = raw.DmgClose,
		DmgFar = raw.DmgFar,
		RPM = defaults.RPM,
		RecoilKick = defaults.RecoilKick,
		Spread = defaults.Spread,
		ADSSpread = defaults.ADSSpread,
		ReloadTime = defaults.ReloadTime,
		ADSZoom = defaults.ADSZoom,
		BurstCount = defaults.BurstCount,
		MaxRangeStuds = defaults.MaxRangeStuds,
		AnimationIds = animIds,
	}

	Weapons[raw.Id] = weapon
	table.insert(OrderedIds, raw.Id)
end

local WeaponsConfig = {}
WeaponsConfig.FireModeMap = FIRE_MODE_MAP
WeaponsConfig.ClassDefaults = CLASS_DEFAULTS
WeaponsConfig.Weapons = Weapons
WeaponsConfig.OrderedIds = OrderedIds
WeaponsConfig.STUDS_PER_METER = 3.57
WeaponsConfig.FALLOFF_METERS = 50

function WeaponsConfig.GetWeapon(weaponId: string): WeaponData?
	return Weapons[weaponId]
end

function WeaponsConfig.SupportsFaction(weapon: WeaponData, factionId: FactionId): boolean
	for _, f in ipairs(weapon.Factions) do
		if f == factionId then
			return true
		end
	end
	return false
end

function WeaponsConfig.CanRoleEquip(
	weaponId: string,
	factionId: FactionId,
	allowedUnit: UnitType,
	playerLevel: number,
	unlockAll: boolean?
): (boolean, string?)
	local weapon = Weapons[weaponId]
	if not weapon then
		return false, "Unknown weapon: " .. weaponId
	end

	if not WeaponsConfig.SupportsFaction(weapon, factionId) then
		return false, weapon.DisplayName .. " is not available for faction " .. factionId
	end

	-- Regular units ("A") cannot equip Special Forces ("S") weapons.
	-- Special Forces ("S") can equip both "A" and "S" weapons.
	if weapon.Unit == "S" and allowedUnit ~= "S" then
		return false, weapon.DisplayName .. " requires Special Forces unit"
	end

	if not unlockAll and playerLevel < weapon.Level then
		return false, "Requires Level " .. tostring(weapon.Level)
	end

	return true, nil
end

function WeaponsConfig.GetWeaponsForRole(factionId: FactionId, allowedUnit: UnitType, slot: WeaponSlot?): { WeaponData }
	local result: { WeaponData } = {}
	for _, id in ipairs(OrderedIds) do
		local w = Weapons[id]
		if WeaponsConfig.SupportsFaction(w, factionId) then
			local unitOk = (w.Unit == "A") or (allowedUnit == "S")
			local slotOk = (slot == nil) or (w.Slot == slot)
			if unitOk and slotOk then
				table.insert(result, w)
			end
		end
	end
	return result
end

return WeaponsConfig
