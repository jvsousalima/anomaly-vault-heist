--!strict
-- EconomyService.luau
-- Server-authoritative wallet, income/sec calculation, 4 global upgrades, sector unlocks,
-- cash capsule slots (5..12), Rebirth with zero-loss Reserve overflow, and rate-limited remotes.

local IS_ROBLOX = typeof(game) == "Instance"

local Players = if IS_ROBLOX then game:GetService("Players") else nil
local ReplicatedStorage = if IS_ROBLOX then game:GetService("ReplicatedStorage") else nil
local RunService = if IS_ROBLOX then game:GetService("RunService") else nil

local function getSharedModule(folderName: string?, moduleName: string): ModuleScript
	local rs = ReplicatedStorage :: ReplicatedStorage
	local sharedFolder = rs:FindFirstChild("Shared") or rs:WaitForChild("Shared", 5)
	assert(sharedFolder ~= nil, "ReplicatedStorage.Shared missing")
	local parentFolder: Instance = sharedFolder
	if folderName ~= nil then
		local sub = sharedFolder:FindFirstChild(folderName) or sharedFolder:WaitForChild(folderName, 5)
		assert(sub ~= nil, `ReplicatedStorage.Shared.{folderName} missing`)
		parentFolder = sub
	end
	local mod = parentFolder:FindFirstChild(moduleName) or parentFolder:WaitForChild(moduleName, 5)
	assert(mod ~= nil and mod:IsA("ModuleScript"), `Shared module missing: {moduleName}`)
	return mod
end

local function getPackageModule(moduleName: string): ModuleScript
	local rs = ReplicatedStorage :: ReplicatedStorage
	local packages = rs:FindFirstChild("Packages") or rs:WaitForChild("Packages", 5)
	assert(packages ~= nil, "ReplicatedStorage.Packages missing")
	local mod = packages:FindFirstChild(moduleName) or packages:WaitForChild(moduleName, 5)
	assert(mod ~= nil and mod:IsA("ModuleScript"), `Package module missing: {moduleName}`)
	return mod
end

local function getSiblingService(serviceName: string): ModuleScript
	local parent = if script ~= nil then script.Parent else nil
	if parent ~= nil then
		local sib = parent:FindFirstChild(serviceName) or parent:WaitForChild(serviceName, 5)
		if sib ~= nil and sib:IsA("ModuleScript") then
			return sib
		end
	end
	local sss = game:GetService("ServerScriptService")
	local services = sss:FindFirstChild("Services") or sss:WaitForChild("Services", 5)
	assert(services ~= nil, "ServerScriptService.Services missing")
	local mod = services:FindFirstChild(serviceName) or services:WaitForChild(serviceName, 5)
	assert(mod ~= nil and mod:IsA("ModuleScript"), `Service missing: {serviceName}`)
	return mod
end

local EconomyMath = if IS_ROBLOX
	then (require :: any)(getSharedModule(nil, "EconomyMath"))
	else require("../../shared/EconomyMath")
local RateLimiter = if IS_ROBLOX
	then (require :: any)(getSharedModule(nil, "RateLimiter"))
	else require("../../shared/RateLimiter")
local EconomyConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "EconomyConfig"))
	else require("../../shared/Config/EconomyConfig")
local AnomaliesConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "AnomaliesConfig"))
	else require("../../shared/Config/AnomaliesConfig")
local SectorsConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "SectorsConfig"))
	else require("../../shared/Config/SectorsConfig")
local MonetizationConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "MonetizationConfig"))
	else require("../../shared/Config/MonetizationConfig")
local Signal = if IS_ROBLOX
	then (require :: any)(getPackageModule("Signal"))
	else require("../../shared/Packages/Signal")

local DataService = if IS_ROBLOX
	then (require :: any)(getSiblingService("DataService"))
	else require("./DataService")
local RemoteBootstrap = if IS_ROBLOX
	then (require :: any)(getSiblingService("RemoteBootstrap"))
	else require("./RemoteBootstrap")

export type AnomalyInstance = {
	Uid: string,
	Id: string,
	Mutation: string?,
	FromPaidRandom: boolean,
}

export type Profile = {
	Cash: number,
	Rebirths: number,
	Upgrades: { [string]: number },
	UnlockedSectors: { [string]: boolean },
	CashSlotsBought: number,
	Capsules: { [number]: AnomalyInstance? },
	Reserve: { AnomalyInstance },
	Index: { [string]: { [string]: boolean } },
	Daily: { Streak: number, LastClaimUnix: number },
	Missions: { [string]: { Progress: number, Target: number, Claimed: boolean, RewardCash: number } },
	PurchaseIds: { [string]: boolean },
	FTUEDone: boolean,
	LastSeenUnix: number,
	PendingBaseCash: number,
}

