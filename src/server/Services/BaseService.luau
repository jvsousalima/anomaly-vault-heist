--!strict
-- BaseService.luau
-- Manages the 6 personal bases, containment capsule slots (4..18), Reserve inventory,
-- anomaly deposit/swap/sell (with Epic+ confirmation), pending cash ticks, and Studio base visuals.

local IS_ROBLOX = typeof(game) == "Instance"

local Players = if IS_ROBLOX then game:GetService("Players") else nil
local ReplicatedStorage = if IS_ROBLOX then game:GetService("ReplicatedStorage") else nil
local RunService = if IS_ROBLOX then game:GetService("RunService") else nil
local Workspace = if IS_ROBLOX then game:GetService("Workspace") else nil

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
local Signal = if IS_ROBLOX
	then (require :: any)(getPackageModule("Signal"))
	else require("../../shared/Packages/Signal")

local DataService = if IS_ROBLOX
	then (require :: any)(getSiblingService("DataService"))
	else require("./DataService")
local EconomyService = if IS_ROBLOX
	then (require :: any)(getSiblingService("EconomyService"))
	else require("./EconomyService")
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

export type TickOpts = {
	EventMult: number?,
	DoubleIncome: boolean?,
	VIP: boolean?,
	AutoCollect: boolean?,
}

local MAX_BASES = 6
local MAX_CAPSULES = 18
local INCOME_TICK_SEC = 1.0
local TOUCH_COLLECT_COOLDOWN = 0.5

local RARITY_RGB: { [string]: { number } } = {
	Common = { 185, 192, 205 },
	Uncommon = { 85, 225, 120 },
	Rare = { 65, 155, 245 },
	Epic = { 165, 70, 245 },
	Legendary = { 255, 165, 35 },
	Mythic = { 240, 40, 85 },
	Cosmic = { 135, 90, 255 },
}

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

local function extractPlayerKey(player: unknown): number?
	if typeof(player) == "Instance" and player:IsA("Player") then
		return player.UserId
	end
	if type(player) == "table" then
		local uid = (player :: { UserId: unknown }).UserId
		if type(uid) == "number" and isFinite(uid) then
			return uid
		end
	end
	return nil
end

local function profileHasUid(profile: Profile, uid: string): boolean
	for slot = 1, MAX_CAPSULES do
		local item = profile.Capsules[slot]
		if item ~= nil and item.Uid == uid then
			return true
		end
	end
	for _, item in profile.Reserve do
		if item.Uid == uid then
			return true
		end
	end
	return false
end

local baseOwners: { [number]: any } = {}
local playerBaseByUserId: { [number]: number } = {}
local lastTouchCollectByBase: { [number]: number } = {}
local baseActionLimiter = RateLimiter.new(12, 6)
local capsuleInteractHandler: ((player: any, baseIndex: number, slotIndex: number) -> boolean)? = nil
local eventMultProvider: () -> number = function(): number
	return 1
end
local studioBindingsWired = false
local initialized = false
local wireStudioBaseInteractions: () -> ()

local BaseService = {}
BaseService.BaseUpdated = createSignal()
BaseService.CashCollected = createSignal()

function BaseService.SetCapsuleInteractHandler(fn: ((player: any, baseIndex: number, slotIndex: number) -> boolean)?)
	capsuleInteractHandler = fn
end

function BaseService.SetEventMultProvider(fn: () -> number)
	eventMultProvider = fn
end

function BaseService.GetUnlockedSlotCount(profile: Profile, hasVaultPass: boolean?): number
	return EconomyService.GetUnlockedSlotCount(profile, hasVaultPass)
end

function BaseService.GetBaseIndex(player: any): number?
	local uid = extractPlayerKey(player)
	if uid == nil then
		return nil
	end
	return playerBaseByUserId[uid]
end

function BaseService.GetBaseOwner(baseIndex: number): any?
	if type(baseIndex) ~= "number" or baseIndex < 1 or baseIndex > MAX_BASES then
		return nil
	end
	return baseOwners[baseIndex]
end

local function getBaseModel(baseIndex: number): Model?
	if not IS_ROBLOX then
		return nil
	end
	local facility = (Workspace :: Workspace):FindFirstChild("Facility")
	if facility == nil then
		return nil
	end
	local bases = facility:FindFirstChild("Bases")
	if bases == nil then
		return nil
	end
	local baseModel = bases:FindFirstChild(`Base_{baseIndex}`)
	if baseModel ~= nil and baseModel:IsA("Model") then
		return baseModel
	end
	return nil
