--!strict
-- TDD verification suite for RemoteBootstrap, DataService, EconomyService, and BaseService under Lune.
-- Covers Review Focus #1 (hostile numeric/clock inputs & 15%/5h offline cap)
-- and Review Focus #2 (Rebirth capsule reset + Reserve overflow with zero anomaly loss).
-- Run: lune run tests/test_economy_rebirth_base.luau

local process = require("@lune/process")

local EconomyMath = require("../src/shared/EconomyMath")
local EconomyConfig = require("../src/shared/Config/EconomyConfig")
local AnomaliesConfig = require("../src/shared/Config/AnomaliesConfig")
local SectorsConfig = require("../src/shared/Config/SectorsConfig")

local RemoteBootstrap = require("../src/server/Services/RemoteBootstrap")
local DataService = require("../src/server/Services/DataService")
local EconomyService = require("../src/server/Services/EconomyService")
local BaseService = require("../src/server/Services/BaseService")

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

local function makeAnomaly(uid: string, id: string, mutation: string?, fromPaidRandom: boolean?): DataService.AnomalyInstance
	return {
		Uid = uid,
		Id = id,
		Mutation = mutation,
		FromPaidRandom = fromPaidRandom == true,
	}
end

local function collectAllUids(profile: DataService.Profile): ({ string }, { [string]: boolean })
	local list: { string } = {}
	local set: { [string]: boolean } = {}
	for slot = 1, 18 do
		local item = profile.Capsules[slot]
		if item ~= nil then
			table.insert(list, item.Uid)
			set[item.Uid] = true
		end
	end
	for _, item in profile.Reserve do
		table.insert(list, item.Uid)
		set[item.Uid] = true
	end
	return list, set
end