export type IncomeOpts = {
	EventMult: number?,
	DoubleIncome: boolean?,
	VIP: boolean?,
}

local MAX_TOTAL_CAPSULES = 18

local function createSignal(): any
	if IS_ROBLOX then
		return Signal.new()
	end
	local listeners: { [(...any) -> ()]: boolean } = {}
	return {
		Connect = function(_self: any, fn: (...any) -> ())
			listeners[fn] = true
			local conn = { Connected = true }
			function conn:Disconnect()
				conn.Connected = false
				listeners[fn] = nil
			end
			conn.Destroy = conn.Disconnect
			return conn
		end,
		Once = function(self: any, fn: (...any) -> ())
			local conn: any
			conn = self:Connect(function(...)
				if conn.Connected then
					conn:Disconnect()
				end
				fn(...)
			end)
			return conn
		end,
		Fire = function(_self: any, ...: any)
			for fn in listeners do
				fn(...)
			end
		end,
		DisconnectAll = function(_self: any)
			table.clear(listeners)
		end,
		Destroy = function(self: any)
			self:DisconnectAll()
		end,
	}
end

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function extractRateKey(player: unknown): unknown
	if typeof(player) == "Instance" and player:IsA("Player") then
		return player.UserId
	end
	if type(player) == "table" and type((player :: { UserId: unknown }).UserId) == "number" then
		return (player :: { UserId: number }).UserId
	end
	return player
end

local function trySpendCash(profile: Profile, cost: number): boolean
	if type(profile.Cash) ~= "number" or not isFinite(profile.Cash) or profile.Cash < 0 then
		return false
	end
	if type(cost) ~= "number" or not isFinite(cost) or cost < 0 then
		return false
	end
	local wallet = { Cash = profile.Cash }
	if not EconomyMath.trySpend(wallet, { Cash = cost }) then
		return false
	end
	profile.Cash = wallet.Cash
	return true
end

local actionLimiter = RateLimiter.new(10, 5)
local passChecker: (player: any, passKey: string) -> boolean = function(player: any, passKey: string): boolean
	if typeof(player) == "Instance" and player:IsA("Player") then
		return player:GetAttribute(`Pass_{passKey}`) == true
	end
	return false
end
local eventMultProvider: () -> number = function(): number
	return 1
end
local initialized = false

local EconomyService = {}
EconomyService.ProfileChanged = createSignal()

function EconomyService.SetPassChecker(fn: (player: any, passKey: string) -> boolean)
	passChecker = fn
end

function EconomyService.SetEventMultProvider(fn: () -> number)
	eventMultProvider = fn
end

function EconomyService.HasPass(player: any, passKey: string): boolean
	if player == nil then
		return false
	end
	return passChecker(player, passKey) == true
end

function EconomyService.GetRebirthPermanentSlots(rebirths: number): number
	if type(rebirths) ~= "number" or not isFinite(rebirths) or rebirths < 0 then
		return 0
	end
	local cleanRebirths = math.floor(rebirths)
	local bonus = 0
	for milestone, slots in EconomyConfig.Rebirth.PermanentSlotMilestones do
		if cleanRebirths >= milestone then
			bonus += slots
		end
	end
	return bonus
end

function EconomyService.GetRebirthRequirement(rebirths: number): number
	local cleanRebirths = EconomyMath.sanitizeAmount(rebirths)
	return EconomyMath.rebirthRequirement(
		EconomyConfig.Rebirth.BaseRequirement,
		EconomyConfig.Rebirth.RequirementGrowth,
		cleanRebirths
	)
end

function EconomyService.GetUnlockedSlotCount(profile: Profile, hasVaultPass: boolean?): number
	local starter = EconomyConfig.StarterSlots
	local cashSlots = EconomyMath.sanitizeLevel(profile.CashSlotsBought, EconomyConfig.MaxCashSlots)
	local rebirthSlots = EconomyService.GetRebirthPermanentSlots(profile.Rebirths)
	local passSlots = if hasVaultPass == true then (MonetizationConfig.Gamepasses.VaultExpansion.BonusSlots or 4) else 0
	return math.clamp(starter + cashSlots + rebirthSlots + passSlots, starter, MAX_TOTAL_CAPSULES)