end

function BaseService.GetBaseSpawnCFrame(baseIndex: number): CFrame?
	local baseModel = getBaseModel(baseIndex)
	if baseModel == nil then
		return nil
	end
	local sp = baseModel:FindFirstChild("SpawnPoint")
	if sp ~= nil and sp:IsA("BasePart") then
		return sp.CFrame + Vector3.new(0, 3, 0)
	end
	return nil
end

function BaseService.RefreshBaseVisuals(baseIndex: number)
	if not IS_ROBLOX then
		return
	end
	local baseModel = getBaseModel(baseIndex)
	if baseModel == nil then
		return
	end

	local owner = baseOwners[baseIndex]
	local profile: Profile? = if owner ~= nil then DataService.GetProfile(owner) else nil
	local hasVaultPass = if owner ~= nil then EconomyService.HasPass(owner, "VaultExpansion") else false
	local unlockedCount = if profile ~= nil
		then EconomyService.GetUnlockedSlotCount(profile, hasVaultPass)
		else EconomyConfig.StarterSlots

	-- Update FacadeSign
	local facadeSign = baseModel:FindFirstChild("FacadeSign")
	local facadeGui = if facadeSign ~= nil then facadeSign:FindFirstChild("FacadeSignGui") else nil
	local boardFrame = if facadeGui ~= nil then facadeGui:FindFirstChild("BoardFrame") else nil
	if boardFrame ~= nil then
		local ownerLabel = boardFrame:FindFirstChild("OwnerLabel")
		local incomeLabel = boardFrame:FindFirstChild("IncomeLabel")
		local rebirthLabel = boardFrame:FindFirstChild("RebirthLabel")

		if ownerLabel ~= nil and ownerLabel:IsA("TextLabel") then
			if owner ~= nil and ((typeof(owner) == "Instance" and owner:IsA("Player")) or (type(owner) == "table" and type((owner :: { Name: unknown }).Name) == "string")) then
				ownerLabel.Text = string.upper((owner :: { Name: string }).Name)
			else
				ownerLabel.Text = `BASE #{baseIndex} — DISPONÍVEL`
			end
		end
		if incomeLabel ~= nil and incomeLabel:IsA("TextLabel") then
			local rate = if profile ~= nil then EconomyService.GetPlayerIncomePerSec(owner, profile) else 0
			incomeLabel.Text = `${EconomyMath.formatNumber(rate)} / seg`
		end
		if rebirthLabel ~= nil and rebirthLabel:IsA("TextLabel") then
			local rb = if profile ~= nil then profile.Rebirths else 0
			rebirthLabel.Text = `{rb} Rebirths`
		end
	end

	-- Update CollectPad billboard
	local collectPad = baseModel:FindFirstChild("CollectPad")
	if collectPad ~= nil then
		local bb = collectPad:FindFirstChild("CollectBillboard")
		local bbFrame = if bb ~= nil then bb:FindFirstChildOfClass("Frame") else nil
		local collectLabel = if bbFrame ~= nil then bbFrame:FindFirstChild("CollectLabel") else nil
		if collectLabel ~= nil and collectLabel:IsA("TextLabel") then
			local pending = if profile ~= nil then EconomyMath.sanitizeAmount(profile.PendingBaseCash) else 0
			collectLabel.Text = if pending > 0
				then `COLETAR: ${EconomyMath.formatNumber(pending)}`
				else "COLETAR TUDO"
		end
	end

	-- Update Capsules
	local capsulesFolder = baseModel:FindFirstChild("Capsules")
	if capsulesFolder ~= nil then
		for slotIndex = 1, MAX_CAPSULES do
			local capsule = capsulesFolder:FindFirstChild(`Capsule_{slotIndex}`)
			if capsule == nil or not capsule:IsA("Model") then
				continue
			end
			local unlocked = slotIndex <= unlockedCount
			local anomaly: AnomalyInstance? = if profile ~= nil then profile.Capsules[slotIndex] else nil

			capsule:SetAttribute("Locked", not unlocked)
			capsule:SetAttribute("AnomalyUid", if anomaly ~= nil then anomaly.Uid else "")
			capsule:SetAttribute("AnomalyId", if anomaly ~= nil then anomaly.Id else "")
			capsule:SetAttribute("Mutation", if anomaly ~= nil and anomaly.Mutation ~= nil then anomaly.Mutation else "")
			capsule:SetAttribute(
				"IncomePerSec",
				if anomaly ~= nil then EconomyService.GetAnomalyIncomePerSec(anomaly) else 0
			)

			local statusRing = capsule:FindFirstChild("StatusRing")
			if statusRing ~= nil and statusRing:IsA("BasePart") then
				if not unlocked then
					statusRing.Color = Color3.fromRGB(100, 110, 135)
				elseif anomaly ~= nil then
					local def = AnomaliesConfig.ById[anomaly.Id]
					local rgb = if def ~= nil then RARITY_RGB[def.Rarity] else nil
					statusRing.Color = if rgb ~= nil
						then Color3.fromRGB(rgb[1], rgb[2], rgb[3])
						else Color3.fromRGB(50, 230, 130)
				else
					statusRing.Color = Color3.fromRGB(50, 230, 130)
				end
			end

			local glassDome = capsule:FindFirstChild("GlassDome")
			if glassDome ~= nil and glassDome:IsA("BasePart") then
				glassDome.Transparency = if unlocked then 0.72 else 0.86
			end

			local emissive = capsule:FindFirstChild("Emissive")
			if emissive ~= nil and emissive:IsA("BasePart") then
				emissive.Color = if unlocked then Color3.fromRGB(70, 235, 255) else Color3.fromRGB(95, 105, 130)
			end

			local anchorPart = capsule:FindFirstChild("AnchorPart")
			local prompt = if anchorPart ~= nil then anchorPart:FindFirstChild("CapsulePrompt") else nil
			if prompt ~= nil and prompt:IsA("ProximityPrompt") then
				if not unlocked then
					local slotPrice = EconomyConfig.CapsuleSlotPrices[slotIndex]
					prompt.ActionText = if slotPrice ~= nil
						then `Desbloquear (${EconomyMath.formatNumber(slotPrice)})`
						else "Bloqueada (Rebirth / Passe)"
				elseif anomaly ~= nil then
					local def = AnomaliesConfig.ById[anomaly.Id]
					prompt.ActionText = if def ~= nil then `Gerenciar {def.DisplayName}` else "Gerenciar Cápsula"
				else
					prompt.ActionText = "Depositar / Gerenciar"
				end
			end
		end
	end
