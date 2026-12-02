--!strict
-- Validation suite for all 5 pure-Luau Config modules under Lune.
-- Run: lune run tests/test_configs.luau
-- Exits 0 when every test passes, 1 otherwise.

local process = require("@lune/process")

local EconomyMath = require("../src/shared/EconomyMath")
local EconomyConfig = require("../src/shared/Config/EconomyConfig")
local AnomaliesConfig = require("../src/shared/Config/AnomaliesConfig")
local SectorsConfig = require("../src/shared/Config/SectorsConfig")
local EventsConfig = require("../src/shared/Config/EventsConfig")
local MonetizationConfig = require("../src/shared/Config/MonetizationConfig")

local passed, failed = 0, 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(`FAIL  {name}\n      {err}`)
	end
end

local function eq(actual: any, expected: any, label: string?)
	if actual ~= expected then
		error(`{label or "value"}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

local function near(actual: number, expected: number, tolerance: number, label: string)
	if math.abs(actual - expected) > tolerance then
		error(`{label}: expected ~{expected}, got {actual}`, 2)
	end
end

local function checkRgbTable(rgb: any, label: string)
	assert(type(rgb) == "table", `{label} must be a table`)
	eq(#rgb, 3, `{label} length`)
	for i = 1, 3 do
		local c = rgb[i]
		assert(type(c) == "number" and c >= 0 and c <= 255 and c % 1 == 0, `{label}[{i}] must be integer 0..255`)
	end
end

-- 1. EconomyConfig tests
test("EconomyConfig core currency, offline cap, slots, and sell multiplier", function()
	eq(EconomyConfig.CurrencyName, "Cash", "CurrencyName")
	eq(EconomyConfig.Offline.Efficiency, 0.15, "Offline.Efficiency")
	eq(EconomyConfig.Offline.MaxHours, 5, "Offline.MaxHours")
	eq(EconomyConfig.StarterSlots, 4, "StarterSlots")
	eq(EconomyConfig.MaxCashSlots, 8, "MaxCashSlots")
	eq(EconomyConfig.ReserveSoftCap, 20, "ReserveSoftCap")
	eq(EconomyConfig.SellValueMultiplierSeconds, 45, "SellValueMultiplierSeconds")
end)

test("EconomyConfig defines exactly 4 global upgrades with CostGrowth in [1.12, 1.18]", function()
	local expectedIds = { "Speed", "Shield", "Claw", "CapsuleEfficiency" }
	local count = 0
	for _ in EconomyConfig.Upgrades do
		count += 1
	end
	eq(count, 4, "upgrade count")

	for _, id in expectedIds do
		local up = EconomyConfig.Upgrades[id]
		assert(up ~= nil, `missing upgrade {id}`)
		assert(up.BaseCost >= 1, `{id}.BaseCost >= 1`)
		assert(up.CostGrowth >= 1.12 and up.CostGrowth <= 1.18, `{id}.CostGrowth in [1.12, 1.18]`)
		assert(up.MaxLevel >= 1, `{id}.MaxLevel >= 1`)
		assert(up.EffectPerLevel > 0, `{id}.EffectPerLevel > 0`)
	end
end)

test("EconomyConfig CapsuleSlotPrices covers slots 5..12 strictly increasing", function()
	local prev = 0
	local count = 0
	for _ in EconomyConfig.CapsuleSlotPrices do
		count += 1
	end
	eq(count, 8, "slot price count")
	for slot = 5, 12 do
		local price = EconomyConfig.CapsuleSlotPrices[slot]
		assert(type(price) == "number" and price > prev, `slot {slot} price strictly increasing`)
		prev = price
	end
end)

test("EconomyConfig Rebirth configuration and milestones", function()
	local rb = EconomyConfig.Rebirth
	assert(rb.BaseRequirement > 0, "BaseRequirement > 0")
	assert(rb.RequirementGrowth >= 1, "RequirementGrowth >= 1")
	eq(rb.MultiplierPerRebirth, 0.5, "MultiplierPerRebirth")
	eq(rb.PermanentSlotMilestones[1], 1, "milestone 1")
	eq(rb.PermanentSlotMilestones[3], 1, "milestone 3")
end)

-- 2. AnomaliesConfig tests
test("AnomaliesConfig rarities, slowdown map, and 3 mutations", function()
	local expectedRarities = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Cosmic" }
	eq(#AnomaliesConfig.Rarities, 7, "7 rarities")
	for i, r in expectedRarities do
		eq(AnomaliesConfig.Rarities[i], r, `rarity[{i}]`)
		eq(AnomaliesConfig.RarityOrder[r], i, `RarityOrder[{r}]`)
	end

	eq(AnomaliesConfig.CarrySlowdownByRarity.Common, 0, "Common slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Uncommon, 0.02, "Uncommon slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Rare, 0.05, "Rare slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Epic, 0.08, "Epic slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Legendary, 0.12, "Legendary slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Mythic, 0.15, "Mythic slowdown")
	eq(AnomaliesConfig.CarrySlowdownByRarity.Cosmic, 0.15, "Cosmic slowdown")

	local mutCount = 0
	for _ in AnomaliesConfig.Mutations do
		mutCount += 1
	end
	eq(mutCount, 3, "mutation count")

	local r = AnomaliesConfig.Mutations.Radioactive
	local g = AnomaliesConfig.Mutations.Golden
	local c = AnomaliesConfig.Mutations.Cosmic
	eq(r.Id, "Radioactive", "Radioactive Id")
	eq(r.DisplayName, "Radioativa", "Radioactive DisplayName")
	eq(r.Mult, 1.75, "Radioactive Mult")
	eq(r.Rank, 1, "Radioactive Rank")
	checkRgbTable(r.Color, "Radioactive.Color")

	eq(g.Id, "Golden", "Golden Id")
	eq(g.DisplayName, "Dourada", "Golden DisplayName")
	eq(g.Mult, 2.0, "Golden Mult")
	eq(g.Rank, 2, "Golden Rank")
	checkRgbTable(g.Color, "Golden.Color")

	eq(c.Id, "Cosmic", "Cosmic Id")
	eq(c.DisplayName, "Cósmica", "Cosmic DisplayName")
	eq(c.Mult, 3.5, "Cosmic Mult")
	eq(c.Rank, 3, "Cosmic Rank")
	checkRgbTable(c.Color, "Cosmic.Color")

	assert(r.Rank < g.Rank and g.Rank < c.Rank, "mutation ranks strictly increasing")
	assert(r.Mult < g.Mult and g.Mult < c.Mult, "mutation mults strictly increasing")
end)

test("AnomaliesConfig defines exactly 21 anomalies (3 per rarity) with valid Blender keys", function()
	local validMeshes: { [string]: boolean } = {}
	for _, k in AnomaliesConfig.BaseMeshKeys do
		validMeshes[k] = true
	end
	eq(#AnomaliesConfig.BaseMeshKeys, 7, "7 base mesh keys")

	local validAccs: { [string]: boolean } = {}
	for _, k in AnomaliesConfig.AccessoryKeys do
		validAccs[k] = true
	end
	eq(#AnomaliesConfig.AccessoryKeys, 8, "8 accessory keys")

	eq(#AnomaliesConfig.List, 21, "21 anomalies in List")
	local byRarity: { [string]: number } = {}
	for _, def in AnomaliesConfig.List do
		assert(type(def.Id) == "string" and #def.Id > 0, "valid Id")
		assert(type(def.DisplayName) == "string" and #def.DisplayName > 0, "valid DisplayName")
		eq(AnomaliesConfig.ById[def.Id], def, `ById[{def.Id}] matches List`)
		assert(AnomaliesConfig.RarityOrder[def.Rarity] ~= nil, `{def.Id} valid Rarity`)
		assert(def.BaseIncomePerSec > 0, `{def.Id} positive BaseIncomePerSec`)
		eq(def.CarrySlowdown, AnomaliesConfig.CarrySlowdownByRarity[def.Rarity], `{def.Id} CarrySlowdown`)
		assert(validMeshes[def.BaseMeshKey], `{def.Id} valid BaseMeshKey {def.BaseMeshKey}`)
		assert(#def.Accessories >= 1, `{def.Id} has at least 1 accessory`)
		for _, acc in def.Accessories do
			assert(validAccs[acc], `{def.Id} valid accessory {acc}`)
		end
		checkRgbTable(def.PrimaryRGB, `{def.Id}.PrimaryRGB`)
		checkRgbTable(def.AccentRGB, `{def.Id}.AccentRGB`)
		assert(def.SectorMin >= 1 and def.SectorMin <= 5, `{def.Id}.SectorMin in 1..5`)
		byRarity[def.Rarity] = (byRarity[def.Rarity] or 0) + 1
	end

	for _, r in AnomaliesConfig.Rarities do
		eq(byRarity[r], 3, `count for rarity {r}`)
	end

	local usedMeshes: { [string]: boolean } = {}
	local usedAccs: { [string]: boolean } = {}
	local maxIncomeByTier: { [number]: number } = {}
	local minIncomeByTier: { [number]: number } = {}
	for _, def in AnomaliesConfig.List do
		usedMeshes[def.BaseMeshKey] = true
		for _, acc in def.Accessories do
			usedAccs[acc] = true
		end
		local tier = AnomaliesConfig.RarityOrder[def.Rarity]
		maxIncomeByTier[tier] = math.max(maxIncomeByTier[tier] or 0, def.BaseIncomePerSec)
		minIncomeByTier[tier] = math.min(minIncomeByTier[tier] or math.huge, def.BaseIncomePerSec)
	end
	for _, k in AnomaliesConfig.BaseMeshKeys do
		assert(usedMeshes[k], `BaseMeshKey {k} used by at least one anomaly`)
	end
	for _, k in AnomaliesConfig.AccessoryKeys do
		assert(usedAccs[k], `AccessoryKey {k} used by at least one anomaly`)
	end
	for tier = 1, 6 do
		assert(minIncomeByTier[tier + 1] > maxIncomeByTier[tier], `tier {tier + 1} min income > tier {tier} max income`)
	end
end)

-- 3. SectorsConfig tests
test("SectorsConfig defines 5 sectors with valid weighted spawn tables summing to 100%", function()
	eq(#SectorsConfig.List, 5, "5 sectors")
	local expectedIds = {
		"Sector1_SafeWing",
		"Sector2_LaserHall",
		"Sector3_BioVault",
		"Sector4_AbyssRift",
		"Sector5_CosmicCore",
	}

	local prevCost = -1
	for i, expectedId in expectedIds do
		local sector = SectorsConfig.List[i]
		eq(sector.Id, expectedId, `sector[{i}].Id`)
		eq(sector.Index, i, `sector[{i}].Index`)
		eq(SectorsConfig.ById[expectedId], sector, `ById[{expectedId}]`)
		assert(sector.UnlockCost > prevCost, `{expectedId} UnlockCost strictly increasing`)
		prevCost = sector.UnlockCost
		assert(sector.MaxActiveSpawns >= 1, `{expectedId} MaxActiveSpawns`)
		assert(sector.SpawnIntervalSec > 0, `{expectedId} SpawnIntervalSec`)

		local odds = EconomyMath.oddsPercent(sector.SpawnTable)
		local total = 0
		for _, entry in sector.SpawnTable do
			assert(AnomaliesConfig.ById[entry.id] ~= nil, `{expectedId} references valid anomaly {entry.id}`)
			total += odds[entry.id]
		end
		near(total, 100, 1e-4, `{expectedId} odds sum`)
	end

	eq(SectorsConfig.List[1].UnlockCost, 0, "Sector 1 free")
	eq(SectorsConfig.List[1].RequiredRebirths, 0, "Sector 1 rebirths 0")
	eq(SectorsConfig.List[2].RequiredRebirths, 0, "Sector 2 rebirths 0")
	eq(SectorsConfig.List[3].RequiredRebirths, 0, "Sector 3 rebirths 0")
	eq(SectorsConfig.List[4].RequiredRebirths, 0, "Sector 4 rebirths 0")
	eq(SectorsConfig.List[5].RequiredRebirths, 1, "Sector 5 requires Rebirth 1")
end)

test("SectorsConfig SecretVaultSpawnTable sums to 100% with valid Epic/Legendary anomalies", function()
	local odds = EconomyMath.oddsPercent(SectorsConfig.SecretVaultSpawnTable)
	local total = 0
	local hasEpicOrLegendary = false
	for _, entry in SectorsConfig.SecretVaultSpawnTable do
		local def = AnomaliesConfig.ById[entry.id]
		assert(def ~= nil, `SecretVault valid anomaly {entry.id}`)
		if def.Rarity == "Epic" or def.Rarity == "Legendary" then
			hasEpicOrLegendary = true
		end
		total += odds[entry.id]
	end
	assert(hasEpicOrLegendary, "SecretVault contains Epic/Legendary")
	near(total, 100, 1e-4, "SecretVault odds sum")
end)

-- 4. EventsConfig tests
test("EventsConfig cycle is 480s with 4 matching events", function()
	eq(EventsConfig.CycleSeconds, 480, "CycleSeconds")
	eq(#EventsConfig.Order, 4, "4 events in Order")
	local eventCount = 0
	for _ in EventsConfig.Events do
		eventCount += 1
	end
	eq(eventCount, 4, "4 events in Events map")

	local validPresets: { [string]: boolean } = {
		TactileToy = true,
		CyberpunkNeon = true,
		EnchantedFantasy = true,
		GoldenSunset = true,
		DarkHorror = true,
		CleanStudio = true,
	}

	for _, eventId in EventsConfig.Order do
		local ev = EventsConfig.Events[eventId]
		assert(ev ~= nil, `missing event {eventId}`)
		eq(ev.Id, eventId, `{eventId}.Id`)
		assert(ev.DurationSec > 0, `{eventId}.DurationSec > 0`)
		assert(ev.NaturalWeight > 0, `{eventId}.NaturalWeight > 0`)
		assert(validPresets[ev.AtmospherePreset], `{eventId}.AtmospherePreset valid`)
		if ev.MutationId ~= nil then
			assert(AnomaliesConfig.Mutations[ev.MutationId] ~= nil, `{eventId}.MutationId exists`)
		end
	end

	local g = EventsConfig.Events.GoldenOverload
	eq(g.DurationSec, 90, "GoldenOverload DurationSec")
	eq(g.IncomeMult, 2.0, "GoldenOverload IncomeMult")
	eq(g.MutationId, "Golden", "GoldenOverload MutationId")
	eq(g.BaseMutationChance, 0.08, "GoldenOverload BaseMutationChance")
	eq(g.SpawnMutationChance, 0.35, "GoldenOverload SpawnMutationChance")
	eq(g.OpensSecretVaults, false, "GoldenOverload OpensSecretVaults")
	eq(g.GuaranteesMythicCosmic, false, "GoldenOverload GuaranteesMythicCosmic")

	local rb = EventsConfig.Events.RedBlackout
	eq(rb.DurationSec, 90, "RedBlackout DurationSec")
	eq(rb.IncomeMult, 1.0, "RedBlackout IncomeMult")
	eq(rb.OpensSecretVaults, true, "RedBlackout OpensSecretVaults")
	eq(rb.MutationId, nil, "RedBlackout MutationId nil")

	local rl = EventsConfig.Events.RadioactiveLeak
	eq(rl.DurationSec, 90, "RadioactiveLeak DurationSec")
	eq(rl.IncomeMult, 1.0, "RadioactiveLeak IncomeMult")
	eq(rl.MutationId, "Radioactive", "RadioactiveLeak MutationId")
	eq(rl.BaseMutationChance, 0.10, "RadioactiveLeak BaseMutationChance")
	eq(rl.SpawnMutationChance, 0.40, "RadioactiveLeak SpawnMutationChance")

	local ca = EventsConfig.Events.CosmicAnomaly
	eq(ca.DurationSec, 60, "CosmicAnomaly DurationSec")
	eq(ca.IncomeMult, 1.5, "CosmicAnomaly IncomeMult")
	eq(ca.MutationId, "Cosmic", "CosmicAnomaly MutationId")
	eq(ca.BaseMutationChance, 0.06, "CosmicAnomaly BaseMutationChance")
	eq(ca.SpawnMutationChance, 0.50, "CosmicAnomaly SpawnMutationChance")
	eq(ca.GuaranteesMythicCosmic, true, "CosmicAnomaly GuaranteesMythicCosmic")
end)

-- 5. MonetizationConfig tests
test("MonetizationConfig mock flag, exact timers, 8 DevProducts, and 6 Gamepasses", function()
	eq(MonetizationConfig.AllowStudioMockPurchases, true, "AllowStudioMockPurchases")

	local t = MonetizationConfig.Timers
	eq(t.KnockoutSec, 6, "KnockoutSec")
	eq(t.WorldDropSec, 25, "WorldDropSec")
	eq(t.FreeBaseTpChannelSec, 3, "FreeBaseTpChannelSec")
	eq(t.VipCombatTagSec, 5, "VipCombatTagSec")
	eq(t.TradeLockSec, 5, "TradeLockSec")
	eq(t.ReviveInvulnSec, 3, "ReviveInvulnSec")

	local expectedProducts = {
		ReviveWithLoot = { Robux = 39, isPaidRandom = false },
		Luck2x15m = { Robux = 49, isPaidRandom = true },
		ForcedRareSpawn = { Robux = 99, isPaidRandom = true },
		TriggerGoldenOrBlackout = { Robux = 79, isPaidRandom = true },
		TriggerCosmicEvent = { Robux = 149, isPaidRandom = true },
		CashPackSmall = { Robux = 49, isPaidRandom = false },
		CashPackMed = { Robux = 129, isPaidRandom = false },
		CashPackLarge = { Robux = 299, isPaidRandom = false },
	}
	local devCount = 0
	for _ in MonetizationConfig.DevProducts do
		devCount += 1
	end
	eq(devCount, 8, "8 DevProducts")
	for key, exp in expectedProducts do
		local prod = MonetizationConfig.DevProducts[key]
		assert(prod ~= nil, `missing DevProduct {key}`)
		eq(prod.Robux, exp.Robux, `{key}.Robux`)
		eq(prod.isPaidRandom, exp.isPaidRandom, `{key}.isPaidRandom`)
		eq(prod.ProductId, 0, `{key}.ProductId placeholder`)
	end
	eq(MonetizationConfig.DevProducts.ForcedRareSpawn.ExclusiveSeconds, 20, "ForcedRareSpawn ExclusiveSeconds")
	eq(MonetizationConfig.DevProducts.CashPackSmall.MinutesOfIncome, 15, "CashPackSmall MinutesOfIncome")
	eq(MonetizationConfig.DevProducts.CashPackSmall.MinCash, 500, "CashPackSmall MinCash")
	eq(MonetizationConfig.DevProducts.CashPackMed.MinutesOfIncome, 45, "CashPackMed MinutesOfIncome")
	eq(MonetizationConfig.DevProducts.CashPackMed.MinCash, 2500, "CashPackMed MinCash")
	eq(MonetizationConfig.DevProducts.CashPackLarge.MinutesOfIncome, 120, "CashPackLarge MinutesOfIncome")
	eq(MonetizationConfig.DevProducts.CashPackLarge.MinCash, 10000, "CashPackLarge MinCash")

	local expectedPasses = {
		AutoCollect = { Robux = 149, isPaidRandom = false },
		EscapeBoots = { Robux = 199, isPaidRandom = false },
		VaultExpansion = { Robux = 249, isPaidRandom = false },
		PermanentLuck = { Robux = 299, isPaidRandom = true },
		DoubleIncome = { Robux = 399, isPaidRandom = false },
		VIP = { Robux = 499, isPaidRandom = false },
	}
	local passCount = 0
	for _ in MonetizationConfig.Gamepasses do
		passCount += 1
	end
	eq(passCount, 6, "6 Gamepasses")
	for key, exp in expectedPasses do
		local pass = MonetizationConfig.Gamepasses[key]
		assert(pass ~= nil, `missing Gamepass {key}`)
		eq(pass.Robux, exp.Robux, `{key}.Robux`)
		eq(pass.isPaidRandom, exp.isPaidRandom, `{key}.isPaidRandom`)
		eq(pass.PassId, 0, `{key}.PassId placeholder`)
	end
	eq(MonetizationConfig.Gamepasses.EscapeBoots.SpeedMult, 1.25, "EscapeBoots.SpeedMult")
	eq(MonetizationConfig.Gamepasses.VaultExpansion.BonusSlots, 4, "VaultExpansion.BonusSlots")
	eq(MonetizationConfig.Gamepasses.PermanentLuck.LuckBonus, 0.5, "PermanentLuck.LuckBonus")
	eq(MonetizationConfig.Gamepasses.DoubleIncome.IncomeMult, 2.0, "DoubleIncome.IncomeMult")
	eq(MonetizationConfig.Gamepasses.VIP.IncomeBonus, 0.20, "VIP.IncomeBonus")
	eq(MonetizationConfig.Gamepasses.VIP.InstantBaseTp, true, "VIP.InstantBaseTp")
end)

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
