--!strict
-- DataService.luau
-- Server-authoritative player profile persistence with UpdateAsync session locking,
-- strict sanitization, 15%/5h server-clock offline earnings, and Studio/Lune fallbacks.

local IS_ROBLOX = typeof(game) == "Instance"

local DataStoreService = if IS_ROBLOX then game:GetService("DataStoreService") else nil
local HttpService = if IS_ROBLOX then game:GetService("HttpService") else nil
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

local EconomyMath = if IS_ROBLOX
	then (require :: any)(getSharedModule(nil, "EconomyMath"))
	else require("../../shared/EconomyMath")
local EconomyConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "EconomyConfig"))
	else require("../../shared/Config/EconomyConfig")
local AnomaliesConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "AnomaliesConfig"))
	else require("../../shared/Config/AnomaliesConfig")
local SectorsConfig = if IS_ROBLOX
	then (require :: any)(getSharedModule("Config", "SectorsConfig"))
	else require("../../shared/Config/SectorsConfig")

export type AnomalyInstance = {
	Uid: string,
	Id: string,
	Mutation: string?,
	FromPaidRandom: boolean,
}

export type MissionState = {
	Progress: number,
	Target: number,
	Claimed: boolean,
	RewardCash: number,
}

export type DailyState = {
	Streak: number,
	LastClaimUnix: number,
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
	Daily: DailyState,
	Missions: { [string]: MissionState },
	PurchaseIds: { [string]: boolean },
	FTUEDone: boolean,
	LastSeenUnix: number,
	PendingBaseCash: number,
}

type SessionLock = {
	JobId: string,
	Timestamp: number,
}

type StoredRecord = {
	SessionLock: SessionLock?,
	Data: any,
}

type SessionEntry = {
	UserId: number,
	Player: any,
	Profile: Profile,
	CanWriteDataStore: boolean,
	LoadedLastSeenUnix: number,
	OfflineApplied: boolean,
}

local DATASTORE_NAME = "AnomalyHeist_PlayerData_v1"
local SESSION_LOCK_TIMEOUT_SEC = 300
local AUTOSAVE_INTERVAL_SEC = 120
local MAX_CAPSULES = 18
local MAX_DAILY_STREAK = 7
local DEFAULT_MISSIONS: { [string]: { Target: number, RewardCash: number } } = {
	Extract = { Target = 3, RewardCash = 250 },
	SurviveEvent = { Target = 1, RewardCash = 500 },
	BuyUpgrade = { Target = 2, RewardCash = 200 },
}

local serverSessionId: string = "Lune_Session"
if IS_ROBLOX then
	local hs = HttpService :: HttpService
	serverSessionId = if game.JobId ~= "" then game.JobId else `Studio_{hs:GenerateGUID(false)}`
end

local sessions: { [number]: SessionEntry } = {}
local inFlightLoads: { [number]: boolean } = {}
local memoryStoreFallback: { [string]: StoredRecord } = {}
local uidCounter = 0
local initialized = false
local warnedMemoryFallback = false

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function resolveNowUnix(nowUnix: number?): number
	if type(nowUnix) == "number" and isFinite(nowUnix) and nowUnix >= 0 then
		return math.floor(nowUnix)
	end
	return os.time()
end

local function nextFallbackUid(): string
	uidCounter += 1
	return `anom_{os.time()}_{uidCounter}`
end

local function extractUserId(player: unknown): number?
	if typeof(player) == "Instance" then
		if player:IsA("Player") then
			return player.UserId
		end
		return nil
	end
	if type(player) == "table" then
		local uid = (player :: { UserId: unknown }).UserId
		if type(uid) == "number" and isFinite(uid) then
			return uid
		end
	end
	return nil
end

local function buildDefaultMissions(): { [string]: MissionState }
	local missions: { [string]: MissionState } = {}
	for key, def in DEFAULT_MISSIONS do
		missions[key] = {
			Progress = 0,
			Target = def.Target,
			Claimed = false,
			RewardCash = def.RewardCash,
		}
	end
	return missions
