--!strict
-- The map of the Earth (key M, D-pad down or the Mapa button): biomes,
-- named places, where you are and, once it has landed, the alien robot.
-- The picture comes from the server (ReplicatedStorage.EarthMap, see
-- MapSystem); the map is centred on the village.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Surface = require(Shared:WaitForChild("Util"):WaitForChild("Surface"))
local Tags = require(Shared:WaitForChild("Tags"))

local Client = script.Parent.Parent
local ActionInput = require(Client:WaitForChild("Input"):WaitForChild("ActionInput"))
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local Layout = require(Gameplay:WaitForChild("Layout"))
local Menus = require(Gameplay:WaitForChild("Menus"))

local MapController = {}

local MENU = "Mapa"
local MAX_WIDTH = 760
local MAX_HEIGHT = 470
local HEADER = 44
local REFRESH = 0.2

local BIOME_COLORS: { [string]: Color3 } = {
	ocean = Color3.fromRGB(90, 170, 245),
	beach = Color3.fromRGB(250, 228, 160),
	meadow = Color3.fromRGB(140, 220, 120),
	forest = Color3.fromRGB(70, 170, 100),
	valley = Color3.fromRGB(190, 150, 230),
	desert = Color3.fromRGB(240, 200, 120),
	mountain = Color3.fromRGB(170, 160, 175),
	snow = Color3.fromRGB(245, 250, 255),
	volcano = Color3.fromRGB(200, 90, 80),
	village = Color3.fromRGB(255, 170, 200),
}

local gui: ScreenGui? = nil
local panel: Frame? = nil
local picture: Frame? = nil
local youDot: Frame? = nil
local robotDot: TextLabel? = nil
local status: TextLabel? = nil
local filled = false
local openToken = 0

-- Map position (0..1) of a latitude/longitude.
local function toMap(latitude: number, longitude: number): Vector2
	return Vector2.new((longitude + 180) / 360, (90 - latitude) / 180)
end

local function earthCenter(): Vector3
	for _, part in CollectionService:GetTagged(Tags.GravityBody) do
		if part:GetAttribute("BodyId") == "earth" and part:IsA("BasePart") then
			return part.Position
		end
	end
	return Vector3.zero
end

local function marker(
	name: string,
	text: string,
	size: number,
	color: Color3,
	parent: Instance
): TextLabel
	local label = Theme.label(name, text, UDim2.fromOffset(size, size), parent)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.ZIndex = 4
	return label
end

local function fill()
	local frame = picture
	local data = ReplicatedStorage:FindFirstChild("EarthMap")
	if filled or not frame or not data or not data:IsA("StringValue") then
		return
	end
	local width = data:GetAttribute("Width")
	local height = data:GetAttribute("Height")
	local biomesJson = data:GetAttribute("Biomes")
	if
		typeof(width) ~= "number"
		or typeof(height) ~= "number"
		or typeof(biomesJson) ~= "string"
	then
		return
	end
	filled = true
	local biomes = HttpService:JSONDecode(biomesJson) :: { string }
	local text = data.Value
	for row = 0, height - 1 do
		for column = 0, width - 1 do
			local index = row * width + column + 1
			local id = string.byte(text, index) - 96
			local cell = Instance.new("Frame")
			cell.BorderSizePixel = 0
			cell.BackgroundColor3 = BIOME_COLORS[biomes[id] or "ocean"] or BIOME_COLORS.ocean
			cell.Position = UDim2.fromScale(column / width, row / height)
			-- A hair bigger than the cell, so no seams show between cells.
			cell.Size = UDim2.new(1 / width, 1, 1 / height, 1)
			cell.Parent = frame
		end
	end

	local placesJson = data:GetAttribute("Places")
	if typeof(placesJson) == "string" then
		local places =
			HttpService:JSONDecode(placesJson) :: { { name: string, lat: number, lon: number } }
		for _, place in places do
			local at = toMap(place.lat, place.lon)
			local label = Theme.label("Place", place.name, UDim2.fromOffset(110, 20), frame)
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(at.X, at.Y)
			label.TextStrokeTransparency = 0.1
			label.ZIndex = 3
			local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
			if limit then
				limit.MaxTextSize = 15
			end
		end
	end
end

