--!strict
-- Signal.luau
-- Implementação leve e tipada de Eventos/Signals para comunicação desacoplada (compatível com Trove)

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	Destroy: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Wait: (self: Signal<T...>) -> T...,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
	Destroy: (self: Signal<T...>) -> (),
}

local Signal = {}
Signal.__index = Signal

function Signal.new<T...>(): Signal<T...>
	local self = setmetatable({
		_listeners = {} :: { [(T...) -> ()]: boolean },
	}, Signal)
	return (self :: any) :: Signal<T...>
end

function Signal:Connect(fn: (...any) -> ()): Connection
	self._listeners[fn] = true
	local connection: Connection
	connection = {
		Connected = true,
		Disconnect = function(conn: Connection)
			if not conn.Connected then
				return
			end
			conn.Connected = false
			self._listeners[fn] = nil
		end,
		Destroy = function(conn: Connection)
			conn:Disconnect()
		end,
	}
	return connection
end

function Signal:Once(fn: (...any) -> ()): Connection
	local connection: Connection
	connection = self:Connect(function(...)
		if connection.Connected then
			connection:Disconnect()
		end
		fn(...)
	end)
	return connection
end

function Signal:Wait(): ...any
	local running = coroutine.running()
	self:Once(function(...)
		task.spawn(running, ...)
	end)
	return coroutine.yield()
end

function Signal:Fire(...: any)
	for fn in pairs(self._listeners) do
		task.spawn(fn, ...)
	end
end

function Signal:DisconnectAll()
	table.clear(self._listeners)
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
