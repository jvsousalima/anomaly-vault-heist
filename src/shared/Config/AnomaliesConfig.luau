--!strict
-- AnomaliesConfig.luau
-- Pure Luau catalog of rarities, mutations, Blender kit keys, and 21 anomalies.

export type MutationDef = {
	Id: string,
	DisplayName: string,
	Mult: number,
	Rank: number,
	Color: { number },
}

export type AnomalyDef = {
	Id: string,
	DisplayName: string,
	Rarity: string,
	BaseIncomePerSec: number,
	CarrySlowdown: number,
	BaseMeshKey: string,
	Accessories: { string },
	PrimaryRGB: { number },
	AccentRGB: { number },
	SectorMin: number,
}

local RARITIES = table.freeze({
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Cosmic",
})

local RARITY_ORDER: { [string]: number } = table.freeze({
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
	Cosmic = 7,
})

local CARRY_SLOWDOWN_BY_RARITY: { [string]: number } = table.freeze({
	Common = 0,
	Uncommon = 0.02,
	Rare = 0.05,
	Epic = 0.08,
	Legendary = 0.12,
	Mythic = 0.15,
	Cosmic = 0.15,
})

local MUTATIONS: { [string]: MutationDef } = table.freeze({
	Radioactive = table.freeze({
		Id = "Radioactive",
		DisplayName = "Radioativa",
		Mult = 1.75,
		Rank = 1,
		Color = table.freeze({ 90, 255, 110 }),
	}),
	Golden = table.freeze({
		Id = "Golden",
		DisplayName = "Dourada",
		Mult = 2.0,
		Rank = 2,
		Color = table.freeze({ 255, 210, 50 }),
	}),
	Cosmic = table.freeze({
		Id = "Cosmic",
		DisplayName = "Cósmica",
		Mult = 3.5,
		Rank = 3,
		Color = table.freeze({ 175, 90, 255 }),
	}),
})

local BASE_MESH_KEYS = table.freeze({
	"WhisperCube",
	"BioOrb",
	"ChronoTotem",
	"PrismBrain",
	"AbyssEye",
	"VoidCore",
	"CosmicCrownRelic",
})

local ACCESSORY_KEYS = table.freeze({
	"GlowingEyes",
	"CrystalSpikes",
	"OrbitalRings",
	"MiniCrown",
	"CyberAntenna",
	"VoidTentacles",
	"HazardHalo",
	"RubberDuckCrest",
})

local function makeAnomaly(
	id: string,
	displayName: string,
	rarity: string,
	baseIncomePerSec: number,
	baseMeshKey: string,
	accessories: { string },
	primaryRGB: { number },
	accentRGB: { number },
	sectorMin: number
): AnomalyDef
	return table.freeze({
		Id = id,
		DisplayName = displayName,
		Rarity = rarity,
		BaseIncomePerSec = baseIncomePerSec,
		CarrySlowdown = CARRY_SLOWDOWN_BY_RARITY[rarity],
		BaseMeshKey = baseMeshKey,
		Accessories = table.freeze(accessories),
		PrimaryRGB = table.freeze(primaryRGB),
		AccentRGB = table.freeze(accentRGB),
		SectorMin = sectorMin,
	})
end

