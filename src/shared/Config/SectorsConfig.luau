--!strict
-- SectorsConfig.luau
-- Pure Luau definitions for all 5 containment sectors and RedBlackout secret vaults.

export type WeightedSpawn = {
	id: string,
	weight: number,
}

export type SectorDef = {
	Id: string,
	Index: number,
	DisplayName: string,
	UnlockCost: number,
	RequiredRebirths: number,
	MaxActiveSpawns: number,
	SpawnIntervalSec: number,
	SpawnTable: { WeightedSpawn },
}

local function makeSpawn(id: string, weight: number): WeightedSpawn
	return table.freeze({
		id = id,
		weight = weight,
	})
end

local function makeSector(
	id: string,
	index: number,
	displayName: string,
	unlockCost: number,
	requiredRebirths: number,
	maxActiveSpawns: number,
	spawnIntervalSec: number,
	spawnTable: { WeightedSpawn }
): SectorDef
	return table.freeze({
		Id = id,
		Index = index,
		DisplayName = displayName,
		UnlockCost = unlockCost,
		RequiredRebirths = requiredRebirths,
		MaxActiveSpawns = maxActiveSpawns,
		SpawnIntervalSec = spawnIntervalSec,
		SpawnTable = table.freeze(spawnTable),
	})
end

local LIST: { SectorDef } = table.freeze({
	makeSector("Sector1_SafeWing", 1, "Ala Segura", 0, 0, 6, 4, {
		makeSpawn("StaticCube", 35),
		makeSpawn("DuckyCube", 25),
		makeSpawn("AntennaBox", 18),
		makeSpawn("SlimeOrb", 14),
		makeSpawn("BlinkingPod", 8),
	}),
	makeSector("Sector2_LaserHall", 2, "Corredor de Lasers", 3_000, 0, 6, 5, {
		makeSpawn("SlimeOrb", 20),
		makeSpawn("BlinkingPod", 22),
		makeSpawn("DuckBioOrb", 24),
		makeSpawn("TickTotem", 20),
		makeSpawn("LaserRadar", 14),
	}),
	makeSector("Sector3_BioVault", 3, "Cofre Biológico", 25_000, 0, 5, 6, {
		makeSpawn("TickTotem", 18),
		makeSpawn("LaserRadar", 20),
		makeSpawn("CrystalMonolith", 24),
		makeSpawn("PrismThinker", 22),
		makeSpawn("OverclockBrain", 16),
	}),
	makeSector("Sector4_AbyssRift", 4, "Fenda Abissal", 150_000, 0, 5, 7, {
		makeSpawn("PrismThinker", 16),
		makeSpawn("OverclockBrain", 22),
		makeSpawn("RoyalDuckBrain", 26),
		makeSpawn("AbyssWatcher", 22),
		makeSpawn("SolarCyclops", 14),
	}),
	makeSector("Sector5_CosmicCore", 5, "Núcleo Cósmico", 1_200_000, 1, 5, 8, {
		makeSpawn("AbyssWatcher", 18),
		makeSpawn("SolarCyclops", 18),
		makeSpawn("RiftGazer", 24),
		makeSpawn("VoidHeart", 15),
		makeSpawn("CrimsonOverlord", 11),
		makeSpawn("GlitchEmperor", 8),
		makeSpawn("AstralRelic", 3),
		makeSpawn("NebulaSingularity", 2),
		makeSpawn("OmegaParadox", 1),
	}),
})

local byId: { [string]: SectorDef } = {}
for _, sector in LIST do
	byId[sector.Id] = sector
end

-- Secret Vaults open in Sectors 2-5 during RedBlackout with 3x Epic/Legendary pool focus.
local SECRET_VAULT_SPAWN_TABLE: { WeightedSpawn } = table.freeze({
	makeSpawn("PrismThinker", 18),
	makeSpawn("OverclockBrain", 21),
	makeSpawn("RoyalDuckBrain", 24),
	makeSpawn("AbyssWatcher", 18),
	makeSpawn("SolarCyclops", 12),
	makeSpawn("RiftGazer", 7),
})

local SectorsConfig = {
	List = LIST,
	ById = table.freeze(byId),
	SecretVaultSpawnTable = SECRET_VAULT_SPAWN_TABLE,
}

return table.freeze(SectorsConfig)
