--!strict
-- Cute Space Miners client entry point. Two-phase bootstrap: init() all
-- controllers, then start() all controllers.

local Controllers = script:FindFirstChild("Controllers")

local loaded: { [string]: any } = {}
if Controllers then
	for _, child in Controllers:GetChildren() do
		if child:IsA("ModuleScript") then
			local ok, result = pcall(require, child)
			if ok then
				loaded[child.Name] = result :: any
			else
				warn(`[CuteSpaceMiners] failed to load {child.Name}: {result}`)
			end
		end
	end
end

for name, controller in loaded do
	if typeof(controller.init) == "function" then
		local ok, err = pcall(controller.init)
		if not ok then
			warn(`[CuteSpaceMiners] {name}.init failed: {err}`)
		end
	end
end

for _, controller in loaded do
	if typeof(controller.start) == "function" then
		task.spawn(controller.start)
	end
end

print("[CuteSpaceMiners] client started")