end

local function sanitizeAnomaly(
	rawItem: unknown,
	seenUids: { [string]: boolean },
	warnings: { string }
): AnomalyInstance?
	if type(rawItem) ~= "table" then
		table.insert(warnings, "Dropped non-table anomaly entry")
		return nil
	end
	local tbl = rawItem :: { [string]: unknown }
	local id = tbl.Id
	if type(id) ~= "string" or AnomaliesConfig.ById[id] == nil then
		table.insert(warnings, `Dropped unknown anomaly Id: {tostring(id)}`)
		return nil
	end

	local uid = tbl.Uid
	if type(uid) ~= "string" or #uid == 0 then
		uid = nextFallbackUid()
		table.insert(warnings, `Generated missing Uid for anomaly {id}`)
	elseif seenUids[uid] then
		table.insert(warnings, `Dropped duplicate anomaly Uid: {uid}`)
		return nil
	end
	seenUids[uid] = true

	local mutation: string? = nil
	if tbl.Mutation ~= nil then
		if type(tbl.Mutation) == "string" and AnomaliesConfig.Mutations[tbl.Mutation] ~= nil then
			mutation = tbl.Mutation
		else
			table.insert(warnings, `Cleared unknown mutation: {tostring(tbl.Mutation)}`)
		end
	end

	return {
		Uid = uid,
		Id = id,
		Mutation = mutation,
		FromPaidRandom = tbl.FromPaidRandom == true,
	}
end

local function serializeProfileForStore(profile: Profile): { [string]: any }
	local serializedCapsules: { [string]: AnomalyInstance } = {}
	for slot = 1, MAX_CAPSULES do
		local item = profile.Capsules[slot]
		if item ~= nil then
			serializedCapsules[tostring(slot)] = {
				Uid = item.Uid,
				Id = item.Id,
				Mutation = item.Mutation,
				FromPaidRandom = item.FromPaidRandom == true,
			}
		end
	end

	local serializedReserve: { AnomalyInstance } = {}
	for _, item in profile.Reserve do
		table.insert(serializedReserve, {
			Uid = item.Uid,
			Id = item.Id,
			Mutation = item.Mutation,
			FromPaidRandom = item.FromPaidRandom == true,
		})
	end

	return {
		Cash = EconomyMath.sanitizeAmount(profile.Cash),
		Rebirths = EconomyMath.sanitizeAmount(profile.Rebirths),
		Upgrades = table.clone(profile.Upgrades),
		UnlockedSectors = table.clone(profile.UnlockedSectors),
		CashSlotsBought = EconomyMath.sanitizeLevel(profile.CashSlotsBought, EconomyConfig.MaxCashSlots),
		Capsules = serializedCapsules,
		Reserve = serializedReserve,
		Index = profile.Index,
		Daily = {
			Streak = math.min(EconomyMath.sanitizeAmount(profile.Daily.Streak), MAX_DAILY_STREAK),
			LastClaimUnix = EconomyMath.sanitizeAmount(profile.Daily.LastClaimUnix),
		},
		Missions = profile.Missions,
		PurchaseIds = table.clone(profile.PurchaseIds),
		FTUEDone = profile.FTUEDone == true,
		LastSeenUnix = profile.LastSeenUnix,
		PendingBaseCash = EconomyMath.sanitizeAmount(profile.PendingBaseCash),
	}
end

local DataService = {}

