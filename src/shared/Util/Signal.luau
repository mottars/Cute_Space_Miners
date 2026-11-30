--!strict
-- A tiny event object for module-to-module events on the same machine
-- (client or server). For client <-> server, use Net instead.
--
--   local changed = Signal.new() :: Signal.Signal<string, number>
--   local connection = changed:Connect(function(id, count) ... end)
--   changed:Fire("pedra", 3)
--   connection:Disconnect()

local Signal = {}
Signal.__index = Signal

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, callback: (T...) -> ()) -> Connection,
	Wait: (self: Signal<T...>) -> T...,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
}

type Listener = {
	callback: (...any) -> (),
	connection: any,
}

function Signal.new(): Signal<...any>
	local self = setmetatable({
		_listeners = {} :: { Listener },
	}, Signal)
	return self :: any
end

function Signal.Connect(self: any, callback: (...any) -> ()): Connection
	local listeners: { Listener } = self._listeners
	local connection = {
		Connected = true,
	}
	local listener: Listener = { callback = callback, connection = connection }
	function connection.Disconnect(_: any)
		if not connection.Connected then
			return
		end
		connection.Connected = false
		local index = table.find(listeners, listener)
		if index then
			table.remove(listeners, index)
		end
	end
	table.insert(listeners, listener)
	return connection :: any
end

function Signal.Once(self: any, callback: (...any) -> ()): Connection
	local connection: Connection
	connection = Signal.Connect(self, function(...)
		connection:Disconnect()
		callback(...)
	end)
	return connection
end

function Signal.Wait(self: any): ...any
	local thread = coroutine.running()
	Signal.Once(self, function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal.Fire(self: any, ...: any)
	-- Copy first: a listener may disconnect itself (or others) while firing.
	local snapshot = table.clone(self._listeners :: { Listener })
	for _, listener in snapshot do
		if listener.connection.Connected then
			task.spawn(listener.callback, ...)
		end
	end
end

function Signal.DisconnectAll(self: any)
	local listeners: { Listener } = self._listeners
	for _, listener in listeners do
		listener.connection.Connected = false
	end
	table.clear(listeners)
end

return Signal
