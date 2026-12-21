# Cute Space Miners

Jogo no Roblox de exploração e mineração espacial, fofo e colorido, em terceira
pessoa. Planetas pequeninos com gravidade própria (estilo Mario Galaxy), física
de voo inspirada em Outer Wilds, crafting, pesquisa, combate contra robôs
alienígenas e fases especiais de ritmo.

## Como rodar no Roblox Studio (Windows)

O código fica aqui no GitHub e é enviado para o Studio pelo **Rojo**.

### Uma vez só

1. Instale o [Roblox Studio](https://create.roblox.com/).
2. Instale o [Rokit](https://github.com/rojo-rbx/rokit) (gerenciador das ferramentas).
   No PowerShell:
   ```powershell
   Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression
   ```
   Feche e abra o PowerShell de novo.
3. Baixe este repositório (`git clone` ou "Code → Download ZIP") e, dentro da pasta:
   ```powershell
   rokit install
   rojo plugin install
   ```
   O segundo comando instala o plugin do Rojo no Studio.

### Toda vez que for testar

1. Na pasta do projeto: `rojo serve`
2. Abra o Studio com um place vazio (o modelo **Baseplate** serve; a base e o
   spawn dele são removidos automaticamente quando o jogo roda).
3. Na aba **Plugins**, clique em **Rojo → Connect**.
4. Aperte **Play** (F5).

Alternativa sem o plugin: `rojo build -o CuteSpaceMiners.rbxlx` e abra esse
arquivo no Studio.

### Progresso salvo no Studio

O jogo salva os pontos e o progresso de cada conta (DataStore). No Studio
isso só funciona com o lugar **publicado** e com **Game Settings → Security →
Enable Studio Access to API Services** ligado. Sem isso o jogo roda normal e
avisa que o progresso não está sendo salvo. O Studio usa um save separado do
jogo publicado. `/salvar` salva na hora e `/zerar` começa do zero.

## Controles (por enquanto)

| Ação | Teclado e mouse | Controle |
| --- | --- | --- |
| Andar | WASD | Analógico esquerdo |
| Pular | Espaço | A |
| Girar a câmera | Botão direito do mouse + arrastar, ou setas ← → | Analógico direito |
| Zoom | Rodinha do mouse | |

## Estrutura

- `src/shared` → `ReplicatedStorage.Shared`: configurações, planetas, gravidade, matemática
- `src/server` → `ServerScriptService.Server`: monta o mundo (planeta, Sol, luz)
- `src/client` → `StarterPlayerScripts.Client`: personagem, câmera, animações

Valores de jogo (velocidade, pulo, câmera) ficam em `src/shared/Config.luau`;
os planetas ficam em `src/shared/Planets.luau`.

## Verificações

- Formatação: `stylua src`
- Lint: `selene src`
- O GitHub Actions roda os dois e um `rojo build` em cada pull request.
