--!strict
-- Bright, saturated, slightly dreamy lighting: a soft blue atmosphere,
-- gentle bloom on glowing things, a little sun shine and candy colours.
-- The time of day stays fixed (World places the Sun along the sun
-- direction, so the clock must not change). No Sky here: space is someone
-- else's job.
--
-- The Earth is round, but Roblox lights the world as if "up" were +Y: the
-- far side of the planet gets almost only Ambient light, so Ambient is
-- kept fairly bright and lilac to keep that side cute instead of dark.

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
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 20
	Lighting.Brightness = 2.1
	Lighting.Ambient = Color3.fromRGB(122, 112, 158)
	Lighting.OutdoorAmbient = Color3.fromRGB(160, 150, 200)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 226)
	Lighting.ColorShift_Bottom = Color3.fromRGB(190, 170, 230)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.ExposureCompensation = -0.25
	Lighting.EnvironmentSpecularScale = 0.4
	Lighting.ShadowSoftness = 0.35
	Lighting.GlobalShadows = true

	-- A light haze, so far hills turn soft blue without hiding the sky.
	local atmosphere = getOrCreate("Atmosphere", "CuteAtmosphere") :: Atmosphere
	atmosphere.Density = 0.2
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(200, 226, 255)
	atmosphere.Decay = Color3.fromRGB(150, 160, 225)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 0.8

	local bloom = getOrCreate("BloomEffect", "CuteBloom") :: BloomEffect
	bloom.Intensity = 0.35
	bloom.Size = 24
	bloom.Threshold = 2.2

	local colors = getOrCreate("ColorCorrectionEffect", "CuteColors") :: ColorCorrectionEffect
	colors.Saturation = 0.22
	colors.Contrast = 0.06
	colors.Brightness = -0.02
	colors.TintColor = Color3.fromRGB(255, 250, 246)

	local rays = getOrCreate("SunRaysEffect", "CuteSunRays") :: SunRaysEffect
	rays.Intensity = 0.06
	rays.Spread = 0.6
end

return LightingSystem
