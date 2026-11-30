--!strict
-- Hides a model or part (a picked-up stick, a mined-out rock) and brings it
-- back later exactly as it was. Remembers every part's look and collision,
-- and switches off its effects and prompts while hidden.
--
--   Visibility.hide(node)
--   task.delay(90, Visibility.show, node)

local Visibility = {}

type Saved = {
	parts: { [BasePart]: { transparency: number, canCollide: boolean, canQuery: boolean } },
	decals: { [Decal]: number },
	toggles: { [Instance]: boolean }, -- emitters, lights, prompts, billboards
}

local saved: { [Instance]: Saved } = setmetatable({}, { __mode = "k" }) :: any

local function each(root: Instance, callback: (Instance) -> ())
	callback(root)
	for _, descendant in root:GetDescendants() do
		callback(descendant)
	end
end

function Visibility.isHidden(root: Instance): boolean
	return saved[root] ~= nil
end

function Visibility.hide(root: Instance)
	if saved[root] then
		return
	end
	local record: Saved = { parts = {}, decals = {}, toggles = {} }
	each(root, function(instance)
		if instance:IsA("BasePart") then
			record.parts[instance] = {
				transparency = instance.Transparency,
				canCollide = instance.CanCollide,
				canQuery = instance.CanQuery,
			}
			instance.Transparency = 1
			instance.CanCollide = false
			-- Not hittable by the miners' raycasts while it is gone.
			instance.CanQuery = false
		elseif instance:IsA("Decal") then
			record.decals[instance] = instance.Transparency
			instance.Transparency = 1
		elseif
			instance:IsA("ParticleEmitter")
			or instance:IsA("Light")
			or instance:IsA("ProximityPrompt")
			or instance:IsA("Beam")
			or instance:IsA("Trail")
		then
			local toggle = instance :: any
			record.toggles[instance] = toggle.Enabled
			toggle.Enabled = false
		elseif instance:IsA("BillboardGui") or instance:IsA("SurfaceGui") then
			record.toggles[instance] = instance.Enabled
			instance.Enabled = false
		end
	end)
	saved[root] = record
end

function Visibility.show(root: Instance)
	local record = saved[root]
	if not record then
		return
	end
	saved[root] = nil
	for part, look in record.parts do
		if part.Parent then
			part.Transparency = look.transparency
			part.CanCollide = look.canCollide
			part.CanQuery = look.canQuery
		end
	end
	for decal, transparency in record.decals do
		if decal.Parent then
			decal.Transparency = transparency
		end
	end
	for instance, enabled in record.toggles do
		if instance.Parent then
			(instance :: any).Enabled = enabled
		end
	end
end

-- Forget a hidden root without restoring it (it was destroyed).
function Visibility.forget(root: Instance)
	saved[root] = nil
end

return Visibility