end

function BaseService.RefreshPlayerBase(player: any)
	local baseIndex = BaseService.GetBaseIndex(player)
	if baseIndex ~= nil then
		BaseService.RefreshBaseVisuals(baseIndex)
	end
end

function BaseService.AssignBase(player: any): number?
	local uid = extractPlayerKey(player)
	if uid == nil then
		return nil
	end
	local existing = playerBaseByUserId[uid]
	if existing ~= nil then
		return existing
	end

	if IS_ROBLOX and (RunService :: RunService):IsRunning() then
		wireStudioBaseInteractions()
	end

	for baseIndex = 1, MAX_BASES do
		if baseOwners[baseIndex] == nil then
			baseOwners[baseIndex] = player
			playerBaseByUserId[uid] = baseIndex
			if typeof(player) == "Instance" and player:IsA("Player") then
				player:SetAttribute("BaseIndex", baseIndex)
			end
			BaseService.RefreshBaseVisuals(baseIndex)
			BaseService.BaseUpdated:Fire(baseIndex, player)
			return baseIndex
		end
	end

	return nil
end

function BaseService.ReleaseBase(player: any)
	local uid = extractPlayerKey(player)
	if uid == nil then
		return
	end
	local baseIndex = playerBaseByUserId[uid]
	if baseIndex == nil then
		return
	end
	playerBaseByUserId[uid] = nil
	if baseOwners[baseIndex] == player then
		baseOwners[baseIndex] = nil
	else
		local ownerUid = extractPlayerKey(baseOwners[baseIndex])
		if ownerUid == uid then
			baseOwners[baseIndex] = nil
		end
	end
	if typeof(player) == "Instance" and player:IsA("Player") then
		player:SetAttribute("BaseIndex", nil)
	end
	BaseService.RefreshBaseVisuals(baseIndex)
	BaseService.BaseUpdated:Fire(baseIndex, nil)
end

