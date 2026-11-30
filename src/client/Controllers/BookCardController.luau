--!strict
-- The page you see when you read a book ("Knowledge.Book"): the book's
-- title, the science, what it teaches and "Você aprendeu: ...!". Also a
-- big celebration banner when a science is learned another way
-- ("Knowledge.Learned": a discovery, research or a feat).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameData = require(Shared:WaitForChild("GameData"))
local Net = require(Shared:WaitForChild("Net"))

local Client = script.Parent.Parent
local Theme = require(Client:WaitForChild("UI"):WaitForChild("Theme"))
local Gameplay = Client:WaitForChild("Gameplay")
local Layout = require(Gameplay:WaitForChild("Layout"))
local Menus = require(Gameplay:WaitForChild("Menus"))

local MENU = "Livro"
local CARD_WIDTH = 520
local CARD_HEIGHT = 380
local BANNER_SECONDS = 2.6

local HOW_TEXT: { [string]: string } = {
	discover = "Descoberta!",
	research = "Pesquisa concluída!",
	feat = "Você conseguiu!",
}

local BookCardController = {}

local gui: ScreenGui? = nil
local card: Frame? = nil
local bookTitle: TextLabel? = nil
local scienceName: TextLabel? = nil
local description: TextLabel? = nil
local learnedLine: TextLabel? = nil
local okButton: TextButton? = nil
local banner: Frame? = nil
local bannerText: TextLabel? = nil
local bannerToken = 0

local function applyRect()
	local screen = gui
	local frame = card
	if not screen or not frame then
		return
	end
	local rect = Layout.panelRect(screen, CARD_WIDTH, CARD_HEIGHT)
	frame.Position = UDim2.fromOffset(rect.x, rect.y)
	frame.Size = UDim2.fromOffset(rect.w, rect.h)
end

local function showBook(scienceId: unknown, learnedNow: unknown)
	local science = if typeof(scienceId) == "string" then GameData.sciences[scienceId] else nil
	local frame = card
	local titleLabel = bookTitle
	local nameLabel = scienceName
	local textLabel = description
	local line = learnedLine
	if not science or not frame or not titleLabel or not nameLabel or not textLabel or not line then
		return
	end
	titleLabel.Text = `📖 {science.learn.book or science.name}`
	nameLabel.Text = `{science.name} · {science.field}`
	textLabel.Text = science.description
	line.Text = if learnedNow == true
		then `Você aprendeu: {science.name}! ✨`
		else `Você já conhece: {science.name}.`
	line.TextColor3 = if learnedNow == true then Theme.Colors.Good else Theme.Colors.TextSoft
	applyRect()
	frame.Visible = true
	Menus.open(MENU, okButton)
end

local function celebrate(scienceId: unknown, how: unknown)
	if how == "book" or typeof(scienceId) ~= "string" then
		return -- the book page already says it
	end
	local science = GameData.sciences[scienceId]
	local frame = banner
	local label = bannerText
	if not science or not frame or not label then
		return
	end
	bannerToken += 1
	local token = bannerToken
	local headline = if typeof(how) == "string" then HOW_TEXT[how] else nil
	label.Text = `✨ {headline or "Nova ciência!"} ✨\n{science.name}`
	local scale = frame:FindFirstChildOfClass("UIScale")
	frame.Visible = true
	frame.BackgroundTransparency = 0.1
	label.TextTransparency = 0
	if scale then
		scale.Scale = 0.4
		TweenService:Create(
			scale,
			TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		):Play()
	end
	task.delay(BANNER_SECONDS, function()
		if token ~= bannerToken then
			return
		end
		local info = TweenInfo.new(0.5)
		TweenService:Create(frame, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(label, info, { TextTransparency = 1 }):Play()
		task.wait(0.5)
		if token == bannerToken then
			frame.Visible = false
		end
	end)
end

local function build()
	local screen = Layout.screen("BookCard", 7)
	gui = screen

	local frame = Theme.panel("Card", UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT), screen)
	frame.BackgroundColor3 = Color3.fromRGB(255, 244, 225) -- a paper page
	frame.Visible = false
	Theme.padding(frame, 16)
	card = frame

	local title = Theme.label("BookTitle", "", UDim2.new(1, 0, 0, 40), frame)
	title.TextColor3 = Color3.fromRGB(120, 70, 50)
	bookTitle = title

	local name = Theme.label("Science", "", UDim2.new(1, 0, 0, 30), frame)
	name.Position = UDim2.fromOffset(0, 44)
	name.TextColor3 = Color3.fromRGB(90, 80, 160)
	scienceName = name

	local text = Instance.new("TextLabel")
	text.Name = "Description"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(0, 82)
	text.Size = UDim2.new(1, 0, 1, -82 - 104)
	text.Font = Theme.BodyFont
	text.TextScaled = true
	text.TextWrapped = true
	text.TextColor3 = Color3.fromRGB(70, 55, 60)
	text.Parent = frame
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.MinTextSize = 12
	limit.Parent = text
	description = text

	local learned = Theme.label("Learned", "", UDim2.new(1, 0, 0, 34), frame)
	learned.AnchorPoint = Vector2.new(0, 1)
	learned.Position = UDim2.new(0, 0, 1, -56)
	learned.TextStrokeTransparency = 0.6
	learnedLine = learned

	local ok = Theme.button("Ok", "Legal!", UDim2.fromOffset(160, 46), frame)
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.Position = UDim2.fromScale(0.5, 1)
	ok.Activated:Connect(function()
		Menus.close(MENU)
	end)
	okButton = ok

	-- The celebration banner, near the top of the screen.
	local bannerFrame = Theme.panel("LearnedBanner", UDim2.fromOffset(420, 96), screen)
	bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
	bannerFrame.Position = UDim2.new(0.5, 0, 0.2, 0)
	bannerFrame.BackgroundColor3 = Color3.fromRGB(70, 110, 190)
	bannerFrame.Visible = false
	Instance.new("UIScale").Parent = bannerFrame
	local bannerLabel = Theme.label("Text", "", UDim2.fromScale(1, 1), bannerFrame)
	bannerLabel.TextStrokeTransparency = 0.4
	banner = bannerFrame
	bannerText = bannerLabel

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function BookCardController.start()
	Layout.start()
	Menus.start()
	build()
	Menus.register(MENU, function()
		local frame = card
		if frame then
			frame.Visible = false
		end
	end)
	Net.event("Knowledge.Book").OnClientEvent:Connect(showBook)
	Net.event("Knowledge.Learned").OnClientEvent:Connect(celebrate)
	Layout.changed:Connect(applyRect)
end

return BookCardController