end

function EconomyService.GetAnomalyIncomePerSec(anomaly: AnomalyInstance): number
	if type(anomaly) ~= "table" or type(anomaly.Id) ~= "string" then
		return 0
	end
	local def = AnomaliesConfig.ById[anomaly.Id]
	if def == nil then
		return 0
	end
	local mult = 1
	if type(anomaly.Mutation) == "string" then
		local mut = AnomaliesConfig.Mutations[anomaly.Mutation]
		if mut ~= nil then
			mult = mut.Mult
		end
	end
	return def.BaseIncomePerSec * mult
end

function EconomyService.GetIncomePerSec(profile: Profile, opts: IncomeOpts?): number
	if type(profile) ~= "table" then
		return 0
	end

	local rawSum = 0
	for slot = 1, MAX_TOTAL_CAPSULES do
		local anomaly = profile.Capsules[slot]
		if anomaly ~= nil then
			rawSum += EconomyService.GetAnomalyIncomePerSec(anomaly)
		end
	end

	local effDef = EconomyConfig.Upgrades.CapsuleEfficiency
	local effLevel = EconomyMath.sanitizeLevel(profile.Upgrades.CapsuleEfficiency, effDef.MaxLevel)
	local effMult = 1 + effLevel * effDef.EffectPerLevel
	local rebirthMult = EconomyMath.rebirthMultiplier(
		EconomyConfig.Rebirth.MultiplierPerRebirth,
		EconomyMath.sanitizeAmount(profile.Rebirths)
	)

	local eventMult = 1
	local doubleMult = 1
	local vipMult = 1
	if opts ~= nil then
		if type(opts.EventMult) == "number" and isFinite(opts.EventMult) and opts.EventMult > 0 then
			eventMult = opts.EventMult
		end
		if opts.DoubleIncome == true then
			doubleMult = MonetizationConfig.Gamepasses.DoubleIncome.IncomeMult or 2.0
		end
		if opts.VIP == true then
			vipMult = 1 + (MonetizationConfig.Gamepasses.VIP.IncomeBonus or 0.20)
		end
	end

	return rawSum * effMult * rebirthMult * eventMult * doubleMult * vipMult
end

function EconomyService.GetPlayerIncomePerSec(player: any, profile: Profile): number
	return EconomyService.GetIncomePerSec(profile, {
		EventMult = eventMultProvider(),
		DoubleIncome = EconomyService.HasPass(player, "DoubleIncome"),
		VIP = EconomyService.HasPass(player, "VIP"),
	})
end

function EconomyService.AddCash(profile: Profile, amount: number): boolean
	if type(profile) ~= "table" then
		return false
	end
	if type(amount) ~= "number" or not isFinite(amount) or amount <= 0 then
		return false
	end
	local current = if isFinite(profile.Cash) and profile.Cash >= 0 then profile.Cash else 0
	local nextCash = current + amount
	if not isFinite(nextCash) then
		return false
	end
	profile.Cash = nextCash
	return true
end

function EconomyService.BuyUpgradeForProfile(profile: Profile, upgradeId: unknown): (boolean, string?)
	if type(profile) ~= "table" or type(upgradeId) ~= "string" then
		return false, "InvalidUpgradeId"
	end
	local def = EconomyConfig.Upgrades[upgradeId]
	if def == nil then
		return false, "UnknownUpgrade"
	end

	local level = EconomyMath.sanitizeLevel(profile.Upgrades[upgradeId], def.MaxLevel)
	if level >= def.MaxLevel then
		return false, "MaxLevelReached"
	end

	local cost = EconomyMath.levelCost(def.BaseCost, def.CostGrowth, level)
	if not trySpendCash(profile, cost) then
		return false, "InsufficientCash"
	end

	profile.Upgrades[upgradeId] = level + 1
	return true, nil
end

function EconomyService.UnlockSectorForProfile(profile: Profile, sectorId: unknown): (boolean, string?)
	if type(profile) ~= "table" or type(sectorId) ~= "string" then
		return false, "InvalidSectorId"
	end
	local sector = SectorsConfig.ById[sectorId]
	if sector == nil then
		return false, "UnknownSector"
	end
	if profile.UnlockedSectors[sectorId] == true then
		return false, "AlreadyUnlocked"
	end

	local rebirths = EconomyMath.sanitizeAmount(profile.Rebirths)
	if rebirths < sector.RequiredRebirths then
		return false, "InsufficientRebirths"
	end

	if not trySpendCash(profile, sector.UnlockCost) then
		return false, "InsufficientCash"
	end

	profile.UnlockedSectors[sectorId] = true
	return true, nil
