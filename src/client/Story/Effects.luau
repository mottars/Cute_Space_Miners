--!strict
-- Small local visual effects for the story and combat: particle bursts,
-- floating text, flashes and beams. Everything here exists only on this
-- client and cleans itself up.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Effects = {}

Effects.Textures = table.freeze({
	Sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Fire = "rbxasset://textures/particles/fire_main.dds",
})

local folder: Folder? = nil

-- A local folder for effect parts (not replicated: made by the client).
function Effects.folder(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "LocalStoryEffects"
	created.Parent = Workspace
	folder = created
	return created
end

-- An invisible anchored part to hang effects on.
function Effects.anchor(position: Vector3, lifetime: number?): Part
	local part = Instance.new("Part")
	part.Name = "EffectAnchor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.new(position)
	part.Parent = Effects.folder()
	if lifetime then
		Debris:AddItem(part, lifetime)
	end
	return part
end

export type BurstOptions = {
	color: Color3,
	count: number,
	speed: number?,
	size: number?,
	lifetime: number?,
	texture: string?,
	light: number?, -- PointLight range, 0 = none
	spread: number?,
}

-- A one-shot burst of particles (and a quick light) at a point.
function Effects.burst(position: Vector3, options: BurstOptions)
	local lifetime = options.lifetime or 0.6
	local part = Effects.anchor(position, lifetime + 0.4)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = options.texture or Effects.Textures.Sparkle
	emitter.Color = ColorSequence.new(options.color, Color3.new(1, 1, 1):Lerp(options.color, 0.5))
	emitter.LightEmission = 1
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	local speed = options.speed or 12
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(options.spread or 180, options.spread or 180)
	local size = options.size or 0.8
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Drag = 4
	emitter.Rate = 0
	emitter.Parent = part
	emitter:Emit(options.count)

	local range = options.light or 10
	if range > 0 then
		local light = Instance.new("PointLight")
		light.Color = options.color
		light.Range = range
		light.Brightness = 3
		light.Parent = part
		TweenService:Create(light, TweenInfo.new(lifetime), { Brightness = 0 }):Play()
	end
end

-- Text that pops up at a point and floats away (damage numbers).
function Effects.floatingText(position: Vector3, text: string, color: Color3, scale: number?)
	local part = Effects.anchor(position, 1.2)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 44)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.Adornee = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(40, 20, 60)
	label.Parent = gui
	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.4 * (scale or 1)
	uiScale.Parent = label
	gui.Parent = part

	TweenService
		:Create(uiScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = scale or 1,
		})
		:Play()
	TweenService:Create(gui, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = Vector3.new(0, 2.5, 0),
	}):Play()
	TweenService:Create(
		label,
		TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.7),
		{
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	):Play()
end

-- A quick white flash over a model.
function Effects.flash(model: Instance, color: Color3?)
	local highlight = Instance.new("Highlight")
	highlight.FillColor = color or Color3.new(1, 1, 1)
	highlight.OutlineColor = color or Color3.new(1, 1, 1)
	highlight.FillTransparency = 0.2
	highlight.OutlineTransparency = 0.3
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = Effects.folder()
	TweenService
		:Create(highlight, TweenInfo.new(0.25), { FillTransparency = 1, OutlineTransparency = 1 })
		:Play()
	Debris:AddItem(highlight, 0.3)
end

-- A glowing line between two points for a moment (zaps, shots).
function Effects.beam(from: Vector3, to: Vector3, color: Color3, width: number?, lifetime: number?)
	local duration = lifetime or 0.15
	local a = Effects.anchor(from, duration + 0.1)
	local b = Effects.anchor(to, duration + 0.1)
	local attachment0 = Instance.new("Attachment")
	attachment0.Parent = a
	local attachment1 = Instance.new("Attachment")
	attachment1.Parent = b
	local beam = Instance.new("Beam")
	beam.Attachment0 = attachment0
	beam.Attachment1 = attachment1
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.FaceCamera = true
	beam.Segments = 6
	beam.Width0 = width or 0.4
	beam.Width1 = (width or 0.4) * 0.6
	beam.CurveSize0 = math.random(-2, 2)
	beam.CurveSize1 = math.random(-2, 2)
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = a
end

return Effects
