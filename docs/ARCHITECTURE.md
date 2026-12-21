# Arquitetura do Cute Space Miners

Este arquivo é o contrato entre as partes do jogo. Quem mexe em um sistema
lê aqui o que os outros sistemas esperam dele. O documento de design (enredo,
planetas, ciências e itens) fica no Claude Docs; os dados do jogo ficam em
`src/shared/Data`.

## Pastas e inicialização

| Pasta | Vira no Roblox | O que tem |
| --- | --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` | Código e dados usados pelo servidor e pelo cliente |
| `src/shared/Data` | `ReplicatedStorage.Shared.Data` | `resources.json`, `sciences.json`, `items.json`, `bodies.json` |
| `src/server` | `ServerScriptService.Server` | Servidor: `Systems/` (carregados sozinhos) e bibliotecas em outras pastas |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | Cliente: `Controllers/` (carregados sozinhos) e bibliotecas (`Input`, `UI`, `Character`, ...) |

Os scripts `init.server.luau` e `init.client.luau` carregam todo ModuleScript
filho de `Systems` (servidor) ou `Controllers` (cliente) e chamam, nesta
ordem, `init()` de todos e depois `start()` de todos (cada `start` em sua
própria thread). Regras:

- `init()` não depende de outro sistema e não espera nada (sem `WaitForChild`
  longo). É onde se criam remotes e se registram comandos de teste.
- `start()` pode usar os outros sistemas e pode esperar.
- Um sistema usa outro com `require(script.Parent.OutroSistema)`.

## Regras de código

- Todo arquivo começa com `--!strict`. Formatação com StyLua (`stylua src`),
  lint com Selene (`selene src`), dados conferidos com
  `python3 tools/validate_data.py`. O CI roda os três e o `rojo build`.
- Comentários do código em inglês; todo texto que o jogador vê em português,
  em frases curtas e amigáveis.
- Nada de `_G`, `shared` ou modelos e áudios de terceiros. O visual é feito
  com peças (`Ball`, `Cylinder`, `Block`, `Wedge`), Terrain e efeitos
  (`ParticleEmitter`, `Beam`, `PointLight`). As únicas assets externas são as
  animações padrão do Roblox.
- O servidor manda. O cliente só pede; o servidor confere tipo e faixa de
  cada argumento, distância, cooldown e inventário. Use `Net.rateLimiter`.
- Sem trabalho por frame desnecessário: IA a 10 Hz, efeitos no cliente,
  decorações ancoradas com `CanQuery`, `CanTouch` e `CastShadow` desligados
  quando não precisam.
- Afinação (números de jogo) fica no topo do módulo de cada sistema.
  `Config.luau` guarda só o que vários módulos usam.

## Módulos compartilhados (`src/shared`)

| Módulo | Para que serve |
| --- | --- |
| `Config` | `Gravity.OneG` (1 g = 110 studs/s²), `Movement` (andar, pulo, dash, nado), `Camera` |
| `Gravity` | `accelerationAt(pos)`, `upAt(pos, fallback)`, `dominantBody(pos)`, `radiusOf(part)`, `strengthAt(R, gs, k, q, r)`, `findBody(bodyId)`, `getBodies()` |
| `GameData` | Dados tipados: `resources`, `sciences`, `items`, `bodies` (mapas por id) e listas; `displayName(id)`, `colorOf(id)`, `miningTier(itemId)`, `booksAt(lugar)`, `discoveryOf(recursoId)`, `recipesAt(estacao)` |
| `SolarLayout` | `compute(sunDirection)` devolve a posição de cada corpo; a Terra fica na origem |
| `Net` | `Net.event(nome)`, `Net.unreliable(nome)`, `Net.func(nome)`, `Net.rateLimiter(porSegundo)` |
| `Tags` | Nomes das tags do CollectionService (tabela abaixo) |
| `Util/Signal` | Eventos entre módulos da mesma máquina: `Signal.new()`, `:Connect`, `:Once`, `:Wait`, `:Fire` |
| `Util/VectorMath` | `projectOnPlane`, `tangent`, `rotationBetween`, `lookAlong`, `smoothAlpha` |
| `Util/Surface` | `groundAt(centro, direção, raioDeOnde, params)`, `standingCFrame(pos, up, giro)`, `directionFromLatLon`, `latLonFromDirection` |

### Gravidade e corpos celestes

Cada corpo é uma peça com a tag `GravityBody` no centro do corpo, com os
atributos `BodyId`, `Radius` (raio médio; na Terra é o nível do mar),
`SurfaceGravity` (studs/s² = `gravity` do JSON × `Config.Gravity.OneG`),
`InfluenceRadius` (studs = `influence` × raio), `CoreRadiusFraction` (`core.k`)
e `CoreDensityRatio` (`core.q`). Dentro do corpo a gravidade segue o modelo de
duas camadas; dentro de várias esferas de influência, a menor ganha.

A Terra tem o eixo em X: polo norte em +X, polo sul em −X, e a vila no
equador, em +Y (latitude 0, longitude 0 em `Surface.directionFromLatLon`).

### Como o mundo é montado

`Systems/World` é o maestro. No `start()` ele calcula as posições
(`SolarLayout`), cria em `Workspace.SolarSystem.<bodyId>` um Model por corpo,
com uma peça invisível `GravityCenter` (a fonte de gravidade, com os
atributos acima) e duas pastas: `Ground` (chão onde se anda) e `Decorations`
(o resto). Depois chama os construtores, cada um recebendo um
`BodyContext` (`src/server/World/Types.luau`):

- `World/Earth`: `Earth.build(context)` e `Earth.biomeAt(direction)`.
- `World/Bodies`: `Bodies.buildAll(contexts)` para todos os outros corpos.

Quando terminam, o `World` deixa os jogadores nascerem
(`CharacterAutoLoads` começa desligado no `default.project.json`) e dispara
`World.ready`. O spawn (`SpawnLocation`) fica na praça da vila e é criado
pelo construtor da Terra.

## Cliente (`src/client`)

| Módulo | Para que serve |
| --- | --- |
| `Input/ActionInput` | Botões do jogo em PC, controle e celular. `onBegan(acao, fn)`, `onEnded(acao, fn)`, `isDown(acao)`, `block(motivo)` e `unblock(motivo)` enquanto um menu está aberto, `getButton(acao)` |
| `Character/CharacterState` | Estado do personagem local: `root`, `humanoid`, `up`, `facing`, `gravity`, `grounded`, `swimming`, `dashing`; `addImpulse(v)`, `setSpeedMultiplier(motivo, x)`, `playAction("Slash" ou "Lunge")` |
| `Character/CharacterAnimator` | Poses (parado, andar, correr, pular, cair, nadar) e golpes |
| `UI/Theme` | Visual dos menus: `panel`, `label`, `button`, `screen`, cores e fonte |
| `UI/Notify` | Mensagens no topo da tela: `Notify.show(texto, tipo)` |
| `Controllers/GravityCharacterController` | Andar, pular, dash e nadar na gravidade do planeta |
| `Controllers/GravityCamera` | Câmera em terceira pessoa com o "para cima" do planeta. Para momentos da história: `GravityCamera.shake(forca, segundos)` e `GravityCamera.lookAt(ponto, segundos)` (outros controllers dão `require(script.Parent.GravityCamera)`) |
| `Controllers/GravityHudController` | Mostra o corpo e a gravidade em g |
| `Controllers/NotifyController` | Liga o remote `Notify.Show` às mensagens |
| `Controllers/DevController` | Comandos de teste no chat, só no Studio |

Ações de `ActionInput`: `Jump`, `Dash`, `Attack`, `Mine`, `UseItem`,
`Inventory`, `Journal`, `Hotbar1` a `Hotbar5`, `HotbarPrev`, `HotbarNext`.
Pegar e conversar usam `ProximityPrompt` (E no teclado, X no controle, toque
no celular). Um menu que abre com controle define `GuiService.SelectedObject`.

## Tags e atributos

| Tag | Quem cria | Atributos | Quem usa |
| --- | --- | --- | --- |
| `GravityBody` | Mundo | `BodyId`, `Radius`, `SurfaceGravity`, `InfluenceRadius`, `CoreRadiusFraction`, `CoreDensityRatio` | Todos |
| `OreNode` | Mundo (minérios); História (árvores derrubadas viram `madeira`) | `Resource` (id do recurso), `Amount` (golpes que faltam), `MaxAmount`, `Depleted` (posto pela Jogabilidade), `NoRespawn` (opcional: some em vez de voltar) | Jogabilidade minera |
| `Pickup` | Mundo; História (sucata de drone) | `Resource`, `Count`, `NoRespawn` (opcional) | Jogabilidade põe o aviso de pegar e faz reaparecer |
| `Tree` | Mundo | `Felled` (bool) | História derruba algumas |
| `Book` | Mundo, dentro da escola, biblioteca e universidade | `ScienceId`, `Place` | Jogabilidade põe o aviso de ler e ensina a ciência |
| `Station` | Jogabilidade (o jogador constrói e coloca) | `StationId` (`bancada`, `fornalha`, `laboratorio`, `estaleiro`), `OwnerUserId` | Jogabilidade |
| `NpcSpawn` | Mundo | `NpcId` | História cria o NPC ali |
| `Npc` | História | `NpcId` | História |
| `Animal` | Mundo (e a IA de passeio) | `Species` (palavra em português, minúscula: `coelho`, `capivara`...), `Health`, `MaxHealth`, `Hurt`, `DisplayName` (opcional) | História machuca; Jogabilidade cura com bandagem |
| `Enemy` | História | `EnemyId`, `Health`, `MaxHealth` | História (combate) |
| `AlienLandingSite` | Mundo (uma peça marcadora no vale) | nenhum | História |
| `VillageCenter` | Mundo (uma peça marcadora na praça) | nenhum | Todos |
| `Home` | Mundo (peça invisível no chão da Sua Casa, na vila) | `Radius` | Jogabilidade só deixa construir estações dentro desse raio |
| `LockedDoor` | Mundo (porta do Arquivo da Biblioteca e da Ala Avançada da Universidade) | `Room` (`arquivo`, `ala_avancada`), `Hint` | O cliente abre a porta só para o jogador com o atributo `Unlocked_<Room>`, que a História dá pelo diálogo (bibliotecário depois do robô; cientista na missão da transmissão) |

Pastas no `Workspace` criadas pela Jogabilidade: `HeldItems` (item na mão de cada
jogador; fica fora do personagem para não pesar no controle de gravidade),
`Stations` (estações colocadas) e `PlantedTrees` (mudas plantadas).

Os NPCs da vila (`NpcId` dos `NpcSpawn`): `professora` (escola, dá as
primeiras missões), `bibliotecario` (biblioteca), `cientista` (universidade),
`ferreira` (oficina perto da praça), `guarda_florestal` (borda da floresta,
cuida dos animais), `crianca` (brinca na praça).

Atributos do Sistema Solar: o modelo de cada corpo tem `Axis`, `Front`,
`VisualRadius`, `LandingDirection` e `Built`. O Sol e os gigantes gasosos e de
gelo têm uma peça `Ground.Mirante` (mirante de vidro flutuante, porque não dá
para pousar neles). Peças que o cliente anima: `SkySpin`, `SkySpinAxis`,
`SkySpinCenter` (giram) e `SkyPulse`, `SkyPulseMin`, `SkyPulseMax` (pulsam).
No cliente, `SkyController.getSpaceFactor()` devolve 0 na Terra de dia e 1 no
espaço ou à noite; use para apagar névoa e atmosfera.

## APIs de servidor entre sistemas

Cada sistema expõe estas funções e sinais. Quem usa chama com
`require(script.Parent.<Sistema>)`.

**Mundo** (`Systems/World`)

- `World.isReady(): boolean`, `World.waitUntilReady()` e `World.ready: Signal`
  (dispara uma vez, quando o terreno, a vila e os planetas estão prontos e os
  personagens podem nascer). Quem usa o mundo no `start()` chama
  `World.waitUntilReady()` primeiro.
- `World.getBody(bodyId): BasePart?` — a peça `GravityCenter` do corpo.
- `World.getBodyModel(bodyId): Model?` e `World.getContext(bodyId)`.
- `World.groundAt(bodyId, direction): Vector3?` — o chão (terreno ou peças da
  pasta `Ground`) naquela direção a partir do centro.
- `World.biomeAt(direction): string` — na Terra: `ocean`, `beach`, `meadow`,
  `forest`, `desert`, `mountain`, `snow`, `volcano`, `valley`, `village`.

**Jogabilidade**

- `InventorySystem.add(player, id, count): boolean`
- `InventorySystem.remove(player, id, count): boolean` — tudo ou nada.
- `InventorySystem.count(player, id): number`
- `InventorySystem.getEquipped(player): string?` — item do espaço escolhido
  na barra.
- `InventorySystem.changed: Signal<Player, string, number>` — jogador, id,
  quantidade nova.
- `KnowledgeSystem.knows(player, scienceId): boolean`
- `KnowledgeSystem.learn(player, scienceId, how): boolean` — `how` é
  `"book"`, `"discover"`, `"research"` ou `"feat"`.
- `KnowledgeSystem.addFeat(player, featId, amount)` — por exemplo
  `"curar_animais"`.
- `KnowledgeSystem.learned: Signal<Player, string>`
- `MiningSystem.mined: Signal<Player, string, number>` — jogador, recurso,
  quantidade.
- `CraftingSystem.crafted: Signal<Player, string, number>`
- Também existem: `InventorySystem.equippedChanged`, `has`, `removeMany`
  (tudo ou nada), `getAll`, `getHotbar`, `clear`; `KnowledgeSystem.getFeat`,
  `getKnown`. `KnowledgeSystem.learn` devolve `false` quando falta uma
  ciência pedida antes.

**História e combate**

- `StorySystem.getStage(): string` — `"calma"`, `"chegada"`, `"perfurando"`,
  `"derrotado"`. `StorySystem.stageChanged: Signal<string>`.
- `CombatSystem.damage(target: Model, amount, attacker: Player?)` — tira vida
  de um `Enemy` e devolve `"hit"`, `"killed"`, `"blocked"` ou `"ignored"`.
- `StorySystem.stageIndex(stage?)`, `getSite()` (posição e "para cima" do
  pouso) e `setStage(stage)` (usado pelo `/historia`).
- `StorySystem.defeated: Signal<{Player}>` — a cada derrota do Escavador,
  quem ajudou (quebrou um núcleo ou estava a até 120 studs do pouso).
  `StorySystem.returnAt()` — hora do servidor em que o robô derrotado pode
  voltar (0 = não está derrotado).
- **Multiplayer:** a história do mundo é uma só, mas o crédito é de cada
  jogador. 3 minutos depois de uma derrota, se algum jogador ainda está nas
  missões `derrotar_drones`, `levar_sucata` ou `derrotar_colossal`, o céu abre
  de novo e outro Escavador chega. Os núcleos ganham +50% de vida por jogador
  a mais perto do pouso (até 3×), e os robôs dos planetas +25% (chefe +50%)
  por jogador a mais perto do acampamento quando nascem.
- `EnemySystem.died: Signal<Model, string, {Player}>`, `damaged`,
  `damage`, `stun`, `knockback`, `spawnDrone`, `guard`/`stopGuard`,
  `clearDrones`, `dronesNear`, `droneCount`, `findEnemy`.
- `NpcSystem.talked: Signal<Player, string>` e `getNpc(id)`.
- `QuestSystem.currentStep(player)`, `complete(player, stepId)`, `setStep`,
  `stepCompleted: Signal<Player, string>`.

Atributos que a História publica: em `Workspace.Story` (`Stage`,
`StageSince`, `SitePosition`, `SiteUp`, `Pollution`, `ReturnAt`, `PollutionRadius` e o
buraco de minhoca: `WormholeState`, `WormholeCFrame`, `WormholeRadius`,
`WormholeSince`); no robô (`LandedAt`, `DefeatedAt`, `DrillSpinning`,
`Powered`); no jogador, a missão atual (`QuestIndex`, `QuestTitle`,
`QuestHint`, `QuestCurrent`, `QuestGoal` e outros); nos inimigos
(`EnemyId` = `drone`, `nucleo` ou `robo`, `Health`, `MaxHealth`, `State`; os
núcleos também `Shielded` e `Broken`; os robôs dos planetas também
`RobotKind`, `RobotName`, `RobotLevel`, `Chief` e `BodyId`).

**Pontos** (`Systems/ScoreSystem`)

- Cada jogador tem `leaderstats` (`Pontos`, `Ciências`, `Lugares`), que a
  lista de jogadores do Roblox mostra, e o atributo `Score`.
- Cada coisa vale uma vez por jogador: ciência (10 + 10 × nível), primeira
  vez que faz um item (5 + 5 × nível), missão (25), corpo novo visitado
  (25 × `chapter`), bioma novo da Terra (10), primeiro drone (10), primeiro
  robô (15) e chefe (40) de cada corpo, Escavador Colossal (100; 25 por
  ajudar de novo).
- `ScoreSystem.award(player, chave, pontos, motivo)` (uma vez por chave),
  `add(player, pontos, motivo)`, `get(player)`, `changed: Signal<Player, number>`.

**Progresso salvo** (`Systems/SaveSystem`, `Gameplay/SaveData`)

- Um DataStore (`Progresso_v1`; no Studio `Progresso_Studio_v1`, para os
  testes nunca mexerem nos saves de verdade), uma chave por jogador
  (`player_<UserId>`), sempre com `UpdateAsync`. Guarda pontos, mochila e
  barra, ciências e feitos, a missão atual e onde estão as bancadas da casa.
  A história do servidor (Escavador, poluição) não é salva.
- Cada sistema salvo tem `exportSave(player)` (tabela simples, só JSON) e
  `importSave(player, dados)` (aceita qualquer coisa: descarta ids que não
  existem mais e números fora da faixa, sem disparar sinais como `learned`).
  Um sistema novo que precise salvar algo segue o mesmo par e entra em
  `SaveSystem` (`snapshotOf` e `apply`).
- No `PlayerRemoving`, esses sistemas soltam o estado do jogador com
  `task.defer`, para o `SaveSystem` ainda conseguir ler tudo na saída.
- Trava de sessão: quem carrega grava `lock = { session, time }`; outro
  servidor espera até 40 s a trava sair e depois assume. O servidor que
  perdeu a trava para de salvar aquele jogador. Salva a cada 60 s, na saída
  e no `BindToClose`.
- O personagem só nasce quando o progresso chegou: o `World` deixa
  `CharacterAutoLoads` desligado e chama `LoadCharacter` quando o atributo
  `ProgressLoaded` do jogador fica verdadeiro (e também renasce depois de
  morrer). Se o save não puder ser lido num servidor de verdade, o jogador
  é convidado a entrar de novo, nunca joga com um perfil vazio.
- Mudou o formato? Aumente `CURRENT_VERSION` e escreva a migração em
  `MIGRATIONS`.

**Robôs dos planetas** (`Systems/RobotSystem`, `src/server/Robots/`)

- Cada corpo de `Robots/Catalog` (todos menos a Terra) tem acampamentos de
  robôs longe do ponto de pouso; corpos sem chão têm um em volta do mirante.
  Um acampamento acorda quando um jogador chega a 170 studs, renasce os
  robôs derrotados (45 s; chefe 90 s) e dorme 15 s depois que todos saem.
- O nível é o `chapter` do corpo em `bodies.json` (Lua 2, Marte 3, ...,
  nave-mãe 9): vida, dano, velocidade, alcance e o tempo de aviso antes do
  ataque vêm de `Catalog.level`. Do nível 4 em diante cada acampamento tem
  um chefe (coroa, 2,5× vida).
- Tipos de movimento: `hover`, `walk`, `burrow` (cava por baixo do chão e não
  leva dano lá). Ataques, sempre avisados no chão: `zap`, `beam` (linha),
  `bomb` (círculo), `charge` (linha e investida), `slam` (anel; pule!),
  `leap` (círculo e salto).
- Os robôs são `Enemy` com `EnemyId = "robo"`: o `CombatSystem` dá o dano, e
  o `RobotSystem` escuta `EnemySystem.damaged` e `died` (explode, solta
  sucata e às vezes o mineral principal do corpo).

## Remotes

Nome no formato `Sistema.Coisa`. O servidor cria todos no `init()`.

| Remote | Direção | Argumentos |
| --- | --- | --- |
| `Notify.Show` | servidor → cliente | `text: string, kind: string` |
| `Dev.Command` | cliente → servidor | `text: string` (só existe no Studio) |
| `Inventory.Sync` | servidor → cliente | `{counts, hotbar[5] ("" = vazio), selected}` |
| `Inventory.SelectSlot` | cliente → servidor | `slot` (1 a 5; até 12 por segundo) |
| `Inventory.SetSlot` | cliente → servidor | `slot, id` (`""` limpa; só item que o jogador tem; 6/s) |
| `Inventory.RequestSync` | cliente → servidor | nenhum (1/s) |
| `Knowledge.Sync` | servidor → cliente | `{known[], feats{}, pending[]}` |
| `Knowledge.RequestSync` | cliente → servidor | nenhum (1/s) |
| `Knowledge.Research` | cliente → servidor | `scienceId` (2/s; ciência de pesquisa, requisitos conhecidos, laboratório a até 16 studs, custo tirado de uma vez) |
| `Knowledge.Book` | servidor → cliente | `scienceId, learnedNow` |
| `Knowledge.Learned` | servidor → cliente | `scienceId, how` |
| `Mining.Hit` | cliente → servidor | um `OreNode` ou um `Vector3` (5/s e 0,3 s entre golpes; a até 15 studs; o nível da ferramenta vem do inventário no servidor; nada de cavar a menos de 70 studs da praça nem na água) |
| `Mining.Result` | servidor → cliente | `position, resourceId ("" = só poeira), count` |
| `Crafting.Craft` | cliente → servidor | `itemId` (4/s; ciências, estação a até 16 studs, ingredientes tirados de uma vez) |
| `Crafting.Open` | servidor → cliente | `stationId` (depois de checar a distância do aviso) |
| `ItemUse.Use` | cliente → servidor | `itemId` (4/s; tem que ser o item na mão; espera própria de cada item) |
| `ItemUse.Effect` | servidor → cliente | `kind` (`heal`, `plant`, `water`, `scan`), `position?` |
| `Combat.Attack` | cliente → servidor | `aim: Vector3` (6/s; vetor finito de tamanho 0,5 a 1,5; espera de 0,45 s; o servidor escolhe a arma pelo item na mão e o alvo: corpo a corpo até 9 studs num cone de 100°, à distância até 80 studs, sempre com linha de visão) |
| `Combat.Hit` | servidor → todos (não confiável) | `target, position, amount, result, from?` |
| `Enemy.Fx` | servidor → todos (não confiável) | `kind` (`explode`, `spawn`, `zap`, `core`), `position`, `target?` |
| `Dialog.Show` | servidor → cliente | `{npcId, name, role, color, lines, choices (até 3), token}` |
| `Dialog.Choose` | cliente → servidor | `token, choice` (0 = tchau; 8/s; o token tem que ser o da conversa aberta; vivo e a até 16 studs do morador) |
| `Dialog.Close` | servidor → cliente | nenhum |
| `Robot.Fx` | servidor → clientes a até 350 studs | `kind` (`aim`, `beam`, `circle`, `ring`, `boom`, `wave`, `dust`), `position`, `other?` (fim da linha ou "para cima"), `size?`, `duration?`, `color?` |
| `Robot.Dust` | servidor → clientes a até 350 studs (não confiável) | igual ao `Robot.Fx`, só `kind = "dust"` |

Cada sistema novo acrescenta aqui os seus, com argumentos e checagens.

## Comandos de teste (só no Studio)

Digite no chat. Um sistema registra os seus no `init()` com
`DevSystem.register(nome, descrição, function(player, args) ... end)`.
`/ajuda` lista todos.

Foguete de teste: `/foguete <lugar>` cria um foguete na sua frente; segure E
para lançar e ele leva você até o lugar (os mesmos pontos do `/ir`). O voo
(`Shared/Util/RocketFlight`) sobe pela normal do chão, contorna todos os
corpos, vira e pousa de ré pela normal do destino. O servidor põe o plano no
foguete (atributos `FlightPlan` e `FlightStart`) e cada cliente move o
foguete (`RocketFlightController`). No destino o foguete espera para levar
você de volta.

Água no chão (`Gameplay/GroundWater`): buracos cavados na Terra abaixo do
lençol d'água (nível do mar + 2 studs) enchem de água, e água do mar, rio ou
lago ao lado de um buraco escorre para ele e pelos túneis cavados, sem subir
acima do próprio nível.

Corpos com `detailRadius` em `bodies.json` são montados nesse raio e depois
ampliados (`Model:ScaleTo`) até o `radius`, para os detalhes crescerem junto. O painel
🛠️ Adm (só no Studio, à esquerda da tela) tem botões para viajar, chamar o
foguete, ganhar itens e mudar a história.

Mapa: `ReplicatedStorage.EarthMap` (StringValue criado pelo MapSystem quando o
mundo fica pronto): uma letra por célula de 5° (`a` = `Heightmap.BIOMES[1]`),
atributos `Width`, `Height`, `Biomes` e `Places` (JSON). O cliente abre o mapa
com M, D-pad para baixo ou o botão Mapa.

Pontos: `/pontos` mostra os seus pontos e o placar do servidor.

Progresso: `/salvar` salva agora; `/zerar` apaga o seu progresso salvo (do
Studio) e começa do zero.

Robôs: `/robos` lista os robôs e o nível de cada corpo; `/robo [tipo] [nível]`
cria um robô de teste na sua frente (sem tipo, o do corpo onde você está).

Sistema Solar: `/ir <lugar>` (nome ou id, sem acento, ou começo único de 3+
letras: `/ir lua`, `/ir marte`, `/ir sol`, `/ir nave`, `/ir terra`) leva a um
ponto de pouso iluminado, ou ao mirante quando o corpo não tem chão; `/corpos`
lista os lugares.

## Dono de cada arquivo

| Área | Arquivos |
| --- | --- |
| Base (CTO) | `src/shared/*.luau`, `src/shared/Util`, `src/client/Input`, `src/client/Character`, `src/client/UI/Theme.luau`, `src/client/UI/Notify.luau`, controllers de gravidade, câmera, HUD de gravidade, notificações e testes, `Systems/World.luau` (maestro), `src/server/World/Types.luau`, `DevSystem`, `NotifySystem`, `CharacterSystem`, `default.project.json`, `docs/` |
| Terra | `src/server/World/Earth/`, `AnimalSystem`, `LightingSystem`, `src/client/Controllers/EarthAmbienceController.luau` (sons e efeitos de ambiente, se precisar) |
| Sistema Solar | `src/server/World/Bodies/`, `src/server/Systems/TravelDevSystem.luau` (comando `/ir`), `src/client/Controllers/SkyController.luau`, `src/client/Sky/` |
| Jogabilidade | `InventorySystem`, `KnowledgeSystem`, `MiningSystem`, `PickupSystem`, `CraftingSystem`, `ItemUseSystem`, `src/server/Gameplay/`, `src/client/Gameplay/`, os controllers de HUD, mochila, diário e construção |
| História e combate | `StorySystem`, `EnemySystem`, `CombatSystem`, `NpcSystem`, `QuestSystem`, `src/server/Story/`, `src/client/Story/`, os controllers de diálogo, missões e combate |
| Pontos | `ScoreSystem` |
| Robôs dos planetas | `RobotSystem`, `src/server/Robots/`, `src/client/Controllers/RobotController.luau` |

Os dados em `src/shared/Data` podem ser ajustados por qualquer área, sempre
rodando `python3 tools/validate_data.py` depois.

## Ainda não existe

- Órbitas e voo de foguete (etapa do foguete).
- Fases de ritmo.