end

function EconomyService.BuyCapsuleSlotForProfile(profile: Profile): (boolean, string?)
	if type(profile) ~= "table" then
		return false, "InvalidProfile"
	end
	local bought = EconomyMath.sanitizeLevel(profile.CashSlotsBought, EconomyConfig.MaxCashSlots)
	if bought >= EconomyConfig.MaxCashSlots then
		return false, "MaxCashSlotsReached"
	end

	local nextSlot = EconomyConfig.StarterSlots + bought + 1
	local price = EconomyConfig.CapsuleSlotPrices[nextSlot]
	if price == nil then
		return false, "MissingSlotPrice"
	end

	if not trySpendCash(profile, price) then
		return false, "InsufficientCash"
	end

	profile.CashSlotsBought = bought + 1
	return true, nil
end

local function compareAnomaliesDesc(a: AnomalyInstance, b: AnomalyInstance): boolean
	local incA = EconomyService.GetAnomalyIncomePerSec(a)
	local incB = EconomyService.GetAnomalyIncomePerSec(b)
	if incA ~= incB then
		return incA > incB
	end
	local defA = AnomaliesConfig.ById[a.Id]
	local defB = AnomaliesConfig.ById[b.Id]
	local rA = if defA ~= nil then (AnomaliesConfig.RarityOrder[defA.Rarity] or 0) else 0
	local rB = if defB ~= nil then (AnomaliesConfig.RarityOrder[defB.Rarity] or 0) else 0
	if rA ~= rB then
		return rA > rB
	end
	return a.Uid < b.Uid
end

function EconomyService.RebirthProfile(profile: Profile, hasVaultPass: boolean?): (boolean, string?)
	if type(profile) ~= "table" then
		return false, "InvalidProfile"
	end

	local currentRebirths = EconomyMath.sanitizeAmount(profile.Rebirths)
	local requirement = EconomyService.GetRebirthRequirement(currentRebirths)
	if type(profile.Cash) ~= "number" or not isFinite(profile.Cash) or profile.Cash < requirement then
		return false, "InsufficientCash"
	end

	-- Atomic Rebirth reset (no yields): resets currency, 4 upgrades, paid sectors, and cash slots 5..12
	profile.Cash = 0
	profile.PendingBaseCash = 0
	profile.CashSlotsBought = 0
	profile.Rebirths = currentRebirths + 1

	for upgradeId in EconomyConfig.Upgrades do
		profile.Upgrades[upgradeId] = 0
	end

	profile.UnlockedSectors = {
		Sector1_SafeWing = true,
	}

	-- Gather all active capsules and sort descending by effective $/s
	local activeAnomalies: { AnomalyInstance } = {}
	for slot = 1, MAX_TOTAL_CAPSULES do
		local item = profile.Capsules[slot]
		if item ~= nil then
			table.insert(activeAnomalies, item)
			profile.Capsules[slot] = nil
		end
	end
	table.sort(activeAnomalies, compareAnomaliesDesc)

	-- Keep top unlocked slots active; move ALL remaining anomalies safely into Reserve (overflow allowed!)
	local newUnlockedSlots = EconomyService.GetUnlockedSlotCount(profile, hasVaultPass == true)
	for i, anomaly in activeAnomalies do
		if i <= newUnlockedSlots then
			profile.Capsules[i] = anomaly
		else
			table.insert(profile.Reserve, anomaly)
		end
	end

	return true, nil
end

function EconomyService.SyncProfileToClient(player: any)
	if not IS_ROBLOX then
		return
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return
	end
	local remote = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.ProfileSync)
	if remote ~= nil then
		remote:FireClient(player, {
			Profile = profile,
			IncomePerSec = EconomyService.GetPlayerIncomePerSec(player, profile),
			UnlockedSlots = EconomyService.GetUnlockedSlotCount(profile, EconomyService.HasPass(player, "VaultExpansion")),
		})
	end
end

