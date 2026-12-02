# Anomaly Heist (Cofre de Anomalias) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the complete playable MVP of *Anomaly Heist (Cofre de Anomalias)* in Roblox Studio (direct via Roblox Studio MCP + Blender MCP, zero Rojo), featuring a 5-sector PvE risk-extraction loop, 6 personal containment bases, modular Blender 3D hero assets & 21 anomalies, calibrated single-currency economy with reduced offline income (15% / 5h), 4 global server events with upgrade-only mutations, atomic anti-dupe player trading, compliant Robux monetization (`Forçar Spawn Raro = 99 R$`), full `Stud-UI-Clean-Roblox` interfaces, and an iterative multi-pass subagent QA gate.

**Architecture:** Data-driven `--!strict` Luau architecture mirrored in `C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist\src\` (for git version control and Lune automated tests) and deployed directly into the open local `.rbxl` via Roblox Studio MCP (`execute_luau`, `save_place`). All 3D hero models and the modular 21-anomaly kit are generated in Blender via Blender MCP (`execute_blender_code`, visually inspected with `look`), exported as `.fbx`/`.glb`, and imported into `ReplicatedStorage/Assets`. All gameplay state, economy, trading, and monetization are 100% server-authoritative.

**Tech Stack:** Luau (`--!strict`), Roblox Studio MCP, Blender MCP (`bpy`), Lune (local economy/logic test runner), `Stud-UI-Clean-Roblox` (`StudUI`, `StudMotion`, `CheckUIIcons`), `roblox-simulator-economy` (`EconomyMath`, `balance.luau`), `_template-base-roblox` 10 packages (`AtmospherePresets`, `WorldBuilderKit`, `ZoneTracker`, `SoundVFXLibrary`, `Signal`, `Spring`, `CameraShaker`, `Trove`, `IconLibrary`), Git.

**Spec:** [2026-12-02-anomaly-vault-heist-design.md](file:///C:/Users/jvara/.gemini/antigravity/scratch/anomaly-vault-heist/docs/superpowers/specs/2026-12-02-anomaly-vault-heist-design.md)

## Global Constraints

- **No Rojo:** Never scaffold `default.project.json` or depend on `rojo serve`; Roblox Studio MCP is the direct sync/build workflow, with local `.luau` mirrors under `src/`.
- **Blender-only Hero Assets:** All 7 base anomaly silhouettes + modular accessories, Containment Capsule, Vault Door, Security Props (laser, camera, turret), Guardian Entities, and Containment Backpack MUST be modeled in Blender and exported (`.fbx`/`.glb`) into `ReplicatedStorage/Assets` (`1 stud = 0.28 m`, pivot `Z=0`, mobile tri budgets: Anomalies `500–2500`, Structures `1000–3500`, Guardians `2000–5000`).
- **Stud-UI-Clean-Roblox Only:** All ScreenGuis built through `StudUI` + `StudMotion` + `CheckUIIcons` (keep French internal instance names `Fenetre`, `Entete`, `Corps`, `Biseau`, `Face`, `Fond`, `Texte`, `Ombre`, `Icone`; pixel offsets + single `WindowScale`).
- **Single Currency (`$`) & Reduced Offline Income:** Exactly one currency (`Cash`); offline income `efficiency = 0.15`, `maxHours = 5`, computed exclusively from server `os.time()`.
- **Exact Prices & Timers:** `Reviver com Loot = 39 R$`, `Sorte 2x = 49 R$`, `Forçar Spawn Raro = 99 R$` (20s buyer-exclusive), `Sobrecarga Dourada / Apagão = 79 R$`, `Anomalia Cósmica = 149 R$`, `Cash Packs = 49/129/299 R$`; Gamepasses `149/199/249/299/399/499 R$`; Global Event cycle = `480s` (8 min); Knockout = `6s`; World drop = `25s`; Free HUD Base TP channel = `3s` (no loot); VIP TP = `0s` (no loot, >5s out-of-combat); Trade lock = `5s`.
- **PolicyService & Anti-Exploit:** `ProcessReceipt` idempotent via `PurchaseId` ledger; all `isPaidRandom = true` items hidden/blocked when `ArePaidRandomItemsRestricted == true`; `fromPaidRandom` anomalies blocked from trading when `not IsPaidItemTradingAllowed`; token-bucket rate limits on every RemoteEvent; zero yields between balance/ownership check and commit.
- **Iterative Subagent QA Gate:** Do not claim completion until Visual/Texture QA, Gameplay/UX QA, and Security/Economy QA subagents pass with 0 console errors, 0 critical bugs, and verified high-quality visuals/textures (rebuilding any failing asset or system).

## Review Focus

1. **Hostile/corrupted numeric & clock inputs:** Client sends `0/0` (`NaN`), `math.huge`, `-500`, unknown `upgradeId`, or DataStore loads a future `lastSeen` timestamp — server must reject safely, sanitize to `0`, and pay `0` offline cash (pinned in **Task 5**).
2. **Rebirth capsule reset with full Reserve overflow:** Player has 12 active capsules and 18/20 items in Reserve, then Rebirths (resetting cash-bought slots 5–12) — excess active anomalies MUST move safely into Reserve (temporarily allowing overflow above soft cap) with zero deleted anomalies (pinned in **Task 5**).
3. **Teleport / combat-tag escape exploit while carrying loot:** Player grabs a Cosmic anomaly and immediately fires `RequestReturnBase` (HUD or VIP) or steps onto a Sector Teleport Pad — server MUST deny all teleports while `carryingAnomaly ~= nil` or combat-tagged within 5s (pinned in **Task 6**).
4. **Trading duplication & bait-and-switch races:** Player offers the same `anomalyUid` twice, offers a currently-carried anomaly, modifies their offer at 0.5s remaining on the 5s lock, or disconnects mid-confirmation — server MUST reject duplicates/carried items, reset both players' ready states on any edit, and abort atomically with zero duplication on disconnect (pinned in **Task 8**).
5. **Duplicate `ProcessReceipt` & regional `PolicyService` bypass:** Roblox delivers the same `PurchaseId` twice, or a restricted player (`ArePaidRandomItemsRestricted == true` / `IsPaidItemTradingAllowed == false`) fires purchase/trade remotes directly — server MUST grant once idempotently and block restricted buys/trades server-side (pinned in **Task 8**).

---

## File Structure Map

```text
C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist\
├── docs/superpowers/
│   ├── specs/2026-12-02-anomaly-vault-heist-design.md
│   └── plans/2026-12-02-anomaly-vault-heist-plan.md
├── blender/
│   ├── generate_assets.py              # Parametric Blender script for modular anomaly kit + all hero structures
│   └── exports/                        # Exported .fbx / .glb meshes ready for Roblox Studio import
├── scripts/
│   ├── studio_sync_manifest.json       # Maps local src/*.luau -> Roblox Studio DataModel paths for MCP deploy
│   ├── economy_balance.json            # Input config for roblox-simulator-economy/scripts/balance.luau
│   └── deploy_to_studio.py             # Generates ordered MCP Luau sync payloads from manifest
├── src/
│   ├── shared/
│   │   ├── Packages/                   # Copied --!strict packages from _template-base-roblox
│   │   ├── UI/                         # Copied StudUI.luau, StudMotion.luau, CheckUIIcons.luau
│   │   ├── EconomyMath.luau            # Copied unchanged from roblox-simulator-economy
│   │   ├── RateLimiter.luau            # Per-player token-bucket rate limiter
│   │   └── Config/
│   │       ├── EconomyConfig.luau
│   │       ├── AnomaliesConfig.luau
│   │       ├── SectorsConfig.luau
│   │       ├── EventsConfig.luau
│   │       └── MonetizationConfig.luau
│   ├── server/
│   │   ├── Main.server.luau
│   │   └── Services/
│   │       ├── RemoteBootstrap.luau    # Creates & types ReplicatedStorage.Remotes
│   │       ├── DataService.luau
│   │       ├── EconomyService.luau
│   │       ├── BaseService.luau
│   │       ├── ExtractionService.luau
│   │       ├── SecurityAIService.luau
│   │       ├── GlobalEventService.luau
│   │       ├── MonetizationService.luau
│   │       ├── TradeService.luau
│   │       └── RetentionService.luau
│   └── client/
│       ├── Main.client.luau
│       └── Controllers/
│           ├── HUDController.luau
│           ├── MenuController.luau
│           ├── TradeController.luau
│           ├── ExtractionFeedbackController.luau
│           └── BaseVisualController.luau
└── tests/
    ├── test_economy_math.luau
    ├── test_configs.luau
    ├── test_economy_rebirth_base.luau
    ├── test_extraction_rules.luau
    ├── test_events_retention.luau
    └── test_trade_monetization.luau