function DataService.CreateDefaultProfile(nowUnix: number?): Profile
	local now = resolveNowUnix(nowUnix)
	local upgrades: { [string]: number } = {}
	for upgradeId in EconomyConfig.Upgrades do
		upgrades[upgradeId] = 0
	end

	local unlockedSectors: { [string]: boolean } = {}
	for _, sector in SectorsConfig.List do
		if sector.UnlockCost == 0 and sector.RequiredRebirths == 0 then
			unlockedSectors[sector.Id] = true
		end
	end
	unlockedSectors.Sector1_SafeWing = true

	return {
		Cash = 0,
		Rebirths = 0,
		Upgrades = upgrades,
		UnlockedSectors = unlockedSectors,
		CashSlotsBought = 0,
		Capsules = {},
		Reserve = {},
		Index = {},
		Daily = {
			Streak = 0,
			LastClaimUnix = 0,
		},
		Missions = buildDefaultMissions(),
		PurchaseIds = {},
		FTUEDone = false,
		LastSeenUnix = now,
		PendingBaseCash = 0,
	}
end

function DataService.SanitizeProfile(raw: any, nowUnix: number?): (Profile, { string })
	local now = resolveNowUnix(nowUnix)
	local warnings: { string } = {}

	if type(raw) ~= "table" then
		table.insert(warnings, "Raw profile invalid; created default")
		return DataService.CreateDefaultProfile(now), warnings
	end

	local profile = DataService.CreateDefaultProfile(now)
	local rawTbl = raw :: { [string]: unknown }

	-- Currencies & counters
	profile.Cash = EconomyMath.sanitizeAmount(rawTbl.Cash)
	if rawTbl.Cash ~= nil and rawTbl.Cash ~= profile.Cash then
		table.insert(warnings, "Repaired Cash")
	end

	profile.PendingBaseCash = EconomyMath.sanitizeAmount(rawTbl.PendingBaseCash)
	if rawTbl.PendingBaseCash ~= nil and rawTbl.PendingBaseCash ~= profile.PendingBaseCash then
		table.insert(warnings, "Repaired PendingBaseCash")
	end

	profile.Rebirths = EconomyMath.sanitizeAmount(rawTbl.Rebirths)
	if rawTbl.Rebirths ~= nil and rawTbl.Rebirths ~= profile.Rebirths then
		table.insert(warnings, "Repaired Rebirths")
	end

	profile.CashSlotsBought = EconomyMath.sanitizeLevel(rawTbl.CashSlotsBought, EconomyConfig.MaxCashSlots)
	if rawTbl.CashSlotsBought ~= nil and rawTbl.CashSlotsBought ~= profile.CashSlotsBought then
		table.insert(warnings, "Repaired CashSlotsBought")
	end

	-- Upgrades
	if type(rawTbl.Upgrades) == "table" then
		for k, v in rawTbl.Upgrades :: { [unknown]: unknown } do
			if type(k) == "string" and EconomyConfig.Upgrades[k] ~= nil then
				local def = EconomyConfig.Upgrades[k]
				local cleanLevel = EconomyMath.sanitizeLevel(v, def.MaxLevel)
				if v ~= cleanLevel then
					table.insert(warnings, `Repaired Upgrade {k}`)
				end
				profile.Upgrades[k] = cleanLevel
			else
				table.insert(warnings, `Dropped unknown Upgrade {tostring(k)}`)
			end
		end
	elseif rawTbl.Upgrades ~= nil then
		table.insert(warnings, "Repaired non-table Upgrades")
	end

	-- UnlockedSectors (Sector1 always unlocked)
	if type(rawTbl.UnlockedSectors) == "table" then
		for k, v in rawTbl.UnlockedSectors :: { [unknown]: unknown } do
			if type(k) == "string" and SectorsConfig.ById[k] ~= nil then
				if v == true then
					profile.UnlockedSectors[k] = true
				elseif k == "Sector1_SafeWing" then
					table.insert(warnings, "Restored Sector1_SafeWing unlock")
				end
			else
				table.insert(warnings, `Dropped unknown Sector {tostring(k)}`)
			end
		end
	elseif rawTbl.UnlockedSectors ~= nil then
		table.insert(warnings, "Repaired non-table UnlockedSectors")
	end
	profile.UnlockedSectors.Sector1_SafeWing = true

	-- Capsules & Reserve (preserve unique UIDs, parse stringified JSON slot keys)
	local seenUids: { [string]: boolean } = {}
	if type(rawTbl.Capsules) == "table" then
		for k, v in rawTbl.Capsules :: { [unknown]: unknown } do
			local slotNum = if type(k) == "number"
				then k
				elseif type(k) == "string" then tonumber(k)
				else nil
			if slotNum == nil or not isFinite(slotNum) or slotNum % 1 ~= 0 or slotNum < 1 or slotNum > MAX_CAPSULES then
				table.insert(warnings, `Dropped invalid capsule slot {tostring(k)}`)
				continue
			end
			local cleanItem = sanitizeAnomaly(v, seenUids, warnings)
			if cleanItem ~= nil then
				profile.Capsules[slotNum] = cleanItem
			end
		end
	elseif rawTbl.Capsules ~= nil then
		table.insert(warnings, "Repaired non-table Capsules")
	end

	if type(rawTbl.Reserve) == "table" then
		for _, v in rawTbl.Reserve :: { unknown } do
			local cleanItem = sanitizeAnomaly(v, seenUids, warnings)
			if cleanItem ~= nil then
				table.insert(profile.Reserve, cleanItem)
			end
		end
	elseif rawTbl.Reserve ~= nil then
		table.insert(warnings, "Repaired non-table Reserve")
	end

	-- Index
	if type(rawTbl.Index) == "table" then
		for anomalyId, variants in rawTbl.Index :: { [unknown]: unknown } do
			if type(anomalyId) == "string" and AnomaliesConfig.ById[anomalyId] ~= nil and type(variants) == "table" then
				local cleanVariants: { [string]: boolean } = {}
				local anyValid = false
				for mutKey, unlocked in variants :: { [unknown]: unknown } do
					local isValidVariant = type(mutKey) == "string"
						and (mutKey == "Normal" or AnomaliesConfig.Mutations[mutKey] ~= nil)
					if isValidVariant and unlocked == true then
						cleanVariants[mutKey :: string] = true
						anyValid = true
					elseif not isValidVariant then
						table.insert(warnings, `Dropped unknown Index variant {tostring(mutKey)}`)
					end
				end
				if anyValid then
					profile.Index[anomalyId] = cleanVariants
				end
			else
				table.insert(warnings, `Dropped unknown Index anomaly {tostring(anomalyId)}`)
			end
		end
	elseif rawTbl.Index ~= nil then
		table.insert(warnings, "Repaired non-table Index")
	end

	-- Daily
	if type(rawTbl.Daily) == "table" then
		local rawDaily = rawTbl.Daily :: { [string]: unknown }
		local streak = EconomyMath.sanitizeLevel(rawDaily.Streak, MAX_DAILY_STREAK)
		if rawDaily.Streak ~= nil and rawDaily.Streak ~= streak then
			table.insert(warnings, "Repaired Daily.Streak")
		end
		local lastClaim = EconomyMath.sanitizeAmount(rawDaily.LastClaimUnix)
		if lastClaim > now then
			lastClaim = now
			table.insert(warnings, "Repaired future Daily.LastClaimUnix")
		elseif rawDaily.LastClaimUnix ~= nil and rawDaily.LastClaimUnix ~= lastClaim then
			table.insert(warnings, "Repaired Daily.LastClaimUnix")
		end
		profile.Daily = {
			Streak = streak,
			LastClaimUnix = lastClaim,
		}
	elseif rawTbl.Daily ~= nil then
		table.insert(warnings, "Repaired non-table Daily")
	end

	-- Missions
	if type(rawTbl.Missions) == "table" then
		for key, entry in rawTbl.Missions :: { [unknown]: unknown } do
			if type(key) == "string" and type(entry) == "table" then
				local m = entry :: { [string]: unknown }
				local defaultDef = DEFAULT_MISSIONS[key]
				local target = if defaultDef ~= nil
					then defaultDef.Target
					else math.max(1, EconomyMath.sanitizeAmount(m.Target))
				local rewardCash = if defaultDef ~= nil
					then defaultDef.RewardCash
					else EconomyMath.sanitizeAmount(m.RewardCash)
				local progress = math.min(EconomyMath.sanitizeAmount(m.Progress), target)
				profile.Missions[key] = {
					Progress = progress,
					Target = target,
					Claimed = m.Claimed == true,
					RewardCash = rewardCash,
				}
			end
		end
	elseif rawTbl.Missions ~= nil then
		table.insert(warnings, "Repaired non-table Missions")
	end

	-- PurchaseIds
	if type(rawTbl.PurchaseIds) == "table" then
		for k, v in rawTbl.PurchaseIds :: { [unknown]: unknown } do
			if type(k) == "string" and #k > 0 and v == true then
				profile.PurchaseIds[k] = true
			else
				table.insert(warnings, `Dropped invalid PurchaseId {tostring(k)}`)
			end
		end
	elseif rawTbl.PurchaseIds ~= nil then
		table.insert(warnings, "Repaired non-table PurchaseIds")
	end

	-- FTUEDone
	if type(rawTbl.FTUEDone) == "boolean" then
		profile.FTUEDone = rawTbl.FTUEDone
	elseif rawTbl.FTUEDone ~= nil then
		table.insert(warnings, "Repaired non-boolean FTUEDone")
	end

	-- LastSeenUnix: future, missing, non-finite, or <= 0 repairs to `now`
	local rawLastSeen = rawTbl.LastSeenUnix
	if type(rawLastSeen) ~= "number" or not isFinite(rawLastSeen) or rawLastSeen <= 0 or rawLastSeen > now then
		if rawLastSeen ~= nil then
			table.insert(warnings, "Repaired invalid or future LastSeenUnix")
		end
		profile.LastSeenUnix = now
	else
		profile.LastSeenUnix = math.floor(rawLastSeen)
	end

	return profile, warnings
