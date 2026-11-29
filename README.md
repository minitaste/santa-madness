# Naughty or Nice: Santa Squad 🎅🎄

A comedic 1–4 player co-op Roblox game built with a code-first **Rojo 7+** and strict **Luau** (`--!strict`) Service-Controller architecture. Players deploy from the North Pole Lobby as Santa's delivery squad, inspect neighborhood houses, evaluate whether NPCs (Kids and Adults) have been **Nice** or **Naughty**, and choose whether to deliver wholesome **Gifts** or unleash hilarious cartoon **Punishments**—or embrace pure holiday chaos!

---

## 1. Rojo 7+ Architecture & Directory Structure

```text
santa-madness/
├── default.project.json
├── README.md
└── src/
    ├── shared/                         # ReplicatedStorage.Shared
    │   ├── Types.luau                  # Strict Luau data models (NPCData, MatchConfig, MatchState, RewardResult)
    │   ├── Network.luau                # Zero-dependency typed RemoteEvent wrapper
    │   ├── Config/
    │   │   ├── GameConfig.luau         # Levels, Difficulty modifiers, Scoring & Progression unlocks
    │   │   ├── NPCConfig.luau          # Kid/Adult names, personalities, deeds, crimes & reaction dialogue
    │   │   └── ActionConfig.luau       # 4 Gifts & 5 Comedic Punishments catalog
    │   └── Util/
    │       └── WorldBuilder.luau       # Procedural 3D builder for Lobby, Houses, Hazards & NPC Rigs
    │
    ├── server/                         # ServerScriptService.Server
    │   ├── init.server.luau            # Deterministic Service bootstrapper (:Init() -> :Start())
    │   └── Services/
    │       ├── DataService.luau        # DataStoreService persistence + automatic Studio memory fallback
    │       ├── ScoreService.luau       # Order vs. Chaos multiplier math, Grade (S-D / CHAOS) & payouts
    │       ├── NPCService.luau         # Seeded NPC spawning, distance validation & 3D punishment physics
    │       ├── MatchService.luau       # Round lifecycle, simultaneous house tracking, hazards & timers
    │       └── LobbyMatchmaker.luau    # 1-4 player Sleigh Portals, leader config, ready check & launch
    │
    └── client/                         # StarterPlayer.StarterPlayerScripts.Client
        ├── init.client.luau            # Deterministic Controller bootstrapper (:Init() -> :Start())
        └── Controllers/
            ├── UIController.luau       # Top Profile Bar, Active Match HUD, Toast Banner & End Tally Modal
            ├── LobbyController.luau    # Sleigh Portal matchmaking panel, Level/Difficulty selector & Ready UI
            └── InteractionController.luau # Overhead Reputation BillboardGui, ProximityPrompt & Gift/Punish Modal
```

---

## 2. Building & Running in Roblox Studio

To build the standalone Roblox place file (`.rbxlx`):

```bash
rojo build -o "santa-madness.rbxlx"
```

Or live-sync into Roblox Studio:

```bash
rojo serve
```

> **Note:** Because `WorldBuilder.luau` procedurally generates the North Pole Lobby, Sleigh Matchmaking Portals, Neighborhood Street, Houses, Hazards, and NPC Rigs, you can press **Play** immediately in Roblox Studio with zero external `.rbxm` setup required.

---

## 3. Expansion & Balancing Guidelines

### A. 5 Comedic Punishment Mechanics (Physics, Constraints & Particles)
Implemented in `src/server/Services/NPCService.luau` and extensible with custom Studio meshes/animations:

1. **Lump of Coal Cannon (`CoalLauncher`)**:
   - Spawns an unanchored `Slate` coal sphere with a soot `ParticleEmitter` trail, propels it via `AssemblyLinearVelocity`, unanchors the NPC `HumanoidRootPart`, and applies `ApplyImpulse` + `ApplyAngularImpulse` while tinting the NPC's face soot-black.
2. **Gift Mummy Wrapper (`GiftMummyWrap`)**:
   - Encases the NPC in a festive striped `Fabric` cylinder cocoon and mounts a neon gold bow on top of their head while rapidly rotating their `HumanoidRootPart` CFrame like a cartoon spinning top.
3. **Personal Blizzard Cloud (`MiniBlizzard`)**:
   - Suspends a localized storm cloud directly above the NPC's `Head` with a downward snow `ParticleEmitter` (`EmissionDirection = Bottom`, `Rate = 85`) and traps the NPC inside a translucent `Enum.Material.Ice` block.
4. **Eggnog & Banana Peel Slip (`EggnogSlip`)**:
   - Spawns a spilled spiced-eggnog cylinder puddle and bright yellow banana peel beneath the NPC's boots, rotating their `HumanoidRootPart` 85 degrees backward into a cartoon slip pose.
5. **Explosive Grandma Fruitcake (`ExplosiveFruitcake`)**:
   - Drops a glowing, ticking fruitcake prop in front of the NPC that detonates after `0.35s` with a non-destructive `Explosion` (`DestroyJointRadiusPercent = 0`), a 95-particle festive confetti burst, and a high-arc upward physics impulse.

### B. Difficulty Modifiers & Balancing Matrix (`GameConfig.luau`)

| Modifier | Easy (*Silent Night*) | Normal (*Jingle Jam*) | Hard (*Blizzard Blitz*) |
| :--- | :--- | :--- | :--- |
| **House Count** | 4 Houses (8 NPCs) | 6 Houses (12 NPCs) | 8 Houses (16 NPCs) |
| **Time Limit** | 300s (5:00) | 240s (4:00) | 180s (3:00) |
| **Reward Multiplier** | `1.00x` | `1.35x` | `1.85x` |
| **Disguised Reputations** | `0%` | `20%` (Masked as `???` until within 14 studs) | `40%` (Masked as `???` until within 14 studs) |
| **Awake Roaming Parents** | Disabled | Enabled (Patrol street; spotting a player deducts `-35 Score` & adds `+25 Chaos`) | Enabled |
| **Barking Guard Dogs** | Disabled | Disabled | Enabled (Patrol front yards; alerting a dog deducts `-5s` from round timer & adds `+30 Chaos`) |

### C. Order vs. Chaos Grading Balance (`ScoreService.luau`)
- **Order Playstyle (`S` / `A` Grade)**: Honoring Nice NPCs with Gifts and punishing Naughty NPCs scales the **Order Multiplier** up to `2.00x`.
- **Chaos Playstyle (`CHAOS` Grade)**: Deliberately punishing innocent Nice kids or gifting Naughty troublemakers generates massive **Chaos Points** (`+85` to `+110` per wrong judgment), scaling the **Chaos Multiplier** up to `2.25x` and unlocking exclusive Krampus titles (*"Krampus Apprentice"*, *"Fruitcake Demolitionist"*, *"Lord of Holiday Anarchy"*).
