--!strict
--[[
	FactionsConfig.luau
	Defines FS (Forças de Segurança: PMESP / ROTA) and IS (Insurgentes: CAC),
	including role metadata, team colors, and default loadouts.
]]

local WeaponsConfig = require(script.Parent.WeaponsConfig)

export type FactionId = WeaponsConfig.FactionId
export type UnitType = WeaponsConfig.UnitType
export type RoleId = "FS_Regular" | "FS_Special" | "IS_Regular"

export type Loadout = {
	Primary: string,
	Secondary: string,
}

export type RoleConfig = {
	Id: RoleId,
	DisplayName: string,
	ShortName: string,
	Faction: FactionId,
	Unit: UnitType,
	UniformColor: Color3,
	AccentColor: Color3,
	DefaultLoadout: Loadout,
}

export type FactionConfig = {
	Id: FactionId,
	DisplayName: string,
	ShortName: string,
	Color: Color3,
	RegularRole: RoleId,
	SpecialRole: RoleId?,
}

local FactionsConfig = {}

FactionsConfig.Factions = {
	FS = {
		Id = "FS",
		DisplayName = "Forças de Segurança",
		ShortName = "FS",
		Color = Color3.fromRGB(52, 120, 214),
		RegularRole = "FS_Regular",
		SpecialRole = "FS_Special",
	},
	IS = {
		Id = "IS",
		DisplayName = "Insurgentes (CAC)",
		ShortName = "IS",
		Color = Color3.fromRGB(205, 70, 58),
		RegularRole = "IS_Regular",
		SpecialRole = nil,
	},
} :: { [FactionId]: FactionConfig }

FactionsConfig.Roles = {
	FS_Regular = {
		Id = "FS_Regular",
		DisplayName = "FS (PMESP)",
		ShortName = "PMESP",
		Faction = "FS",
		Unit = "A",
		UniformColor = Color3.fromRGB(55, 75, 110),
		AccentColor = Color3.fromRGB(70, 145, 240),
		DefaultLoadout = {
			Primary = "BullsB4",
			Secondary = "B22Gen5",
		},
	},
	FS_Special = {
		Id = "FS_Special",
		DisplayName = "FS Especial (ROTA)",
		ShortName = "ROTA",
		Faction = "FS",
		Unit = "S",
		UniformColor = Color3.fromRGB(48, 52, 58),
		AccentColor = Color3.fromRGB(230, 185, 60),
		DefaultLoadout = {
			Primary = "FHStainL",
			Secondary = "B22Gen5",
		},
	},
	IS_Regular = {
		Id = "IS_Regular",
		DisplayName = "IS (CAC)",
		ShortName = "CAC",
		Faction = "IS",
		Unit = "A",
		UniformColor = Color3.fromRGB(98, 72, 58),
		AccentColor = Color3.fromRGB(214, 78, 66),
		DefaultLoadout = {
			Primary = "ARA4",
			Secondary = "B38",
		},
	},
} :: { [RoleId]: RoleConfig }

FactionsConfig.RoleOrder = { "FS_Regular", "FS_Special", "IS_Regular" } :: { RoleId }

function FactionsConfig.GetRole(roleId: RoleId): RoleConfig
	return FactionsConfig.Roles[roleId]
end

function FactionsConfig.GetFaction(factionId: FactionId): FactionConfig
	return FactionsConfig.Factions[factionId]
end

function FactionsConfig.CloneDefaultLoadout(roleId: RoleId): Loadout
	local role = FactionsConfig.Roles[roleId]
	return {
		Primary = role.DefaultLoadout.Primary,
		Secondary = role.DefaultLoadout.Secondary,
	}
end

return FactionsConfig
