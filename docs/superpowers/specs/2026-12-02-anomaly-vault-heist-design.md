# Design Document — Jogo #1: Cofre de Anomalias (Anomaly Heist)

**Data:** 2026-12-02  
**Status:** APROVADO pelo dono do projeto  
**Workspace / Projeto:** `C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist`  
**Escopo:** Projeto completo (MVP jogável com Trading + QA iterativo por subagentes + base modular para atualizações semanais e futuros jogos do estúdio)

---

## 1. Intenção e o "Por Quê"

Criar um jogo de Roblox projetado desde a raiz com base em dados reais de retenção, descoberta e monetização da plataforma, com foco em:

- **Alto clique na descoberta (CTR):** tema diferenciado que foge dos clones genéricos de pets, misturando **Assalto a Cofres de Alta Segurança** com **Contenção de Anomalias Vivas** (estética estilizada limpa + humor/raridades absurdas ideais para clipes no TikTok/YouTube Shorts).
- **Retenção de 30+ minutos por sessão:** entrada sem fricção (< 30 segundos até a primeira recompensa), micro-loop viciante de 20–45 segundos, desbloqueio de novos setores a cada 5–10 minutos e **Eventos Globais do Servidor** com timer visível a cada 8 minutos.
- **Retorno diário saudável (D1/D7/D30):** renda offline propositalmente reduzida, Recompensas Diárias, Index de Coleção com bônus permanentes, Rebirth sem perda de coleção e pipeline estruturado para **atualizações semanais**.
- **Monetização forte e ética em Robux:** foco em impulso emocional justo (reviver mantendo loot, disparar eventos climáticos globais), conveniência permanente (Gamepasses) e transparência total dentro das políticas da Roblox, preservando aprovação acima de 90%.
- **Escala de estúdio:** viável para iniciar **solo (~6h/dia)** com apoio de subagentes de IA, organizado em arquitetura modular pronta para integrar um desenvolvedor experiente futuramente e reutilizar sistemas-chave nos próximos jogos/mapas do estúdio.

---

## 2. Metas, Não-Metas e Anti-Metas

### Metas
1. **FTUE < 30 segundos:** jogador nasce na própria Base-Cofre, segue guia visual direto ao Setor 1, captura a primeira Anomalia, volta vivo e trava na cápsula com ganho imediato de dinheiro/seg.
2. **Qualidade visual acima da média:** todos os modelos 3D de destaque (hero assets) criados no **Blender** e exportados limpos para o Roblox Studio, combinados com a UI tátil do kit **Stud-UI-Clean-Roblox**.
3. **Economia matematicamente balanceada:** curvas de preço, renda, Rebirth e renda offline testadas via `roblox-simulator-economy` (Lune) antes de travar os números finais, com 100% de autoridade no servidor.
4. **Fluxo direto via MCP (sem Rojo):** desenvolvimento direto no Roblox Studio via **Roblox Studio MCP** + **Blender MCP**, com espelho dos scripts `.luau` no workspace local para versionamento e testes automatizados em Lune.
5. **Paridade Mobile + PC:** controles confortáveis para toque e teclado/mouse, UI escalável via `WindowScale` único e orçamento de polígonos/partículas leve para 60 FPS no celular.
6. **Facilidade de Live-Ops semanal:** todo conteúdo (anomalias, setores, mutações, eventos, loja) orientado a tabelas de configuração (`Config/`), permitindo lançar novidades semanais sem reescrever lógica central.
7. **Sistema de Trocas (Trading) seguro no MVP:** troca de anomalias entre jogadores no servidor com janela dupla `Stud-UI`, trava anti-golpe de 5s, transferência atômica anti-duplicação e respeito a `PolicyService.IsPaidItemTradingAllowed`.
8. **Qualidade verificada por QA iterativo:** após a construção, subagentes dedicados de QA auditam código/exploits, inspecionam visualmente modelos/texturas no Blender e testam jogabilidade/UI/texturas ao vivo no Roblox Studio — recriando o que não ficar excelente até atingir alto padrão visual e funcional.

### Não-Metas (Fora do Escopo do MVP)
- Uso de Rojo (explicitamente descartado pelo dono do projeto em favor do Roblox Studio MCP).
- Invasão ou roubo permanente dentro da Base de outros jogadores (PvP de base).
- Mundo aberto gigante, combate complexo estilo RPG/FPS ou modo Tower Defense.

