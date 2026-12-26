--!strict
--[[
	RoundManager.server.luau
	Full Tactical FPS round state machine:
	  Intermission -> IntroCutscene (3s) -> Phase1_Ambush ->
	  ReinforcementCutscene (3s) -> Phase2_CounterAttack -> RoundEnd

	Features:
	- Randomly splits players into FS and IS at round start
	- Solo testing support (1 player spawns as FS + 4 target dummy rigs as IS)
	- ROTA second-chance respawn queue: FS players eliminated in Phase 1
	  respawn at the start of Phase 2 as FS_Special (ROTA) with their ROTA loadout
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local FactionsConfig = require(Configs:WaitForChild("FactionsConfig"))
local ScenariosConfig = require(Configs:WaitForChild("ScenariosConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ServerRegistry = require(script.Parent.ServerRegistry)

Remotes.InitServer()

local GreyboxAPI = ServerRegistry.WaitFor("GreyboxBuilder")
local LoadoutAPI = ServerRegistry.WaitFor("LoadoutManager")
local CombatAPI = ServerRegistry.WaitFor("CombatServer")

local roundStateEvent = Remotes.GetEvent("RoundStateChanged")
local playCutsceneEvent = Remotes.GetEvent("PlayCutscene")
local getInitialStateFn = Remotes.GetFunction("GetInitialState")

export type RoundPhase =
	"Intermission"
	| "IntroCutscene"
	| "Phase1_Ambush"
	| "ReinforcementCutscene"
	| "Phase2_CounterAttack"
	| "RoundEnd"

type RoundStateSnapshot = {
	ScenarioId: string,
	ScenarioName: string,
	Theater: string,
	Phase: RoundPhase,
	PhaseDisplayName: string,
	TimeRemaining: number,
	FSAlive: number,
	ISAlive: number,
	RotaQueueCount: number,
	Winner: string?,
	StatusMessage: string,
	SoloMode: boolean,
}

local currentScenario = ScenariosConfig.GetScenario(ScenariosConfig.DefaultScenarioId)

local currentPhase: RoundPhase = "Intermission"
local currentPhaseDisplay = "Intermission"
local timeRemaining = 0
local winnerText: string? = nil
local statusMessage = "Preparing tactical operation..."
local isSoloMode = false

local playerFactions: { [Player]: FactionsConfig.FactionId } = {}
local playerRoles: { [Player]: FactionsConfig.RoleId } = {}
local playerAlive: { [Player]: boolean } = {}
local rotaRespawnQueue: { [Player]: boolean } = {}
local deathConnections: { [Player]: RBXScriptConnection } = {}

local function countQueue(): number
	local n = 0
	for _ in pairs(rotaRespawnQueue) do
		n += 1
	end
	return n
end

local function countAlive(): (number, number)
	local fsAlive = 0
	local isAlive = 0
	for player, alive in pairs(playerAlive) do
		if alive and player.Parent == Players then
			local faction = playerFactions[player]
			if faction == "FS" then
				fsAlive += 1
			elseif faction == "IS" then
				isAlive += 1
			end
		end
	end
	if isSoloMode then
		isAlive += GreyboxAPI.GetAliveDummyCount()
	end
	return fsAlive, isAlive
end

local function buildSnapshot(): RoundStateSnapshot
	local fsAlive, isAlive = countAlive()
	return {
		ScenarioId = currentScenario.Id,
		ScenarioName = currentScenario.DisplayName,
		Theater = currentScenario.Theater,
		Phase = currentPhase,
		PhaseDisplayName = currentPhaseDisplay,
		TimeRemaining = math.max(0, math.ceil(timeRemaining)),
		FSAlive = fsAlive,
		ISAlive = isAlive,
		RotaQueueCount = countQueue(),
		Winner = winnerText,
		StatusMessage = statusMessage,
		SoloMode = isSoloMode,
	}
end

local function broadcastState(): ()
	roundStateEvent:FireAllClients(buildSnapshot())
end

local function applyUniformTint(character: Model, roleConfig: FactionsConfig.RoleConfig): ()
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name ~= "Head" and desc.Name ~= "HumanoidRootPart" then
			desc.Color = roleConfig.UniformColor
		end
	end
end

local function clearDeathConnection(player: Player): ()
	local conn = deathConnections[player]
	if conn then
		conn:Disconnect()
		deathConnections[player] = nil
	end
end

local function spawnPlayerForRole(player: Player, roleId: FactionsConfig.RoleId, spawnGroup: string, index: number): ()
	clearDeathConnection(player)

	local roleConfig = FactionsConfig.GetRole(roleId)
	playerFactions[player] = roleConfig.Faction
	playerRoles[player] = roleId
	playerAlive[player] = true

	player:SetAttribute("Faction", roleConfig.Faction)
	player:SetAttribute("Role", roleId)
	player:SetAttribute("Alive", true)

	player:LoadCharacter()
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	local humanoid = character:WaitForChild("Humanoid", 5)

	character:SetAttribute("Faction", roleConfig.Faction)
	character:SetAttribute("Role", roleId)
	applyUniformTint(character, roleConfig)

	local spawns = GreyboxAPI.GetSpawnCFrames(spawnGroup)
	local targetCF = spawns[((index - 1) % #spawns) + 1]
	if hrp and hrp:IsA("BasePart") then
		character:PivotTo(targetCF)
	end

	local loadout = LoadoutAPI.GetPlayerLoadout(player, roleId)
	CombatAPI.AssignLoadout(player, loadout, roleConfig.Faction)

	if humanoid and humanoid:IsA("Humanoid") then
		deathConnections[player] = humanoid.Died:Connect(function()
			playerAlive[player] = false
			player:SetAttribute("Alive", false)
			CombatAPI.DisablePlayer(player)

			-- ROTA reinforcement rule: FS players eliminated in Phase 1 queue for Phase 2 respawn
			if
				currentPhase == "Phase1_Ambush"
				and playerFactions[player] == currentScenario.ReinforcementRule.EligibleFaction
			then
				rotaRespawnQueue[player] = true
			end
			broadcastState()
		end)
	end
end

local function spawnPlayerInLobby(player: Player, index: number): ()
	clearDeathConnection(player)
	playerAlive[player] = false
	player:SetAttribute("Alive", false)
	player:SetAttribute("Role", "Spectator")
	CombatAPI.DisablePlayer(player)

	player:LoadCharacter()
	local character = player.Character or player.CharacterAdded:Wait()
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	local spawns = GreyboxAPI.GetSpawnCFrames("Lobby")
	local targetCF = spawns[((index - 1) % #spawns) + 1]
	if hrp and hrp:IsA("BasePart") then
		character:PivotTo(targetCF)
	end
end

local function shufflePlayers(list: { Player }): { Player }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = math.random(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local function waitCountdown(seconds: number, earlyStopCheck: (() -> boolean)?): ()
	timeRemaining = seconds
	broadcastState()
	while timeRemaining > 0 do
		task.wait(1)
		timeRemaining -= 1
		broadcastState()
		if earlyStopCheck and earlyStopCheck() then
			return
		end
	end
end

Players.PlayerRemoving:Connect(function(player: Player)
	clearDeathConnection(player)
	playerFactions[player] = nil
	playerRoles[player] = nil
	playerAlive[player] = nil
	rotaRespawnQueue[player] = nil
	broadcastState()
end)

getInitialStateFn.OnServerInvoke = function(player: Player)
	return {
		roundState = buildSnapshot(),
		loadouts = LoadoutAPI.GetAllLoadouts(player),
		unlockAll = LoadoutAPI.IsUnlockAllEnabled(),
		playerLevel = LoadoutAPI.GetPlayerLevel(player),
	}
end

-- Main round state machine loop
task.spawn(function()
	while true do
		-- Wait until at least 1 player is in the server
		if #Players:GetPlayers() == 0 then
			currentPhase = "Intermission"
			currentPhaseDisplay = "Waiting for Players"
			timeRemaining = 0
			statusMessage = "Waiting for operators to join..."
			task.wait(1)
			continue
		end

		local intermissionDur, phase1Dur, phase2Dur = ScenariosConfig.GetDurations(currentScenario)

		-- 1. INTERMISSION
		currentPhase = "Intermission"
		currentPhaseDisplay = "Intermission"
		winnerText = nil
		table.clear(rotaRespawnQueue)
		table.clear(playerFactions)
		table.clear(playerRoles)
		table.clear(playerAlive)
		statusMessage = "Press [M] to customize FS (PMESP), ROTA, and IS (CAC) loadouts."

		for idx, player in ipairs(Players:GetPlayers()) do
			task.spawn(spawnPlayerInLobby, player, idx)
		end
		GreyboxAPI.ResetDummies()
		waitCountdown(intermissionDur)

		local activePlayers = Players:GetPlayers()
		if #activePlayers == 0 then
			continue
		end

		isSoloMode = (#activePlayers == 1)

		-- Randomly split players into FS and IS (Solo mode puts the player on FS vs target dummies)
		local shuffled = shufflePlayers(activePlayers)
		local fsList: { Player } = {}
		local isList: { Player } = {}
		if isSoloMode then
			table.insert(fsList, shuffled[1])
		else
			for idx, p in ipairs(shuffled) do
				if idx % 2 == 1 then
					table.insert(fsList, p)
				else
					table.insert(isList, p)
				end
			end
		end

		-- 2. INTRO CUTSCENE (3s placeholder)
		currentPhase = "IntroCutscene"
		currentPhaseDisplay = "Ambush Inbound"
		statusMessage = currentScenario.DisplayName .. " (" .. currentScenario.Theater .. ") — " .. currentScenario.Description
		playCutsceneEvent:FireAllClients({
			cutsceneType = "Intro",
			duration = currentScenario.IntroCutsceneDuration,
			title = "SCENARIO 01: " .. string.upper(currentScenario.DisplayName),
			subtitle = "PMESP Patrol Ambushed — Hold until ROTA arrives",
		})
		waitCountdown(currentScenario.IntroCutsceneDuration)

		-- 3. PHASE 1: AMBUSH
		currentPhase = "Phase1_Ambush"
		currentPhaseDisplay = currentScenario.Phase1Name
		statusMessage = "FS (PMESP): Survive the ambush! | IS (CAC): Eliminate all FS."

		for idx, p in ipairs(fsList) do
			spawnPlayerForRole(p, "FS_Regular", "FS_Ambush", idx)
		end
		for idx, p in ipairs(isList) do
			spawnPlayerForRole(p, "IS_Regular", "IS_Ambush", idx)
		end

		local phase1Winner: string? = nil
		waitCountdown(phase1Dur, function()
			local fsAlive, isAlive = countAlive()
			if isAlive == 0 then
				phase1Winner = "FS (PMESP) VICTORY — All Insurgents Eliminated"
				return true
			end
			if fsAlive == 0 and not isSoloMode then
				phase1Winner = "IS (CAC) VICTORY — Ambush Complete"
				return true
			end
			-- In solo mode, if player dies in Phase 1, fast-forward to ROTA reinforcement!
			if fsAlive == 0 and isSoloMode then
				return true
			end
			return false
		end)

		if phase1Winner then
			-- Skip Phase 2 if match was already decided in Phase 1
			currentPhase = "RoundEnd"
			currentPhaseDisplay = "Round Over"
			winnerText = phase1Winner
			statusMessage = phase1Winner
			waitCountdown(currentScenario.RoundEndDuration)
			continue
		end

		-- 4. REINFORCEMENT CUTSCENE (3s placeholder)
		currentPhase = "ReinforcementCutscene"
		currentPhaseDisplay = "ROTA Arrival"
		statusMessage = "ROTA Special Forces entering the theater!"
		playCutsceneEvent:FireAllClients({
			cutsceneType = "RotaArrival",
			duration = currentScenario.ReinforcementCutsceneDuration,
			title = "ROTA REINFORCEMENTS ARRIVING",
			subtitle = "Eliminated FS operators deploying as Special Forces",
		})
		waitCountdown(currentScenario.ReinforcementCutsceneDuration)

		-- 5. PHASE 2: COUNTER-ATTACK (Respawn queued FS players as FS_Special / ROTA)
		currentPhase = "Phase2_CounterAttack"
		currentPhaseDisplay = currentScenario.Phase2Name
		statusMessage = "ROTA has entered the perimeter! Eliminate remaining insurgents."

		local rotaIndex = 1
		for player in pairs(rotaRespawnQueue) do
			if player.Parent == Players then
				spawnPlayerForRole(player, currentScenario.ReinforcementRule.RespawnRole, "ROTA_Reinforce", rotaIndex)
				rotaIndex += 1
			end
		end
		table.clear(rotaRespawnQueue)
		broadcastState()

		local phase2Winner: string? = nil
		waitCountdown(phase2Dur, function()
			local fsAlive, isAlive = countAlive()
			if isAlive == 0 then
				phase2Winner = "FS (PMESP / ROTA) VICTORY — Sector Secured"
				return true
			end
			if fsAlive == 0 then
				phase2Winner = "IS (CAC) VICTORY — Forces Overrun"
				return true
			end
			return false
		end)

		if not phase2Winner then
			local fsAlive, isAlive = countAlive()
			if fsAlive >= isAlive then
				phase2Winner = "FS (PMESP / ROTA) VICTORY — Perimeter Held"
			else
				phase2Winner = "IS (CAC) VICTORY — Tactical Advantage"
			end
		end

		-- 6. ROUND END
		currentPhase = "RoundEnd"
		currentPhaseDisplay = "Round Over"
		winnerText = phase2Winner
		statusMessage = phase2Winner or "Round Complete"
		for _, p in ipairs(Players:GetPlayers()) do
			CombatAPI.DisablePlayer(p)
		end
		waitCountdown(currentScenario.RoundEndDuration)
	end
end)
