--!strict
-- EconomyConfig.luau
-- Pure Luau economy parameters calibrated via scripts/balance.luau.

export type UpgradeDef = {
	Id: string,
	DisplayName: string,
	Description: string,
	BaseCost: number,
	CostGrowth: number,
	MaxLevel: number,
	EffectPerLevel: number,
}

export type RebirthConfig = {
	BaseRequirement: number,
	RequirementGrowth: number,
	MultiplierPerRebirth: number,
	PermanentSlotMilestones: { [number]: number },
}

export type OfflineConfig = {
	Efficiency: number,
	MaxHours: number,
}

local EconomyConfig = {
	CurrencyName = "Cash",

	Offline = table.freeze({
		Efficiency = 0.15,
		MaxHours = 5,
	}) :: OfflineConfig,

	Upgrades = table.freeze({
		Speed = table.freeze({
			Id = "Speed",
			DisplayName = "Velocidade",
			Description = "+2.5% velocidade de movimento por nível.",
			BaseCost = 75,
			CostGrowth = 1.14,
			MaxLevel = 25,
			EffectPerLevel = 0.025,
		}),
		Shield = table.freeze({
			Id = "Shield",
			DisplayName = "Escudo de Contenção",
			Description = "+1 golpe suportado antes do nocaute.",
			BaseCost = 120,
			CostGrowth = 1.16,
			MaxLevel = 20,
			EffectPerLevel = 1,
		}),
		Claw = table.freeze({
			Id = "Claw",
			DisplayName = "Garra de Contenção",
			Description = "Reduz lentidão de carga e tempo de captura em 3% por nível.",
			BaseCost = 90,
			CostGrowth = 1.15,
			MaxLevel = 25,
			EffectPerLevel = 0.03,
		}),
		CapsuleEfficiency = table.freeze({
			Id = "CapsuleEfficiency",
			DisplayName = "Eficiência das Cápsulas",
			Description = "+10% de renda global em todas as cápsulas ativas.",
			BaseCost = 100,
			CostGrowth = 1.15,
			MaxLevel = 40,
			EffectPerLevel = 0.10,
		}),
	}) :: { [string]: UpgradeDef },

	StarterSlots = 4,
	MaxCashSlots = 8,
	ReserveSoftCap = 20,

	CapsuleSlotPrices = table.freeze({
		[5] = 1_500,
		[6] = 4_500,
		[7] = 12_000,
		[8] = 30_000,
		[9] = 75_000,
		[10] = 180_000,
		[11] = 420_000,
		[12] = 900_000,
	}) :: { [number]: number },

	Rebirth = table.freeze({
		BaseRequirement = 500_000,
		RequirementGrowth = 1.72,
		MultiplierPerRebirth = 0.5,
		PermanentSlotMilestones = table.freeze({
			[1] = 1,
			[3] = 1,
		}),
	}) :: RebirthConfig,

	SellValueMultiplierSeconds = 45,
}

return table.freeze(EconomyConfig)
