--!strict
-- RemoteBootstrap.luau
-- Creates and types ReplicatedStorage.Remotes for all server services and client controllers.
-- Works natively in Roblox Studio and provides a lightweight mock container under Lune.

local IS_ROBLOX = typeof(game) == "Instance"
local ReplicatedStorage = if IS_ROBLOX then game:GetService("ReplicatedStorage") else nil

export type RemoteClassName = "RemoteEvent" | "RemoteFunction"

export type RemoteSpec = {
	Name: string,
	ClassName: RemoteClassName,
	Category: string,
}

export type MockSignal = {
	Connect: (self: MockSignal, fn: (...any) -> ()) -> { Connected: boolean, Disconnect: (self: any) -> () },
	Fire: (self: MockSignal, ...any) -> (),
}

export type MockRemote = {
	Name: string,
	ClassName: string,
	IsA: (self: MockRemote, className: string) -> boolean,
	OnServerEvent: MockSignal,
	OnServerInvoke: ((player: any, ...any) -> ...any)?,
	FireClient: (self: MockRemote, player: any, ...any) -> (),
	FireAllClients: (self: MockRemote, ...any) -> (),
}

export type MockFolder = {
	Name: string,
	FindFirstChild: (self: MockFolder, name: string) -> MockRemote?,
	WaitForChild: (self: MockFolder, name: string, timeout: number?) -> MockRemote?,
	GetChildren: (self: MockFolder) -> { MockRemote },
}

local NAMES = table.freeze({
	-- Economy
	BuyUpgrade = "BuyUpgrade",
	UnlockSector = "UnlockSector",
	BuyCapsuleSlot = "BuyCapsuleSlot",
	RequestRebirth = "RequestRebirth",
	ProfileSync = "ProfileSync",
	GetProfile = "GetProfile",
	OfflineIncomeToast = "OfflineIncomeToast",

	-- Base
	CollectPendingCash = "CollectPendingCash",
	MoveCapsuleToReserve = "MoveCapsuleToReserve",
	EquipFromReserve = "EquipFromReserve",
	SellAnomaly = "SellAnomaly",
	DepositCarried = "DepositCarried",
	BaseUpdated = "BaseUpdated",

	-- Extraction
	PickupAnomaly = "PickupAnomaly",
	TeleportToSector = "TeleportToSector",
	RequestReturnBase = "RequestReturnBase",
	DropCarriedLoot = "DropCarriedLoot",
	ExtractionState = "ExtractionState",
	WorldSpawnsSync = "WorldSpawnsSync",
	SecurityAlert = "SecurityAlert",

	-- Events
	GlobalEventState = "GlobalEventState",
	GlobalEventBanner = "GlobalEventBanner",

	-- Monetization
	RequestMockPurchase = "RequestMockPurchase",
	PromptPurchase = "PromptPurchase",
	PolicyInfoSync = "PolicyInfoSync",
	PurchaseFeedback = "PurchaseFeedback",

	-- Trade
	SendTradeInvite = "SendTradeInvite",
	RespondTradeInvite = "RespondTradeInvite",
	SetTradeOffer = "SetTradeOffer",
	SetTradeReady = "SetTradeReady",
	CancelTrade = "CancelTrade",
	TradeStateSync = "TradeStateSync",
	SetTradeOptOut = "SetTradeOptOut",

	-- Retention
	ClaimDailyReward = "ClaimDailyReward",
	CompleteFTUE = "CompleteFTUE",
	RetentionSync = "RetentionSync",
})

