--!strict
--[[
	Remotes.luau
	Centralized RemoteEvent & RemoteFunction accessor so server and client
	share exact remote names without race conditions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local EVENT_NAMES = {
	"FireWeapon", -- Client -> Server: { weaponId, origin, directions, fireMode }
	"ReloadWeapon", -- Client -> Server: { weaponId }
	"EquipWeapon", -- Client -> Server: { slot }
	"WeaponFiredFX", -- Server -> Clients: { shooter, weaponId, origin, hitPositions }
	"HitConfirm", -- Server -> Client: { damage, isKill, isHeadshot, distanceMeters }
	"AmmoUpdate", -- Server -> Client: { primaryId, primaryAmmo, secondaryId, secondaryAmmo, activeSlot, isReloading }
	"RoundStateChanged", -- Server -> Clients: state snapshot table
	"PlayCutscene", -- Server -> Clients: { cutsceneType, duration, title, subtitle }
	"UpdateLoadout", -- Client -> Server: { roleId, slot, weaponId }
	"LoadoutUpdated", -- Server -> Client: { loadouts, errorMessage? }
}

local FUNCTION_NAMES = {
	"GetInitialState", -- Client -> Server: returns { roundState, loadouts, unlockAll, playerLevel }
}

local Remotes = {}

local function getOrCreateFolder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	else
		return ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
end

function Remotes.InitServer(): ()
	assert(RunService:IsServer(), "Remotes.InitServer() must only be called on the server")
	local folder = getOrCreateFolder()

	for _, name in ipairs(EVENT_NAMES) do
		if not folder:FindFirstChild(name) then
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
		end
	end

	for _, name in ipairs(FUNCTION_NAMES) do
		if not folder:FindFirstChild(name) then
			local fn = Instance.new("RemoteFunction")
			fn.Name = name
			fn.Parent = folder
		end
	end
end

function Remotes.GetEvent(name: string): RemoteEvent
	local folder = getOrCreateFolder()
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		return ev
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

function Remotes.GetFunction(name: string): RemoteFunction
	local folder = getOrCreateFolder()
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteFunction") then
			return existing
		end
		local fn = Instance.new("RemoteFunction")
		fn.Name = name
		fn.Parent = folder
		return fn
	end
	return folder:WaitForChild(name) :: RemoteFunction
end

return Remotes
