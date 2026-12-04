--!strict
-- What the villagers say. Each NPC answers with a dialog node built from the
-- story stage and the player's quest step; talking can complete quest steps
-- and give rewards (through the DialogContext from QuestSystem).
--
-- Dialogs.root(npcId, context) -> DialogNode

local Types = require(script.Parent:WaitForChild("Types"))
local Quests = require(script.Parent:WaitForChild("Quests"))

type Node = Types.DialogNode
type Choice = Types.DialogChoice
type Context = Types.DialogContext

local MAX_CHOICES = 3

local Dialogs = {}

local function say(lines: { string }, choices: { Choice }?): Node
	return { lines = lines, choices = choices }
end

local function pick(list: { string }): string
	return list[math.random(1, #list)]
end

-- One line for each story stage.
local function byStage(
	context: Context,
	calma: string,
	chegada: string,
	perfurando: string,
	derrotado: string
): string
	local lines: { [string]: string } = {
		calma = calma,
		chegada = chegada,
		perfurando = perfurando,
		derrotado = derrotado,
	}
	return lines[context.stage] or calma
end

local FACTS: { [string]: { string } } = {
	professora = {
		"Sabia que a Terra é redonda? Por isso a gravidade puxa tudo para o centro dela!",
		"As plantas fazem comida com a luz do Sol. Isso se chama fotossíntese!",
		"Tudo é feito de átomos: coisinhas pequenas demais para ver!",
	},
	bibliotecario = {
		"Existem livros com mais de mil anos. E ainda dá para ler!",
		"Cada pedra conta uma história. A Geologia ensina a ler essas histórias.",
		"Shhh... os livros contam segredos para quem lê com calma.",
	},
	cientista = {
		"A luz do Sol leva uns oito minutos para chegar até aqui!",
		"Ímãs muito fortes conseguem fazer coisas flutuarem!",
		"Sinais de rádio viajam na velocidade da luz. Rapidíssimo!",
	},
	ferreira = {
		"Bronze é cobre misturado com estanho. Fica bem mais duro!",
		"Metal quente fica mole e dá para moldar. Mas não encoste: queima!",
		"Uma boa ferramenta faz metade do trabalho!",
	},
	guarda_florestal = {
		"As árvores dão sombra, frutas e ar fresquinho!",
		"Uma muda plantada hoje vira uma árvore grandona amanhã.",
		"Bicho machucado precisa de carinho e de uma bandagem.",
	},
	crianca = {
		"Aqui eu pulo altão! A gravidade é diferente em cada lugar!",
		"Quando eu crescer, vou ser astronauta!",
		"Os drones têm cara de fofos, mas dão choquinho. Cuidado!",
	},
}

----------------------------------------------------------------------------
-- The villagers
----------------------------------------------------------------------------

local function professora(context: Context): Node
	if context.complete("conhecer_professora") then
		return say({
			"Oi! Eu sou a Professora Clara. Bem-vindo à nossa vila!",
			"Aqui a gente aprende ciência fazendo coisas de verdade.",
			"Comece lendo os livros de Geologia e Ecologia. Eles ficam aqui na Escola!",
		}, {
			{
				text = "Que livros são esses?",
				run = function(): Node?
					return say({
						"Pedras e Minerais ensina a reconhecer as rochas.",
						"Amigos da Floresta ensina a cuidar dos bichinhos.",
						"O Seu Otto, da Biblioteca, também adora ler junto!",
					})
				end,
			},
		})
	end
	if context.complete("contar_professora") then
		return say({
			"Um robô gigante?! E um buraco roxo no céu?",
			"Calma, turma. Ciência começa com observação!",
			"Primeiro vamos fazer ferramentas. Junte galhos, pedregulhos e fibras.",
		})
	end
	if context.step == "ver_vale" and context.stage ~= "calma" then
		return say({
			"Você viu aquilo no céu?",
			"Vá até o vale da floresta com cuidado e depois me conte tudo!",
		})
	end
	return say({
		byStage(
			context,
			"Que dia lindo para aprender coisas novas!",
			"O céu se abriu! Fiquem juntos, turma!",
			"Aquele robô está machucando a floresta. Precisamos ajudar!",
			"Vocês foram incríveis! Agora temos muito o que estudar."
		),
	})
end

-- Gives the player the key of a locked room (a LockedDoor with this
-- Room). True the first time, so the villager can say so.
local function unlockOnce(context: Context, room: string): boolean
	local attribute = "Unlocked_" .. room
	if context.player:GetAttribute(attribute) == true then
		return false
	end
	context.player:SetAttribute(attribute, true)
	return true
end

local function bibliotecario(context: Context): Node
	if
		(context.stage == "derrotado" or context.reached("estudar"))
		and unlockOnce(context, "arquivo")
	then
		return say({
			"Vocês salvaram a vila! Os livros pararam de tremer.",
			"Tome: a chave do Arquivo, lá no fundo da Biblioteca. 🗝️",
			"Lá tem mapas antigos e o livro do Sistema Solar. Leia com carinho!",
		})
	end
	if context.step == "ler_livros" then
		local missing: string? = nil
		for _, book in Quests.BOOKS do
			if not context.knows(book) then
				missing = book
				break
			end
		end
		if missing then
			local book: string = missing
			return say({
				"Shhh... bem-vindo à Biblioteca!",
				"Os livros de Geologia e Ecologia ficam na Escola, mas eu posso ler com você.",
			}, {
				{
					text = "Vamos ler juntos!",
					run = function(): Node?
						if context.learn(book) then
							local title = if book == "geologia_basica"
								then "Pedras e Minerais"
								else "Amigos da Floresta"
							return say({
								`Lemos "{title}"! Que leitura gostosa.`,
								"Volte se quiser ler mais!",
							})
						end
						return say({
							"Hmm, as páginas estão grudadas...",
							"Tente ler esse na Escola!",
						})
					end,
				},
			})
		end
	end
	return say({
		byStage(
			context,
			"Shhh... aqui é lugar de silêncio e de boas histórias.",
			"Que barulho é esse lá fora? Nem consigo ler!",
			"Esse robô faz tanto barulho que os livros tremem!",
			"Ufa, voltou o silêncio. Vou escrever um livro sobre vocês!"
		),
	})
end

local function cientista(context: Context): Node
	if context.reached("transmissao") and unlockOnce(context, "ala_avancada") then
		return say({
			"Para chegar até a nave-mãe, você vai precisar estudar MUITO.",
			"Tome a chave da Ala Avançada da Universidade. 🗝️",
			"Lá estão os livros de eletrônica, foguetes, física nuclear e mais!",
		})
	end
	if context.step == "levar_sucata" then
		if context.count("sucata_alien") > 0 and context.complete("levar_sucata") then
			return say({
				"Isso é sucata alienígena? Fascinante!",
				"Olha esses circuitos... não são da Terra!",
				"Vamos parar aquele robô. Depois estudamos tudo com calma!",
			})
		end
		return say({
			"Eu preciso de um pedaço de sucata alienígena para estudar!",
			"Derrote um drone e traga a sucata que ele deixar cair.",
		})
	end
	if context.step == "estudar" then
		local choices: { Choice } = {}
		if context.canTeachAll then
			table.insert(choices, {
				text = "Me ensina?",
				run = function(): Node?
					for _, science in Quests.STUDY do
						context.learn(science)
					end
					return say({ "Pronto! Agora você entende a tecnologia dos alienígenas!" })
				end,
			})
		end
		return say({
			"Agora é hora de estudar o robô!",
			"Examine sucata alienígena e cristais de Astralita. Você vai precisar entender Eletricidade.",
		}, choices)
	end
	if context.complete("transmissao") then
		return say({
			"Descobri uma coisa incrível dentro do robô!",
			"Ele mandava uma transmissão para uma nave-mãe, lá no espaço!",
			"Os alienígenas querem a Astralita da Terra.",
			"Para chegar até eles... vamos precisar de um foguete!",
		})
	end
	if context.step == "foguete" then
		return say({
			"Um foguete precisa de muita ciência: metal, combustível e eletrônica.",
			"Continue estudando. Um dia vamos voar até as estrelas!",
		})
	end
	return say({
		byStage(
			context,
			"Meus aparelhos captaram um sinal estranho vindo do céu...",
			"O sinal ficou fortíssimo! Tem alguma coisa chegando!",
			"Esse robô quer a Astralita, um cristal raro. Não podemos deixar!",
			"Que robô fascinante! Quero estudar cada parafuso."
		),
	})
end

local function ferreira(context: Context): Node
	if context.reached("derrotar_drones") and not context.reached("derrotar_colossal") then
		if
			context.count("marreta_madeira") < 1
			and context.giveOnce("marreta", "marreta_madeira", 1)
		then
			return say({
				"Vai enfrentar os drones? Leve minha Marreta de madeira!",
				"Escolha ela na barra e dê umas marretadas. Bora!",
			})
		end
		return say({
			"Bata nos drones até eles caírem. Mas cuidado com o choquinho!",
			"Quando não tiver drone perto do robô, os escudos dos núcleos caem.",
		})
	end
	if context.step == "juntar_materiais" or context.step == "fazer_picareta" then
		return say({
			"Ferramenta boa começa com material bom!",
			"Com galhos, pedregulhos e fibras dá para fazer uma Picareta de pedra. Abra a Mochila!",
		})
	end
	return say({
		byStage(
			context,
			"Oi! Eu faço ferramentas. Se precisar de uma, me chame!",
			"Que barulhão foi esse? Quase derrubei meu martelo!",
			"Tem drones por aí. Melhor estar preparado!",
			"Quero derreter essa sucata e inventar coisas novas!"
		),
	})
end

local function guarda(context: Context): Node
	if context.step == "falar_guarda" then
		context.complete("falar_guarda")
		local gave = context.giveOnce("bandagens", "bandagem", 2)
		return say({
			"Que bom que você veio! Os bichinhos da floresta estão machucados.",
			if gave
				then "Tome duas bandagens. Use nos animais feridos!"
				else "Faça bandagens com fibras e use nos animais feridos!",
			"Os que estão machucados ficam tristes e quietinhos.",
		})
	end
	if context.step == "curar_animais" then
		return say({
			"Cada bichinho curado fica feliz de novo!",
			`Você já curou {math.min(context.progress, context.goal)} de {context.goal}.`,
		})
	end
	return say({
		byStage(
			context,
			"A floresta está tranquila hoje. Escute os passarinhos!",
			"O que é aquilo descendo no vale?!",
			"A fumaça daquele robô está derrubando as árvores!",
			"A fumaça está sumindo. Vamos plantar mudas e cuidar da floresta!"
		),
	})
end

local function crianca(context: Context): Node
	if context.step == "ver_vale" and context.stage ~= "calma" then
		return say({
			"O robô caiu lá no vale da floresta! Vai lá ver!",
			"Eu fico aqui... de longe!",
		})
	end
	return say({
		byStage(
			context,
			"Oi! Eu sou a Pipoca! Quer brincar de pular?",
			"Olha o céu! Tem um buraco roxo lá em cima!",
			"Aquele robô é gigante! Você vai derrotar ele, né?",
			"Você é o herói da vila! Quero ser igual a você!"
		),
	})
end

local handlers: { [string]: (Context) -> Node } = {
	professora = professora,
	bibliotecario = bibliotecario,
	cientista = cientista,
	ferreira = ferreira,
	guarda_florestal = guarda,
	crianca = crianca,
}

-- The first node when a player talks to an NPC. Adds "curiosity" and "what
-- now?" choices when there is room.
function Dialogs.root(npcId: string, context: Context): Node
	local handler = handlers[npcId]
	local node = if handler then handler(context) else say({ "Olá!" })
	local choices: { Choice } = node.choices or {}
	local facts = FACTS[npcId]
	if facts and #choices < MAX_CHOICES then
		table.insert(choices, {
			text = "Me conta uma curiosidade!",
			run = function(): Node?
				return say({ pick(facts) })
			end,
		})
	end
	if #choices < MAX_CHOICES and context.hint ~= "" then
		table.insert(choices, {
			text = "O que eu faço agora?",
			run = function(): Node?
				local title, hint = context.status()
				return say({
					`Sua missão: {title}.`,
					if hint ~= "" then hint else "Explore e divirta-se!",
				})
			end,
		})
	end
	node.choices = choices
	return node
end

return Dialogs