end

function DataService.ComputeOfflineIncome(profile: Profile, nowUnix: number, incomePerSec: number): number
	if type(profile) ~= "table" then
		return 0
	end
	if type(nowUnix) ~= "number" or not isFinite(nowUnix) or nowUnix < 0 then
		return 0
	end
	if type(incomePerSec) ~= "number" or not isFinite(incomePerSec) or incomePerSec <= 0 then
		return 0
	end
	local lastSeen = profile.LastSeenUnix
	if type(lastSeen) ~= "number" or not isFinite(lastSeen) or lastSeen < 0 then
		return 0
	end

	local awaySeconds = nowUnix - lastSeen
	if not (awaySeconds > 0) then
		return 0
	end

	return EconomyMath.offlineIncome(
		awaySeconds,
		incomePerSec,
		EconomyConfig.Offline.MaxHours,
		EconomyConfig.Offline.Efficiency
	)
end

local function getStore(): any?
	if not IS_ROBLOX then
		return nil
	end
	local ok, store = pcall(function()
		return (DataStoreService :: DataStoreService):GetDataStore(DATASTORE_NAME)
	end)
	if ok then
		return store
	end
	return nil
end

local function isStudioApiError(errMsg: unknown): boolean
	local text = string.lower(tostring(errMsg))
	return string.find(text, "studio", 1, true) ~= nil
		or string.find(text, "not allowed", 1, true) ~= nil
		or string.find(text, "502", 1, true) ~= nil
		or string.find(text, "publish", 1, true) ~= nil
		or game.PlaceId == 0
