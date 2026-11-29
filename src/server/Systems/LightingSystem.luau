--!strict
-- Bright, saturated, slightly dreamy lighting. A first pass: the space sky,
-- day/night and the full visual style come in a later step.

local Lighting = game:GetService("Lighting")

local LightingSystem = {}

local function getOrCreate(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	local created = Instance.new(className :: any)
	created.Name = name
	created.Parent = Lighting
	return created
end

function LightingSystem.init()
	-- The sun direction depends on the time of day, and the Sun part is
	-- placed along it, so keep the clock fixed for now.
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 20
	Lighting.Brightness = 3
	Lighting.Ambient = Color3.fromRGB(70, 60, 110)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 140, 190)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.ShadowSoftness = 0.4

	local bloom = getOrCreate("BloomEffect", "CuteBloom") :: BloomEffect
	bloom.Intensity = 0.8
	bloom.Size = 36
	bloom.Threshold = 1.4

	local colors = getOrCreate("ColorCorrectionEffect", "CuteColors") :: ColorCorrectionEffect
	colors.Saturation = 0.25
	colors.Contrast = 0.08
	colors.Brightness = 0.02
	colors.TintColor = Color3.fromRGB(255, 248, 245)
end

return LightingSystem
