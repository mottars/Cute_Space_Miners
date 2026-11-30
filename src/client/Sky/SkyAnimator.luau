--!strict
-- Gentle animations asked for by the body builders through attributes
-- (see Build.spin and Build.pulse on the server):
--   SkySpin (radians/s), SkySpinAxis, SkySpinCenter: turn around an axis
--   SkyPulse (cycles/s), SkyPulseMin, SkyPulseMax: breathe the transparency
-- Only parts near the camera are animated. Client only: the changes stay on
-- this screen.

local SkyAnimator = {}

local RANGE = 9000 -- studs from the camera

type Spin = { part: BasePart, base: CFrame, axis: Vector3, center: Vector3, speed: number }
type Pulse = { part: BasePart, speed: number, low: number, high: number, phase: number }

local spins: { Spin } = {}
local pulses: { Pulse } = {}
local seen: { [BasePart]: boolean } = {}

local function number(part: Instance, name: string, fallback: number): number
	local value = part:GetAttribute(name)
	return if typeof(value) == "number" then value else fallback
end

local function vector(part: Instance, name: string, fallback: Vector3): Vector3
	local value = part:GetAttribute(name)
	return if typeof(value) == "Vector3" then value else fallback
end

local function consider(instance: Instance)
	if not instance:IsA("BasePart") or seen[instance] then
		return
	end
	local spin = instance:GetAttribute("SkySpin")
	local pulse = instance:GetAttribute("SkyPulse")
	if typeof(spin) ~= "number" and typeof(pulse) ~= "number" then
		return
	end
	seen[instance] = true
	if typeof(spin) == "number" then
		local axis = vector(instance, "SkySpinAxis", Vector3.yAxis)
		table.insert(spins, {
			part = instance,
			base = instance.CFrame,
			axis = if axis.Magnitude > 0.5 then axis.Unit else Vector3.yAxis,
			center = vector(instance, "SkySpinCenter", instance.Position),
			speed = spin,
		})
	end
	if typeof(pulse) == "number" then
		table.insert(pulses, {
			part = instance,
			speed = pulse,
			low = number(instance, "SkyPulseMin", 0),
			high = number(instance, "SkyPulseMax", 0.5),
			phase = math.random() * 2 * math.pi,
		})
	end
end

-- Watches a folder (the Solar System) for animated parts.
function SkyAnimator.watch(root: Instance)
	for _, descendant in root:GetDescendants() do
		consider(descendant)
	end
	root.DescendantAdded:Connect(consider)
end

function SkyAnimator.update(cameraPosition: Vector3, now: number)
	for _, spin in spins do
		if (spin.center - cameraPosition).Magnitude < RANGE then
			local turn = CFrame.fromAxisAngle(spin.axis, now * spin.speed)
			spin.part.CFrame = CFrame.new(spin.center) * turn * CFrame.new(-spin.center) * spin.base
		end
	end
	for _, pulse in pulses do
		local part = pulse.part
		if (part.Position - cameraPosition).Magnitude < RANGE then
			local wave = 0.5 + 0.5 * math.sin(now * pulse.speed * 2 * math.pi + pulse.phase)
			part.Transparency = pulse.low + (pulse.high - pulse.low) * wave
		end
	end
end

return SkyAnimator