end

local function acquireViaDataStore(store: any, key: string): (boolean, any?, boolean)
	local loadedRaw: any = nil
	local lockConflict = false

	for attempt = 1, 3 do
		lockConflict = false
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old: any)
				local attemptNow = os.time()
				if type(old) == "table" and type(old.SessionLock) == "table" then
					local lock = old.SessionLock :: SessionLock
					local age = attemptNow - (if type(lock.Timestamp) == "number" then lock.Timestamp else 0)
					if lock.JobId ~= serverSessionId and age < SESSION_LOCK_TIMEOUT_SEC then
						lockConflict = true
						return nil
					end
					loadedRaw = old.Data
				elseif type(old) == "table" then
					-- Support raw/legacy record without envelope
					loadedRaw = old
				else
					loadedRaw = nil
				end

				return {
					SessionLock = {
						JobId = serverSessionId,
						Timestamp = attemptNow,
					},
					Data = loadedRaw,
				}
			end)
		end)

		if ok and not lockConflict then
			return true, loadedRaw, false
		end
		if not ok and isStudioApiError(err) then
			return false, err, true
		end
		if attempt < 3 and IS_ROBLOX then
			task.wait(1 + attempt)
		end
	end

	return false, if lockConflict then "SessionLockedByAnotherServer" else "DataStoreReadFailed", false