```

---

### Task 1: Workspace Bootstrap, Git Repo, Lune CLI & Shared Libraries

**Files:**
- Create: `C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist\.gitignore`
- Create: `C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist\scripts\studio_sync_manifest.json`
- Copy into `src/shared/Packages/`: all 10 modules from `C:\Users\jvara\.gemini\antigravity\scratch\_template-base-roblox\src\shared\Packages\`
- Copy into `src/shared/UI/`: `StudUI.luau`, `StudMotion.luau`, `CheckUIIcons.luau` from `C:\Users\jvara\.gemini\config\skills\stud-ui-clean-roblox\src\`
- Copy into `src/shared/EconomyMath.luau`: unchanged from `C:\Users\jvara\.gemini\config\skills\roblox-simulator-economy\scripts\economy_math.luau`
- Create: `src/shared/RateLimiter.luau`
- Test: `tests/test_economy_math.luau` (copied from `roblox-simulator-economy` + `RateLimiter` test)

**Interfaces:**
- Consumes: External skill libraries (`_template-base-roblox`, `stud-ui-clean-roblox`, `roblox-simulator-economy`).
- Produces:
  - `EconomyMath`: `levelCost(baseCost, growth, owned) -> number`, `trySpend(wallet, costs) -> boolean`, `sanitizeAmount(v) -> number`, `sanitizeLevel(v, max) -> number`, `formatNumber(v, decimals?) -> string`, `oddsPercent(outcomes) -> {number}`, `pickWeighted(outcomes, roll) -> any`
  - `RateLimiter.new(capacity: number, refillPerSec: number) -> Limiter` with `limiter:allow(key: any, now: number?) -> boolean` and `limiter:clear(key: any)`
  - `scripts/studio_sync_manifest.json`: array of `{ localPath: string, dataModelPath: string, className: "ModuleScript"|"Script"|"LocalScript" }`

- [ ] **Step 1: Initialize Git repository and install/verify Lune CLI**
  - Run `git init` in `C:\Users\jvara\.gemini\antigravity\scratch\anomaly-vault-heist` and create `.gitignore` ignoring `*.rbxl.lock`, `*.blend1`, `tmp/`.
  - Install Lune (`v0.11.1+` Windows x64 binary into local tool dir or PATH) and verify `lune --version` outputs a valid version.

- [ ] **Step 2: Copy vetted base packages, Stud UI kit, and `EconomyMath.luau`**
  - Copy the 10 `--!strict` packages into `src/shared/Packages/`, the 3 Stud UI modules into `src/shared/UI/`, and `economy_math.luau` unchanged into `src/shared/EconomyMath.luau`.

- [ ] **Step 3: Write failing test for `RateLimiter` alongside `EconomyMath` suite**
  - Create `tests/test_economy_math.luau` running all 13 `roblox-simulator-economy` assertions plus:
    ```luau
    local rl = RateLimiter.new(2, 1)
    assert(rl:allow("p1", 0) == true)
    assert(rl:allow("p1", 0) == true)
    assert(rl:allow("p1", 0) == false) -- burst exhausted
    assert(rl:allow("p1", 1.1) == true) -- refilled 1 token
    ```

- [ ] **Step 4: Run test to verify failure on missing `RateLimiter`**
  - Run: `lune run tests/test_economy_math.luau`
  - Expected: FAIL (`RateLimiter` not found).

- [ ] **Step 5: Implement `src/shared/RateLimiter.luau` and `scripts/studio_sync_manifest.json`**
  - Implement token-bucket `RateLimiter` (`--!strict`) with deterministic optional `now` parameter for unit tests (defaults to `os.clock()`).
  - Create `scripts/studio_sync_manifest.json` registering all shared/server/client files from the File Structure Map.

- [ ] **Step 6: Run tests and commit**
  - Run: `lune run tests/test_economy_math.luau`
  - Expected: PASS (exit code 0, all assertions green).
  - Commit: `git add -A && git commit -m "chore: bootstrap workspace, shared packages, StudUI, EconomyMath, and RateLimiter"`

---

### Task 2: Data-Driven Config Layer & Calibrated Economy Balance

**Files:**
- Create: `src/shared/Config/EconomyConfig.luau`
- Create: `src/shared/Config/AnomaliesConfig.luau`
- Create: `src/shared/Config/SectorsConfig.luau`
- Create: `src/shared/Config/EventsConfig.luau`
- Create: `src/shared/Config/MonetizationConfig.luau`
- Create: `scripts/economy_balance.json`
- Test: `tests/test_configs.luau`

**Interfaces:**
- Consumes: `EconomyMath`
- Produces:
  - `EconomyConfig`: `{ CurrencyName = "Cash", Offline = { Efficiency = 0.15, MaxHours = 5 }, Upgrades = { Speed, Shield, Claw, CapsuleEfficiency }, CapsuleSlotPrices: {[number]: number}, Rebirth = { BaseRequirement, RequirementGrowth, MultiplierPerRebirth, PermanentSlotMilestones = {[1]=1, [3]=1} } }`
  - `AnomaliesConfig`: `{ Rarities = {"Common","Uncommon","Rare","Epic","Legendary","Mythic","Cosmic"}, Mutations = { Radioactive={Mult=1.75,Rank=1}, Golden={Mult=2.0,Rank=2}, Cosmic={Mult=3.5,Rank=3} }, ById: {[string]: AnomalyDef}, List: {AnomalyDef} }` (exactly 21 anomalies = 3 per rarity; each `AnomalyDef` defines `Id, DisplayName, Rarity, BaseIncomePerSec, CarrySlowdown, BaseMeshKey, Accessories: {string}, PrimaryColor, AccentColor, SectorMin`)
  - `SectorsConfig`: `{ List: {SectorDef}, ById: {[string]: SectorDef} }` (5 sectors: `Sector1_SafeWing` free, `Sector2_LaserHall`, `Sector3_BioVault`, `Sector4_AbyssRift`, `Sector5_CosmicCore` requiring Rebirth 1; weighted spawn tables summing to 100%)
  - `EventsConfig`: `{ CycleSeconds = 480, Events = { GoldenOverload, RedBlackout, RadioactiveLeak, CosmicAnomaly } }`
  - `MonetizationConfig`: `{ AllowStudioMockPurchases = true, DevProducts = { ReviveWithLoot={Robux=39,isPaidRandom=false}, Luck2x15m={Robux=49,isPaidRandom=true}, ForcedRareSpawn={Robux=99,isPaidRandom=true,ExclusiveSeconds=20}, TriggerGoldenOrBlackout={Robux=79,isPaidRandom=true}, TriggerCosmicEvent={Robux=149,isPaidRandom=true}, CashPackSmall={Robux=49,isPaidRandom=false}, CashPackMed={Robux=129,isPaidRandom=false}, CashPackLarge={Robux=299,isPaidRandom=false} }, Gamepasses = { AutoCollect=149, EscapeBoots=199, VaultExpansion=249, PermanentLuck=299, DoubleIncome=399, VIP=499 } }`

- [ ] **Step 1: Write failing config validation test `tests/test_configs.luau`**
  - Assert:
    - `EconomyConfig.Offline.Efficiency == 0.15` and `EconomyConfig.Offline.MaxHours == 5`
    - Exactly 4 global upgrades (`Speed`, `Shield`, `Claw`, `CapsuleEfficiency`) with `costGrowth` in `[1.12, 1.18]`
    - Exactly 21 anomalies, 3 per each of the 7 rarities, all referencing valid modular Blender mesh keys
    - Exactly 3 mutations with strictly increasing `Rank` and `Mult` (`1.75 < 2.0 < 3.5`)
    - Exactly 5 sectors; each sector's `EconomyMath.oddsPercent(sector.SpawnTable)` sums to `100` (within `1e-4`)
    - `MonetizationConfig.DevProducts.ForcedRareSpawn.Robux == 99` and `ExclusiveSeconds == 20` and `isPaidRandom == true`
    - `EventsConfig.CycleSeconds == 480` and 4 events defined

- [ ] **Step 2: Run test to verify failure**
  - Run: `lune run tests/test_configs.luau`
  - Expected: FAIL (config modules missing).

- [ ] **Step 3: Calibrate economy numbers via `balance.luau` and write all 5 Config modules**
  - Create `scripts/economy_balance.json` and run `lune run C:\Users\jvara\.gemini\config\skills\roblox-simulator-economy\scripts\balance.luau scripts/economy_balance.json`.
  - Tune until first 10 upgrade levels take `5–15s` each and Rebirth `vs prev` stays in `1.3x–1.5x`.
  - Write `EconomyConfig.luau`, `AnomaliesConfig.luau`, `SectorsConfig.luau`, `EventsConfig.luau`, and `MonetizationConfig.luau` matching the calibrated numbers and Interfaces block.

- [ ] **Step 4: Run tests and commit**
  - Run: `lune run tests/test_configs.luau`
  - Expected: PASS (exit code 0).
  - Commit: `git add scripts/economy_balance.json src/shared/Config tests/test_configs.luau && git commit -m "feat: add calibrated data-driven configs for anomalies, sectors, events, economy, and monetization"`

---

### Task 3: Blender 3D Hero Assets & Modular 21-Anomaly Kit (Blender MCP → `.fbx`/`.glb` → Studio)

**Files:**
- Create: `blender/generate_assets.py`
- Export: `blender/exports/AnomaliesKit/*.fbx` (7 base silhouettes + 8 modular accessories)
- Export: `blender/exports/Hero/*.fbx` (`ContainmentCapsule.fbx`, `VaultDoor.fbx`, `LaserEmitter.fbx`, `SecurityCamera.fbx`, `SentinelTurret.fbx`, `GuardianPatrol.fbx`, `GuardianStalker.fbx`, `ContainmentBackpack.fbx`)
- Import in Roblox Studio: `ReplicatedStorage/Assets/AnomaliesKit/*` and `ReplicatedStorage/Assets/Hero/*`

**Interfaces:**
- Consumes: `AnomaliesConfig.luau` (`BaseMeshKey` and `Accessories` keys)
- Produces: Named 3D Model/MeshPart templates under `ReplicatedStorage/Assets/` in the open `.rbxl`:
  - `ReplicatedStorage.Assets.AnomaliesKit.Bases[BaseMeshKey]` (each has Attachment sockets: `SocketTop`, `SocketFront`, `SocketOrbit`, `SocketAura`, pivot at bottom center)
  - `ReplicatedStorage.Assets.AnomaliesKit.Accessories[AccessoryKey]`
  - `ReplicatedStorage.Assets.Hero.{ContainmentCapsule, VaultDoor, LaserEmitter, SecurityCamera, SentinelTurret, GuardianPatrol, GuardianStalker, ContainmentBackpack}`

- [ ] **Step 1: Verify Blender MCP addon connection**
  - Call `blender:get_addon_status` via `call_mcp_tool`. Ensure Blender is responsive and clean scene is ready.

- [ ] **Step 2: Author `blender/generate_assets.py` and generate all 7 anomaly bases + 8 modular accessories**
  - Build stylized, clean low-poly/mid-poly meshes (`1 stud = 0.28 m`, origin at `Z=0`, smoothed/beveled silhouettes, distinct material slots for `Primary`, `Accent`, `Emissive` so Roblox Luau can tint rarity/mutations cleanly):
    - 7 bases: `WhisperCube` (Common), `BioOrb` (Uncommon), `ChronoTotem` (Rare), `PrismBrain` (Epic), `AbyssEye` (Legendary), `VoidCore` (Mythic), `CosmicCrownRelic` (Cosmic).
    - 8 accessories: `GlowingEyes`, `CrystalSpikes`, `OrbitalRings`, `MiniCrown`, `CyberAntenna`, `VoidTentacles`, `HazardHalo`, `RubberDuckCrest` (viral absurd touch!).
  - Assert in Python script before export: every anomaly base `< 1,500 tris`, every accessory `< 800 tris`, zero inverted normals, non-zero bounding box.

- [ ] **Step 3: Visually inspect Anomaly Kit in Blender (`blender:look`) and refine**
  - Render/inspect silhouettes & lighting via `blender:look`. If any silhouette reads as plain primitive/blocky or has visual defects, iterate on `generate_assets.py` and re-inspect until crisp and appealing.

- [ ] **Step 4: Generate Hero Structures (Capsule, VaultDoor, Security Props, 2 Guardians, Backpack) and inspect (`blender:look`)**
  - Extend `blender/generate_assets.py` to build all 8 Hero models within budgets (`Structures 1,000–3,500 tris`, `Guardians 2,000–5,000 tris` with separable torso/head/limbs for animation).
  - Visually inspect each via `blender:look` and iterate until sleek Sci-Fi Heist + Clean Stud quality is achieved.

- [ ] **Step 5: Export `.fbx`/`.glb` files and import into Roblox Studio `ReplicatedStorage/Assets`**
  - Export all meshes cleanly to `blender/exports/` with Roblox scale applied (`apply_unit_scale`, `Z=0` pivot).
  - Import into `ReplicatedStorage/Assets/AnomaliesKit` and `ReplicatedStorage/Assets/Hero` inside Roblox Studio (verifying sockets `SocketTop`/`SocketFront`/`SocketOrbit`/`SocketAura` and exact scale in studs via Roblox Studio MCP `execute_luau` + `screen_capture`), then `save_place`.

- [ ] **Step 6: Commit Blender generator script and manifest updates**
  - Commit: `git add blender/generate_assets.py && git commit -m "feat: create Blender modular anomaly kit and hero 3D assets"`

---

### Task 4: World Architecture in Roblox Studio (Hub, 6 Bases, 5 Sectors & Lighting)

**Files:**
- Create: `src/server/WorldBuilder.luau` (idempotent edit-time builder script run via Studio MCP to construct/rebuild the Facility layout using `WorldBuilderKit`, `AtmospherePresets`, and `ReplicatedStorage.Assets.Hero`)
- Modify in Studio: `Workspace/Facility/{Hub, Bases/Base_1..Base_6, Sectors/Sector1..Sector5, TeleportPads, SecretVaults}`

**Interfaces:**
- Consumes: `ReplicatedStorage.Assets.Hero.*`, `SectorsConfig`, `Packages.WorldBuilderKit`, `Packages.AtmospherePresets`
- Produces: Deterministic Workspace hierarchy queried by server services:
  - `Workspace.Facility.Bases.Base_1..Base_6`: each has `SpawnPoint`, `CollectPad`, `FacadeSign` (SurfaceGui), `SafeZoneVolume`, `Capsules.Capsule_1..Capsule_18` (each cloned from Blender `ContainmentCapsule` with `AnchorPart`, `InteractPrompt`, `StatusRing`)
  - `Workspace.Facility.Sectors[sectorId]`: each has `EntryGate` (Blender `VaultDoor`), `EntryPadDestination`, `ReturnCorridorZone`, `HazardFolder`, `SpawnPoints`, `SecretVaultSpot` (for `RedBlackout`), `PatrolWaypoints`
  - `Workspace.Facility.TeleportPads[sectorId]`: Hub-side one-way pads (Hub → Sector)
  - `Workspace.Facility.Hub.FTUEAnchor`: guide target for Sector 1 entrance (~8s run from Bases)

- [ ] **Step 1: Verify Roblox Studio MCP connection and active place**
  - Call `Roblox_Studio:list_roblox_studios` and `Roblox_Studio:get_studio_state`. Ensure local `.rbxl` is open and `ReplicatedStorage/Assets` + `Packages` are present.

- [ ] **Step 2: Implement `src/server/WorldBuilder.luau` and execute in Studio Edit mode**
  - Build Hub + 6 semicircle Bases (all 18 Blender capsules placed cleanly per base, slots 5–18 styled as locked until purchased) + 5 compact sequential Sectors with Blender Vault Doors, Security Props, patrol waypoints, and <15s return escape corridors.
  - Apply crisp Sci-Fi Heist + Stud Toy lighting preset via `AtmospherePresets`.

- [ ] **Step 3: Verify layout geometry, travel times, and visuals via MCP**
  - Run an `execute_luau` audit checking: every base has 18 capsule anchors, every sector has `>= 4` spawn points, distance Base → Sector 1 entry is `<= 140 studs` (~8–9s walk), all return corridors `<= 220 studs` (<15s walk).
  - Capture overview & closeup screenshots via `Roblox_Studio:screen_capture`, refine any cramped or flat visual areas, then `save_place`.

- [ ] **Step 4: Commit `WorldBuilder.luau`**
  - Commit: `git add src/server/WorldBuilder.luau && git commit -m "feat: build modular Facility hub, 6 containment bases, and 5 heist sectors"`

---

### Task 5: Persistence, Economy & Base Services (`DataService`, `EconomyService`, `BaseService`)

**Files:**
- Create: `src/server/Services/RemoteBootstrap.luau`
- Create: `src/server/Services/DataService.luau`
- Create: `src/server/Services/EconomyService.luau`
- Create: `src/server/Services/BaseService.luau`
- Test: `tests/test_economy_rebirth_base.luau`

**Interfaces:**
- Consumes: `EconomyMath`, `EconomyConfig`, `AnomaliesConfig`, `SectorsConfig`, `RateLimiter`, `Packages.Signal`
- Produces:
  - `DataService`: `LoadProfile(player) -> Profile`, `GetProfile(player) -> Profile?`, `SaveProfile(player) -> boolean`, `ComputeOfflineIncome(profile, nowUnix: number, incomePerSec: number) -> number`, `CreateDefaultProfile() -> Profile`
    - `Profile` schema: `{ Cash: number, Rebirths: number, Upgrades: {[string]: number}, UnlockedSectors: {[string]: boolean}, CashSlotsBought: number, Capsules: {[number]: AnomalyInstance?}, Reserve: {AnomalyInstance}, Index: {[string]: {[string]: boolean}}, Daily: {Streak: number, LastClaimUnix: number}, Missions: {...}, PurchaseIds: {[string]: boolean}, FTUEDone: boolean, LastSeenUnix: number }`
    - `AnomalyInstance`: `{ Uid: string, Id: string, Mutation: string?, FromPaidRandom: boolean }`
  - `EconomyService`: `GetIncomePerSec(profile, eventMult?, passMults?) -> number`, `BuyUpgrade(player, upgradeId) -> (boolean, string?)`, `UnlockSector(player, sectorId) -> (boolean, string?)`, `BuyCapsuleSlot(player) -> (boolean, string?)`, `RequestRebirth(player) -> (boolean, string?)`, `AddCash(profile, amount)`
  - `BaseService`: `AssignBase(player) -> number`, `ReleaseBase(player)`, `GetUnlockedSlotCount(profile, hasVaultPass: boolean) -> number`, `DepositAnomaly(player, anomaly: AnomalyInstance, preferredSlot?: number) -> (boolean, string)`, `MoveToReserve(player, slotIndex) -> boolean`, `EquipFromReserve(player, reserveUid, slotIndex) -> boolean`, `SellAnomaly(player, source, targetId, confirmedEpic: boolean) -> (boolean, number)`, `CollectPendingCash(player) -> number`

- [ ] **Step 1: Write failing Lune tests in `tests/test_economy_rebirth_base.luau` (covering Review Focus #1 & #2)**
  - Test cases:
    - Hostile inputs: `BuyUpgrade` with `0/0`, `math.huge`, `-10`, `"InvalidId"` all return `false` without mutating `Cash`.
    - Offline income: `ComputeOfflineIncome` with `away = 10 * 3600` caps at `5 * 3600 * rate * 0.15`; `lastSeen > now` (future clock) pays `0`.
    - Rebirth overflow (Review Focus #2): player with 12 active capsules + 18 items in Reserve Rebirths → `Cash == 0`, all 4 upgrades `== 0`, `CashSlotsBought == 0`, `UnlockedSectors` reset to `Sector1` only, `Rebirths == 1`, top 5 anomalies (4 starter + 1 Rebirth slot) remain active, remaining 7 moved safely to Reserve (`#Reserve == 25`, **0 anomalies lost**).
    - `SellAnomaly` rejects `Epic+` when `confirmedEpic == false` and succeeds when `true`.

- [ ] **Step 2: Run test to verify failure**
  - Run: `lune run tests/test_economy_rebirth_base.luau`
  - Expected: FAIL (services missing).

- [ ] **Step 3: Implement `RemoteBootstrap`, `DataService`, `EconomyService`, and `BaseService`**
  - Keep pure logic modules testable under Lune (injecting Roblox services when running in Studio).
  - `DataService`: `UpdateAsync` with session lock ID, periodic autosave (120s), `PlayerRemoving` + `BindToClose` flush, `sanitizeAmount`/`sanitizeLevel` on load & save.
  - `EconomyService`: zero `yield` between `trySpend` and state update; rate-limited remotes via `RateLimiter`.
  - `BaseService`: 6-base pool, visual capsule updates fired to clients, Reserve overflow allowed on Rebirth so collection is never deleted.

- [ ] **Step 4: Run tests and commit**
  - Run: `lune run tests/test_economy_rebirth_base.luau`
  - Expected: PASS (exit code 0).
  - Commit: `git add src/server/Services/RemoteBootstrap.luau src/server/Services/DataService.luau src/server/Services/EconomyService.luau src/server/Services/BaseService.luau tests/test_economy_rebirth_base.luau && git commit -m "feat: implement DataService, EconomyService, and BaseService with Rebirth and 15%/5h offline cap"`

---

### Task 6: Extraction Risk Loop, Teleport Rules & PvE Security AI (`ExtractionService`, `SecurityAIService`)

**Files:**
- Create: `src/server/Services/ExtractionService.luau`
- Create: `src/server/Services/SecurityAIService.luau`
- Test: `tests/test_extraction_rules.luau`

**Interfaces:**
- Consumes: `SectorsConfig`, `AnomaliesConfig`, `EconomyMath`, `BaseService`, `EconomyService`, `RateLimiter`, `Packages.ZoneTracker`, `Packages.Signal`
- Produces:
  - `ExtractionService`:
    - `SpawnSectorAnomaly(sectorId, options?: { ForcedRarityMin?: string, ExclusiveToUserId?: number, ExclusiveSeconds?: number, Mutation?: string, FromPaidRandom?: boolean }) -> WorldSpawn`
    - `TryPickupAnomaly(player, spawnUid) -> (boolean, string?)`
    - `GetCarryState(player) -> { Anomaly: AnomalyInstance?, Slowdown: number, AlertLevel: number }`
    - `ApplyDamage(player, amount: number, source: string)` (updates combat tag `lastCombatTime`, triggers 6s Knockout when shield reaches 0 while carrying)
    - `ResolveKnockoutRevive(player) -> boolean` (called by `MonetizationService` on 39 R$ receipt: restores full shield + 3s invulnerability, keeps anomaly)
    - `ForceDropAndRespawn(player)` (free button or 6s timeout → spawns 25s world drop with rarity beam contestable by anyone)
    - `TryTeleportToSector(player, sectorId) -> (boolean, string?)` (one-way Hub → unlocked Sector; **blocked if carrying**)
    - `TryReturnToBase(player, isVIP: boolean) -> (boolean, string?)` (**blocked if carrying**; VIP instant if `now - lastCombatTime > 5`; non-VIP starts 3s standing channel canceled on damage/move)
    - `DepositCarriedAtBase(player) -> (boolean, string?)`
    - Signals: `AnomalyExtracted(player, anomaly)`, `PlayerKnockedOut(player, anomaly, deadlineUnix)`
  - `SecurityAIService`: `Start()`, `SetBlackoutMode(active: boolean)` (runs timed/moving lasers, rotating alert cameras, bio toxic cycles, and Patrol/Stalker Guardians prioritizing high-rarity carriers).

- [ ] **Step 1: Write failing Lune tests in `tests/test_extraction_rules.luau` (covering Review Focus #3)**
  - Test cases:
    - Player carrying an anomaly calls `TryReturnToBase(p, true)` (VIP) and `TryReturnToBase(p, false)` (HUD) and `TryTeleportToSector(p, "Sector2_LaserHall")` → ALL return `false, "CarryingLoot"`.
    - Non-carrying VIP damaged 2s ago calls `TryReturnToBase(p, true)` → returns `false, "InCombat"`; at `t + 5.1s` → returns `true`.
    - Paid spawn (`ExclusiveToUserId = 101`, `ExclusiveSeconds = 20`): user `202` calls `TryPickupAnomaly` at `t + 10s` → `false, "ExclusiveSpawn"`; user `101` succeeds; or user `202` succeeds at `t + 21s`.
    - Knockout while carrying → enters 6s knockout state; `ResolveKnockoutRevive` restores shield & keeps carry; timeout creates 25s contestable world drop pickable by another player.

- [ ] **Step 2: Run test to verify failure**
  - Run: `lune run tests/test_extraction_rules.luau`
  - Expected: FAIL.

- [ ] **Step 3: Implement `ExtractionService.luau` and `SecurityAIService.luau`**
  - Validate character distance (`<= 14 studs`) on all pickup/deposit requests server-side.
  - Ensure `SecurityAIService` uses efficient server heartbeat ticks (`0.1s` AI update cadence, zero heavy per-frame raycast spam) and smoothly scales aggression during `RedBlackout`.

- [ ] **Step 4: Run tests and commit**
  - Run: `lune run tests/test_extraction_rules.luau`
  - Expected: PASS (exit code 0).
  - Commit: `git add src/server/Services/ExtractionService.luau src/server/Services/SecurityAIService.luau tests/test_extraction_rules.luau && git commit -m "feat: implement ExtractionService risk loop, teleport guards, and SecurityAIService"`

---

### Task 7: Global Server Events, Upgrade-Only Mutations & Retention (`GlobalEventService`, `RetentionService`)

**Files:**
- Create: `src/server/Services/GlobalEventService.luau`
- Create: `src/server/Services/RetentionService.luau`
- Test: `tests/test_events_retention.luau`

**Interfaces:**
- Consumes: `EventsConfig`, `AnomaliesConfig`, `EconomyMath`, `DataService`, `BaseService`, `ExtractionService`, `SecurityAIService`
- Produces:
  - `GlobalEventService`:
    - `Start()` (runs 480s automatic cycle, replicates `{ NextEventUnix, ActiveEventId?, EndsAtUnix?, TriggeredByName? }`)
    - `TriggerEvent(eventId: string, triggeredByPlayer?: Player) -> boolean`
    - `TryApplyMutation(anomaly: AnomalyInstance, mutationId: string) -> boolean` (**single-slot, upgrade-only**: applies iff `current == nil` or `newRank > currentRank`; never downgrades)
    - `GetActiveIncomeMultiplier() -> number` (`2.0` during `GoldenOverload`, else `1.0`)
    - `GetActiveLuckMultiplier() -> number`
  - `RetentionService`:
    - `RecordAnomalyDiscovery(player, anomalyId: string, mutationId: string?) -> { NewEntry: boolean, UnlockedMilestone?: number }`
    - `GetIndexBonuses(profile) -> { LuckBonus: number, SpeedBonus: number }` (25/50/75/100% milestones)
    - `ClaimDailyReward(player) -> (boolean, Reward?)` (7-day cycle with server `os.time()` 24h cooldown)
    - `AdvanceMission(player, missionType: "Extract"|"SurviveEvent"|"BuyUpgrade", delta: number)`
    - `CompleteFTUE(player)`

- [ ] **Step 1: Write failing Lune tests in `tests/test_events_retention.luau`**
  - Test cases:
    - `TryApplyMutation`: `nil → Radioactive (1.75x)` returns `true`; `Radioactive → Golden (2.0x)` returns `true`; `Golden → Radioactive (1.75x)` returns `false` (no downgrade); `Golden → Cosmic (3.5x)` returns `true`.
    - Global event mutation pass mutates active base capsules without touching Reserve or downgrading higher mutations.
    - Index milestone calculation accurately hits 25%/50%/75%/100% across `21 × 4 = 84` entries and returns non-zero permanent bonuses.
    - Daily reward refuses double-claim within 24h and wraps cleanly after Day 7.

- [ ] **Step 2: Run test to verify failure**
  - Run: `lune run tests/test_events_retention.luau`
  - Expected: FAIL.

- [ ] **Step 3: Implement `GlobalEventService.luau` and `RetentionService.luau`**
  - Wire `GlobalEventService` to toggle `SecurityAIService.SetBlackoutMode`, open Secret Vault spawns (3x Epic/Legendary weights during `RedBlackout`), guarantee 1 Mythic/Cosmic spawn during `CosmicAnomaly`, and broadcast server banners with buyer's name when paid.
  - Wire `RetentionService` to `ExtractionService.AnomalyExtracted`, `GlobalEventService`, and `EconomyService`.

- [ ] **Step 4: Run tests and commit**
  - Run: `lune run tests/test_events_retention.luau`
  - Expected: PASS (exit code 0).
  - Commit: `git add src/server/Services/GlobalEventService.luau src/server/Services/RetentionService.luau tests/test_events_retention.luau && git commit -m "feat: implement GlobalEventService mutations and RetentionService Index/Daily/Missions"`

---

### Task 8: Compliant Monetization & Atomic Anti-Dupe Trading (`MonetizationService`, `TradeService`)

**Files:**
- Create: `src/server/Services/MonetizationService.luau`
- Create: `src/server/Services/TradeService.luau`
- Test: `tests/test_trade_monetization.luau`

**Interfaces:**
- Consumes: `MonetizationConfig`, `DataService`, `EconomyService`, `BaseService`, `ExtractionService`, `GlobalEventService`, `RateLimiter`
- Produces:
  - `MonetizationService`:
    - `Init()` (registers `MarketplaceService.ProcessReceipt`, `PromptGamePassPurchaseFinished`, fetches `PolicyService` per player on join)
    - `GetPlayerPolicy(player) -> { PaidRandomRestricted: boolean, PaidTradingAllowed: boolean }`
    - `HasGamepass(player, passKey: string) -> boolean`
    - `CanPurchaseProduct(player, productKey: string) -> (boolean, string?)` (blocks `isPaidRandom = true` when `PaidRandomRestricted`)
    - `HandleReceipt(receiptInfo) -> Enum.ProductPurchaseDecision` (idempotent via `profile.PurchaseIds[receiptInfo.PurchaseId]`, grants Revive/Luck2x/99 R$ Exclusive Forced Spawn/Events/Dynamic Cash)
    - `StudioMockPurchase(player, kind: "DevProduct"|"Gamepass", key: string) -> boolean` (strictly guarded by `RunService:IsStudio() and MonetizationConfig.AllowStudioMockPurchases`)
  - `TradeService`:
    - `SendInvite(fromPlayer, toPlayer) -> (boolean, string?)`
    - `RespondInvite(player, inviteId, accept: boolean) -> boolean`
    - `SetOffer(player, tradeId, anomalyUids: {string}) -> (boolean, string?)` (max 4 UIDs, rejects duplicates, rejects currently-carried anomaly, rejects `FromPaidRandom` if either player has `PaidTradingAllowed == false`; resets both players' `Ready` and cancels countdown!)
    - `SetReady(player, tradeId, ready: boolean) -> boolean` (when both ready, starts 5s countdown lock; any edit or cancel aborts)
    - `ExecuteAtomicSwap(tradeId) -> (boolean, string?)` (zero-yield verification of exact UID ownership for both players → atomic swap → re-index & trigger `DataService.SaveProfile` for both)
    - `CancelTrade(tradeId, reason: string)` (invoked on button click or `PlayerRemoving`)

- [ ] **Step 1: Write failing Lune tests in `tests/test_trade_monetization.luau` (covering Review Focus #4 & #5)**
  - Test cases:
    - **Trade anti-dupe & anti-scam (Review Focus #4):**
      - Offering `{uidA, uidA}` (duplicate UID) → rejected.
      - Offering an anomaly currently being carried in a sector → rejected.
      - Editing offer when 5s countdown is at 0.5s remaining → resets both `Ready = false` and cancels timer.
      - Player B disconnects during countdown → trade cancels, both inventories 100% unchanged.
      - Happy path: atomic swap transfers exact UIDs with zero duplication (`totalCountBefore == totalCountAfter`) and updates both players' Index.
    - **Monetization idempotency & `PolicyService` (Review Focus #5):**
      - Delivering same `PurchaseId = "rcpt_1"` twice for `CashPackSmall` grants cash **exactly once** and returns `PurchaseGranted` both times.
      - Player with `PaidRandomRestricted = true` calling `CanPurchaseProduct(p, "ForcedRareSpawn")` or `Luck2x15m` → returns `false, "PolicyRestricted"`.
      - Player with `PaidTradingAllowed = false` attempting to trade an anomaly with `FromPaidRandom = true` → rejected by `TradeService.SetOffer`.

- [ ] **Step 2: Run test to verify failure**
  - Run: `lune run tests/test_trade_monetization.luau`
  - Expected: FAIL.

- [ ] **Step 3: Implement `MonetizationService.luau` and `TradeService.luau`**
  - Wire `ForcedRareSpawn` (99 R$) to call `ExtractionService.SpawnSectorAnomaly` with `ExclusiveToUserId = player.UserId, ExclusiveSeconds = 20, FromPaidRandom = true`.
  - Wire `ReviveWithLoot` (39 R$) to `ExtractionService.ResolveKnockoutRevive`.
  - Wire `TradeService` `PlayerRemoving` hook to cancel active trades cleanly.

- [ ] **Step 4: Run tests and commit**
  - Run: `lune run tests/test_trade_monetization.luau`
  - Expected: PASS (exit code 0).
  - Commit: `git add src/server/Services/MonetizationService.luau src/server/Services/TradeService.luau tests/test_trade_monetization.luau && git commit -m "feat: implement compliant MonetizationService (99 R$ spawn, PolicyService) and atomic TradeService"`

---

### Task 9: Stud-UI-Clean-Roblox Screens & Client Controllers

**Files:**
- Create: `src/client/UIBuilder.luau` (edit-time/runtime builder using `StudUI`, `StudMotion`, `CheckUIIcons` to construct all ScreenGuis faithfully to `stud-ui-clean-roblox` tokens)
- Create: `src/client/Controllers/HUDController.luau`
- Create: `src/client/Controllers/MenuController.luau`
- Create: `src/client/Controllers/TradeController.luau`
- Create: `src/client/Controllers/ExtractionFeedbackController.luau`
- Create: `src/client/Controllers/BaseVisualController.luau`
- Create: `src/client/Main.client.luau`
- Create: `src/server/Main.server.luau`

**Interfaces:**
- Consumes: `ReplicatedStorage.UI.{StudUI, StudMotion, CheckUIIcons}`, `ReplicatedStorage.Assets.AnomaliesKit.*`, `ReplicatedStorage.Shared.Config.*`, `ReplicatedStorage.Shared.EconomyMath`, `ReplicatedStorage.Remotes.*`, `Packages.{CameraShaker, SoundVFXLibrary, AtmospherePresets, Spring, Trove}`
- Produces:
  - Complete `Stud-UI` ScreenGuis (`HUD`, `MenuShop`, `MenuUpgrades`, `MenuIndex`, `MenuTrade`, `MenuRebirth`, `MenuDaily`, `ModalKnockout`) with single `WindowScale` responsive scaling, tinted outlines, 2px extruded `UI.ShadowText`, spinning sunbursts, blur 18 + FOV +8 window transitions, and `Motion.BindButton` springy feedback.
  - `BaseVisualController.AssembleAnomalyModel(anomalyDef, mutationId?) -> Model`: clones Blender base silhouette + attaches Blender modular accessories to sockets + applies mutation color/glow/particles cleanly at 60 FPS.
  - `ExtractionFeedbackController`: FTUE floor guide beam/arrow to Sector 1 → Capsule 1, shield bar + carry indicator, flee FOV ramp, `CameraShaker` on alarm/hit, guardian proximity heartbeat/siren, `Motion.Float` gain popups.

- [ ] **Step 1: Build all `Stud-UI-Clean-Roblox` ScreenGuis via `UIBuilder.luau`**
  - Follow `stud-ui-clean-roblox/SKILL.md` rules strictly (offsets for `1050×620` + `WindowScale`, French internal names preserved, strict color semantics, 100% odds disclosure panel inside Shop for `isPaidRandom` items, Trade dual 4-slot panel with 5s lock countdown bar, Knockout 6s modal with 39 R$ purple button vs free gray drop button).

- [ ] **Step 2: Implement the 5 Client Controllers + `Main.client.luau` + `Main.server.luau`**
  - `HUDController`: formatted `Cash` & `$/s` (`EconomyMath.formatNumber`), Global Event `UI.Pill` countdown, offline welcome-back toast, side 3D Stud menu tiles + `Voltar à Base` (3s channel progress / VIP instant indicator).
  - `MenuController`: Shop (auto-hides `isPaidRandom` items when `PolicyService` restricts; routes Studio clicks to `StudioMockPurchase` when in Studio), Upgrades (4 global upgrades + capsule slot unlocks), Index (7 rarity tabs + 4 mutation badges + milestone bar), Rebirth (clearly shows what resets vs what stays in Reserve), Daily Rewards (7-day calendar + 3 session missions).
  - `TradeController`: player list invites, opt-out toggle, 4-slot staging, live `$/s` comparison, 5s countdown lock UI.
  - `ExtractionFeedbackController` & `BaseVisualController`: modular Blender anomaly rendering, smooth bobbing/spin, carry backpack attachment, FTUE guidance, audio/VFX polish.
  - `Main.server.luau`: boots all 10 server services in deterministic dependency order.

- [ ] **Step 3: Commit client/server entrypoints and UI controllers**
  - Commit: `git add src/client src/server/Main.server.luau && git commit -m "feat: implement Stud-UI screens, client controllers, modular Blender assembler, and server bootstrap"`

---

### Task 10: Full Studio MCP Deployment & Live Integration Smoke Test

**Files:**
- Create: `scripts/deploy_to_studio.py`
- Modify in Studio: `ReplicatedStorage`, `ServerScriptService`, `StarterPlayer/StarterPlayerScripts`, `StarterGui`

**Interfaces:**
- Consumes: `scripts/studio_sync_manifest.json`, all `src/**/*.luau` files, Roblox Studio MCP
- Produces: Fully wired, saved, playable `.rbxl` in Roblox Studio with all scripts, UIs, Blender assets, and world geometry synchronized.

- [ ] **Step 1: Sync all Luau modules into Roblox Studio via MCP and run `UIBuilder`**
  - Deploy `Packages`, `UI` (`StudUI`, `StudMotion`, `CheckUIIcons`), `Shared` (`EconomyMath`, `RateLimiter`, `Config/*`), `ServerScriptService` (`Main` + all 10 Services), and `StarterPlayerScripts` (`Main` + all 5 Controllers) via `Roblox_Studio:execute_luau` / `multi_edit`.
  - Build static `StarterGui` templates once in Edit mode (never rebuilding on respawn), then call `Roblox_Studio:save_place`.

- [ ] **Step 2: Execute live Playtest smoke test in Roblox Studio MCP**
  - Call `Roblox_Studio:start_stop_play` (Play).
  - Read `Roblox_Studio:get_console_output` → assert **0 errors / 0 warnings** from our scripts.
  - Run automated server/client verification script via `execute_luau`:
    - Verify player assigned Base 1 with 4 active capsules + FTUE active.
    - Simulate pickup in Sector 1 → deposit in Capsule 1 → assert `$/s > 0` within 30s.
    - Trigger Studio mock purchase for `ForcedRareSpawn` (99 R$) & `TriggerCosmicEvent` (149 R$) → assert exclusive spawn & Cosmic Event banner/mutation trigger cleanly.
    - Open each Stud UI window temporarily, capture `screen_capture`, verify blur=18 + FOV+8 + crisp rendering on mobile & desktop aspect ratios.
  - Stop Play (`start_stop_play`) and save (`save_place`).

- [ ] **Step 3: Commit deployment helper**
  - Commit: `git add scripts/deploy_to_studio.py && git commit -m "chore: add Studio MCP deployment script and pass initial live playtest"`

---

### Task 11: Iterative Multi-Pass Subagent QA Gate (Visual/Textures, Gameplay/UX, Security/Exploits)

**Files:**
- Create: `docs/qa/QA-REPORT.md` (records every round, defects found, fixes applied, and final sign-off evidence)
- Modify: any Blender asset (`blender/generate_assets.py`), Studio geometry, UI layout, or `.luau` script flagged during QA rounds.

**Interfaces:**
- Consumes: Completed playable `.rbxl` in Roblox Studio, Blender project/exports, Lune test suite.
- Produces: Verified, high-polish, bug-free MVP passing all 3 independent QA audits across as many fix-and-retest iterations as needed.

- [ ] **Step 1: Dispatch 3 fresh specialized QA subagents**
  1. **QA Agent 1 — Visual, 3D Meshes & Textures Auditor:** inspects Blender renders (`blender:look`) and live Roblox Studio screenshots (`screen_capture`) of Hub, Bases, all 5 Sectors, modular Anomalies, Capsules, Vault Doors, Guardians, and every Stud UI screen. Flags any boxy/ugly geometry, texture/material flaws, poor contrast/lighting, scale mismatch, or mobile UI clipping.
  2. **QA Agent 2 — Gameplay, Fun & Retention Tester:** runs live Studio playtests (`start_stop_play`, `execute_luau`, `get_console_output`) testing FTUE < 30s, carry slowdown/tension, knockout 6s + 39 R$ mock revive vs free 25s contestable drop, upgrades, Rebirth (verifying Reserve preservation), all 4 Global Events & upgrade-only mutations, Trading 5s anti-scam lock, Daily Rewards, Index milestones, and Game Feel (audio/VFX/camera).
  3. **QA Agent 3 — Security, Anti-Exploit & Performance Auditor:** fuzz-tests every RemoteEvent (`NaN`, `math.huge`, negative values, unknown IDs, teleport while carrying, trade duplicate UID / disconnect race, duplicate `ProcessReceipt`, restricted `PolicyService` flags, rate-limit spam), re-runs all 5 Lune test suites, and verifies triangle counts & instance counts for 60 FPS mobile performance.

- [ ] **Step 2: Iterate — Fix, Rebuild Ugly Assets/Systems, and Re-Audit**
  - For every defect or visual flaw reported:
    - Fix root cause in `.luau` / Studio / `blender/generate_assets.py` (do NOT settle for first attempt if textures, silhouettes, lighting, or game feel are subpar — regenerate and re-import!).
    - Re-run all Lune tests (`tests/*.luau`) AND re-verify live in Studio (`start_stop_play` + `screen_capture` + `get_console_output`).
    - Re-dispatch the relevant QA subagent until **0 critical/major bugs, 0 console errors, 100% Lune tests green, and Visual/Texture QA approves**.

- [ ] **Step 3: Save final verified `.rbxl`, write `docs/qa/QA-REPORT.md`, and commit**
  - Call `Roblox_Studio:save_place`.
  - Write concise `docs/qa/QA-REPORT.md` documenting all QA rounds, fixed issues, screenshots/checks verified, and clear guide for adding weekly updates (new anomalies/sectors/events) and swapping placeholder `0` monetization IDs on publish.
  - Commit: `git add -A && git commit -m "chore: pass multi-pass subagent QA gate and finalize MVP"`
