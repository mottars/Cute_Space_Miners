--!strict
-- Safe access to the systems of other teams (InventorySystem,
-- KnowledgeSystem, CraftingSystem, ...). The story keeps working when one of
-- them is missing or fails: every call is protected, and a missing system
-- answers with harmless defaults (no items, nothing known).
--
-- Only call these from start() or later, never while modules are loading.

local Systems = script.Parent.Parent:WaitForChild("Systems")

local Optional = {}

-- Module tables by name; false marks a module that failed to load.
local loaded: { [string]: any } = {}

-- The system's module table, or nil when it does not exist.
function Optional.get(name: string): any
	local cached = loaded[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local module = Systems:FindFirstChild(name)
	if not module or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(function()
		return require(module) :: any
	end)
	local value: any = if ok and typeof(result) == "table" then result else false
	loaded[name] = value
	return if value == false then nil else value
end

-- Calls system.functionName(...) safely: returns ok and the first result.
function Optional.call(name: string, functionName: string, ...: any): (boolean, any)
	local system = Optional.get(name)
	if not system then
		return false, nil
	end
	local fn = system[functionName]
	if typeof(fn) ~= "function" then
		return false, nil
	end
	return pcall(fn, ...)
end

-- How many of an item the player has (InventorySystem.count).
function Optional.count(player: Player, itemId: string): number
	local ok, result = Optional.call("InventorySystem", "count", player, itemId)
	return if ok and typeof(result) == "number" then result else 0
end

-- Gives items (InventorySystem.add). False when it did not happen.
function Optional.add(player: Player, itemId: string, amount: number): boolean
	local ok, result = Optional.call("InventorySystem", "add", player, itemId, amount)
	return ok and result == true
end

-- The item in the player's chosen hotbar slot (InventorySystem.getEquipped).
function Optional.equipped(player: Player): string?
	local ok, result = Optional.call("InventorySystem", "getEquipped", player)
	return if ok and typeof(result) == "string" then result else nil
end

-- Whether the player knows a science (KnowledgeSystem.knows).
function Optional.knows(player: Player, scienceId: string): boolean
	local ok, result = Optional.call("KnowledgeSystem", "knows", player, scienceId)
	return ok and result == true
end

-- Connects to a signal of another system (for example
-- InventorySystem.changed). Returns false when there is nothing to connect.
function Optional.connect(name: string, signalName: string, callback: (...any) -> ()): boolean
	local system = Optional.get(name)
	if not system then
		return false
	end
	local signal = system[signalName]
	local kind = typeof(signal)
	if
		kind ~= "RBXScriptSignal" and not (kind == "table" and typeof(signal.Connect) == "function")
	then
		return false
	end
	local ok = pcall(function()
		signal:Connect(callback)
	end)
	return ok
end

return Optional
