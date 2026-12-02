--!strict
-- EventsConfig.luau
-- Pure Luau definitions for the 480s Global Server Event cycle and 4 MVP events.

export type EventDef = {
	Id: string,
	DisplayName: string,
	DurationSec: number,
	NaturalWeight: number,
	IncomeMult: number,
	LuckMult: number,
	MutationId: string?,
	BaseMutationChance: number,
	SpawnMutationChance: number,
	OpensSecretVaults: boolean,
	GuaranteesMythicCosmic: boolean,
	AtmospherePreset: string,
}

local EventsConfig = {
	CycleSeconds = 480,

	Order = table.freeze({
		"GoldenOverload",
		"RedBlackout",
		"RadioactiveLeak",
		"CosmicAnomaly",
	}),

	Events = table.freeze({
		GoldenOverload = table.freeze({
			Id = "GoldenOverload",
			DisplayName = "Sobrecarga Dourada",
			DurationSec = 90,
			NaturalWeight = 35,
			IncomeMult = 2.0,
			LuckMult = 1.25,
			MutationId = "Golden",
			BaseMutationChance = 0.08,
			SpawnMutationChance = 0.35,
			OpensSecretVaults = false,
			GuaranteesMythicCosmic = false,
			AtmospherePreset = "GoldenSunset",
		}),
		RedBlackout = table.freeze({
			Id = "RedBlackout",
			DisplayName = "Apagão Vermelho",
			DurationSec = 90,
			NaturalWeight = 30,
			IncomeMult = 1.0,
			LuckMult = 1.5,
			MutationId = nil,
			BaseMutationChance = 0,
			SpawnMutationChance = 0,
			OpensSecretVaults = true,
			GuaranteesMythicCosmic = false,
			AtmospherePreset = "DarkHorror",
		}),
		RadioactiveLeak = table.freeze({
			Id = "RadioactiveLeak",
			DisplayName = "Vazamento Radioativo",
			DurationSec = 90,
			NaturalWeight = 25,
			IncomeMult = 1.0,
			LuckMult = 1.25,
			MutationId = "Radioactive",
			BaseMutationChance = 0.10,
			SpawnMutationChance = 0.40,
			OpensSecretVaults = false,
			GuaranteesMythicCosmic = false,
			AtmospherePreset = "CyberpunkNeon",
		}),
		CosmicAnomaly = table.freeze({
			Id = "CosmicAnomaly",
			DisplayName = "Anomalia Cósmica",
			DurationSec = 60,
			NaturalWeight = 10,
			IncomeMult = 1.5,
			LuckMult = 2.0,
			MutationId = "Cosmic",
			BaseMutationChance = 0.06,
			SpawnMutationChance = 0.50,
			OpensSecretVaults = false,
			GuaranteesMythicCosmic = true,
			AtmospherePreset = "EnchantedFantasy",
		}),
	}) :: { [string]: EventDef },
}

return table.freeze(EventsConfig)