function BaseService.DepositAnomalyToProfile(
	profile: Profile,
	anomaly: AnomalyInstance,
	hasVaultPass: boolean?,
	preferredSlot: number?
): (boolean, string, number?)
	if type(profile) ~= "table" or type(anomaly) ~= "table" then
		return false, "InvalidInput", nil
	end
	if type(anomaly.Id) ~= "string" or AnomaliesConfig.ById[anomaly.Id] == nil then
		return false, "UnknownAnomaly", nil
	end
	if type(anomaly.Uid) ~= "string" or #anomaly.Uid == 0 then
		return false, "InvalidUid", nil
	end
	if profileHasUid(profile, anomaly.Uid) then
		return false, "DuplicateUid", nil
	end

	local cleanMutation: string? = nil
	if anomaly.Mutation ~= nil and type(anomaly.Mutation) == "string" and AnomaliesConfig.Mutations[anomaly.Mutation] ~= nil then
		cleanMutation = anomaly.Mutation
	end

	local cleanItem: AnomalyInstance = {
		Uid = anomaly.Uid,
		Id = anomaly.Id,
		Mutation = cleanMutation,
		FromPaidRandom = anomaly.FromPaidRandom == true,
	}

	local unlockedCount = EconomyService.GetUnlockedSlotCount(profile, hasVaultPass == true)

	if type(preferredSlot) == "number" and isFinite(preferredSlot) and preferredSlot % 1 == 0 then
		if preferredSlot >= 1 and preferredSlot <= unlockedCount and profile.Capsules[preferredSlot] == nil then
			profile.Capsules[preferredSlot] = cleanItem
			return true, "Capsule", preferredSlot
		end
	end

	for slot = 1, unlockedCount do
		if profile.Capsules[slot] == nil then
			profile.Capsules[slot] = cleanItem
			return true, "Capsule", slot
		end
	end

	table.insert(profile.Reserve, cleanItem)
	return true, "Reserve", nil
end

function BaseService.MoveCapsuleToReserve(profile: Profile, slotIndex: number): (boolean, string?)
	if type(profile) ~= "table" or type(slotIndex) ~= "number" or not isFinite(slotIndex) or slotIndex % 1 ~= 0 then
		return false, "InvalidSlot"
	end
	if slotIndex < 1 or slotIndex > MAX_CAPSULES then
		return false, "SlotOutOfRange"
	end
	local occupant = profile.Capsules[slotIndex]
	if occupant == nil then
		return false, "EmptySlot"
	end
	profile.Capsules[slotIndex] = nil
	table.insert(profile.Reserve, occupant)
	return true, nil
end

function BaseService.EquipFromReserve(
	profile: Profile,
	reserveUid: string,
	slotIndex: number,
	hasVaultPass: boolean?
): (boolean, string?)
	if type(profile) ~= "table" or type(reserveUid) ~= "string" or #reserveUid == 0 then
		return false, "InvalidUid"
	end
	if type(slotIndex) ~= "number" or not isFinite(slotIndex) or slotIndex % 1 ~= 0 then
		return false, "InvalidSlot"
	end
	local unlockedCount = EconomyService.GetUnlockedSlotCount(profile, hasVaultPass == true)
	if slotIndex < 1 or slotIndex > unlockedCount then
		return false, "SlotLocked"
	end

	local foundIndex: number? = nil
	for idx, item in profile.Reserve do
		if item.Uid == reserveUid then
			foundIndex = idx
			break
		end
	end
	if foundIndex == nil then
		return false, "NotInReserve"
	end

	local toEquip = profile.Reserve[foundIndex]
	local currentOccupant = profile.Capsules[slotIndex]
	if currentOccupant ~= nil then
		profile.Reserve[foundIndex] = currentOccupant
	else
		table.remove(profile.Reserve, foundIndex)
	end
	profile.Capsules[slotIndex] = toEquip
	return true, nil
end

