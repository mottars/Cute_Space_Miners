--!strict
-- Cute Space Miners server entry point. Two-phase bootstrap: init() all
-- systems, then start() all systems. A system's init() must not depend on
-- another system; anything that does goes in start().

local Systems = script:FindFirstChild("Systems")

local loaded: { [string]: any } = {}
if Systems then
	for _, child in Systems:GetChildren() do
		if child:IsA("ModuleScript") then
			loaded[child.Name] = require(child) :: any
		end
	end
end

for _, system in loaded do
	if typeof(system.init) == "function" then
		system.init()
	end
end

for _, system in loaded do
	if typeof(system.start) == "function" then
		task.spawn(system.start)
	end
end

print("[CuteSpaceMiners] server started")