-- 1. RemoteBootstrap tests
test("RemoteBootstrap exports consistent unique Names and EnsureRemotes works in Lune", function()
	local requiredNames = {
		"BuyUpgrade",
		"UnlockSector",
		"BuyCapsuleSlot",
		"RequestRebirth",
		"ProfileSync",
		"CollectPendingCash",
		"MoveCapsuleToReserve",
		"EquipFromReserve",
		"SellAnomaly",
		"DepositCarried",
		"PickupAnomaly",
		"TeleportToSector",
		"RequestReturnBase",
		"DropCarriedLoot",
		"GlobalEventState",
		"RequestMockPurchase",
		"SendTradeInvite",
		"RespondTradeInvite",
		"SetTradeOffer",
		"SetTradeReady",
		"CancelTrade",
		"ClaimDailyReward",
		"CompleteFTUE",
	}

	local seen: { [string]: boolean } = {}
	for _, k in requiredNames do
		local val = RemoteBootstrap.Names[k]
		assert(type(val) == "string" and #val > 0, `missing RemoteBootstrap.Names.{k}`)
		assert(not seen[val], `duplicate remote name {val}`)
		seen[val] = true
	end

	local folder = RemoteBootstrap.EnsureRemotes()
	assert(folder ~= nil, "EnsureRemotes returned nil")
	for _, k in requiredNames do
		local remote = folder:FindFirstChild(RemoteBootstrap.Names[k])
		assert(remote ~= nil, `missing remote instance {k}`)
	end
end)

-- 2. DataService: Default Profile & Sanitization (Review Focus #1)
test("DataService CreateDefaultProfile initializes clean schema", function()
	local now = 1_750_000_000
	local p = DataService.CreateDefaultProfile(now)
	eq(p.Cash, 0, "Cash")
	eq(p.Rebirths, 0, "Rebirths")
	eq(p.CashSlotsBought, 0, "CashSlotsBought")
	eq(p.PendingBaseCash, 0, "PendingBaseCash")
	eq(p.FTUEDone, false, "FTUEDone")
	eq(p.LastSeenUnix, now, "LastSeenUnix")
	eq(p.UnlockedSectors.Sector1_SafeWing, true, "Sector1 unlocked")
	for upgradeId in EconomyConfig.Upgrades do
		eq(p.Upgrades[upgradeId], 0, `Upgrade {upgradeId}`)
	end
	eq(#p.Reserve, 0, "Reserve empty")
end)

test("DataService SanitizeProfile repairs NaN/inf/negative/future fields and drops unknown IDs", function()
	local now = 1_750_000_000
	local corrupted: any = {
		Cash = 0 / 0,
		PendingBaseCash = -999,
		Rebirths = math.huge,
		CashSlotsBought = 99,
		Upgrades = {
			Speed = 999,
			Shield = -10,
			Claw = 0 / 0,
			CapsuleEfficiency = 7.9,
			HackerSpeed = 50,
		},
		UnlockedSectors = {
			Sector1_SafeWing = false,
			Sector2_LaserHall = true,
			BogusSector = true,
		},
		Capsules = {
			["1"] = makeAnomaly("u1", "StaticCube", "Golden", false),
			["2"] = makeAnomaly("u2", "TotallyFakeAnomaly", nil, false),
			["3"] = makeAnomaly("u3", "SlimeOrb", "FakeMutation", true),
			["99"] = makeAnomaly("u4", "StaticCube", nil, false),
		},
		Reserve = {
			makeAnomaly("u5", "OmegaParadox", "Cosmic", true),
			makeAnomaly("u6", "NotAnAnomaly", nil, false),
		},
		Index = {
			StaticCube = { Normal = true, FakeMut = true },
			UnknownMonster = { Normal = true },
		},
		Daily = { Streak = 40, LastClaimUnix = now + 5000 },
		PurchaseIds = { rcpt_1 = true, rcpt_bad = "yes" },
		FTUEDone = "nope",
		LastSeenUnix = now + 12345,
	}

	local clean, warnings = DataService.SanitizeProfile(corrupted, now)
	assert(#warnings > 0, "expected sanitization warnings")
	eq(clean.Cash, 0, "NaN Cash -> 0")
	eq(clean.PendingBaseCash, 0, "negative PendingBaseCash -> 0")
	eq(clean.Rebirths, 0, "inf Rebirths -> 0")
	eq(clean.CashSlotsBought, EconomyConfig.MaxCashSlots, "CashSlotsBought clamped")
	eq(clean.Upgrades.Speed, EconomyConfig.Upgrades.Speed.MaxLevel, "Speed clamped")
	eq(clean.Upgrades.Shield, 0, "negative Shield -> 0")
	eq(clean.Upgrades.Claw, 0, "NaN Claw -> 0")
	eq(clean.Upgrades.CapsuleEfficiency, 7, "CapsuleEfficiency floored")
	eq(clean.Upgrades.HackerSpeed, nil, "unknown upgrade dropped")
	eq(clean.UnlockedSectors.Sector1_SafeWing, true, "Sector1 restored")
	eq(clean.UnlockedSectors.Sector2_LaserHall, true, "Sector2 kept")
	eq(clean.UnlockedSectors.BogusSector, nil, "unknown sector dropped")
	assert(clean.Capsules[1] ~= nil and (clean.Capsules[1] :: any).Uid == "u1", "Capsule 1 restored from string key")
	eq(clean.Capsules[2], nil, "unknown anomaly in Capsule 2 dropped")
	assert(clean.Capsules[3] ~= nil and (clean.Capsules[3] :: any).Mutation == nil, "unknown mutation cleared")
	eq(clean.Capsules[99], nil, "out-of-range slot 99 dropped")
	eq(#clean.Reserve, 1, "only valid Reserve item kept")
	eq(clean.Reserve[1].Uid, "u5", "Reserve u5 kept")
	eq(clean.Index.UnknownMonster, nil, "unknown Index entry dropped")
	eq(clean.Index.StaticCube.FakeMut, nil, "unknown Index mutation dropped")
	eq(clean.Index.StaticCube.Normal, true, "valid Index entry kept")
	eq(clean.PurchaseIds.rcpt_1, true, "valid PurchaseId kept")
	eq(clean.PurchaseIds.rcpt_bad, nil, "non-boolean PurchaseId dropped")
	eq(clean.FTUEDone, false, "invalid FTUEDone -> false")
	eq(clean.LastSeenUnix, now, "future LastSeenUnix repaired to now")

	-- Valid past LastSeenUnix must be preserved
	local past = now - 3600
	local cleanPast = DataService.SanitizeProfile({ LastSeenUnix = past }, now)
	eq(cleanPast.LastSeenUnix, past, "valid past LastSeenUnix preserved")
end)

-- 3. DataService: Offline Income 15% / 5h cap & future clock protection (Review Focus #1)
test("DataService ComputeOfflineIncome enforces 15% efficiency, 5h cap, and 0 on future/corrupt clock", function()
	local baseTime = 1_750_000_000
	local p = DataService.CreateDefaultProfile(baseTime)
	local rate = 100

	-- 10 hours away -> strictly capped at 5 hours * 3600 * rate * 0.15
	local expectedCap = math.floor(5 * 3600 * rate * 0.15)
	eq(DataService.ComputeOfflineIncome(p, baseTime + 10 * 3600, rate), expectedCap, "10h capped at 5h")

	-- 1 hour away -> exact 1h * 3600 * rate * 0.15
	eq(DataService.ComputeOfflineIncome(p, baseTime + 3600, rate), math.floor(3600 * rate * 0.15), "1h offline")

	-- Future clock (away = -100) -> 0
	eq(DataService.ComputeOfflineIncome(p, baseTime - 100, rate), 0, "future clock pays 0")
	eq(DataService.ComputeOfflineIncome(p, baseTime, rate), 0, "0 away pays 0")

	-- NaN / inf / negative rate -> 0
	eq(DataService.ComputeOfflineIncome(p, 0 / 0, rate), 0, "NaN nowUnix pays 0")
	eq(DataService.ComputeOfflineIncome(p, baseTime + 3600, 0 / 0), 0, "NaN rate pays 0")
	eq(DataService.ComputeOfflineIncome(p, baseTime + 3600, -50), 0, "negative rate pays 0")

	p.LastSeenUnix = 0 / 0
	eq(DataService.ComputeOfflineIncome(p, baseTime + 3600, rate), 0, "NaN LastSeenUnix pays 0")
end)

test("DataService session Load/Save/Release works in Lune in-memory fallback", function()
	local player: any = { UserId = 9001, Name = "TesterOne" }
	local loaded = DataService.LoadProfile(player)
	assert(DataService.GetProfile(player) == loaded, "GetProfile matches LoadProfile")
	loaded.Cash = 4250
	eq(DataService.SaveProfile(player), true, "SaveProfile succeeds")
	assert(DataService.GetProfile(player) == loaded, "SaveProfile preserves in-memory Profile reference")
	DataService.ReleaseProfile(player)
	eq(DataService.GetProfile(player), nil, "GetProfile nil after release")

	local reloaded = DataService.LoadProfile(player)
	eq(reloaded.Cash, 4250, "reloaded Cash persisted in store")
	DataService.ReleaseProfile(player)
end)

-- 4. EconomyService: Hostile input rejection (Review Focus #1)
test("EconomyService rejects NaN, inf, negative, unknown IDs, and non-strings without mutating Cash", function()
	local p = DataService.CreateDefaultProfile(1000)
	p.Cash = 50_000

	eq(EconomyService.AddCash(p, 0 / 0), false, "AddCash NaN")
	eq(EconomyService.AddCash(p, math.huge), false, "AddCash inf")
	eq(EconomyService.AddCash(p, -500), false, "AddCash -500")
	eq(EconomyService.AddCash(p, 0), false, "AddCash 0")
	eq(p.Cash, 50_000, "Cash unchanged after rejected AddCash")

	local ok1 = EconomyService.BuyUpgradeForProfile(p, "UnknownId")
	local ok2 = EconomyService.BuyUpgradeForProfile(p, 0 / 0)
	local ok3 = EconomyService.BuyUpgradeForProfile(p, math.huge)
	local ok4 = EconomyService.BuyUpgradeForProfile(p, -500)
	local ok5 = EconomyService.BuyUpgradeForProfile(p, nil)
	eq(ok1, false, "BuyUpgrade UnknownId")
	eq(ok2, false, "BuyUpgrade NaN")
	eq(ok3, false, "BuyUpgrade inf")
	eq(ok4, false, "BuyUpgrade -500")
	eq(ok5, false, "BuyUpgrade nil")
	eq(p.Cash, 50_000, "Cash unchanged after rejected BuyUpgrade")

	local s1 = EconomyService.UnlockSectorForProfile(p, "UnknownSector")
	local s2 = EconomyService.UnlockSectorForProfile(p, 0 / 0)
	local s3 = EconomyService.UnlockSectorForProfile(p, -10)
	local s4 = EconomyService.UnlockSectorForProfile(p, 123)
	eq(s1, false, "UnlockSector UnknownSector")
	eq(s2, false, "UnlockSector NaN")
	eq(s3, false, "UnlockSector -10")
	eq(s4, false, "UnlockSector number")
	eq(p.Cash, 50_000, "Cash unchanged after rejected UnlockSector")

	-- Player wrapper + RateLimiter enforcement + ProfileChanged signal
	local mockPlayer: any = { UserId = 9002, Name = "SpamTester" }
	local sp = DataService.LoadProfile(mockPlayer)
	sp.Cash = 50_000
	local signalCount = 0
	local conn = EconomyService.ProfileChanged:Connect(function(plr: any)
		if plr == mockPlayer then
			signalCount += 1
		end
	end)

	eq(EconomyService.BuyUpgrade(mockPlayer, "UnknownId"), false, "wrapper rejects UnknownId")
	eq(EconomyService.BuyUpgrade(mockPlayer, 0 / 0), false, "wrapper rejects NaN")
	eq(sp.Cash, 50_000, "wrapper kept Cash untouched")
	eq(signalCount, 0, "ProfileChanged not fired on rejected buys")

	-- Remaining burst capacity is 8 (2 used above out of 10), then rate limited
	local succeeded = 0
	local rateLimited = false
	for _ = 1, 12 do
		local ok, err = EconomyService.BuyUpgrade(mockPlayer, "Speed")
		if ok then
			succeeded += 1
		elseif err == "RateLimited" then
			rateLimited = true
			break
		end
	end
	eq(succeeded, 8, "8 remaining burst calls succeed")
	eq(rateLimited, true, "RateLimiter blocks burst overflow")
	eq(signalCount, 8, "ProfileChanged fired 8 times")
	conn:Disconnect()

	DataService.ReleaseProfile(mockPlayer)
	EconomyService.ClearRateLimit(mockPlayer)
end)

-- 5. EconomyService: Upgrades, Sectors, Slots & Income Math
test("EconomyService upgrades, sectors, slots, and GetIncomePerSec multipliers match config", function()
	local p = DataService.CreateDefaultProfile(1000)
	p.Cash = 5_000_000

	-- Speed level 0 -> 1 costs 75
	local expectedCost0 = EconomyMath.levelCost(EconomyConfig.Upgrades.Speed.BaseCost, EconomyConfig.Upgrades.Speed.CostGrowth, 0)
	local okUp, errUp = EconomyService.BuyUpgradeForProfile(p, "Speed")
	eq(okUp, true, errUp)
	eq(p.Upgrades.Speed, 1, "Speed = 1")
	eq(p.Cash, 5_000_000 - expectedCost0, "Cash spent exact levelCost")

	-- Sector 5 requires Rebirth 1
	local okS5Before = EconomyService.UnlockSectorForProfile(p, "Sector5_CosmicCore")
	eq(okS5Before, false, "Sector5 blocked before Rebirth 1")

	-- Sector 2 unlocks cleanly
	local cashBeforeS2 = p.Cash
	local okS2 = EconomyService.UnlockSectorForProfile(p, "Sector2_LaserHall")
	eq(okS2, true, "Sector2 unlocked")
	eq(p.UnlockedSectors.Sector2_LaserHall, true, "Sector2 flag set")
	eq(p.Cash, cashBeforeS2 - SectorsConfig.ById.Sector2_LaserHall.UnlockCost, "Sector2 cost deducted")

	-- Slot math & CapsuleSlot purchases (slots 5..12)
	eq(EconomyService.GetUnlockedSlotCount(p, false), 4, "4 starter slots")
	eq(EconomyService.GetUnlockedSlotCount(p, true), 8, "4 starter + 4 VaultExpansion")
	for slot = 5, 12 do
		local okSlot = EconomyService.BuyCapsuleSlotForProfile(p)
		eq(okSlot, true, `bought slot {slot}`)
	end
	eq(p.CashSlotsBought, 8, "8 cash slots bought")
	eq(EconomyService.GetUnlockedSlotCount(p, false), 12, "12 slots unlocked without pass")
	eq(EconomyService.GetUnlockedSlotCount(p, true), 16, "16 slots unlocked with pass")
	eq(EconomyService.BuyCapsuleSlotForProfile(p), false, "cannot exceed 8 cash slots")

	-- Milestones: R1 = +1, R3 = +1 => +2 total
	eq(EconomyService.GetRebirthPermanentSlots(0), 0, "R0 bonus slots")
	eq(EconomyService.GetRebirthPermanentSlots(1), 1, "R1 bonus slots")
	eq(EconomyService.GetRebirthPermanentSlots(2), 1, "R2 bonus slots")
	eq(EconomyService.GetRebirthPermanentSlots(3), 2, "R3 bonus slots")
	p.Rebirths = 3
	eq(EconomyService.GetUnlockedSlotCount(p, true), 18, "max 18 slots at R3 + VaultPass + 8 cash slots")

	-- Income calculation
	p.Rebirths = 2 -- multiplier = 1 + 2*0.5 = 2.0
	p.Upgrades.CapsuleEfficiency = 5 -- multiplier = 1 + 5*0.10 = 1.5
	p.Capsules[1] = makeAnomaly("a1", "StaticCube", nil) -- 6/s
	p.Capsules[2] = makeAnomaly("a2", "StaticCube", "Golden") -- 6 * 2.0 = 12/s
	-- Raw sum = 18/s * 1.5 (eff) * 2.0 (rebirth) = 54/s
	near(EconomyService.GetIncomePerSec(p), 54, 1e-6, "base + eff + rebirth income")
	-- With GoldenOverload (2.0) + DoubleIncome (2.0) + VIP (1.20) = 54 * 2.0 * 2.0 * 1.20 = 259.2
	near(
		EconomyService.GetIncomePerSec(p, { EventMult = 2.0, DoubleIncome = true, VIP = true }),
		259.2,
		1e-6,
		"stacked event + pass income"
	)
end)

-- 6. Review Focus #2: Rebirth resets & moves excess active capsules into Reserve with ZERO loss
test("Review Focus #2: Rebirth keeps top unlocked capsules and overflows excess into Reserve with zero loss", function()
	local p = DataService.CreateDefaultProfile(1000)
	p.CashSlotsBought = 8
	p.Upgrades.Speed = 10
	p.Upgrades.Shield = 7
	p.Upgrades.Claw = 5
	p.Upgrades.CapsuleEfficiency = 12
	p.UnlockedSectors.Sector2_LaserHall = true
	p.UnlockedSectors.Sector3_BioVault = true
	p.PendingBaseCash = 1234
	p.FTUEDone = true
	p.PurchaseIds["rcpt_keep"] = true
	p.Daily.Streak = 4
	p.Index.OmegaParadox = { Cosmic = true }

	-- 12 active capsules with mixed rarities & mutations (intentionally unsorted)
	local activeSpecs = {
		{ uid = "act_01", id = "StaticCube", mut = nil },          -- 6
		{ uid = "act_02", id = "OmegaParadox", mut = "Cosmic" },   -- 22,750 (#1)
		{ uid = "act_03", id = "SlimeOrb", mut = nil },            -- 16
		{ uid = "act_04", id = "VoidHeart", mut = "Golden" },      -- 2,000 (#4)
		{ uid = "act_05", id = "DuckyCube", mut = "Radioactive" }, -- 14
		{ uid = "act_06", id = "AstralRelic", mut = "Golden" },    -- 6,400 (#2)
		{ uid = "act_07", id = "TickTotem", mut = nil },           -- 42
		{ uid = "act_08", id = "CrimsonOverlord", mut = "Cosmic" },-- 4,725 (#3)
		{ uid = "act_09", id = "PrismThinker", mut = nil },        -- 120
		{ uid = "act_10", id = "RiftGazer", mut = "Golden" },      -- 1,160 (#5)
		{ uid = "act_11", id = "LaserRadar", mut = "Golden" },     -- 108
		{ uid = "act_12", id = "OverclockBrain", mut = nil },      -- 160
	}
	for slot, spec in activeSpecs do
		p.Capsules[slot] = makeAnomaly(spec.uid, spec.id, spec.mut)
	end

	-- 18 anomalies in Reserve (30 total anomalies)
	for i = 1, 18 do
		table.insert(p.Reserve, makeAnomaly(`res_{i}`, "AntennaBox", nil))
	end

	local expectedBeforeList, expectedUidSet = collectAllUids(p)
	eq(#expectedBeforeList, 30, "30 total anomalies before rebirth")

	local req = EconomyMath.rebirthRequirement(EconomyConfig.Rebirth.BaseRequirement, EconomyConfig.Rebirth.RequirementGrowth, 0)
	p.Cash = req - 1
	local okShort = EconomyService.RebirthProfile(p, false)
	eq(okShort, false, "rebirth denied when 1 cash short")
	eq(p.Rebirths, 0, "Rebirths still 0")

	p.Cash = req
	local okRb, errRb = EconomyService.RebirthProfile(p, false)
	eq(okRb, true, errRb)

	-- Resets verified
	eq(p.Cash, 0, "Cash reset to 0")
	eq(p.PendingBaseCash, 0, "PendingBaseCash reset to 0")
	eq(p.CashSlotsBought, 0, "CashSlotsBought reset to 0")
	eq(p.Rebirths, 1, "Rebirths incremented to 1")
	for upgradeId in EconomyConfig.Upgrades do
		eq(p.Upgrades[upgradeId], 0, `Upgrade {upgradeId} reset to 0`)
	end
	eq(p.UnlockedSectors.Sector1_SafeWing, true, "Sector1 kept")
	eq(p.UnlockedSectors.Sector2_LaserHall, nil, "Sector2 reset")
	eq(p.UnlockedSectors.Sector3_BioVault, nil, "Sector3 reset")

	-- Persistent metadata preserved
	eq(p.FTUEDone, true, "FTUEDone kept")
	eq(p.PurchaseIds["rcpt_keep"], true, "PurchaseIds kept")
	eq(p.Daily.Streak, 4, "Daily Streak kept")
	eq(p.Index.OmegaParadox.Cosmic, true, "Index kept")

	-- Unlocked slots = 4 starter + 1 Rebirth 1 milestone = 5
	local newUnlocked = EconomyService.GetUnlockedSlotCount(p, false)
	eq(newUnlocked, 5, "newUnlockedSlots == 5")

	-- Top 5 highest $/s active anomalies kept in slots 1..5 in descending order
	local expectedTop5 = { "act_02", "act_06", "act_08", "act_04", "act_10" }
	for slot = 1, 5 do
		local cap = p.Capsules[slot]
		assert(cap ~= nil, `slot {slot} occupied`)
		eq((cap :: DataService.AnomalyInstance).Uid, expectedTop5[slot], `slot {slot} has rank #{slot} anomaly`)
	end
	for slot = 6, 12 do
		eq(p.Capsules[slot], nil, `slot {slot} cleared to nil`)
	end

	-- Reserve overflowed cleanly from 18 -> 25 (zero deleted!)
	eq(#p.Reserve, 25, "Reserve holds 18 + 7 = 25 anomalies")
	local afterList, afterUidSet = collectAllUids(p)
	eq(#afterList, 30, "total anomaly count == 30 (zero lost)")
	for uid in expectedUidSet do
		assert(afterUidSet[uid], `preserved UID {uid}`)
	end

	-- Rebirth with hasVaultPass = true: at Rebirth 1 => 4 + 1 + 4 = 9 unlocked slots
	local pv = DataService.CreateDefaultProfile(1000)
	pv.CashSlotsBought = 8
	for slot = 1, 12 do
		pv.Capsules[slot] = makeAnomaly(`vp_{slot}`, if slot <= 9 then "VoidHeart" else "StaticCube", nil)
	end
	for i = 1, 10 do
		table.insert(pv.Reserve, makeAnomaly(`vp_res_{i}`, "StaticCube", nil))
	end
	pv.Cash = EconomyService.GetRebirthRequirement(0)
	eq(EconomyService.RebirthProfile(pv, true), true, "Rebirth with VaultPass succeeds")
	eq(EconomyService.GetUnlockedSlotCount(pv, true), 9, "9 slots unlocked at R1 with VaultPass")
	for slot = 1, 9 do
		assert(pv.Capsules[slot] ~= nil, `VaultPass slot {slot} occupied`)
	end
	for slot = 10, 12 do
		eq(pv.Capsules[slot], nil, `VaultPass slot {slot} cleared`)
	end
	eq(#pv.Reserve, 13, "10 + 3 excess moved to Reserve")
end)

-- 7. BaseService: Base assignment, deposit/reserve/equip/sell, and income ticks
test("BaseService AssignBase/ReleaseBase manages 6-base pool cleanly", function()
	local players: { any } = {}
	for i = 1, 6 do
		local plr = { UserId = 7000 + i, Name = `P{i}` }
		players[i] = plr
		local idx = BaseService.AssignBase(plr)
		eq(idx, i, `assigned base {i}`)
		eq(BaseService.GetBaseIndex(plr), i, `GetBaseIndex {i}`)
	end

	local p7: any = { UserId = 7007, Name = "P7" }
	eq(BaseService.AssignBase(p7), nil, "7th player gets nil when all 6 full")

	BaseService.ReleaseBase(players[3])
	eq(BaseService.GetBaseIndex(players[3]), nil, "released player base is nil")
	eq(BaseService.AssignBase(p7), 3, "freed base 3 assigned to P7")

	for _, plr in players do
		BaseService.ReleaseBase(plr)
	end
	BaseService.ReleaseBase(p7)
end)

test("BaseService Deposit, MoveToReserve, EquipFromReserve swap, and SellAnomaly Epic+ confirmation", function()
	local p = DataService.CreateDefaultProfile(1000)

	-- Deposit into slots 1..4 (unlocked), then 5th overflows to Reserve
	for i = 1, 4 do
		local ok, where, slot = BaseService.DepositAnomalyToProfile(p, makeAnomaly(`d_{i}`, "StaticCube", nil), false)
		eq(ok, true, `deposit {i}`)
		eq(where, "Capsule", `deposit {i} goes to Capsule`)
		eq(slot, i, `deposit {i} slot`)
	end

	local ok5, where5, slot5 = BaseService.DepositAnomalyToProfile(p, makeAnomaly("d_5", "PrismThinker", "Golden"), false)
	eq(ok5, true, "deposit 5 overflows cleanly")
	eq(where5, "Reserve", "deposit 5 in Reserve")
	eq(slot5, nil, "deposit 5 slot nil")
	eq(#p.Reserve, 1, "Reserve count 1")

	-- EquipFromReserve swaps cleanly with occupant in slot 1
	local okSwap = BaseService.EquipFromReserve(p, "d_5", 1, false)
	eq(okSwap, true, "EquipFromReserve swap succeeded")
	assert(p.Capsules[1] ~= nil and (p.Capsules[1] :: DataService.AnomalyInstance).Uid == "d_5", "d_5 equipped in slot 1")
	eq(#p.Reserve, 1, "Reserve still size 1 after swap")
	eq(p.Reserve[1].Uid, "d_1", "previous occupant d_1 swapped to Reserve")

	-- MoveCapsuleToReserve empties slot 2 into Reserve
	eq(BaseService.MoveCapsuleToReserve(p, 2), true, "MoveCapsuleToReserve slot 2")
	eq(p.Capsules[2], nil, "slot 2 now empty")
	eq(#p.Reserve, 2, "Reserve now 2")

	-- SellAnomalyFromProfile blocks Epic+ unless confirmedEpic == true
	local okFailEpic, payFailEpic = BaseService.SellAnomalyFromProfile(p, "Capsule", 1, false) -- PrismThinker is Epic
	eq(okFailEpic, false, "Epic sell blocked without confirmation")
	eq(payFailEpic, 0, "0 paid on blocked Epic sell")
	assert(p.Capsules[1] ~= nil, "Epic anomaly still in capsule")

	local cashBefore = p.Cash
	local expectedEpicPayout = math.floor(120 * 2.0 * EconomyConfig.SellValueMultiplierSeconds) -- PrismThinker (120) * Golden (2.0) * 45 = 10800
	local okSellEpic, payEpic = BaseService.SellAnomalyFromProfile(p, "Capsule", 1, true)
	eq(okSellEpic, true, "Epic sell succeeds when confirmedEpic == true")
	eq(payEpic, expectedEpicPayout, "Epic payout matches 45s income")
	eq(p.Capsules[1], nil, "Epic anomaly removed after sell")
	eq(p.Cash, cashBefore + expectedEpicPayout, "Cash credited")

	-- Legendary & Mythic also blocked without confirmation
	table.insert(p.Reserve, makeAnomaly("leg_1", "AbyssWatcher", nil))
	table.insert(p.Reserve, makeAnomaly("myt_1", "VoidHeart", nil))
	eq(BaseService.SellAnomalyFromProfile(p, "Reserve", "leg_1", false), false, "Legendary blocked without confirmation")
	eq(BaseService.SellAnomalyFromProfile(p, "Reserve", "myt_1", false), false, "Mythic blocked without confirmation")

	-- Cosmic in Reserve blocked without confirmation, succeeds with confirmation
	table.insert(p.Reserve, makeAnomaly("cos_1", "OmegaParadox", "Cosmic"))
	local okFailCosmic = BaseService.SellAnomalyFromProfile(p, "Reserve", "cos_1", false)
	eq(okFailCosmic, false, "Cosmic Reserve sell blocked without confirmation")
	local okSellCosmic, payCosmic = BaseService.SellAnomalyFromProfile(p, "Reserve", "cos_1", true)
	eq(okSellCosmic, true, "Cosmic Reserve sell confirmed")
	eq(payCosmic, math.floor(6500 * 3.5 * EconomyConfig.SellValueMultiplierSeconds), "Cosmic payout exact")

	-- Common anomaly sells without confirmation
	local okSellCommon, payCommon = BaseService.SellAnomalyFromProfile(p, "Reserve", "d_1", false)
	eq(okSellCommon, true, "Common sells without confirmation")
	eq(payCommon, 6 * EconomyConfig.SellValueMultiplierSeconds, "Common payout exact")
end)

test("BaseService TickIncome and CollectPendingCash handle manual collect and AutoCollect", function()
	local p = DataService.CreateDefaultProfile(1000)
	p.Capsules[1] = makeAnomaly("t1", "StaticCube", nil) -- 6/s

	local earned = BaseService.TickIncome(p, 10)
	eq(earned, 60, "earned 60 in 10s")
	eq(p.PendingBaseCash, 60, "stored in PendingBaseCash")
	eq(p.Cash, 0, "Cash still 0 before collect")

	local collected = BaseService.CollectPendingCash(p)
	eq(collected, 60, "collected 60")
	eq(p.PendingBaseCash, 0, "PendingBaseCash cleared")
	eq(p.Cash, 60, "Cash updated to 60")

	-- AutoCollect bypasses PendingBaseCash directly into Cash
	local autoEarned = BaseService.TickIncome(p, 5, { AutoCollect = true })
	eq(autoEarned, 30, "auto earned 30 in 5s")
	eq(p.PendingBaseCash, 0, "PendingBaseCash remains 0")
	eq(p.Cash, 90, "Cash updated directly to 90")
end)

print(`\n{passed} passed, {failed} failed`)
process.exit(if failed > 0 then 1 else 0)
