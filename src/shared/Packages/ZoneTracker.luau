--!strict
-- ZoneTracker.luau
-- Detector espacial de zonas (Safezone, Loja, Arena, Área VIP) leve e sem lag usando OverlapParams + Signal.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Signal = require(script.Parent:WaitForChild("Signal"))

export type Zone = {
	CFrame: CFrame,
	Size: Vector3,
	PlayerEntered: Signal.Signal<Player>,
	PlayerExited: Signal.Signal<Player>,
	IsPlayerInside: (self: Zone, player: Player) -> boolean,
	GetPlayersInside: (self: Zone) -> { Player },
	Destroy: (self: Zone) -> (),
}

local ZoneTracker = {}
ZoneTracker.__index = ZoneTracker

function ZoneTracker.fromPart(zonePart: BasePart, checkInterval: number?): Zone
	return ZoneTracker.new(zonePart.CFrame, zonePart.Size, checkInterval)
end

function ZoneTracker.new(zoneCFrame: CFrame, zoneSize: Vector3, checkInterval: number?): Zone
	local self = setmetatable({
		CFrame = zoneCFrame,
		Size = zoneSize,
		PlayerEntered = Signal.new(),
		PlayerExited = Signal.new(),
		_inside = {} :: { [Player]: boolean },
		_interval = checkInterval or 0.2,
		_accum = 0,
		_conn = nil :: RBXScriptConnection?,
		_removingConn = nil :: RBXScriptConnection?,
	}, ZoneTracker)

	self._removingConn = Players.PlayerRemoving:Connect(function(plr: Player)
		if self._inside[plr] then
			self._inside[plr] = nil
			self.PlayerExited:Fire(plr)
		end
	end)

	self._conn = RunService.Heartbeat:Connect(function(dt: number)
		self._accum += dt
		if self._accum < self._interval then
			return
		end
		self._accum = 0
		self:_step()
	end)

	return (self :: any) :: Zone
end

function ZoneTracker:_step()
	local currentInside: { [Player]: boolean } = {}
	local halfSize = self.Size * 0.5

	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if root and hum and hum.Health > 0 then
			local localPos = self.CFrame:PointToObjectSpace(root.Position)
			if
				math.abs(localPos.X) <= halfSize.X
				and math.abs(localPos.Y) <= halfSize.Y
				and math.abs(localPos.Z) <= halfSize.Z
			then
				currentInside[plr] = true
				if not self._inside[plr] then
					self._inside[plr] = true
					self.PlayerEntered:Fire(plr)
				end
			end
		end
	end

	for plr in pairs(self._inside) do
		if not currentInside[plr] then
			self._inside[plr] = nil
			self.PlayerExited:Fire(plr)
		end
	end
end

function ZoneTracker:IsPlayerInside(player: Player): boolean
	return self._inside[player] == true
end

function ZoneTracker:GetPlayersInside(): { Player }
	local list: { Player } = {}
	for plr in pairs(self._inside) do
		table.insert(list, plr)
	end
	return list
end

function ZoneTracker:Destroy()
	if self._conn then
		self._conn:Disconnect()
		self._conn = nil
	end
	if self._removingConn then
		self._removingConn:Disconnect()
		self._removingConn = nil
	end
	self.PlayerEntered:Destroy()
	self.PlayerExited:Destroy()
	table.clear(self._inside)
end

return ZoneTracker