function EconomyService.GrantOfflineIncome(player: any, nowUnix: number?): number
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return 0
	end
	local now = if type(nowUnix) == "number" and isFinite(nowUnix) then math.floor(nowUnix) else os.time()
	local rate = EconomyService.GetPlayerIncomePerSec(player, profile)
	local earned = DataService.ComputeOfflineIncome(profile, now, rate)
	local lastSeen = profile.LastSeenUnix
	local awaySec = math.max(0, now - lastSeen)

	if earned > 0 then
		EconomyService.AddCash(profile, earned)
		EconomyService.ProfileChanged:Fire(player, profile)
		if IS_ROBLOX and typeof(player) == "Instance" and player:IsA("Player") then
			local toast = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.OfflineIncomeToast)
			if toast ~= nil then
				toast:FireClient(player, earned, awaySec)
			end
		end
	end

	DataService.MarkOfflineIncomeApplied(player, now)
	EconomyService.SyncProfileToClient(player)
	return earned
end

function EconomyService.BuyUpgrade(player: any, upgradeId: unknown): (boolean, string?)
	local key = extractRateKey(player)
	if not actionLimiter:allow(key) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local ok, err = EconomyService.BuyUpgradeForProfile(profile, upgradeId)
	if ok then
		EconomyService.ProfileChanged:Fire(player, profile)
		EconomyService.SyncProfileToClient(player)
	end
	return ok, err
end

function EconomyService.UnlockSector(player: any, sectorId: unknown): (boolean, string?)
	local key = extractRateKey(player)
	if not actionLimiter:allow(key) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local ok, err = EconomyService.UnlockSectorForProfile(profile, sectorId)
	if ok then
		EconomyService.ProfileChanged:Fire(player, profile)
		EconomyService.SyncProfileToClient(player)
	end
	return ok, err
end

function EconomyService.BuyCapsuleSlot(player: any): (boolean, string?)
	local key = extractRateKey(player)
	if not actionLimiter:allow(key) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local ok, err = EconomyService.BuyCapsuleSlotForProfile(profile)
	if ok then
		EconomyService.ProfileChanged:Fire(player, profile)
		EconomyService.SyncProfileToClient(player)
	end
	return ok, err
end

function EconomyService.RequestRebirth(player: any, hasVaultPassOverride: boolean?): (boolean, string?)
	local key = extractRateKey(player)
	if not actionLimiter:allow(key) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local hasVaultPass = if hasVaultPassOverride ~= nil
		then hasVaultPassOverride == true
		else EconomyService.HasPass(player, "VaultExpansion")
	local ok, err = EconomyService.RebirthProfile(profile, hasVaultPass)
	if ok then
		EconomyService.ProfileChanged:Fire(player, profile)
		EconomyService.SyncProfileToClient(player)
	end
	return ok, err
end

function EconomyService.ClearRateLimit(player: any)
	actionLimiter:clear(extractRateKey(player))
end

function EconomyService.Init()
	if initialized then
		return
	end
	initialized = true
	RemoteBootstrap.EnsureRemotes()

	local buyUpgradeEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.BuyUpgrade)
	if buyUpgradeEvent ~= nil then
		buyUpgradeEvent.OnServerEvent:Connect(function(player: Player, upgradeId: unknown)
			EconomyService.BuyUpgrade(player, upgradeId)
		end)
	end

	local unlockSectorEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.UnlockSector)
	if unlockSectorEvent ~= nil then
		unlockSectorEvent.OnServerEvent:Connect(function(player: Player, sectorId: unknown)
			EconomyService.UnlockSector(player, sectorId)
		end)
	end

	local buySlotEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.BuyCapsuleSlot)
	if buySlotEvent ~= nil then
		buySlotEvent.OnServerEvent:Connect(function(player: Player)
			EconomyService.BuyCapsuleSlot(player)
		end)
	end

	local rebirthEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.RequestRebirth)
	if rebirthEvent ~= nil then
		rebirthEvent.OnServerEvent:Connect(function(player: Player)
			EconomyService.RequestRebirth(player, nil)
		end)
	end

	local getProfileFn = RemoteBootstrap.GetRemoteFunction(RemoteBootstrap.Names.GetProfile)
	if getProfileFn ~= nil and IS_ROBLOX then
		getProfileFn.OnServerInvoke = function(player: Player)
			local profile = DataService.GetProfile(player)
			if profile == nil then
				return nil
			end
			return {
				Profile = profile,
				IncomePerSec = EconomyService.GetPlayerIncomePerSec(player, profile),
				UnlockedSlots = EconomyService.GetUnlockedSlotCount(
					profile,
					EconomyService.HasPass(player, "VaultExpansion")
				),
			}
		end
	end

	if IS_ROBLOX and (RunService :: RunService):IsRunning() then
		(Players :: Players).PlayerRemoving:Connect(function(player: Player)
			EconomyService.ClearRateLimit(player)
		end)
	end
end

return table.freeze(EconomyService)
