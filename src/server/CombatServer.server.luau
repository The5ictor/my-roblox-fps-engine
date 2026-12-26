--!strict
--[[
	CombatServer.server.luau
	Server-authoritative weapon state & hit validation:
	- Ammo tracking, reload timers, fire-rate checks
	- Raycast verification & multi-pellet shotgun support (G500)
	- Distance conversion (1 meter ~= 3.57 studs): DmgClose (<50m) vs DmgFar (>=50m)
	- Friendly-fire protection via Faction attribute
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local WeaponsConfig = require(Configs:WaitForChild("WeaponsConfig"))
local FactionsConfig = require(Configs:WaitForChild("FactionsConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ServerRegistry = require(script.Parent.ServerRegistry)

Remotes.InitServer()

local fireWeaponEvent = Remotes.GetEvent("FireWeapon")
local reloadWeaponEvent = Remotes.GetEvent("ReloadWeapon")
local equipWeaponEvent = Remotes.GetEvent("EquipWeapon")
local weaponFiredFXEvent = Remotes.GetEvent("WeaponFiredFX")
local hitConfirmEvent = Remotes.GetEvent("HitConfirm")
local ammoUpdateEvent = Remotes.GetEvent("AmmoUpdate")

local HEADSHOT_MULTIPLIER = 1.5
local MAX_ORIGIN_OFFSET_STUDS = 14

type PlayerCombatState = {
	PrimaryId: string,
	PrimaryAmmo: number,
	SecondaryId: string,
	SecondaryAmmo: number,
	ActiveSlot: WeaponsConfig.WeaponSlot,
	LastFireTime: number,
	IsReloading: boolean,
	ReloadToken: number,
	Faction: FactionsConfig.FactionId?,
	Enabled: boolean,
}

local combatStates: { [Player]: PlayerCombatState } = {}

local function syncAmmoToClient(player: Player, state: PlayerCombatState): ()
	ammoUpdateEvent:FireClient(player, {
		primaryId = state.PrimaryId,
		primaryAmmo = state.PrimaryAmmo,
		secondaryId = state.SecondaryId,
		secondaryAmmo = state.SecondaryAmmo,
		activeSlot = state.ActiveSlot,
		isReloading = state.IsReloading,
		enabled = state.Enabled,
	})
end

local function getActiveWeaponId(state: PlayerCombatState): string
	return if state.ActiveSlot == "Primary" then state.PrimaryId else state.SecondaryId
end

local function getActiveAmmo(state: PlayerCombatState): number
	return if state.ActiveSlot == "Primary" then state.PrimaryAmmo else state.SecondaryAmmo
end

local function setActiveAmmo(state: PlayerCombatState, amount: number): ()
	if state.ActiveSlot == "Primary" then
		state.PrimaryAmmo = amount
	else
		state.SecondaryAmmo = amount
	end
end

local function getTargetFaction(model: Model): string?
	local attr = model:GetAttribute("Faction")
	if typeof(attr) == "string" then
		return attr
	end
	local targetPlayer = Players:GetPlayerFromCharacter(model)
	if targetPlayer then
		local pAttr = targetPlayer:GetAttribute("Faction")
		if typeof(pAttr) == "string" then
			return pAttr
		end
	end
	return nil
end

equipWeaponEvent.OnServerEvent:Connect(function(player: Player, payload: any)
	local state = combatStates[player]
	if not state or not state.Enabled then
		return
	end
	if typeof(payload) ~= "table" then
		return
	end
	local slot = payload.slot
	if slot ~= "Primary" and slot ~= "Secondary" then
		return
	end
	if state.ActiveSlot == slot then
		return
	end

	state.ActiveSlot = slot
	state.IsReloading = false
	state.ReloadToken += 1
	syncAmmoToClient(player, state)
end)

reloadWeaponEvent.OnServerEvent:Connect(function(player: Player)
	local state = combatStates[player]
	if not state or not state.Enabled or state.IsReloading then
		return
	end

	local weaponId = getActiveWeaponId(state)
	local weapon = WeaponsConfig.GetWeapon(weaponId)
	if not weapon then
		return
	end

	if getActiveAmmo(state) >= weapon.MagSize then
		return
	end

	state.IsReloading = true
	state.ReloadToken += 1
	local token = state.ReloadToken
	syncAmmoToClient(player, state)

	task.delay(weapon.ReloadTime, function()
		local current = combatStates[player]
		if not current or current.ReloadToken ~= token then
			return
		end
		setActiveAmmo(current, weapon.MagSize)
		current.IsReloading = false
		syncAmmoToClient(player, current)
	end)
end)

fireWeaponEvent.OnServerEvent:Connect(function(player: Player, payload: any)
	local state = combatStates[player]
	if not state or not state.Enabled or state.IsReloading then
		return
	end
	if typeof(payload) ~= "table" then
		return
	end

	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not hrp or not hrp:IsA("BasePart") then
		return
	end

	local weaponId = getActiveWeaponId(state)
	local weapon = WeaponsConfig.GetWeapon(weaponId)
	if not weapon then
		return
	end

	local currentAmmo = getActiveAmmo(state)
	if currentAmmo <= 0 then
		return
	end

	-- Fire rate validation (allow small 15% network jitter margin)
	local minInterval = (60 / weapon.RPM) * 0.85
	local now = os.clock()
	if (now - state.LastFireTime) < minInterval then
		return
	end

	local origin = payload.origin
	local directions = payload.directions
	if typeof(origin) ~= "Vector3" or typeof(directions) ~= "table" then
		return
	end

	-- Validate ray origin is reasonably near the shooter's character
	if (origin - hrp.Position).Magnitude > MAX_ORIGIN_OFFSET_STUDS then
		origin = hrp.Position + Vector3.new(0, 1.5, 0)
	end

	-- Consume 1 round
	state.LastFireTime = now
	setActiveAmmo(state, currentAmmo - 1)
	syncAmmoToClient(player, state)

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { character }
	rayParams.IgnoreWater = true

	local pelletCount = math.min(#directions, weapon.Pellets)
	if pelletCount < 1 then
		return
	end

	local hitPositions: { Vector3 } = {}
	local damageAccumulator: { [Humanoid]: { damage: number, isHeadshot: boolean, distanceMeters: number } } = {}

	for i = 1, pelletCount do
		local rawDir = directions[i]
		if typeof(rawDir) ~= "Vector3" or rawDir.Magnitude < 0.001 then
			continue
		end
		local unitDir = rawDir.Unit
		local result = Workspace:Raycast(origin, unitDir * weapon.MaxRangeStuds, rayParams)
		if result then
			table.insert(hitPositions, result.Position)
			local hitPart = result.Instance
			local targetModel = hitPart:FindFirstAncestorOfClass("Model")
			if targetModel then
				local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
				if targetHum and targetHum.Health > 0 then
					local targetFaction = getTargetFaction(targetModel)
					-- Prevent friendly fire
					if not state.Faction or not targetFaction or targetFaction ~= state.Faction then
						local distanceStuds = (result.Position - origin).Magnitude
						local distanceMeters = distanceStuds / WeaponsConfig.STUDS_PER_METER
						local baseDmg = if distanceMeters < WeaponsConfig.FALLOFF_METERS
							then weapon.DmgClose
							else weapon.DmgFar
						local isHeadshot = hitPart.Name == "Head"
						local finalDmg = if isHeadshot then math.round(baseDmg * HEADSHOT_MULTIPLIER) else baseDmg

						local entry = damageAccumulator[targetHum]
						if not entry then
							damageAccumulator[targetHum] = {
								damage = finalDmg,
								isHeadshot = isHeadshot,
								distanceMeters = distanceMeters,
							}
						else
							entry.damage += finalDmg
							entry.isHeadshot = entry.isHeadshot or isHeadshot
							entry.distanceMeters = math.min(entry.distanceMeters, distanceMeters)
						end
					end
				end
			end
		else
			table.insert(hitPositions, origin + unitDir * math.min(weapon.MaxRangeStuds, 400))
		end
	end

	-- Apply accumulated damage (cleanly aggregates multi-pellet shotgun hits like G500)
	for targetHum, info in pairs(damageAccumulator) do
		local wasAlive = targetHum.Health > 0
		targetHum:TakeDamage(info.damage)
		local isKill = wasAlive and targetHum.Health <= 0
		hitConfirmEvent:FireClient(player, {
			damage = info.damage,
			isKill = isKill,
			isHeadshot = info.isHeadshot,
			distanceMeters = math.floor(info.distanceMeters + 0.5),
		})
	end

	-- Replicate muzzle/tracer FX to other clients
	for _, otherPlayer in ipairs(Players:GetPlayers()) do
		if otherPlayer ~= player then
			weaponFiredFXEvent:FireClient(otherPlayer, {
				shooter = player,
				weaponId = weaponId,
				origin = origin,
				hitPositions = hitPositions,
			})
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	combatStates[player] = nil
end)

local CombatAPI = {}

function CombatAPI.AssignLoadout(player: Player, loadout: FactionsConfig.Loadout, factionId: FactionsConfig.FactionId): ()
	local primaryWeapon = WeaponsConfig.GetWeapon(loadout.Primary)
	local secondaryWeapon = WeaponsConfig.GetWeapon(loadout.Secondary)

	local state: PlayerCombatState = {
		PrimaryId = loadout.Primary,
		PrimaryAmmo = if primaryWeapon then primaryWeapon.MagSize else 30,
		SecondaryId = loadout.Secondary,
		SecondaryAmmo = if secondaryWeapon then secondaryWeapon.MagSize else 15,
		ActiveSlot = "Primary",
		LastFireTime = 0,
		IsReloading = false,
		ReloadToken = 0,
		Faction = factionId,
		Enabled = true,
	}

	combatStates[player] = state
	syncAmmoToClient(player, state)
end

function CombatAPI.DisablePlayer(player: Player): ()
	local state = combatStates[player]
	if state then
		state.Enabled = false
		state.IsReloading = false
		state.ReloadToken += 1
		syncAmmoToClient(player, state)
	end
end

ServerRegistry.Register("CombatServer", CombatAPI)
