---
description: "Hallorama Protot core architecture, 5-layer dependency rules, CommandBus contract, and mandatory Godot 4 verification invariants."
---

# Hallorama Protot — Agent Engineering Contract

## 1. Mission & Platform
Build **Hallorama Protot**, a deterministic, command-driven 3D sandbox meta-engine on **Godot 4.x (GDScript only, native Linux/CachyOS, offline-first)**. Every world entity, physics parameter, visual preset, trigger rule, and cutscene timeline lives in plain-text JSON and auto-scanned asset folders so human menus (`F1`-`F6`) and local LLMs operate the exact same runtime state.

## 2. Hard Invariants (Never Violate)
1. **Strict Static Typing:** Every variable, parameter, and return type in `.gd` files MUST be explicitly typed (`var speed: float = 8.0`, `func execute(cmd: Dictionary) -> bool:`).
2. **No Hand-Edited Complex `.tscn` Files:** Keep `scenes/main.tscn` minimal (root node, `WorldEnvironment`, `DirectionalLight3D`, Floor `StaticBody3D`). Build all `F1`-`F6` UI panels and spawned entities procedurally in GDScript.
3. **Single Command Entry Point:** No UI control or external bridge may mutate simulation or presentation nodes directly. Every button, slider, hotkey, and LLM payload MUST call `CommandBus.execute(cmd: Dictionary)`.
4. **Zero Unresolved Assets:** If `assets/models/`, `assets/animations/`, or `assets/textures/ps2/` are empty or missing files, fall back cleanly to primitive `BoxMesh`/`CapsuleMesh`, procedural checkerboard `ImageTexture`, or nearest-neighbor downscaled `high/` textures. Never throw null-reference errors on missing art.
5. **UI Input Safety:** Every `F1`-`F6` panel MUST set `mouse_filter = Control.MOUSE_FILTER_STOP`. World raycasts MUST abort if `get_viewport().gui_get_hovered_control() != null`. Opening any menu sets `Input.mouse_mode = Input.MOUSE_MODE_VISIBLE`; closing all menus restores `Input.mouse_mode = Input.MOUSE_MODE_CAPTURED` (guarded for headless mode).
6. **Atomic Verification Gate:** After any code or schema edit, execute `./verify.sh`. Do not mark a task complete until `./verify.sh` exits `0` and outputs `GREEN LIGHT`.
7. **Atomic File Writes:** All JSON writes (`state/*.json`, `bridge/state_out.json`, `cutscenes/*.json`) MUST write to a `.tmp` sibling and rename atomically via `Persistence.write_json_atomic()`.

## 3. Strict 5-Layer Dependency Topology
| Layer | Path / Modules | Allowed Dependencies |
| :--- | :--- | :--- |
| **1. Kernel** | `core/CommandBus.gd`, `core/StateRegistry.gd`, `core/EventBus.gd` (Autoloads) | None |
| **2. Data** | `core/AssetScanner.gd`, `core/Persistence.gd`, `state/*.json` | Kernel |
| **3. Simulation** | `systems/PlayerController.gd`, `systems/ImpactSystem.gd`, `systems/FluidZone.gd`, `systems/NPCEntity.gd`, `systems/TriggerEvaluator.gd`, `systems/WorldManager.gd` | Kernel, Data |
| **4. Presentation** | `systems/GraphicsManager.gd`, `shaders/master_swap.gdshader`, `systems/CameraRig.gd`, `systems/CinemaRunner.gd` | Kernel, Data |
| **5. Interfaces** | `ui/DevMenu.gd`, `ui/FeelTriggerMenu.gd`, `ui/StoryCinemaMenu.gd`, `ui/GraphicsMenu.gd`, `ui/CommandConsole.gd`, `ui/MenuRouter.gd`, `core/LLMBridge.gd` | Kernel (plus read-only `AssetScanner`/`Persistence` listings) |

> **Layer Purity Note:** `LLMBridge.gd` reads live player/entity telemetry from `StateRegistry` (updated by simulation nodes) rather than referencing `PlayerController` or `NPCEntity` directly.

## 4. Locked Autoload Contracts (Do Not Rename)
Register in `project.godot` under `[autoload]`:
- `CommandBus="*res://core/CommandBus.gd"`
- `StateRegistry="*res://core/StateRegistry.gd"`
- `EventBus="*res://core/EventBus.gd"`

### `CommandBus.gd` Signals
- `signal command_executed(cmd: Dictionary)`
- `signal entity_spawned(data: Dictionary)`
- `signal entity_deleted(entity_id: String)`
- `signal hostility_changed(entity_id: String, state: String)` # `"hostile" | "neutral" | "friendly" | "attracted"`
- `signal movement_mode_changed(entity_id: String, mode: String)` # `"static" | "guard_look" | "patrol" | "follow"`
- `signal waypoints_updated(entity_id: String, points: Array)`
- `signal feel_updated(params: Dictionary)`
- `signal graphics_preset_changed(preset: String)` # `"ps2" | "high" | "wireframe"`
- `signal trigger_added(rule: Dictionary)`
- `signal trigger_toggled(trigger_id: String, enabled: bool)`
- `signal trigger_removed(trigger_id: String)`
- `signal story_nodes_linked(from_id: String, to_id: String)`
- `signal story_node_added(node_data: Dictionary)`
- `signal cutscene_requested(cutscene_id: String)`
- `signal snapshot_saved(path: String)`
- `signal snapshot_loaded(path: String)`
- `signal undo_requested()`
- `signal entity_teleported(entity_id: String, pos: Array)`
- `signal camera_mode_changed(mode: String)` # `"third_person" | "first_person"`
- `signal photo_mode_changed(enabled: bool)`
- `signal bridge_ws_toggled(enabled: bool, port: int)`
- `signal region_changed(region_id: String)`
- `signal groundbreak_requested(pos: Array, radius: float, force: float)`
- `signal story_advance_requested(target_node_id: String)`
- `signal coop_host_requested(port: int)`
- `signal coop_join_requested(host: String, port: int)`
- `signal coop_stop_requested()`
- `signal workspace_save_requested(ws_name: String, author: String, note: String)`
- `signal workspace_load_requested(ws_name: String)`
- `signal workspace_merge_requested(ws_name: String, strategy: String)`
- `signal dialogue_requested(dialogue_id: String)`