### Anti-Metas (O que caracterizaria fracasso)
- **Visual "feito de blocos genéricos":** usar Parts improvisadas no Studio no lugar de modelos estilizados feitos no Blender para anomalias, cápsulas, portas de cofre e guardiões.
- **Renda offline excessiva:** se o jogador voltar e estiver rico demais para pular conteúdo sem jogar, o jogo perde a graça e o jogador enjoa.
- **Paywalls ou frustração tóxica:** perder permanentemente uma anomalia rara já guardada na base ou travar progresso atrás de Robux (gera dislikes e derruba o algoritmo).
- **Tempos mortos ou atalhos que quebrem o risco:** caminhadas vazias acima de 15 segundos para entrar na ação, ou teleportes que permitam fugir com loot sem enfrentar os perigos do setor.

---

## 3. Abordagens Consideradas

Antes de definir este design, avaliamos 3 caminhos principais para o primeiro jogo com base nos rankings ao vivo de `roblox.com/charts`:

| Abordagem | Resumo | Trade-offs | Decisão |
| :--- | :--- | :--- | :--- |
| **1. Extração de Risco + Base Passiva + Eventos ao Vivo** *(Fusão: Assalto a Cofres + Contenção de Anomalias)* | Invadir setores de contenção, burlar segurança/entidades, roubar anomalias vivas e contê-las em cápsulas na base para gerar $/s + mutações em eventos globais. | Menor tempo até MVP viciante, updates semanais rápidos, monetização comprovada e ótimo encaixe com `Stud-UI-Clean-Roblox` + Blender. Exige forte game feel e tema original para se destacar dos clones. | **Escolhida (Jogo #1)** |
| **2. Sobrevivência Co-op em Noites/Ondas com Acampamento** | 1–6 jogadores coletam recursos de dia e defendem a base à noite tentando bater recordes. | Excelente retenção por partida (30–45 min) e forte apelo para clipes/amigos; porém maior complexidade de IA/co-op e monetização mais delicada no MVP. | **Guardada no Backlog (Jogo #2)** |
| **3. Tower Defense com Colecionáveis** | Partidas de ondas + Modo Infinito com unidades de roleta. | Líder em faturamento médio, mas altíssimo custo de produção de dezenas de unidades animadas 3D para início solo sem marca famosa. | **Descartada** |

**Decisão de risco entre jogadores (dentro da Abordagem 1):**
- **Escolhida — Opção A (PvE Intenso + Disputa pelo Loot nas Zonas, Base 100% Segura):** O perigo vem de lasers, câmeras, alarmes de Lockdown e Entidades Guardiãs. Se o jogador cair carregando uma anomalia na zona de risco, pode reviver com Robux mantendo o loot ou soltar; ao soltar, a anomalia cai no chão da zona por 25s e qualquer jogador pode correr para pegá-la. Uma vez contida na cápsula da Base, pertence ao jogador em definitivo.
- **Descartada para o MVP — Opção B (Invasão/Roubo de Bases):** Gera mais atrito, risco de frustração/dislikes em iniciantes e exige sistemas complexos de anti-griefing.

---

## 4. Design de Gameplay e Loops de Retenção

### 4.1 Primeiro Minuto (FTUE < 30s)
1. Jogador entra no servidor e recebe automaticamente uma das **6 Bases-Cofre** posicionadas em semicírculo ao redor do **Saguão Central (Hub)**.
2. Um feixe-guia no chão e um banner discreto (`StudUI`) apontam diretamente para o portão do **Setor 1 (Ala Segura)**, a ~8 segundos de corrida.
3. No Setor 1, uma Anomalia Comum brilha próxima à entrada com prompt imediato de captura (`E` / botão de toque).
4. Ao pegar, a anomalia acopla nas costas/garra de contenção do personagem com feedback visual e sonoro; a seta muda para a **Cápsula #1 vazia** na Base do jogador.
5. Ao encaixar na Cápsula: explosão de partículas (`SoundVFXLibrary`), som tátil de trava, holograma de `+$X/s` começa a subir instantaneamente e o botão de Upgrade pisca no HUD.

### 4.2 Micro-Loop (20–45 segundos) e Regras de Teleporte
`Sair da Base → Entrar no Setor → Evitar Lasers/Câmeras/Guardiões → Capturar Anomalia Viva → Fugir a pé sob Alerta/Peso → Depositar na Cápsula → Coletar Dinheiro → Melhorar Status / Desbloquear Próximo Setor`

- **Tensão proporcional à raridade:** enquanto carrega uma anomalia, o jogador recebe penalidade leve de velocidade e aumento de alerta conforme o tier (`Common` = 0%; `Rare` = -5%; `Epic` = -8%; `Legendary` = -12%; `Mythic/Cosmic` = -15% + feixe de alerta visível e guardiões próximos em alerta). Melhorar **Velocidade** e **Garra de Contenção** reduz essa penalidade.
- **Regras de Teleporte e Combate** *(Decisão de Design — Proposta do Arquiteto)*:
  - **Carregando Anomalia:** **todos os teleportes ficam bloqueados** (Pads de Setor, botão HUD "Voltar à Base" e Teleporte VIP). A extração exige fugir vivo até a saída do setor/Base, preservando a adrenalina e o valor do produto *Reviver com Loot*.
  - **Pads de Teleporte dos Setores:** **mão única (Hub → Entrada do Setor desbloqueado)** — elimina caminhada morta para entrar na ação, enquanto cada setor possui um corredor curto de fuga de volta ao Hub (< 15s de corrida).
  - **Botão Grátis "Voltar à Base" (HUD):** funciona apenas sem anomalia na mão, exigindo **canalização parado de 3s** (cancelada se sofrer dano ou alerta).
  - **Teleporte Rápido VIP:** funciona sem anomalia na mão e **fora de combate** (sem dano ou perseguição de guardião nos últimos **5s**), com teleporte **instantâneo (0s)**.
- **Estado de Nocaute e Disputa no Mapa:**
  - Cada jogador tem uma barra de **Escudo de Contenção** (começa suportando 2 golpes; melhorável via upgrades).
  - Ao zerar o escudo dentro de um setor carregando uma anomalia, o jogador entra em **Nocaute por 6 segundos** (imune a mais dano):
    - Botão 1 (Roxo/Robux): **"Reviver com Loot — 39 R$"** (recupera escudo cheio + 3s de invulnerabilidade para concluir a fuga).
    - Botão 2 (Cinza/Grátis): **"Soltar e Voltar pra Base"** (renasce instantaneamente na Base sem perder dinheiro).
  - Se soltar ou os 6s expirarem: a anomalia cai no chão do setor com um **feixe vertical colorido da raridade** durante **25 segundos** (após isso desaparece). Qualquer outro jogador na zona pode correr e capturar esse loot caído.
  - Se cair sem carregar anomalia: respawn rápido na Base (1,5s), zero punição de moedas.

### 4.3 Setores de Contenção do MVP (Progressão de 0 a 45+ minutos)
Todos os setores conectam-se ao Hub central com corredores curtos de saída + Pads de Teleporte (mão única Hub → Setor):

| Setor | Acesso (Alvo de Tempo) | Raridades Principais | Perigos PvE |
| :--- | :--- | :--- | :--- |
| **1. Ala Segura** | Grátis (0 min) | Common, Uncommon | Lasers estáticos temporizados lentos. |
| **2. Corredor de Lasers** | Dinheiro (~4–6 min) | Uncommon, Rare | Lasers móveis + câmeras rotativas (acionam alarme/lentidão). |
| **3. Cofre Biológico** | Dinheiro (~12–16 min) | Rare, Epic | Poças tóxicas intermitentes + 1 Sentinela Patrulheira. |
| **4. Fenda Abissal** | Dinheiro (~22–30 min) | Epic, Legendary | Portas com ciclo de fechamento + Entidade Guardiã rápida que persegue quem carrega loot raro. |
| **5. Núcleo Cósmico** | Dinheiro + Rebirth 1 (~35–50 min) | Legendary, Mythic, Cosmic | Combinação de lasers + Guardião de Elite + Lockdown dinâmico com cofres bônus. |

**Catálogo Inicial:** 21 Anomalias no MVP (3 por tier nas 7 raridades do `Stud-UI-Clean-Roblox`: `Common`, `Uncommon`, `Rare`, `Epic`, `Legendary`, `Mythic`, `Cosmic`).

### 4.4 Base-Cofre Pessoal
- **6 Bases por servidor** (1 por jogador, atribuída no join e limpa no leave).
- **Cápsulas de Contenção:**
  - **4 cápsulas iniciais** (permanentes).
  - **+8 cápsulas compráveis com dinheiro** (slots 5–12).
  - **+2 cápsulas permanentes** via marcos de Rebirth (Rebirth 1 e Rebirth 3).
  - **+4 cápsulas permanentes** via Gamepass (*Expansão de Cofre*).
  - Total máximo no MVP: **18 cápsulas**.
- **Inventário de Reserva (Cofre Interno):** guarda até **20 anomalias reservas** (expansível) para nunca descartar uma anomalia rara quando todas as cápsulas ativas estiverem ocupadas ou após um Rebirth.
- **Gestão rápida:** interagir com uma cápsula mostra `$/s`, mutação e opções de **Mover para Reserva / Trocar / Vender** (com modal de confirmação para `Epic+`). Pad/botão **"Coletar Tudo"** na entrada da base.
- **Fator Social:** outros jogadores podem visitar a base para ver cápsulas, mutações e o painel holográfico de fachada exibindo `$/s` e Rebirths (zona segura sem roubo/interferência).

### 4.5 Eventos Globais do Servidor e Regras de Mutação
- Ciclo automático a cada **8 minutos** (timer sempre visível no HUD superior via `UI.Pill`).
- **Regras de Mutação** *(Decisão de Design — Proposta do Arquiteto)*:
  - **1 slot de mutação por anomalia** (`mutation: string?` — sem empilhamento exponencial que quebraria a economia).
  - **Apenas upgrade, nunca downgrade:** se um evento rolar uma mutação de multiplicador **maior** que a atual, substitui a anterior; uma mutação menor nunca sobrescreve uma maior.
  - **Alcance dos eventos de mutação:** os 3 eventos de mutação abaixo rolam chance tanto em anomalias recém-spawnadas nos setores quanto (com chance controlada de 5–10% por evento) nas anomalias já contidas nas cápsulas ativas da Base — premiando quem permanece online durante o evento.
- **4 Eventos no MVP:**
  1. **Sobrecarga Dourada (90s):** +100% renda temporária nas bases + chance de mutação **Dourada (x2,0 $/s)**.
  2. **Apagão Vermelho (90s):** iluminação de emergência (`AtmospherePresets`), guardiões mais ágeis e abertura de **Cofres Secretos** nos Setores 2–5 com **3x chance** de Epic/Legendary.
  3. **Vazamento Radioativo (90s):** névoa verde neon + spawns extras + chance de mutação **Radioativa (x1,75 $/s)**.
  4. **Anomalia Cósmica (60s — raro no ciclo natural ou ativado via Robux):** céu cósmico, anúncio global destacando quem ativou (se pago), chance de mutação **Cósmica (x3,5 $/s)** e **1 spawn garantido** de `Mythic` ou `Cosmic` disputado no mapa.

### 4.6 Rebirth, Index e Recompensas Diárias
- **Moeda única no MVP (`$` Dinheiro/Energia)** *(Decisão de Design — Proposta do Arquiteto)*: sem segunda moeda paralela no MVP, mantendo HUD, loja, DataStore e curva de balanceamento limpos.
- **Upgrades Repetíveis (todos resetam no Rebirth):**
  1. `Velocidade` (reduz tempo de corrida e compensa peso).
  2. `Escudo de Contenção` (+golpes suportados antes de nocaute).
  3. `Garra de Contenção` (reduz lentidão ao carregar anomalias raras + agiliza captura).
  4. `Eficiência Global das Cápsulas` *(Decisão de Design — Proposta do Arquiteto)*: upgrade **global** único (`+10% $/s` por nível em todas as cápsulas ativas; não precisa evoluir cápsula por cápsula).
- **Regras de Rebirth** *(Decisão de Design — Proposta do Arquiteto)*:
  - Exige atingir a meta de Dinheiro do Rebirth `k` (curva calibrada em Lune).
  - **Reseta:** Dinheiro atual, os 4 upgrades repetíveis, desbloqueios de setores pagos em dinheiro e os **slots compráveis com dinheiro (slots 5–12)** — movendo automaticamente qualquer anomalia que estava nos slots 5–12 para o **Inventário de Reserva** (zero perda de coleção!).
  - **Mantém:** 100% das Anomalias conquistadas (as 4 melhores já ficam ativas nos slots 1–4 + slots permanentes de Rebirth/Gamepass), Index, Gamepasses, Recompensas Diárias e multiplicador de Rebirth.
  - **Por que assim:** evita que o jogador recompre todos os Setores 2–4 em 1 segundo mantendo 18 cápsulas ativas, mas dá a sensação deliciosa de voltar muito mais rápido usando suas melhores anomalias + multiplicador permanente (`+50%` por Rebirth).
- **Index de Coleção:** registra cada anomalia e cada mutação descoberta (21 anomalias × 4 estados: Normal, Radioativa, Dourada, Cósmica). Marcos de coleção (25%, 50%, 75%, 100%) concedem bônus permanentes de Sorte e Velocidade.
- **Recompensas Diárias (7 dias) + 3 Missões Curtas de Sessão** ("Extraia 3 anomalias", "Sobreviva a 1 Evento Global", "Compre 2 upgrades").

### 4.7 Sistema de Trocas (Trading) — Incluído no MVP
- **Fluxo seguro de troca:**
  1. Botão **Trocar (Trade)** no HUD abre a lista de jogadores no servidor (com opção de desativar convites de troca nas configurações).
  2. Ao aceitar convite, ambos abrem a janela dupla de troca (`StudUI`) mostrando suas anomalias disponíveis (cápsulas ou reserva; anomalias carregadas no meio de uma corrida não podem entrar na troca).
  3. Cada lado seleciona até **4 anomalias** (exibindo raridade, mutação e `$/s` real).
  4. **Proteção anti-golpe:** ambos clicam em **Confirmar** → inicia contagem regressiva de **5 segundos** bloqueando edição. Se qualquer lado alterar a oferta, o aceite zera imediatamente.
  5. **Troca atômica anti-duplicação (100% servidor):** servidor verifica posse exata dos UIDs de ambos os lados sem `yield`, executa a transferência em memória numa única operação, atualiza as cápsulas/reserva, registra o histórico de troca e dispara salvamento dos dois perfis. Se qualquer jogador desconectar antes do fim da contagem, a troca é cancelada sem efeito.
- **Conformidade `PolicyService`:** respeita `IsPaidItemTradingAllowed` (anomalias originadas de spawn pago / itens pagos ficam marcadas com `fromPaidRandom = true` e bloqueadas de troca para jogadores com restrição regional).

---

## 5. Economia e Renda Offline

Baseada integralmente na skill **`roblox-simulator-economy`**:

- **Autoridade 100% no Servidor:** nenhum RemoteEvent aceita valores monetários ou preços vindos do cliente. O cliente envia apenas IDs de intenção; o servidor valida distância, estado, saldo, rate-limit (token bucket) e executa sem `yield` entre checagem e débito.
- **Renda Offline Reduzida (Regra Explícita do Projeto):**
  - **Eficiência:** `15%` da renda online por segundo (`efficiency = 0.15`).
  - **Teto máximo acumulado:** `5 horas` (`maxHours = 5`).
  - **Relógio do servidor:** usa apenas `os.time()` salvo no `lastSeen`. Tempo ausente `<= 0` (ou futuro/corrompido) paga `0`.
  - **Objetivo:** acolher o jogador no dia seguinte sem jamais inflacionar a carteira nem tirar a graça de jogar ativo.
- **Calibração Matemática Obrigatória (Lune):**
  - Rodar `lune run scripts/balance.luau` antes de travar os números finais:
    - Primeiros 10 upgrades levam **5–15 segundos** cada.
    - `costGrowth` entre `1.12` e `1.18` para os 4 upgrades repetíveis.
    - Relação `vs prev` de cada Rebirth entre `1.3x` e `1.5x`.
  - Usar `EconomyMath.luau` inalterado + rodar `test_economy_math.luau` para validar `trySpend`, sanitizadores anti-NaN/infinito e `formatNumber`.

---

## 6. Monetização em Robux e Conformidade

### Developer Products (Impulso — 39 a 299 R$)
| Produto | Preço Sugerido | Flag `isPaidRandom` | Comportamento |
| :--- | :--- | :--- | :--- |
| **Reviver com Loot** | 39 R$ | `false` | Aparece nos 6s de nocaute com loot; restaura escudo + 3s invulnerável. |
| **Sorte 2x (15 min)** | 49 R$ | `true` | Dobra peso de raridades altas/mutações (exibe odds atualizadas). |
| **Forçar Spawn Raro na Zona** | 99 R$ | `true` | Spawna 1 anomalia Rare+ no setor atual — **exclusiva do comprador por 20s** *(Decisão de Design — Proposta do Arquiteto)* para ninguém roubar o spawn pago; se cair em nocaute depois de pegar, segue regra normal de queda 25s. |
| **Ativar Sobrecarga Dourada / Apagão** | 79 R$ | `true` | Dispara o evento para o servidor todo com banner destacando o comprador. |
| **Ativar Anomalia Cósmica** | 149 R$ | `true` | Evento Cósmico global + spawn garantido Mythic/Cosmic + anúncio com nome do comprador. |
| **Pacotes de Dinheiro (P / M / G)** | 49 / 129 / 299 R$ | `false` | Valor dinâmico baseado em minutos equivalentes do `$/s` atual (com piso inicial). |

### Gamepasses (Conveniência Permanente — 149 a 499 R$)
| Gamepass | Preço Sugerido | Flag `isPaidRandom` | Benefício |
| :--- | :--- | :--- | :--- |
| **Auto-Coleta** | 149 R$ | `false` | Coleta automaticamente a renda das cápsulas. |
| **Botas de Fuga** | 199 R$ | `false` | +25% velocidade base permanente. |
| **Expansão de Cofre (+4 Slots)** | 249 R$ | `false` | +4 Cápsulas permanentes na Base (mantidas no Rebirth). |
| **Sorte Permanente (+50%)** | 299 R$ | `true` | Aumenta chance de raridades altas e mutações permanentemente. |
| **Renda 2x Permanente** | 399 R$ | `false` | Dobra todo dinheiro/seg gerado pelas cápsulas. |
| **VIP** | 499 R$ | `false` | Tag VIP, +20% renda extra, aura exclusiva e teleporte instantâneo à Base fora de combate (sem loot). |

### Conformidade, `PolicyService` e Modo Local de Testes
- **ProcessReceipt idempotente:** registro de `PurchaseId` no perfil do jogador para nunca perder nem duplicar compras.
- **Mapeamento `PolicyService`** *(Decisão de Design — Proposta do Arquiteto)*: todos os itens marcados `isPaidRandom = true` acima são ocultados/bloqueados automaticamente quando `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted == true`. Para jogadores não restritos, a UI exibe 100% das odds calculadas a partir da **mesma tabela** usada no `pickWeighted` do servidor.
- **Fluxo Local (`.rbxl` antes de publicar):** `MonetizationConfig.luau` nasce com IDs placeholder `0` e flag `AllowStudioMockPurchases = true` (ativa **somente** quando `RunService:IsStudio() == true`) para testar todo o fluxo de loja/reviver/eventos no Studio antes de criar os IDs reais na publicação.

---

## 7. Pipeline de Arte 3D (Blender → Roblox Studio) e UI

### 7.1 Escopo 3D no Blender (Kit Modular — Decisão Confirmada)
Todos os hero assets são modelados no **Blender** via Blender MCP (`execute_blender_code`) e exportados como `.fbx`/`.glb` para importação em **`ReplicatedStorage/Assets`** no arquivo `.rbxl` local do Roblox Studio:

1. **Kit Modular das 21 Anomalias (100% Blender):**
   - **7 Silhuetas-Base** no Blender (uma por raridade: `Common` → `Cosmic`, ex.: Cubo/Orbe/Totem/Relógio/Prisma/Olho-Núcleo/Anel Cósmico).
   - **Peças & Acessórios Modulares** no Blender (olhos estilizados, cristais, coroas, anéis orbitais, antenas/tentáculos, auras geométricas) acopláveis em sockets definidos + paletas de cores/materiais distintos → produz **21 anomalias visualmente únicas e expressivas** mantendo orçamento leve e velocidade de produção.
2. **Estruturas Hero no Blender:**
   - **Cápsula de Contenção** (base chanfrada, anéis emissores de raridade, cúpula de vidro, visor frontal).
   - **Porta de Cofre Blindada** (batente + engrenagem circular + LEDs de status).
   - **Segurança & Armadilhas** (emissor de laser, câmera/holofote articulado, torre sentinela).
   - **Entidades Guardiãs** (2–3 arquétipos estilizados com partes separáveis para animação procedural).
   - **Garra/Mochila de Contenção** (acoplada às costas do jogador ao extrair).
3. **O que fica no Roblox Studio:**
   - Chão, paredes modulares dos corredores, placas de setor, volumes de colisão/triggers (`ZoneTracker`), iluminação (`AtmospherePresets`) e VFX/partículas (`SoundVFXLibrary`).

### 7.2 Padrão Técnico de Exportação (Blender → Roblox)
- **Escala:** calibrada para `1 stud = 0.28 m` (verificada no import dentro do Studio).
- **Orçamento de Polígonos (Mobile 60 FPS):** Anomalias montadas `500 – 2.500 tris`; Cápsulas/Portas/Armadilhas `1.000 – 3.500 tris`; Entidades Guardiãs `2.000 – 5.000 tris`.
- **Limpeza de malha:** pivô centralizado na base (`Z=0` no Blender), normais corrigidas, partes separáveis por material/cor para permitir coloração de mutações via Luau no Roblox.

### 7.3 Interface (Stud-UI-Clean-Roblox) e Game Feel
- Construída 100% com `StudUI.luau`, `StudMotion.luau` e `CheckUIIcons.luau` inseridos em `ReplicatedStorage/UI` via Roblox Studio MCP:
  - **HUD:** saldo + `$/s`, `UI.Pill` de Evento Global no topo, barra de Escudo + Anomalia Carregada na parte inferior, grade lateral 3D Stud (Loja, Upgrades, Index, Rebirth, Diário, Voltar à Base).
  - **Janelas:** Loja (com aviso de odds quando aplicável), Upgrades, Index com abas de raridade/mutação, Rebirth, Recompensas Diárias, Modal de Nocaute (6s).
  - **Game Feel:** `CameraShaker` em alarmes/impactos, FOV dinâmico na fuga, som de trava/burst ao conter anomalia, números flutuantes (`Motion.Float`), sunburst giratório nos itens raros e blur/FOV suave ao abrir menus.

---

## 8. Arquitetura Técnica (Roblox Studio MCP Direto — Sem Rojo)

### 8.1 Fluxo de Trabalho e Fonte de Verdade
- **Fonte de verdade do jogo:** arquivo `.rbxl` aberto no **Roblox Studio**, editado e verificado diretamente pelo **Roblox Studio MCP** (`execute_luau`, `multi_edit`, `script_read`, `save_place`, `start_stop_play`, `screen_capture`, `get_console_output`).
- **Espelho local no workspace (`C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist`):** guarda o design doc, planos, scripts de geração Blender (`.py`), arquivos exportados `.fbx`/`.glb`, cópia versionada dos módulos `.luau` e suíte de testes de economia em **Lune** — garantindo histórico, portabilidade para futuros jogos e facilidade para trabalhar com subagentes ou um segundo desenvolvedor.
- **Pacotes Base Reutilizados:** os módulos `--!strict` do `_template-base-roblox` (`AtmospherePresets`, `WorldBuilderKit`, `ZoneTracker`, `SoundVFXLibrary`, `Signal`, `Spring`, `CameraShaker`, `Trove`) são copiados diretamente para `ReplicatedStorage/Packages` no lugar via MCP (sem depender de Rojo).

### 8.2 Hierarquia no DataModel do Roblox Studio
```text
ReplicatedStorage/
├── Assets/                # Meshes importados do Blender (.fbx/.glb): AnomaliesKit, Capsule, VaultDoor, Security, Guardians, Backpack
├── Packages/              # Pacotes base reutilizáveis (AtmospherePresets, ZoneTracker, SoundVFXLibrary, Signal, Spring, CameraShaker, Trove...)
├── UI/                    # StudUI, StudMotion, CheckUIIcons
├── Shared/
│   ├── EconomyMath        # Copiado de roblox-simulator-economy (testado em Lune)
│   └── Config/            # Dados editáveis para updates semanais:
│       ├── EconomyConfig
│       ├── AnomaliesConfig
│       ├── SectorsConfig
│       ├── EventsConfig
│       └── MonetizationConfig
└── Remotes/               # RemoteEvents / RemoteFunctions (gerados e validados no bootstrap do servidor)

ServerScriptService/
├── Main                   # Bootstrap ordenado de todos os serviços
└── Services/
    ├── DataService        # DataStoreService (UpdateAsync, session lock, BindToClose, sanitização, renda offline 15% / 5h)
    ├── EconomyService     # Carteira ($), $/s, 4 upgrades globais, Rebirth, rate limit token-bucket
    ├── BaseService        # 6 bases, cápsulas (4–18), reserva (20+), coleta, troca/venda
    ├── ExtractionService  # Spawns, captura, exclusividade 20s de spawn pago, peso/alerta, teleporte/combate, nocaute 6s, queda 25s
    ├── SecurityAIService  # Lasers temporizados, câmeras, sentinelas e entidades guardiãs
    ├── GlobalEventService # Ciclo 8 min, mutações single-slot (upgrade-only), cofres secretos, triggers pagos
    ├── MonetizationService# ProcessReceipt idempotente, Gamepasses, PolicyService, Studio mock purchases
    ├── TradeService       # Troca atômica anti-duplicação (4 slots, lock 5s, PolicyService.IsPaidItemTradingAllowed)
    └── RetentionService   # Index (anomalias × mutações), Diário 7d, 3 Missões de Sessão, FTUE

StarterPlayer/StarterPlayerScripts/
├── Main                   # Bootstrap dos controllers
└── Controllers/
    ├── HUDController
    ├── MenuController
    ├── TradeController
    ├── ExtractionFeedbackController
    └── BaseVisualController # Montagem modular das anomalias + animações client-side leves (60 FPS)
```

### 8.3 Gate de QA Iterativo com Subagentes (Obrigatório Antes de Encerrar)
Após concluir a construção inicial, o projeto só é considerado pronto depois de passar por **rodadas iterativas de QA com subagentes especializados** (recriando assets, scripts ou telas sempre que algum critério falhar):
1. **QA Visual 3D & Texturas (Blender + Studio):** inspeção visual de cada mesh/textura no Blender (`look`) e no Studio (`screen_capture`) verificando silhueta, proporção em studs, cores, iluminação, materiais e ausência de artefatos ou aspecto "bloco genérico".
2. **QA Funcional & Experiência do Jogador (Studio Playtest):** testes ao vivo (`start_stop_play`, `execute_luau`, `get_console_output`) cobrindo FTUE < 30s, captura, fuga, nocaute/reviver, depósito na cápsula, upgrades, Rebirth, eventos globais, mutações, Trading atômico, loja simulada e zero erros no console.
3. **QA de Segurança, Economia & Performance:** revisão de anti-exploit (rate-limits, validação server-side, tentativa de envio de `NaN`/`math.huge`/UIDs falsos/duplicação no trade), verificação dos testes Lune (`test_economy_math.luau` + `balance.luau`) e checagem de contagem de triângulos/instâncias para 60 FPS no mobile.

---

## 9. O que Fica a Critério do Construtor (Builder)

- Dimensões exatas em studs do Hub, das 6 Bases e dos 5 Setores (respeitando < 15s de caminhada morta).
- Nomes finais, descrições divertidas e combinações visuais exatas das 21 anomalias no kit modular Blender.
- Seleção exata dos ícones em `CheckUIIcons` e efeitos sonoros em `SoundVFXLibrary`/`StudMotion`.
- Nomes internos de RemoteEvents, pastas de export `.fbx`/`.glb` e casos de teste automatizados em Lune.
- Detalhes internos de animação procedural (bobbing, rotação, brilho de mutação) das anomalias e guardiões.

---

## 10. Backlog Separado (Fora deste Projeto)

- **Jogo #2 (Estacionado):** *Sobrevivência Co-op em Noites/Ondas com Acampamento* (inspirado em *99 Nights in the Forest* / *Dead Rails*). Será especificado e planejado em um documento próprio quando for iniciado, reaproveitando os pacotes base, pipeline Blender e fluxo MCP deste estúdio.
