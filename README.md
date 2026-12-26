# Tactical FPS Prototype (Roblox Studio + Rojo)

A modular, data-driven Tactical FPS prototype built in strict Luau (`--!strict`) for Roblox Studio using Rojo.

## Project Structure

```text
.
├── default.project.json          # Rojo mapping (Shared, Server, Client)
├── .github/workflows/build.yml   # Auto-builds TacticalFPS.rbxlx on push to main
└── src/
    ├── shared/                   # -> ReplicatedStorage.Shared
    │   ├── Remotes.luau          # Centralized RemoteEvent/RemoteFunction registry
    │   ├── Spring.luau           # Procedural spring physics for sway, bob & recoil
    │   └── Configs/
    │       ├── WeaponsConfig.luau    # 15 weapons, class defaults, AnimationIds
    │       ├── FactionsConfig.luau   # FS (PMESP/ROTA) & IS (CAC) definitions
    │       └── ScenariosConfig.luau  # Multi-scenario config (Scenario 01: Emboscada)
    ├── server/                   # -> ServerScriptService.Server
    │   ├── ServerRegistry.luau       # Race-free inter-service registry
    │   ├── GreyboxBuilder.server.luau # Auto-generates test arena & target dummies
    │   ├── LoadoutManager.server.luau # Validates & stores per-role player loadouts
    │   ├── CombatServer.server.luau   # Server-authoritative hit & damage validation
    │   └── RoundManager.server.luau   # Round state machine & ROTA reinforcement queue
    └── client/                   # -> StarterPlayer.StarterPlayerScripts.Client
        ├── ViewmodelBuilder.luau      # Procedural swap-in greybox viewmodel builder
        ├── FPSController.client.luau  # Camera, ADS, recoil, fire modes, lean, tracers
        ├── CutscenePlayer.client.luau # Intro Ambush & ROTA Arrival camera tweens
        └── UIController.client.luau   # Tactical HUD & Loadout Menu (FS / ROTA / IS)
```

## Quick Start

### Option A: Download Auto-Built Place from GitHub Actions (No Local Rojo Needed)
1. Push to `main` (or manually trigger the **Build Roblox Place** workflow in the **Actions** tab).
2. Download the `TacticalFPS-rbxlx` artifact from the latest workflow run.
3. Unzip and open `TacticalFPS.rbxlx` directly in **Roblox Studio**, then press **Play (F5)**.

### Option B: Live Sync with Rojo CLI
1. Install [Rojo](https://rojo.space/docs/v7/getting-started/installation/) (via Rokit, Aftman, or Cargo) and the **Rojo Roblox Studio plugin**.
2. From the repository root, start the Rojo dev server:
   ```bash
   rojo serve default.project.json
   ```
3. Open a blank Baseplate in **Roblox Studio**, open the **Rojo** plugin, and click **Connect** (`localhost:34872`).
4. Press **Play (F5)** — `GreyboxBuilder` automatically builds the test arena and 4 target dummy rigs if no map exists in `Workspace`.

To build a standalone place file locally:
```bash
rojo build default.project.json -o TacticalFPS.rbxlx
```

## Controls

| Key | Action |
| :--- | :--- |
| `Left Click` | Fire weapon |
| `Right Click` (hold) | Aim Down Sights (ADS) |
| `R` | Reload |
| `V` | Cycle fire mode (`Semi` / `Burst` / `Auto`) |
| `1` / `2` | Equip Primary / Secondary weapon |
| `Q` / `E` | Tactical lean left / right |
| `M` | Open / close Loadout Menu |

## Testing Configuration
- **Fast Round Timers**: In `src/shared/Configs/ScenariosConfig.luau`, toggle `DevFastTimers = true` (default `true` for quick 30s / 20s solo testing; set `false` for full 300s / 120s match timers).
- **Unlock All Weapons**: In `src/server/LoadoutManager.server.luau`, `UnlockAllForTesting = true` lets you test all 15 weapons immediately regardless of player level.
- **Solo Testing**: When only 1 player is in the server, `RoundManager` automatically starts the round and spawns target dummy rigs (`TargetDummies`) so you can test damage falloff (`< 50m` vs `> 50m`), shotgun pellets (`G500`), and round transitions solo.

## Swapping In Real 3D Weapon Models & Animations
- **3D Models**: Place a `Model` named `<WeaponId>` (e.g., `BullsB4`) inside `ReplicatedStorage.Shared.Assets.Weapons` containing at minimum:
  - `Handle` (`BasePart`, set as `PrimaryPart`)
  - `Muzzle` (`Attachment` on the barrel tip)
  - `AimPart` (`BasePart` aligned with iron sights/optic)
  `ViewmodelBuilder` automatically detects and clones custom models if present, falling back to the procedural greybox model otherwise.
- **Animations**: Fill in the `AnimationIds` table (`Idle`, `Equip`, `Fire`, `Reload`, `ADSIdle`) in `src/shared/Configs/WeaponsConfig.luau`.
