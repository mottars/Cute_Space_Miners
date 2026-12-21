--!strict
-- Helpers for the saved progress (Systems/SaveSystem): turning the plain
-- tables read back from the DataStore into safe values. Saved data was
-- written by an older version of the game, so anything in it may be
-- missing, of the wrong type or refer to an id that no longer exists:
-- every reader here drops what it does not understand instead of failing.

local SaveData = {}

local function isFinite(value: unknown): boolean
	return typeof(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- A whole number in [min, max], or `default`.
function SaveData.integer(value: unknown, min: number, max: number, default: number): number
	if not isFinite(value) then
		return default
	end
	return math.clamp(math.floor(value :: number), min, max)
end

-- A list of strings that pass `keep` (duplicates removed), as a set.
function SaveData.set(value: unknown, keep: ((string) -> boolean)?): { [string]: boolean }
	local result: { [string]: boolean } = {}
	if typeof(value) ~= "table" then
		return result
	end
	for _, entry in value :: { any } do
		if typeof(entry) == "string" and #entry <= 128 and (not keep or keep(entry)) then
			result[entry] = true
		end
	end
	return result
end

-- A set as a sorted list (JSON keeps lists better than maps of booleans).
function SaveData.list(set: { [string]: boolean }): { string }
	local result = {}
	for key, present in set do
		if present then
			table.insert(result, key)
		end
	end
	table.sort(result)
	return result
end

-- { [id] = whole number in [1, max] } for ids that pass `keep`.
function SaveData.counts(
	value: unknown,
	max: number,
	keep: ((string) -> boolean)?
): { [string]: number }
	local result: { [string]: number } = {}
	if typeof(value) ~= "table" then
		return result
	end
	for key, count in value :: { [any]: any } do
		if typeof(key) == "string" and #key <= 128 and (not keep or keep(key)) then
			local amount = SaveData.integer(count, 0, max, 0)
			if amount > 0 then
				result[key] = amount
			end
		end
	end
	return result
end

-- A table field, or an empty table.
function SaveData.section(value: unknown, name: string): { [string]: any }
	if typeof(value) ~= "table" then
		return {}
	end
	local section = (value :: { [string]: any })[name]
	return if typeof(section) == "table" then section else {}
end

-- CFrame <-> 12 numbers.
function SaveData.fromCFrame(cframe: CFrame): { number }
	local components = { cframe:GetComponents() }
	for index, number in components do
		-- Four decimals are plenty (and keep the saved text short).
		components[index] = math.round(number * 10000) / 10000
	end
	return components
end

function SaveData.toCFrame(value: unknown, maxDistance: number): CFrame?
	if typeof(value) ~= "table" then
		return nil
	end
	local list = value :: { any }
	if #list ~= 12 then
		return nil
	end
	for _, number in list do
		if not isFinite(number) then
			return nil
		end
	end
	local n = list :: { number }
	local cframe =
		CFrame.new(n[1], n[2], n[3], n[4], n[5], n[6], n[7], n[8], n[9], n[10], n[11], n[12])
	if cframe.Position.Magnitude > maxDistance then
		return nil
	end
	-- Rebuild the rotation so a slightly skewed matrix becomes a clean one.
	return CFrame.lookAlong(cframe.Position, cframe.LookVector, cframe.UpVector)
end

return SaveData