local SPECS: { RemoteSpec } = table.freeze({
	-- Economy
	table.freeze({ Name = NAMES.BuyUpgrade, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.UnlockSector, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.BuyCapsuleSlot, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.RequestRebirth, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.ProfileSync, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.GetProfile, ClassName = "RemoteFunction" :: RemoteClassName, Category = "Economy" }),
	table.freeze({ Name = NAMES.OfflineIncomeToast, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Economy" }),

	-- Base
	table.freeze({ Name = NAMES.CollectPendingCash, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),
	table.freeze({ Name = NAMES.MoveCapsuleToReserve, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),
	table.freeze({ Name = NAMES.EquipFromReserve, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),
	table.freeze({ Name = NAMES.SellAnomaly, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),
	table.freeze({ Name = NAMES.DepositCarried, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),
	table.freeze({ Name = NAMES.BaseUpdated, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Base" }),

	-- Extraction
	table.freeze({ Name = NAMES.PickupAnomaly, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.TeleportToSector, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.RequestReturnBase, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.DropCarriedLoot, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.ExtractionState, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.WorldSpawnsSync, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),
	table.freeze({ Name = NAMES.SecurityAlert, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Extraction" }),

	-- Events
	table.freeze({ Name = NAMES.GlobalEventState, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Events" }),
	table.freeze({ Name = NAMES.GlobalEventBanner, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Events" }),

	-- Monetization
	table.freeze({ Name = NAMES.RequestMockPurchase, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Monetization" }),
	table.freeze({ Name = NAMES.PromptPurchase, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Monetization" }),
	table.freeze({ Name = NAMES.PolicyInfoSync, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Monetization" }),
	table.freeze({ Name = NAMES.PurchaseFeedback, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Monetization" }),

	-- Trade
	table.freeze({ Name = NAMES.SendTradeInvite, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.RespondTradeInvite, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.SetTradeOffer, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.SetTradeReady, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.CancelTrade, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.TradeStateSync, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),
	table.freeze({ Name = NAMES.SetTradeOptOut, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Trade" }),

	-- Retention
	table.freeze({ Name = NAMES.ClaimDailyReward, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Retention" }),
	table.freeze({ Name = NAMES.CompleteFTUE, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Retention" }),
	table.freeze({ Name = NAMES.RetentionSync, ClassName = "RemoteEvent" :: RemoteClassName, Category = "Retention" }),
})

local mockFolderCache: MockFolder? = nil
local mockChildrenMap: { [string]: MockRemote } = {}

local function createMockSignal(): MockSignal
	local listeners: { [(...any) -> ()]: boolean } = {}
	return {
		Connect = function(_self: MockSignal, fn: (...any) -> ())
			listeners[fn] = true
			local conn = { Connected = true }
			function conn:Disconnect()
				conn.Connected = false
				listeners[fn] = nil
			end
			return conn
		end,
		Fire = function(_self: MockSignal, ...: any)
			for fn in listeners do
				fn(...)
			end
		end,
	}
end

local function createMockRemote(spec: RemoteSpec): MockRemote
	return {
		Name = spec.Name,
		ClassName = spec.ClassName,
		IsA = function(self: MockRemote, className: string): boolean
			return self.ClassName == className or className == "Instance"
		end,
		OnServerEvent = createMockSignal(),
		OnServerInvoke = nil,
		FireClient = function(_self: MockRemote, _player: any, ...: any) end,
		FireAllClients = function(_self: MockRemote, ...: any) end,
	}
end

local RemoteBootstrap = {}
RemoteBootstrap.Names = NAMES
RemoteBootstrap.Specs = SPECS

function RemoteBootstrap.EnsureRemotes(): any
	if not IS_ROBLOX then
		if mockFolderCache ~= nil then
			return mockFolderCache
		end
		table.clear(mockChildrenMap)
		local childrenList: { MockRemote } = {}
		for _, spec in SPECS do
			local mockRemote = createMockRemote(spec)
			mockChildrenMap[spec.Name] = mockRemote
			table.insert(childrenList, mockRemote)
		end
		local folder: MockFolder = {
			Name = "Remotes",
			FindFirstChild = function(_self: MockFolder, name: string): MockRemote?
				return mockChildrenMap[name]
			end,
			WaitForChild = function(_self: MockFolder, name: string, _timeout: number?): MockRemote?
				return mockChildrenMap[name]
			end,
			GetChildren = function(_self: MockFolder): { MockRemote }
				return table.clone(childrenList)
			end,
		}
		mockFolderCache = folder
		return folder
	end

	local rs = ReplicatedStorage :: ReplicatedStorage
	local existing = rs:FindFirstChild("Remotes")
	local remotesFolder: Folder
	if existing ~= nil and existing:IsA("Folder") then
		remotesFolder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		local created = Instance.new("Folder")
		created.Name = "Remotes"
		created.Parent = rs
		remotesFolder = created
	end

	for _, spec in SPECS do
		local child = remotesFolder:FindFirstChild(spec.Name)
		if child ~= nil and not child:IsA(spec.ClassName) then
			child:Destroy()
			child = nil
		end
		if child == nil then
			local remote = Instance.new(spec.ClassName)
			remote.Name = spec.Name
			remote.Parent = remotesFolder
		end
	end

	return remotesFolder
end

function RemoteBootstrap.GetRemoteEvent(name: string): RemoteEvent?
	local folder = RemoteBootstrap.EnsureRemotes()
	local child = folder:FindFirstChild(name)
	if child == nil then
		return nil
	end
	if IS_ROBLOX then
		if typeof(child) == "Instance" and child:IsA("RemoteEvent") then
			return child
		end
		return nil
	end
	if child:IsA("RemoteEvent") then
		return (child :: any) :: RemoteEvent
	end
	return nil
end

function RemoteBootstrap.GetRemoteFunction(name: string): RemoteFunction?
	local folder = RemoteBootstrap.EnsureRemotes()
	local child = folder:FindFirstChild(name)
	if child == nil then
		return nil
	end
	if IS_ROBLOX then
		if typeof(child) == "Instance" and child:IsA("RemoteFunction") then
			return child
		end
		return nil
	end
	if child:IsA("RemoteFunction") then
		return (child :: any) :: RemoteFunction
	end
	return nil
end

return table.freeze(RemoteBootstrap)
