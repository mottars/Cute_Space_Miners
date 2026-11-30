--!strict
-- Icons without any image assets: a rounded tile in the thing's colour
-- (GameData.colorOf) with an emoji, or a chemical symbol for minerals.
--
--   local icon = Icons.make("pedra", UDim2.fromOffset(48, 48), parent)
--   Icons.set(icon, "cobre") -- reuse the same tile for another id

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameData"))

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Icons = {}

-- Short symbols for resources: chemistry for minerals, emoji for the rest.
local RESOURCE_SYMBOLS: { [string]: string } = {
	galho = "🌿",
	fibra = "🌾",
	pedregulho = "●",
	fruta = "⭐",
	agua = "💧",
	madeira = "🌲",
	pedra = "⛰️",
	argila = "🏺",
	areia = "SiO₂",
	carvao = "C",
	cobre = "Cu",
	estanho = "Sn",
	sal = "NaCl",
	calcario = "CaCO₃",
	gelo = "❄️",
	ferro = "Fe",
	quartzo = "💎",
	ouro = "Au",
	bauxita = "Al",
	enxofre = "S",
	obsidiana = "◆",
	terras_raras = "Nd",
	astralita = "✨",
	sucata_alien = "👾",
	regolito = "🌑",
	helio3 = "³He",
	ilmenita = "Ti",
	gelo_lunar = "❄️",
	grafite = "C",
	acido_sulfurico = "H₂SO₄",
	fosfina = "PH₃",
	perclorato = "ClO₄",
	gelo_co2 = "CO₂",
	olivina = "◆",
	esferulas_hematita = "Fe",
	ferro_niquel = "FeNi",
	platina = "Pt",
	salmoura_ceres = "Na",
	hidrogenio_metalico = "H",
	reliquia_jupiter = "🌀",
	lava_io = "🌋",
	gelo_europa = "❄️",
	sulfato_magnesio = "Mg",
	biomaterial_europa = "🧬",
	magnetita = "Fe₃O₄",
	gelo_aneis = "❄️",
	metano_liquido = "CH₄",
	tolinas = "🌫️",
	silica_enceladus = "SiO₂",
	diamante = "💎",
	gelo_nitrogenio = "N₂",
	gelos_volateis = "☄️",
	glicina = "🧬",
	plasma_solar = "☀️",
	materia_escura = "🌌",
}

local ITEM_SYMBOLS: { [string]: string } = {
	picareta_pedra = "⛏️",
	picareta_bronze = "⛏️",
	broca_eletrica = "⚙️",
	broca_laser = "⚙️",
	broca_plasma = "⚙️",
	extrator_alta_pressao = "⚙️",
	coletor_gravitacional = "🌀",
	bancada = "🔨",
	fornalha = "🔥",
	laboratorio = "🧪",
	estaleiro = "🚀",
	marreta_madeira = "🔨",
	martelo_bronze = "🔨",
	bastao_eletrico = "⚡",
	blaster_ions = "💥",
	canhao_plasma = "☄️",
	laser_diamante = "🔆",
	lanca_gravitacional = "🔱",
	bandagem = "➕",
	muda = "🌱",
	balde = "🧺",
	lanterna = "🔦",
	scanner = "📡",
	jetpack = "💨",
	sonda_solar = "🛰️",
	placa_vidro = "⬜",
	bronze = "CuSn",
	barra_ferro = "Fe",
	fio_cobre = "🧵",
	pilha = "🔋",
	ima = "🧲",
	silicio = "Si",
	aluminio = "Al",
	chip = "💾",
	combustivel_h2o2 = "⛽",
	combustivel_metano = "⛽",
	computador_bordo = "💻",
	titanio = "Ti",
	reator_fusao = "☀️",
	folha_grafeno = "🕸️",
	celula_combustivel = "🔋",
	polimero_espacial = "🧴",
	placa_casimir = "✨",
	tijolo_regolito = "🧱",
	tanque_oxigenio = "🎈",
	estacao_espacial = "🛰️",
	base_lunar = "🌙",
	base_marciana = "🏠",
	habitat_flutuante = "☁️",
}

local CATEGORY_SYMBOLS: { [string]: string } = {
	mineral = "💎",
	organico = "🌱",
	exotico = "✨",
	material = "🔩",
	ferramenta = "🔧",
	arma = "⚔️",
	traje = "🥽",
	foguete = "🚀",
	veiculo = "🛸",
	estacao = "🛠️",
	construcao = "🏠",
	consumivel = "🍀",
}

function Icons.symbol(id: string): string
	local symbol = RESOURCE_SYMBOLS[id] or ITEM_SYMBOLS[id]
	if symbol then
		return symbol
	end
	local entry: any = GameData.resources[id] or GameData.items[id]
	if entry and CATEGORY_SYMBOLS[entry.category] then
		return CATEGORY_SYMBOLS[entry.category]
	end
	return string.upper(string.sub(GameData.displayName(id), 1, 2))
end

-- Fills an icon tile (made by Icons.make) for another id; "" makes it empty.
function Icons.set(icon: Frame, id: string)
	local label = icon:FindFirstChild("Symbol") :: TextLabel?
	if id == "" then
		icon.BackgroundColor3 = Theme.Colors.PanelLight
		icon.BackgroundTransparency = 0.5
		if label then
			label.Text = ""
		end
		return
	end
	icon.BackgroundColor3 = GameData.colorOf(id)
	icon.BackgroundTransparency = 0.1
	if label then
		label.Text = Icons.symbol(id)
	end
end

function Icons.make(id: string, size: UDim2, parent: Instance?): Frame
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.Size = size
	icon.BorderSizePixel = 0
	Theme.corner(icon, UDim.new(0.25, 0))

	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Color3.new(1, 1, 1)
	outline.Thickness = 2
	outline.Transparency = 0.4
	outline.Parent = icon

	local label = Instance.new("TextLabel")
	label.Name = "Symbol"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.8, 0.8)
	label.BackgroundTransparency = 1
	label.Font = Theme.Font
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.35
	label.TextStrokeColor3 = Color3.fromRGB(40, 30, 70)
	label.Parent = icon

	Icons.set(icon, id)
	icon.Parent = parent
	return icon
end

return Icons