function BaseService.SellAnomalyFromProfile(
	profile: Profile,
	source: unknown,
	targetKey: unknown,
	confirmedEpic: unknown
): (boolean, number, string?)
	if type(profile) ~= "table" then
		return false, 0, "InvalidProfile"
	end
	if source ~= "Capsule" and source ~= "Reserve" then
		return false, 0, "InvalidSource"
	end

	local anomaly: AnomalyInstance? = nil
	local reserveIndex: number? = nil
	local capsuleSlot: number? = nil

	if source == "Capsule" then
		if type(targetKey) ~= "number" or not isFinite(targetKey) or targetKey % 1 ~= 0 then
			return false, 0, "InvalidSlot"
		end
		if targetKey < 1 or targetKey > MAX_CAPSULES then
			return false, 0, "SlotOutOfRange"
		end
		capsuleSlot = targetKey
		anomaly = profile.Capsules[targetKey]
	else
		if type(targetKey) ~= "string" or #targetKey == 0 then
			return false, 0, "InvalidUid"
		end
		for idx, item in profile.Reserve do
			if item.Uid == targetKey then
				reserveIndex = idx
				anomaly = item
				break
			end
		end
	end

	if anomaly == nil then
		return false, 0, "AnomalyNotFound"
	end

	local def = AnomaliesConfig.ById[anomaly.Id]
	local rarityOrder = if def ~= nil then (AnomaliesConfig.RarityOrder[def.Rarity] or 1) else 1
	local epicOrder = AnomaliesConfig.RarityOrder.Epic or 4
	if rarityOrder >= epicOrder and confirmedEpic ~= true then
		return false, 0, "ConfirmationRequired"
	end

	local effectiveIncome = EconomyService.GetAnomalyIncomePerSec(anomaly)
	local payout = math.floor(effectiveIncome * EconomyConfig.SellValueMultiplierSeconds)

	if source == "Capsule" then
		profile.Capsules[capsuleSlot :: number] = nil
	else
		table.remove(profile.Reserve, reserveIndex :: number)
	end

	if payout > 0 then
		EconomyService.AddCash(profile, payout)
	end

	return true, payout, nil
end

function BaseService.TickIncome(profile: Profile, dt: number, opts: TickOpts?): number
	if type(profile) ~= "table" or type(dt) ~= "number" or not isFinite(dt) or dt <= 0 then
		return 0
	end

	local rate = EconomyService.GetIncomePerSec(profile, opts)
	if rate <= 0 then
		if opts ~= nil and opts.AutoCollect == true and isFinite(profile.PendingBaseCash) and profile.PendingBaseCash > 0 then
			BaseService.CollectPendingCash(profile)
		end
		return 0
	end

	local gained = rate * dt
	if not isFinite(gained) or gained <= 0 then
		return 0
	end

	if opts ~= nil and opts.AutoCollect == true then
		if isFinite(profile.PendingBaseCash) and profile.PendingBaseCash > 0 then
			BaseService.CollectPendingCash(profile)
		end
		EconomyService.AddCash(profile, gained)
		return gained
	end

	local currentPending = if isFinite(profile.PendingBaseCash) and profile.PendingBaseCash >= 0
		then profile.PendingBaseCash
		else 0
	local nextPending = currentPending + gained
	if isFinite(nextPending) then
		profile.PendingBaseCash = nextPending
	end
	return gained
end

function BaseService.CollectPendingCash(profile: Profile): number
	if type(profile) ~= "table" then
		return 0
	end
	local pending = profile.PendingBaseCash
	if type(pending) ~= "number" or not isFinite(pending) or pending <= 0 then
		profile.PendingBaseCash = 0
		return 0
	end
	profile.PendingBaseCash = 0
	EconomyService.AddCash(profile, pending)
	return pending
end

local function notifyBaseMutation(player: any)
	BaseService.RefreshPlayerBase(player)
	EconomyService.SyncProfileToClient(player)
	local profile = DataService.GetProfile(player)
	if profile ~= nil then
		EconomyService.ProfileChanged:Fire(player, profile)
	end
	local baseIndex = BaseService.GetBaseIndex(player)
	if baseIndex ~= nil then
		BaseService.BaseUpdated:Fire(baseIndex, player)
	end
end

function BaseService.DepositAnomaly(player: any, anomaly: AnomalyInstance, preferredSlot: number?): (boolean, string, number?)
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded", nil
	end
	local hasVaultPass = EconomyService.HasPass(player, "VaultExpansion")
	local ok, where, slot = BaseService.DepositAnomalyToProfile(profile, anomaly, hasVaultPass, preferredSlot)
	if ok then
		notifyBaseMutation(player)
	end
	return ok, where, slot
end

function BaseService.MoveToReserve(player: any, slotIndex: number): (boolean, string?)
	local uid = extractPlayerKey(player)
	if uid == nil or not baseActionLimiter:allow(uid) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local ok, err = BaseService.MoveCapsuleToReserve(profile, slotIndex)
	if ok then
		notifyBaseMutation(player)
	end
	return ok, err
end

