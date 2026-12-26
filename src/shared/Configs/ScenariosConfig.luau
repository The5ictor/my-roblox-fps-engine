--!strict
--[[
	ScenariosConfig.luau
	Multi-scenario theater configuration.
	Includes Scenario 01: "Emboscada" (SP) with Phase 1 Ambush & Phase 2 ROTA Reinforcement.
]]

local FactionsConfig = require(script.Parent.FactionsConfig)

export type ReinforcementRule = {
	TriggerPhase: string,
	EligibleFaction: FactionsConfig.FactionId,
	RespawnRole: FactionsConfig.RoleId,
	FallbackLoadout: FactionsConfig.Loadout,
	Description: string,
}

export type ScenarioConfig = {
	Id: string,
	DisplayName: string,
	Theater: string,
	Description: string,
	IntermissionDuration: number,
	IntroCutsceneDuration: number,
	ReinforcementCutsceneDuration: number,
	RoundEndDuration: number,
	Phase1Name: string,
	Phase1Duration: number,
	Phase2Name: string,
	Phase2Duration: number,
	DevPhase1Duration: number,
	DevPhase2Duration: number,
	DevIntermissionDuration: number,
	ReinforcementRule: ReinforcementRule,
}

local ScenariosConfig = {}

-- Set true for fast solo testing in Roblox Studio (30s / 20s phases).
-- Set false for full tactical match timers (300s / 120s).
ScenariosConfig.DevFastTimers = true

ScenariosConfig.DefaultScenarioId = "Emboscada"

ScenariosConfig.Scenarios = {
	Emboscada = {
		Id = "Emboscada",
		DisplayName = "Emboscada",
		Theater = "SP",
		Description = "PMESP patrol is ambushed by CAC insurgents. Hold the perimeter until ROTA reinforcements arrive.",
		IntermissionDuration = 12,
		IntroCutsceneDuration = 3,
		ReinforcementCutsceneDuration = 3,
		RoundEndDuration = 8,
		Phase1Name = "Phase 1: Ambush",
		Phase1Duration = 300, -- 5 minutes
		Phase2Name = "Phase 2: ROTA Counter-Attack",
		Phase2Duration = 120, -- 2 minutes
		DevPhase1Duration = 30,
		DevPhase2Duration = 20,
		DevIntermissionDuration = 8,
		ReinforcementRule = {
			TriggerPhase = "Phase2_CounterAttack",
			EligibleFaction = "FS",
			RespawnRole = "FS_Special",
			FallbackLoadout = {
				Primary = "FHStainL",
				Secondary = "B22Gen5",
			},
			Description = "Eliminated FS operators respawn at Phase 2 as ROTA (FS_Special) with their Special Forces loadout.",
		},
	},
} :: { [string]: ScenarioConfig }

function ScenariosConfig.GetScenario(scenarioId: string?): ScenarioConfig
	local id = scenarioId or ScenariosConfig.DefaultScenarioId
	return ScenariosConfig.Scenarios[id] or ScenariosConfig.Scenarios[ScenariosConfig.DefaultScenarioId]
end

function ScenariosConfig.GetDurations(scenario: ScenarioConfig): (number, number, number)
	if ScenariosConfig.DevFastTimers then
		return scenario.DevIntermissionDuration, scenario.DevPhase1Duration, scenario.DevPhase2Duration
	end
	return scenario.IntermissionDuration, scenario.Phase1Duration, scenario.Phase2Duration
end

return ScenariosConfig
