--!strict
-- ProximityPrompts for things in the world ("Pegar", "Ler", "Usar"), all
-- with the same buttons: E on the keyboard, X on a gamepad, a tap on phones.
--
-- Also follows a tag with CollectionService, so behaviour is added to
-- instances whenever the world team creates them (now or later) and removed
-- when they go away.

local CollectionService = game:GetService("CollectionService")

local Prompts = {}

export type PromptOptions = {
	actionText: string,
	objectText: string,
	distance: number?,
	holdDuration: number?,
	name: string?,
	-- Hide the prompt when a wall is in the way (books inside buildings).
	lineOfSight: boolean?,
}

-- The part a prompt or an effect should sit on: the instance itself, the
-- model's PrimaryPart, a child called "Main", or the first part inside.
function Prompts.hostPart(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	end
	if instance:IsA("Model") and instance.PrimaryPart then
		return instance.PrimaryPart
	end
	local main = instance:FindFirstChild("Main")
	if main and main:IsA("BasePart") then
		return main
	end
	return instance:FindFirstChildWhichIsA("BasePart", true)
end

function Prompts.create(host: BasePart, options: PromptOptions): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = options.name or "GameplayPrompt"
	prompt.ActionText = options.actionText
	prompt.ObjectText = options.objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.HoldDuration = options.holdDuration or 0
	prompt.MaxActivationDistance = options.distance or 10
	prompt.RequiresLineOfSight = options.lineOfSight == true
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = host
	return prompt
end

-- Calls `added(instance)` for every instance with the tag, now and in the
-- future. `added` may return a cleanup function, called when the tag is
-- removed or the instance is destroyed. Instances whose parts are not there
-- yet (a model tagged before its parts were added) are retried as soon as a
-- part appears.
function Prompts.watchTag(tag: string, added: (Instance) -> (() -> ())?)
	local cleanups: { [Instance]: () -> () } = {}
	local waiting: { [Instance]: RBXScriptConnection } = {}

	local function stopWaiting(instance: Instance)
		local connection = waiting[instance]
		if connection then
			connection:Disconnect()
			waiting[instance] = nil
		end
	end

	local function setup(instance: Instance)
		if cleanups[instance] or not CollectionService:HasTag(instance, tag) then
			return
		end
		if not Prompts.hostPart(instance) then
			if not waiting[instance] then
				waiting[instance] = instance.DescendantAdded:Connect(function(descendant)
					if descendant:IsA("BasePart") then
						stopWaiting(instance)
						-- Let the rest of the model arrive first.
						task.defer(setup, instance)
					end
				end)
			end
			return
		end
		local ok, result = pcall(added, instance)
		if not ok then
			warn(`[Gameplay] {tag} setup failed for {instance:GetFullName()}: {result}`)
			return
		end
		cleanups[instance] = if typeof(result) == "function" then result else function() end
	end

	local function teardown(instance: Instance)
		stopWaiting(instance)
		local cleanup = cleanups[instance]
		cleanups[instance] = nil
		if cleanup then
			cleanup()
		end
	end

	CollectionService:GetInstanceAddedSignal(tag):Connect(setup)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(teardown)
	for _, instance in CollectionService:GetTagged(tag) do
		task.spawn(setup, instance)
	end
end

return Prompts