local function update()
	local dot, robot, line = youDot, robotDot, status
	if not dot or not robot or not line then
		return
	end
	fill()
	local center = earthCenter()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") and (root.Position - center).Magnitude < 600 then
		local latitude, longitude = Surface.latLonFromDirection(root.Position - center)
		local at = toMap(latitude, longitude)
		dot.Position = UDim2.fromScale(at.X, at.Y)
		dot.Visible = true
		line.Text = string.format(
			"Você está em %.0f° de latitude, %.0f° de longitude",
			latitude,
			longitude
		)
	else
		dot.Visible = false
		line.Text = "Você está longe da Terra."
	end

	local story = Workspace:FindFirstChild("Story")
	local site = story and story:GetAttribute("SitePosition")
	local stage = story and story:GetAttribute("Stage")
	if typeof(site) == "Vector3" and stage ~= nil and stage ~= "calma" then
		local latitude, longitude = Surface.latLonFromDirection(site - center)
		local at = toMap(latitude, longitude)
		robot.Position = UDim2.fromScale(at.X, at.Y)
		robot.Visible = true
	else
		robot.Visible = false
	end
end

local function applyRect()
	local screen, frame = gui, panel
	if not screen or not frame then
		return
	end
	local rect = Layout.panelRect(screen, MAX_WIDTH, MAX_HEIGHT)
	frame.Position = UDim2.fromOffset(rect.x, rect.y)
	frame.Size = UDim2.fromOffset(rect.w, rect.h)
end

local function hide()
	local frame = panel
	if frame then
		frame.Visible = false
	end
end

local function open()
	local frame = panel
	if not frame then
		return
	end
	applyRect()
	frame.Visible = true
	Menus.open(MENU)
	openToken += 1
	local token = openToken
	task.spawn(function()
		while Menus.isOpen(MENU) and token == openToken do
			update()
			task.wait(REFRESH)
		end
	end)
end

local function build()
	local screen = Layout.screen("Mapa", 6)
	local frame = Theme.panel("Panel", UDim2.fromOffset(MAX_WIDTH, MAX_HEIGHT), screen)
	frame.Visible = false
	Theme.padding(frame, 10)
	panel = frame
	gui = screen

	local title =
		Theme.label("Title", "🗺️ Mapa da Terra", UDim2.new(1, -HEADER, 0, HEADER - 8), frame)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local closeButton =
		Theme.button("Close", "✕", UDim2.fromOffset(HEADER - 8, HEADER - 8), frame)
	closeButton.AnchorPoint = Vector2.new(1, 0)
	closeButton.Position = UDim2.fromScale(1, 0)
	closeButton.BackgroundColor3 = Theme.Colors.Bad
	closeButton.Activated:Connect(function()
		Menus.close(MENU)
	end)

	-- The picture keeps the 2:1 shape of a latitude/longitude map.
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, HEADER)
	holder.Size = UDim2.new(1, 0, 1, -HEADER - 26)
	holder.Parent = frame
	local map = Instance.new("Frame")
	map.Name = "Picture"
	map.AnchorPoint = Vector2.new(0.5, 0.5)
	map.Position = UDim2.fromScale(0.5, 0.5)
	map.Size = UDim2.fromScale(1, 1)
	map.BackgroundColor3 = BIOME_COLORS.ocean
	map.BorderSizePixel = 0
	map.ClipsDescendants = true
	map.Parent = holder
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 2
	aspect.Parent = map
	Theme.corner(map)
	picture = map

	local dot = Instance.new("Frame")
	dot.Name = "You"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(14, 14)
	dot.BackgroundColor3 = Theme.Colors.Accent
	dot.ZIndex = 5
	dot.Visible = false
	Theme.corner(dot, UDim.new(1, 0))
	Theme.stroke(dot, 3, 0)
	dot.Parent = map
	youDot = dot

	robotDot = marker("Robot", "🤖", 26, Color3.new(1, 1, 1), map)

	local line = Theme.label("Status", "", UDim2.new(1, 0, 0, 22), frame)
	line.AnchorPoint = Vector2.new(0, 1)
	line.Position = UDim2.fromScale(0, 1)
	line.TextColor3 = Theme.Colors.TextSoft
	status = line
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function MapController.start()
	Layout.start()
	Menus.start()
	build()
	Menus.register(MENU, hide)
	ActionInput.onBegan("Map", function()
		if Menus.isOpen(MENU) then
			Menus.close(MENU)
		else
			open()
		end
	end)
	Layout.changed:Connect(applyRect)
end

return MapController
