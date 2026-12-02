--!strict
-- MonetizationConfig.luau
-- Pure Luau definitions for DevProducts, Gamepasses, PolicyService flags, and gameplay timers.

export type DevProductDef = {
	Key: string,
	DisplayName: string,
	Robux: number,
	ProductId: number,
	isPaidRandom: boolean,
	DurationSec: number?,
	LuckMult: number?,
	ExclusiveSeconds: number?,
	MinRarity: string?,
	CandidateEvents: { string }?,
	EventId: string?,
	MinutesOfIncome: number?,
	MinCash: number?,
}

export type GamepassDef = {
	Key: string,
	DisplayName: string,
	Robux: number,
	PassId: number,
	isPaidRandom: boolean,
	SpeedMult: number?,
	BonusSlots: number?,
	LuckBonus: number?,
	IncomeMult: number?,
	IncomeBonus: number?,
	InstantBaseTp: boolean?,
}

local MonetizationConfig = {
	AllowStudioMockPurchases = true,

	Timers = table.freeze({
		KnockoutSec = 6,
		WorldDropSec = 25,
		FreeBaseTpChannelSec = 3,
		VipCombatTagSec = 5,
		TradeLockSec = 5,
		ReviveInvulnSec = 3,
	}),

	DevProducts = table.freeze({
		ReviveWithLoot = table.freeze({
			Key = "ReviveWithLoot",
			DisplayName = "Reviver com Loot",
			Robux = 39,
			ProductId = 0,
			isPaidRandom = false,
		}),
		Luck2x15m = table.freeze({
			Key = "Luck2x15m",
			DisplayName = "Sorte 2x (15 min)",
			Robux = 49,
			ProductId = 0,
			isPaidRandom = true,
			DurationSec = 900,
			LuckMult = 2.0,
		}),
		ForcedRareSpawn = table.freeze({
			Key = "ForcedRareSpawn",
			DisplayName = "Forçar Spawn Raro",
			Robux = 99,
			ProductId = 0,
			isPaidRandom = true,
			ExclusiveSeconds = 20,
			MinRarity = "Rare",
		}),
		TriggerGoldenOrBlackout = table.freeze({
			Key = "TriggerGoldenOrBlackout",
			DisplayName = "Sobrecarga Dourada / Apagão",
			Robux = 79,
			ProductId = 0,
			isPaidRandom = true,
			CandidateEvents = table.freeze({ "GoldenOverload", "RedBlackout" }),
		}),
		TriggerCosmicEvent = table.freeze({
			Key = "TriggerCosmicEvent",
			DisplayName = "Ativar Anomalia Cósmica",
			Robux = 149,
			ProductId = 0,
			isPaidRandom = true,
			EventId = "CosmicAnomaly",
		}),
		CashPackSmall = table.freeze({
			Key = "CashPackSmall",
			DisplayName = "Pacote de Dinheiro P",
			Robux = 49,
			ProductId = 0,
			isPaidRandom = false,
			MinutesOfIncome = 15,
			MinCash = 500,
		}),
		CashPackMed = table.freeze({
			Key = "CashPackMed",
			DisplayName = "Pacote de Dinheiro M",
			Robux = 129,
			ProductId = 0,
			isPaidRandom = false,
			MinutesOfIncome = 45,
			MinCash = 2_500,
		}),
		CashPackLarge = table.freeze({
			Key = "CashPackLarge",
			DisplayName = "Pacote de Dinheiro G",
			Robux = 299,
			ProductId = 0,
			isPaidRandom = false,
			MinutesOfIncome = 120,
			MinCash = 10_000,
		}),
	}) :: { [string]: DevProductDef },

	Gamepasses = table.freeze({
		AutoCollect = table.freeze({
			Key = "AutoCollect",
			DisplayName = "Auto-Coleta",
			Robux = 149,
			PassId = 0,
			isPaidRandom = false,
		}),
		EscapeBoots = table.freeze({
			Key = "EscapeBoots",
			DisplayName = "Botas de Fuga",
			Robux = 199,
			PassId = 0,
			isPaidRandom = false,
			SpeedMult = 1.25,
		}),
		VaultExpansion = table.freeze({
			Key = "VaultExpansion",
			DisplayName = "Expansão de Cofre (+4)",
			Robux = 249,
			PassId = 0,
			isPaidRandom = false,
			BonusSlots = 4,
		}),
		PermanentLuck = table.freeze({
			Key = "PermanentLuck",
			DisplayName = "Sorte Permanente (+50%)",
			Robux = 299,
			PassId = 0,
			isPaidRandom = true,
			LuckBonus = 0.5,
		}),
		DoubleIncome = table.freeze({
			Key = "DoubleIncome",
			DisplayName = "Renda 2x Permanente",
			Robux = 399,
			PassId = 0,
			isPaidRandom = false,
			IncomeMult = 2.0,
		}),
		VIP = table.freeze({
			Key = "VIP",
			DisplayName = "Passe VIP",
			Robux = 499,
			PassId = 0,
			isPaidRandom = false,
			IncomeBonus = 0.20,
			InstantBaseTp = true,
		}),
	}) :: { [string]: GamepassDef },
}

return table.freeze(MonetizationConfig)