end

function DataService.LoadProfile(player: any): Profile
	local userId = extractUserId(player)
	assert(userId ~= nil, "DataService.LoadProfile: invalid player")

	while inFlightLoads[userId] do
		if IS_ROBLOX then
			task.wait(0.05)
		else
			break
		end
	end

	local existing = sessions[userId]
	if existing ~= nil then
		return existing.Profile
	end

	inFlightLoads[userId] = true
	local now = os.time()
	local key = `Player_{userId}`
	local canWriteDataStore = false
	local rawData: any = nil

	if IS_ROBLOX then
		local store = getStore()
		if store ~= nil then
			local ok, resultOrErr, studioFallback = acquireViaDataStore(store, key)
			if ok then
				canWriteDataStore = true
				rawData = resultOrErr
			elseif studioFallback or (RunService :: RunService):IsStudio() then
				if not warnedMemoryFallback then
					warnedMemoryFallback = true
					warn(`[DataService] DataStore unavailable in local Studio ({tostring(resultOrErr)}); using in-memory session fallback.`)
				end
				local memRec = memoryStoreFallback[key]
				rawData = if memRec ~= nil then memRec.Data else nil
			else
				warn(`[DataService] Failed to load profile for {userId}: {tostring(resultOrErr)} (saves disabled for safety)`)
			end
		end
	else
		local memRec = memoryStoreFallback[key]
		rawData = if memRec ~= nil then memRec.Data else nil
	end

	inFlightLoads[userId] = nil

	local profile: Profile
	if rawData ~= nil then
		local sanitized, warnings = DataService.SanitizeProfile(rawData, now)
		profile = sanitized
		if #warnings > 0 and IS_ROBLOX then
			warn(`[DataService] Sanitized profile for {userId}: {table.concat(warnings, "; ")}`)
		end
	else
		profile = DataService.CreateDefaultProfile(now)
	end

	local loadedLastSeen = profile.LastSeenUnix
	sessions[userId] = {
		UserId = userId,
		Player = player,
		Profile = profile,
		CanWriteDataStore = canWriteDataStore,
		LoadedLastSeenUnix = loadedLastSeen,
		OfflineApplied = false,
	}

	if typeof(player) == "Instance" and player:IsA("Player") then
		player:SetAttribute("DataLoaded", true)
		if player.Parent == nil then
			-- Player disconnected while DataStore UpdateAsync was in flight; release lock immediately
			DataService.ReleaseProfile(player)
		end
	end

	return profile
end

function DataService.GetProfile(player: any): Profile?
	local userId = extractUserId(player)
	if userId == nil then
		return nil
	end
	local entry = sessions[userId]
	if entry == nil then
		return nil
	end
	return entry.Profile
end

function DataService.IsProfileLoaded(player: any): boolean
	return DataService.GetProfile(player) ~= nil