### `CommandBus.execute(cmd: Dictionary) -> bool` Valid Verbs
`spawn_entity`, `delete_entity`, `set_hostility`, `set_movement_mode`, `set_waypoints`, `set_feel`, `set_graphics`, `add_trigger`, `toggle_trigger`, `remove_trigger`, `add_story_node`, `link_story_nodes`, `play_cutscene`, `play_dialogue`, `save_snapshot`, `load_snapshot`, `teleport_entity`, `set_camera_mode`, `set_photo_mode`, `set_bridge_ws`, `load_region`, `trigger_groundbreak`, `advance_story`, `host_coop`, `join_coop`, `stop_coop`, `save_workspace`, `load_workspace`, `merge_workspace`, `undo`.
- Deduplicate non-empty `cmd_id` values via a bounded ring buffer (`MAX_SEEN_IDS = 512`).
- Record every executed command in a bounded history log (`MAX_HISTORY = 256`) and maintain undo entries for `spawn_entity`, `delete_entity`, `set_hostility`, `set_movement_mode`, `set_waypoints`, `set_feel`, `set_graphics`, `teleport_entity`, `set_camera_mode`, and `set_photo_mode`.
- Log unknown verbs via `push_warning()` and return `false` without crashing.

### `EventBus.gd` Signal
- `signal gameplay_event(event_name: String, source_id: String, target_id: String, payload: Dictionary)`
Valid `event_name` values: `"on_enter"`, `"on_hit"`, `"on_kill"`, `"on_anim_frame"`, `"on_mission_state"`.

## 5. Deterministic Boot Sequence
0. Run `ProjectLayout.ensure_structure(true)` to guarantee every functional folder exists (`assets/*`, `state/*`, `cutscenes/`, `dialogues/`, `bridge/`, `exports/`), and hydrate `state/game_config.json`.
1. Initialize Autoloads (`CommandBus`, `StateRegistry`, `EventBus`).
2. Run `AssetScanner` over `assets/models/`, `assets/animations/`, `assets/audio/{sfx,music,dialogue}/`, `assets/textures/`.
3. Hydrate `state/graphics.json` and `state/feel.json`; emit baseline presets.
4. Hydrate `state/region.json` (or switchable presets in `state/regions/*.json`); spawn buildings, bases, fluid zones, and NPCs into `StateRegistry`.
5. Hydrate `state/triggers.json` and `state/story_graph.json`; arm `TriggerEvaluator` and `StoryRunner`.
6. Start `LLMBridge` polling `bridge/command_in.json` (optional WebSocket `127.0.0.1:8765`) and `NetSync` (optional ENet LAN Co-op `:24567`).

## 6. Hotkey Map
- `F1`: Dev Menu (Spawner, **Filter Search**, **Prefabs**, **Duplicate / Bring Here**, **Grid Snap + `R` 45° Rotate**, Hostility, Movement Mode, Waypoints, Region Switcher, Snapshots)
- `F2`: Feel & Trigger Menu (**1-Click Presets**, Physics Sliders + Trigger Dropdown Table)
- `F3`: Story Graph & Cinema Menu (`GraphEdit` + Validator + **Advance Story** + Cutscene Runner + Ghost Paths + Audio Hook)
- `F4`: Graphics & Camera Menu (`PS2` / `High` / `Wireframe` + Shader Sliders + 1P/3P + Photo Mode + **Fullscreen / FPS**)
- `F5` / `F9`: Instant Region Snapshot Save / Reset (`state/region.json`)
- `F6`: Command Console & Bridge Inspector (Live log, Undo, raw JSON dispatch, WebSocket toggle, **LAN Co-op Host/Join**, state export)
- `F7`: **Collab & Workspaces Menu** (Save/load/diff/3-way merge JSON layers into `main`, Export AI Brief)
- `F8`: **Files, Folder Importer & Game Setup** (`FileDialog` file/folder auto-routing import, **drag-and-drop**, folder browser, spawn preview, `state/game_config.json`)
- `F10`: **Multi-Game Hub** (Create/switch/duplicate/delete isolated games under `games/<slug>/` with templates and tailored folder needs)
- `Ctrl+K`: **Quick Action Palette** (type `ps2`, `high`, `wire`, `1p`, `3p`, `photo`, `save`, `reset`, `slam`, `play`, `fps`, `games`, `import`, etc.)
- `Tab`: Toggle clean **Play Mode** (hides editor HUD to test/record like a finished game)
- `V`: Toggle `first_person` / `third_person` camera
- `P`: Toggle Photo Mode (`freeze_and_orbit`, mouse wheel zoom)
- `G`: Trigger Groundbreak radial shockwave
- `E`: **Talk** to nearby NPC with a linked `dialogue` JSON (`play_dialogue`)
- `Ctrl+Z`: Undo last undoable command via `CommandBus`
- `WASD` + `Space` + `Left Click` / `Right Click`: Move, Jump, Attack / Parry Window
