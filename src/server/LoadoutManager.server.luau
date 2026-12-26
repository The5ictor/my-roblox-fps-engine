--!strict
--[[
	LoadoutManager.server.luau
	Stores and validates each player's customized loadouts for:
	- FS_Regular (PMESP)
	- FS_Special (ROTA)
	- IS_Regular (CAC)
	Validates faction, unit ("A"/"S"), weapon slot, and player level.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local WeaponsConfig = require(Configs:WaitForChild("WeaponsConfig"))
local FactionsConfig = require(Configs:WaitForChild("FactionsConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ServerRegistry = require(script.Parent.ServerRegistry)

Remotes.InitServer()

-- Phase 1 prototyping toggle: allows testing all 15 weapons regardless of player level.
local UnlockAllForTesting = true

type RoleId = FactionsConfig.RoleId
type Loadout = FactionsConfig.Loadout
type PlayerLoadouts = { [RoleId]: Loadout }

local playerLoadouts: { [Player]: PlayerLoadouts } = {}
local playerLevels: { [Player]: number } = {}

local updateLoadoutEvent = Remotes.GetEvent("UpdateLoadout")
local loadoutUpdatedEvent = Remotes.GetEvent("LoadoutUpdated")

local function createDefaultPlayerLoadouts(): PlayerLoadouts
	return {
		FS_Regular = FactionsConfig.CloneDefaultLoadout("FS_Regular"),
		FS_Special = FactionsConfig.CloneDefaultLoadout("FS_Special"),
		IS_Regular = FactionsConfig.CloneDefaultLoadout("IS_Regular"),
	}
end

local function ensurePlayerData(player: Player): PlayerLoadouts
	local existing = playerLoadouts[player]
	if existing then
		return existing
	end
	local created = createDefaultPlayerLoadouts()
	playerLoadouts[player] = created
	playerLevels[player] = 0
	return created
end

Players.PlayerAdded:Connect(function(player: Player)
	ensurePlayerData(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	playerLoadouts[player] = nil
	playerLevels[player] = nil
end)

-- Initialize players already present (e.g., Studio Play Solo)
for _, player in ipairs(Players:GetPlayers()) do
	ensurePlayerData(player)
end

updateLoadoutEvent.OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end

	local roleId = payload.roleId
	local slot = payload.slot
	local weaponId = payload.weaponId

	if typeof(roleId) ~= "string" or typeof(slot) ~= "string" or typeof(weaponId) ~= "string" then
		return
	end

	local roleConfig = FactionsConfig.Roles[roleId :: RoleId]
	if not roleConfig then
		loadoutUpdatedEvent:FireClient(player, {
			loadouts = ensurePlayerData(player),
			errorMessage = "Invalid role: " .. roleId,
		})
		return
	end

	if slot ~= "Primary" and slot ~= "Secondary" then
		loadoutUpdatedEvent:FireClient(player, {
			loadouts = ensurePlayerData(player),
			errorMessage = "Invalid slot: " .. slot,
		})
		return
	end

	local weapon = WeaponsConfig.GetWeapon(weaponId)
	if not weapon then
		loadoutUpdatedEvent:FireClient(player, {
			loadouts = ensurePlayerData(player),
			errorMessage = "Unknown weapon: " .. weaponId,
		})
		return
	end

	if weapon.Slot ~= slot then
		loadoutUpdatedEvent:FireClient(player, {
			loadouts = ensurePlayerData(player),
			errorMessage = weapon.DisplayName .. " cannot be equipped in " .. slot,
		})
		return
	end

	local level = playerLevels[player] or 0
	local allowed, reason = WeaponsConfig.CanRoleEquip(
		weaponId,
		roleConfig.Faction,
		roleConfig.Unit,
		level,
		UnlockAllForTesting
	)

	local loadouts = ensurePlayerData(player)
	if not allowed then
		loadoutUpdatedEvent:FireClient(player, {
			loadouts = loadouts,
			errorMessage = reason or "Weapon not allowed",
		})
		return
	end

	if slot == "Primary" then
		loadouts[roleId :: RoleId].Primary = weaponId
	else
		loadouts[roleId :: RoleId].Secondary = weaponId
	end

	loadoutUpdatedEvent:FireClient(player, {
		loadouts = loadouts,
		errorMessage = nil,
	})
end)

local LoadoutAPI = {}

function LoadoutAPI.GetPlayerLoadout(player: Player, roleId: RoleId): Loadout
	local loadouts = ensurePlayerData(player)
	local chosen = loadouts[roleId]
	if not chosen then
		return FactionsConfig.CloneDefaultLoadout(roleId)
	end
	return {
		Primary = chosen.Primary,
		Secondary = chosen.Secondary,
	}
end

function LoadoutAPI.GetAllLoadouts(player: Player): PlayerLoadouts
	return ensurePlayerData(player)
end

function LoadoutAPI.GetPlayerLevel(player: Player): number
	return playerLevels[player] or 0
end

function LoadoutAPI.IsUnlockAllEnabled(): boolean
	return UnlockAllForTesting
end

ServerRegistry.Register("LoadoutManager", LoadoutAPI)