end

function DataService.GetLoadedLastSeenUnix(player: any): number?
	local userId = extractUserId(player)
	if userId == nil then
		return nil
	end
	local entry = sessions[userId]
	if entry == nil then
		return nil
	end
	return entry.LoadedLastSeenUnix
end

function DataService.MarkOfflineIncomeApplied(player: any, nowUnix: number?)
	local userId = extractUserId(player)
	if userId == nil then
		return
	end
	local entry = sessions[userId]
	if entry == nil then
		return
	end
	entry.OfflineApplied = true
	entry.Profile.LastSeenUnix = resolveNowUnix(nowUnix)
end

function DataService.SaveProfile(player: any, releaseLock: boolean?): boolean
	local userId = extractUserId(player)
	if userId == nil then
		return false
	end
	local entry = sessions[userId]
	if entry == nil then
		return false
	end

	local now = os.time()
	entry.Profile.LastSeenUnix = now
	local cleanSnapshot = DataService.SanitizeProfile(entry.Profile, now)

	local key = `Player_{userId}`
	local payloadData = serializeProfileForStore(cleanSnapshot)
	local nextLock: SessionLock? = if releaseLock == true
		then nil
		else {
			JobId = serverSessionId,
			Timestamp = now,
		}

	if not IS_ROBLOX or not entry.CanWriteDataStore then
		memoryStoreFallback[key] = {
			SessionLock = nextLock,
			Data = payloadData,
		}
		return true
	end

	local store = getStore()
	if store == nil then
		return false
	end

	local abortedByLock = false
	local ok, err = pcall(function()
		store:UpdateAsync(key, function(old: any)
			if type(old) == "table" and type(old.SessionLock) == "table" then
				local lock = old.SessionLock :: SessionLock
				if lock.JobId ~= serverSessionId then
					abortedByLock = true
					return nil
				end
			end
			return {
				SessionLock = nextLock,
				Data = payloadData,
			}
		end)
	end)

	if not ok then
		warn(`[DataService] Save failed for {userId}: {tostring(err)}`)
		return false
	end
	if abortedByLock then
		warn(`[DataService] Save aborted for {userId}: session lock owned by another server`)
		return false
	end
	return true
end

function DataService.ReleaseProfile(player: any)
	local userId = extractUserId(player)
	if userId == nil then
		return
	end
	if sessions[userId] ~= nil then
		DataService.SaveProfile(player, true)
		sessions[userId] = nil
	end
end

function DataService.ResetInMemoryStore()
	table.clear(sessions)
	table.clear(memoryStoreFallback)
end

function DataService.Init()
	if initialized then
		return
	end
	initialized = true
	if not IS_ROBLOX then
		return
	end

	local rs = RunService :: RunService
	if not rs:IsRunning() then
		return
	end

	local plrs = Players :: Players
	for _, player in plrs:GetPlayers() do
		task.spawn(DataService.LoadProfile, player)
	end

	plrs.PlayerAdded:Connect(function(player: Player)
		DataService.LoadProfile(player)
	end)

	plrs.PlayerRemoving:Connect(function(player: Player)
		DataService.ReleaseProfile(player)
	end)

	game:BindToClose(function()
		local activePlayers: { Player } = {}
		for _, entry in sessions do
			if typeof(entry.Player) == "Instance" and entry.Player:IsA("Player") then
				table.insert(activePlayers, entry.Player)
			end
		end
		local remaining = #activePlayers
		if remaining == 0 then
			return
		end
		for _, plr in activePlayers do
			task.spawn(function()
				DataService.ReleaseProfile(plr)
				remaining -= 1
			end)
		end
		local deadline = os.clock() + 25
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.05)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL_SEC)
			for _, entry in sessions do
				if entry.Player ~= nil then
					DataService.SaveProfile(entry.Player, false)
				end
			end
		end
	end)
end

return table.freeze(DataService)