local LIST: { AnomalyDef } = table.freeze({
	-- Common (3)
	makeAnomaly("StaticCube", "Cubo Sussurrante", "Common", 6, "WhisperCube", { "GlowingEyes" }, { 185, 192, 205 }, { 115, 220, 255 }, 1),
	makeAnomaly("DuckyCube", "Cubo Quack-404", "Common", 8, "WhisperCube", { "RubberDuckCrest", "GlowingEyes" }, { 235, 225, 150 }, { 255, 165, 45 }, 1),
	makeAnomaly("AntennaBox", "Caixa de Sinal Perdido", "Common", 10, "WhisperCube", { "CyberAntenna", "GlowingEyes" }, { 150, 165, 185 }, { 120, 255, 175 }, 1),

	-- Uncommon (3)
	makeAnomaly("SlimeOrb", "Orbe Gelatinosa", "Uncommon", 16, "BioOrb", { "GlowingEyes", "CrystalSpikes" }, { 85, 225, 120 }, { 180, 255, 145 }, 1),
	makeAnomaly("BlinkingPod", "Cápsula Pisca-Pisca", "Uncommon", 20, "BioOrb", { "CyberAntenna", "HazardHalo" }, { 70, 205, 175 }, { 255, 235, 90 }, 1),
	makeAnomaly("DuckBioOrb", "Gosma Pato-Mutante", "Uncommon", 24, "BioOrb", { "RubberDuckCrest", "OrbitalRings" }, { 105, 240, 155 }, { 255, 195, 55 }, 2),

	-- Rare (3)
	makeAnomaly("TickTotem", "Totem do Tic-Tac", "Rare", 42, "ChronoTotem", { "OrbitalRings", "GlowingEyes" }, { 65, 155, 245 }, { 165, 235, 255 }, 2),
	makeAnomaly("LaserRadar", "Totem Anti-Laser", "Rare", 54, "ChronoTotem", { "CyberAntenna", "HazardHalo" }, { 45, 125, 230 }, { 255, 85, 110 }, 2),
	makeAnomaly("CrystalMonolith", "Monólito Congelado", "Rare", 68, "ChronoTotem", { "CrystalSpikes", "MiniCrown" }, { 95, 195, 255 }, { 220, 248, 255 }, 3),

	-- Epic (3)
	makeAnomaly("PrismThinker", "Cérebro Prisma", "Epic", 120, "PrismBrain", { "OrbitalRings", "CrystalSpikes" }, { 165, 70, 245 }, { 245, 145, 255 }, 3),
	makeAnomaly("OverclockBrain", "Cérebro 999 IQ", "Epic", 160, "PrismBrain", { "CyberAntenna", "GlowingEyes", "HazardHalo" }, { 135, 55, 235 }, { 80, 255, 240 }, 3),
	makeAnomaly("RoyalDuckBrain", "Pato Telepata", "Epic", 210, "PrismBrain", { "RubberDuckCrest", "MiniCrown", "OrbitalRings" }, { 190, 85, 255 }, { 255, 215, 70 }, 4),

	-- Legendary (3)
	makeAnomaly("AbyssWatcher", "Olho do Abismo", "Legendary", 360, "AbyssEye", { "VoidTentacles", "HazardHalo" }, { 255, 165, 35 }, { 255, 75, 45 }, 4),
	makeAnomaly("SolarCyclops", "Ciclope Dourado", "Legendary", 460, "AbyssEye", { "MiniCrown", "OrbitalRings" }, { 255, 200, 50 }, { 255, 245, 175 }, 4),
	makeAnomaly("RiftGazer", "Vigília Dimensional", "Legendary", 580, "AbyssEye", { "CrystalSpikes", "VoidTentacles", "GlowingEyes" }, { 245, 130, 25 }, { 185, 95, 255 }, 5),

	-- Mythic (3)
	makeAnomaly("VoidHeart", "Núcleo do Vazio", "Mythic", 1_000, "VoidCore", { "VoidTentacles", "OrbitalRings", "GlowingEyes" }, { 240, 40, 85 }, { 255, 140, 175 }, 5),
	makeAnomaly("CrimsonOverlord", "Soberano Carmesim", "Mythic", 1_350, "VoidCore", { "MiniCrown", "CrystalSpikes", "HazardHalo" }, { 210, 20, 65 }, { 255, 215, 80 }, 5),
	makeAnomaly("GlitchEmperor", "Imperador Glitch", "Mythic", 1_750, "VoidCore", { "CyberAntenna", "VoidTentacles", "OrbitalRings" }, { 255, 55, 120 }, { 75, 255, 230 }, 5),

	-- Cosmic (3)
	makeAnomaly("AstralRelic", "Coroa Astral", "Cosmic", 3_200, "CosmicCrownRelic", { "MiniCrown", "OrbitalRings", "CrystalSpikes" }, { 105, 70, 245 }, { 195, 245, 255 }, 5),
	makeAnomaly("NebulaSingularity", "Singularidade Pato-Deus", "Cosmic", 4_500, "CosmicCrownRelic", { "RubberDuckCrest", "OrbitalRings", "HazardHalo" }, { 145, 65, 255 }, { 255, 225, 80 }, 5),
	makeAnomaly("OmegaParadox", "Paradoxo Ômega", "Cosmic", 6_500, "CosmicCrownRelic", { "MiniCrown", "VoidTentacles", "OrbitalRings", "GlowingEyes" }, { 75, 45, 210 }, { 255, 105, 235 }, 5),
})

local byId: { [string]: AnomalyDef } = {}
for _, def in LIST do
	byId[def.Id] = def
end

local AnomaliesConfig = {
	Rarities = RARITIES,
	RarityOrder = RARITY_ORDER,
	CarrySlowdownByRarity = CARRY_SLOWDOWN_BY_RARITY,
	Mutations = MUTATIONS,
	BaseMeshKeys = BASE_MESH_KEYS,
	AccessoryKeys = ACCESSORY_KEYS,
	List = LIST,
	ById = table.freeze(byId),
}

return table.freeze(AnomaliesConfig)
