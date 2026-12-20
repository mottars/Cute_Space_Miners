--!strict
-- The story quest chain. Every player walks it at their own pace, one step
-- after another (see Systems/QuestSystem for how each step is checked).

export type Step = {
	id: string,
	title: string, -- shown in the tracker
	hint: string, -- what to do, shown under the title
	goal: number, -- 1 for "do it once"
	waitHint: string?, -- shown instead of the hint while the story is calm
	returnHint: string?, -- shown while the robot is down and the player has not beaten it
}

local Quests = {}

Quests.BOOKS = { "geologia_basica", "ecologia" }
Quests.STUDY = { "xenotecnologia", "supercondutividade" }
Quests.MATERIALS = {
	{ id = "galho", amount = 2 },
	{ id = "pedregulho", amount = 3 },
	{ id = "fibra", amount = 2 },
}
Quests.HEALS = 3
Quests.DRONES = 3
Quests.VALLEY_DISTANCE = 70 -- studs from the robot that count as "seeing the valley"

Quests.steps = {
	{
		id = "conhecer_professora",
		title = "Conheça a Professora Clara",
		hint = "Ela está na Escola da vila.",
		goal = 1,
	},
	{
		id = "ler_livros",
		title = "Hora da leitura",
		hint = "Leia Geologia básica e Ecologia (na Escola ou com o Seu Otto).",
		goal = 2,
	},
	{
		id = "ver_vale",
		title = "O céu se abriu!",
		hint = "Vá até o vale da floresta ver o que caiu.",
		waitHint = "Fique de olho no céu...",
		goal = 1,
	},
	{
		id = "contar_professora",
		title = "Conte para a Professora",
		hint = "Volte à Escola e conte o que você viu.",
		goal = 1,
	},
	{
		id = "juntar_materiais",
		title = "Junte materiais",
		hint = "2 galhos, 3 pedregulhos e 2 fibras.",
		goal = 7,
	},
	{
		id = "fazer_picareta",
		title = "Faça uma picareta",
		hint = "Abra a Mochila e faça a Picareta de pedra.",
		goal = 1,
	},
	{
		id = "falar_guarda",
		title = "Fale com o Guarda Juca",
		hint = "Ele cuida da floresta, perto das árvores.",
		goal = 1,
	},
	{
		id = "curar_animais",
		title = "Cure os bichinhos",
		hint = "Use bandagens nos animais machucados.",
		goal = Quests.HEALS,
	},
	{
		id = "derrotar_drones",
		title = "Derrote 3 drones",
		hint = "A Bia, na Oficina, tem uma marreta para você.",
		returnHint = "Outro jogador já derrotou o robô. Ele volta pelo céu daqui a pouco!",
		goal = Quests.DRONES,
	},
	{
		id = "levar_sucata",
		title = "Leve sucata à Dra. Estela",
		hint = "Pegue sucata alienígena e vá à Universidade.",
		goal = 1,
	},
	{
		id = "derrotar_colossal",
		title = "Derrote o Escavador Colossal",
		hint = "Afaste os drones e quebre os 3 núcleos brilhantes!",
		returnHint = "Outro jogador já derrotou o robô. Ele volta pelo céu daqui a pouco!",
		goal = 1,
	},
	{
		id = "estudar",
		title = "Estude o robô",
		hint = "Descubra Xenotecnologia e Supercondutividade (precisa de Eletricidade).",
		goal = 2,
	},
	{
		id = "transmissao",
		title = "Uma descoberta!",
		hint = "A Dra. Estela quer falar com você na Universidade.",
		goal = 1,
	},
	{
		id = "foguete",
		title = "Continua: construa um foguete!",
		hint = "Um dia vamos voar até a nave-mãe.",
		goal = 1,
	},
} :: { Step }

Quests.indexOf = {} :: { [string]: number }
for index, step in Quests.steps do
	Quests.indexOf[step.id] = index
end

return Quests