function BaseService.EquipFromReservePlayer(player: any, reserveUid: string, slotIndex: number): (boolean, string?)
	local uid = extractPlayerKey(player)
	if uid == nil or not baseActionLimiter:allow(uid) then
		return false, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, "ProfileNotLoaded"
	end
	local hasVaultPass = EconomyService.HasPass(player, "VaultExpansion")
	local ok, err = BaseService.EquipFromReserve(profile, reserveUid, slotIndex, hasVaultPass)
	if ok then
		notifyBaseMutation(player)
	end
	return ok, err
end

function BaseService.SellAnomaly(
	player: any,
	source: unknown,
	targetKey: unknown,
	confirmedEpic: unknown
): (boolean, number, string?)
	local uid = extractPlayerKey(player)
	if uid == nil or not baseActionLimiter:allow(uid) then
		return false, 0, "RateLimited"
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return false, 0, "ProfileNotLoaded"
	end
	local ok, payout, err = BaseService.SellAnomalyFromProfile(profile, source, targetKey, confirmedEpic)
	if ok then
		notifyBaseMutation(player)
	end
	return ok, payout, err
end

function BaseService.CollectPlayerCash(player: any): number
	local uid = extractPlayerKey(player)
	if uid == nil or not baseActionLimiter:allow(uid) then
		return 0
	end
	local profile = DataService.GetProfile(player)
	if profile == nil then
		return 0
	end
	local collected = BaseService.CollectPendingCash(profile)
	if collected > 0 then
		BaseService.CashCollected:Fire(player, collected)
		notifyBaseMutation(player)
	end
	return collected
end

function BaseService.ClearRateLimit(player: any)
	local uid = extractPlayerKey(player)
	if uid ~= nil then
		baseActionLimiter:clear(uid)
	end
end

wireStudioBaseInteractions = function()
	if studioBindingsWired or not IS_ROBLOX then
		return
	end
	local facility = (Workspace :: Workspace):FindFirstChild("Facility")
	if facility == nil or facility:FindFirstChild("Bases") == nil then
		return
	end
	studioBindingsWired = true

	for baseIndex = 1, MAX_BASES do
		local baseModel = getBaseModel(baseIndex)
		if baseModel == nil then
			continue
		end

		local collectPad = baseModel:FindFirstChild("CollectPad")
		if collectPad ~= nil and collectPad:IsA("BasePart") then
			collectPad.Touched:Connect(function(hit: BasePart)
				local owner = baseOwners[baseIndex]
				if owner == nil or typeof(owner) ~= "Instance" or not owner:IsA("Player") then
					return
				end
				local character = hit.Parent
				if character == nil or character ~= owner.Character then
					return
				end
				local now = os.clock()
				if now - (lastTouchCollectByBase[baseIndex] or 0) < TOUCH_COLLECT_COOLDOWN then
					return
				end
				lastTouchCollectByBase[baseIndex] = now
				BaseService.CollectPlayerCash(owner)
			end)

			local collectPrompt = collectPad:FindFirstChild("CollectPrompt")
			if collectPrompt ~= nil and collectPrompt:IsA("ProximityPrompt") then
				collectPrompt.Triggered:Connect(function(player: Player)
					if baseOwners[baseIndex] ~= player then
						return
					end
					BaseService.CollectPlayerCash(player)
				end)
			end
		end

		local capsulesFolder = baseModel:FindFirstChild("Capsules")
		if capsulesFolder ~= nil then
			for slotIndex = 1, MAX_CAPSULES do
				local capsule = capsulesFolder:FindFirstChild(`Capsule_{slotIndex}`)
				local anchorPart = if capsule ~= nil then capsule:FindFirstChild("AnchorPart") else nil
				local prompt = if anchorPart ~= nil then anchorPart:FindFirstChild("CapsulePrompt") else nil
				if prompt ~= nil and prompt:IsA("ProximityPrompt") then
					prompt.Triggered:Connect(function(player: Player)
						if baseOwners[baseIndex] ~= player then
							return
						end
						if capsuleInteractHandler ~= nil then
							local handled = capsuleInteractHandler(player, baseIndex, slotIndex)
							if handled then
								return
							end
						end

						local profile = DataService.GetProfile(player)
						if profile == nil then
							return
						end
						local hasVaultPass = EconomyService.HasPass(player, "VaultExpansion")
						local unlockedCount = EconomyService.GetUnlockedSlotCount(profile, hasVaultPass)
						if slotIndex > unlockedCount then
							local nextCashSlot = EconomyConfig.StarterSlots + profile.CashSlotsBought + 1
							if slotIndex == nextCashSlot and profile.CashSlotsBought < EconomyConfig.MaxCashSlots then
								EconomyService.BuyCapsuleSlot(player)
							end
							return
						end

						local remote = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.BaseUpdated)
						if remote ~= nil then
							remote:FireClient(player, {
								Action = "InspectCapsule",
								BaseIndex = baseIndex,
								SlotIndex = slotIndex,
								Anomaly = profile.Capsules[slotIndex],
							})
						end
					end)
				end
			end
		end
	end
