# AGENTS.md — Naughty or Nice: Santa Squad

Guidelines for AI agents and developers working in this Roblox **Rojo 7+ / Luau** codebase.

---

## 1. Project Overview & Tech Stack

- **Game:** *Naughty or Nice: Santa Squad* (1–4 player comedic co-op Roblox game).
- **Workflow:** Code-first using **Rojo 7+** (`default.project.json`) and **strict Luau** (`--!strict`).
- **Dependencies:** Zero external Wally packages by design. Use native Roblox APIs and lightweight internal modules (`Network.luau`, deterministic `Init`/`Start` bootstrappers).
- **Studio Playability:** Every feature should remain playable out-of-the-box in Roblox Studio via procedural fallbacks in `WorldBuilder.luau` and in-memory DataStore fallbacks in `DataService.luau`.

---

## 2. Directory Structure & Rojo Mapping

| Local Path | Roblox DataModel Path | Responsibility |
| :--- | :--- | :--- |
| `src/shared/` | `ReplicatedStorage.Shared` | Shared types, network wrapper, static configs, procedural builders |
| `src/server/` | `ServerScriptService.Server` | Authoritative game logic, Services, persistence, physics/VFX authority |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Client Controllers, HUD/Modals, overhead `BillboardGui`, input handling |

### Key Files
- `src/shared/Types.luau` — Single source of truth for all exported Luau types.
- `src/shared/Network.luau` — Typed `RemoteEvent` registry (`SantaSquadNetwork` folder).
- `src/shared/Config/` — Pure data modules (`GameConfig.luau`, `NPCConfig.luau`, `ActionConfig.luau`).
- `src/shared/Util/WorldBuilder.luau` — Procedural Lobby, Party Portals, Neighborhood, Houses, and NPC rigs.
- `src/server/init.server.luau` — Boots `Network` and all `src/server/Services/*`.
- `src/client/init.client.luau` — Boots `Network` and all `src/client/Controllers/*`.

---

## 3. Architecture & Lifecycle Rules

### Service-Controller Pattern
- **Server Services** (`src/server/Services/<Name>.luau`) own authoritative state, validation, scoring, round loops, and persistence.
- **Client Controllers** (`src/client/Controllers/<Name>.luau`) own local UI, input, prompts, and visual feedback.
- Every Service and Controller exposes two lifecycle methods:
  - `Module:Init()` — Synchronous setup: wire `Network` listeners, build initial UI/world state, register callbacks. Do **not** yield indefinitely here.
  - `Module:Start()` — Asynchronous runtime work (spawned in `task.spawn`): `PlayerAdded` sweeps, `RunService.Heartbeat` loops, initial client sync requests.
- Register new Services in `src/server/init.server.luau` and new Controllers in `src/client/init.client.luau` in dependency order.

### Dependency Boundaries
- `src/shared/*` **must never** require anything from `src/server` or `src/client`.
- `src/client/*` **must never** require anything from `src/server`.
- Avoid circular requires between Services. Use dependency inversion / callbacks (e.g., `NPCService:SetOnNPCResolvedCallback(...)` hooked by `MatchService:Init()`).

---

## 4. Luau Style & Typing Conventions

- **Strict Mode:** Start every `.luau` file with `--!strict` followed by a brief `[[ ... ]]` module header comment.
- **Formatting:** Use **tabs** for indentation (standard Roblox/StyLua style). Keep functions small, focused, and readable.
- **Naming:**
  - `PascalCase`: Module names, Services, Controllers, exported `type` names, public methods (`Service:StartMatch`), and Roblox `Instance.Name` values.
  - `camelCase`: Local variables, parameters, private helper functions (`makePart`, `refreshNPCBillboard`).
  - `UPPER_SNAKE_CASE`: File-level constants (`DATASTORE_NAME`, `HOUSE_COLORS`).
- **Types:**
  - Place cross-module types in `src/shared/Types.luau` using `export type`.
  - Annotate all public function parameters and return types.
  - Keep internal state tables explicitly typed (e.g., `local activeNPCs: { [string]: ActiveNPCRecord } = {}`).
- **Task & Lifecycle Hygiene:**
  - Always use the `task` library (`task.spawn`, `task.delay`, `task.wait`, `task.defer`, `task.cancel`) — never deprecated `spawn`, `delay`, or `wait`.
  - Always check `instance.Parent` before mutating parts/UI inside delayed callbacks or loops so round cleanup never throws errors.
  - Track and `task.cancel` background threads (like hazard patrols or countdowns) when a match or party state ends.

---

## 5. Networking & Server Authority

- **Adding Remotes:** Add any new remote name to **both** `export type RemoteName` and `REMOTE_NAMES` in `src/shared/Network.luau`. Never create ad-hoc `RemoteEvent` instances elsewhere.
- **Zero-Trust Server Validation:** Every `Network.OnServerEvent` handler must:
  1. Type-check all incoming arguments (`type(arg) == "string"`, enum membership, config lookup).
  2. Verify player permissions and state (e.g., Party Leader check, `IsResolved == false`, `IsPlayerInMatch`).
  3. Enforce proximity/cooldown checks where applicable (e.g., `GameConfig.InteractionRangeStuds` in `NPCService`).
  4. Mutate lock flags (like `record.Data.IsResolved = true`) **before** any yielding or effect calls to prevent double-trigger race conditions.
- **Entity Replication:** Mirror read-only NPC/world metadata onto `Instance` Attributes (`SetAttribute` / `GetAttribute`) so client controllers can react cleanly via `AttributeChanged`.

---

## 6. Persistence & Studio Compatibility

- Wrap all `DataStoreService` calls in `pcall` (`DataService.luau`).
- Maintain automatic in-memory fallback when running in unpublished Studio places so local playtesting never errors.
- Always reconcile loaded profile tables with defaults (`reconcileProfile`) so newly added profile fields migrate safely for existing players.

---

## 7. Checklists for Common Extensions

### Adding a New Gift or Punishment
1. Add the ID to `GiftId` or `PunishmentId` in `src/shared/Types.luau`.
2. Add its definition and display order in `src/shared/Config/ActionConfig.luau`.
3. Implement its 3D prop or physics/particle behavior in `src/server/Services/NPCService.luau` (`spawnGiftPropEffect` or `executePunishmentPhysics`).
4. Update hotkey mappings in `src/client/Controllers/InteractionController.luau` if needed.

### Adding a New Level or Difficulty
1. Add level/difficulty config in `src/shared/Config/GameConfig.luau`.
2. Update `WorldBuilder.BuildNeighborhood` if the new level requires custom geometry or props.
3. Update `LobbyController.luau` selectors if exposing new level options to the Party Leader.

---

## 8. Build & Verification

After making code changes, always verify that the Rojo project builds cleanly without tree or syntax errors:

```bash
rojo build -o "santa-madness.rbxlx"
```

For live-syncing changes into Roblox Studio:

```bash
rojo serve
```

> **Verification rule:** Never leave broken requires, mismatched `RemoteName` unions, or unbuildable `default.project.json` mappings. Confirm `rojo build` exits with code `0` before finishing a task.