end

function BaseService.Init()
	if initialized then
		return
	end
	initialized = true
	RemoteBootstrap.EnsureRemotes()

	local collectEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.CollectPendingCash)
	if collectEvent ~= nil then
		collectEvent.OnServerEvent:Connect(function(player: Player)
			BaseService.CollectPlayerCash(player)
		end)
	end

	local moveEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.MoveCapsuleToReserve)
	if moveEvent ~= nil then
		moveEvent.OnServerEvent:Connect(function(player: Player, slotIndex: unknown)
			if type(slotIndex) ~= "number" then
				return
			end
			BaseService.MoveToReserve(player, slotIndex)
		end)
	end

	local equipEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.EquipFromReserve)
	if equipEvent ~= nil then
		equipEvent.OnServerEvent:Connect(function(player: Player, reserveUid: unknown, slotIndex: unknown)
			if type(reserveUid) ~= "string" or type(slotIndex) ~= "number" then
				return
			end
			BaseService.EquipFromReservePlayer(player, reserveUid, slotIndex)
		end)
	end

	local sellEvent = RemoteBootstrap.GetRemoteEvent(RemoteBootstrap.Names.SellAnomaly)
	if sellEvent ~= nil then
		sellEvent.OnServerEvent:Connect(function(player: Player, source: unknown, targetKey: unknown, confirmedEpic: unknown)
			BaseService.SellAnomaly(player, source, targetKey, confirmedEpic == true)
		end)
	end

	EconomyService.ProfileChanged:Connect(function(player: any)
		BaseService.RefreshPlayerBase(player)
	end)

	if not IS_ROBLOX then
		return
	end

	local rs = RunService :: RunService
	if not rs:IsRunning() then
		return
	end

	wireStudioBaseInteractions()

	local plrs = Players :: Players
	local function onPlayerJoined(player: Player)
		DataService.LoadProfile(player)
		local baseIdx = BaseService.AssignBase(player)
		EconomyService.GrantOfflineIncome(player)
		if baseIdx ~= nil then
			BaseService.RefreshBaseVisuals(baseIdx)
		end

		local function spawnAtBase(character: Model)
			local idx = BaseService.GetBaseIndex(player)
			if idx == nil then
				return
			end
			local spawnCF = BaseService.GetBaseSpawnCFrame(idx)
			if spawnCF ~= nil then
				task.defer(function()
					if character.Parent ~= nil then
						character:PivotTo(spawnCF)
					end
				end)
			end
		end

		if player.Character ~= nil then
			spawnAtBase(player.Character)
		end
		player.CharacterAdded:Connect(spawnAtBase)
	end

	for _, player in plrs:GetPlayers() do
		task.spawn(onPlayerJoined, player)
	end
	plrs.PlayerAdded:Connect(onPlayerJoined)
	plrs.PlayerRemoving:Connect(function(player: Player)
		BaseService.ClearRateLimit(player)
		BaseService.ReleaseBase(player)
	end)

	-- Income tick loop (1 Hz)
	local accum = 0
	rs.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < INCOME_TICK_SEC then
			return
		end
		local stepDt = accum
		accum = 0
		local eventMult = eventMultProvider()

		for _, player in plrs:GetPlayers() do
			local profile = DataService.GetProfile(player)
			if profile == nil then
				continue
			end
			local gained = BaseService.TickIncome(profile, stepDt, {
				EventMult = eventMult,
				DoubleIncome = EconomyService.HasPass(player, "DoubleIncome"),
				VIP = EconomyService.HasPass(player, "VIP"),
				AutoCollect = EconomyService.HasPass(player, "AutoCollect"),
			})
			if gained > 0 then
				BaseService.RefreshPlayerBase(player)
				EconomyService.SyncProfileToClient(player)
			end
		end
	end)
end

return table.freeze(BaseService)
