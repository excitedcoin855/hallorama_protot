# Hallorama Protot

A deterministic, command-driven **3D sandbox meta-engine** built on **Godot 4.x (GDScript only, offline-first, native Linux/CachyOS)**.

Every world entity, physics parameter, visual preset, trigger rule, region biome, and cutscene timeline lives in plain-text JSON and auto-scanned asset folders — so human menus (`F1`–`F6`) and local LLMs operate the exact same runtime state through `CommandBus.execute()`.

## Quick Start

Requires **Godot 4.x** (tested on **4.8-stable**) and `jq`.

```bash
git clone https://github.com/excitedcoin855/hallorama_protot.git
cd hallorama_protot
./run.sh            # auto-runs --import on first launch, then opens Godot
# Or manually:
godot --headless --path . --import
godot --path .      # or: prime-run godot --path . (hybrid NVIDIA)
```

> **Troubleshooting a blank screen:** On a fresh clone (before `.godot/` exists), running `godot --path .` directly without `--import` fails to find `class_name` scripts. Running `./run.sh` or `godot --headless --path . --import` fixes it. If Vulkan has driver issues, run `./run.sh --rendering-driver opengl3`.

### Using It Like an App & Easy Updating (`VERSION` + `./update.sh`)
```bash
# Install clickable Linux app menu icons (+ optional Desktop shortcut):
./install-desktop.sh --desktop
# This adds TWO entries to your app launcher:
#   • Hallorama Protot         — launches the engine with one click
#   • Update Hallorama Protot  — pulls latest main, rebuilds Godot cache & verifies

# Or update / check from the terminal anytime:
./update.sh --check          # check if newer commits exist (no changes)
./update.sh                  # auto-stash edits, pull main, --import, ./verify.sh

# Export standalone binaries (root project OR an individual game from games/<slug>/):
./export.sh linux [game_slug]      # -> dist/<name>-linux/<name>.x86_64
./export.sh windows [game_slug]    # -> dist/<name>-windows/<name>.exe
./export.sh all [game_slug]
```
> Your custom games inside `games/*` and `state/active_game.json` are gitignored, so running `./update.sh` never overwrites them. You can also click **`Check Updates`** inside **`F10` (Multi-Game Hub)** to see your version and whether updates are waiting.
*(No local export templates? Run the **"Build Executables (.exe & Linux)"** workflow from the GitHub Actions tab to download ready-made Windows `.exe` and Linux `.x86_64` zips.)*

Run the automated headless verification suite (JSON check + import/parse + shader compile + 120-frame scene boot + integration smoke suite):

```bash
./verify.sh
```

## Controls & Menus

- `WASD` move · `Space` jump · `Mouse` look · `Left Click` melee attack · `Right Click` parry (`0.35s` bonus hitstop/knockback/damage)
- `E` **Talk** to nearby NPC with a linked dialogue (e.g., walk near `guard_01` for `[E] Talk to guard_01`)
- `V` toggle **3rd Person ↔ 1st Person** camera
- `P` toggle **Photo Mode** (freezes world, mouse orbit, scroll-wheel zoom)
- `G` trigger **Groundbreak** radial shockwave
- `F5` / `F9` save / reset `state/region.json` (with timestamped backups in `state/snapshots/`)
- `Ctrl+Z` undo last undoable command
- `Esc` close active menu and re-capture cursor

| Key | Panel | Capabilities |
| :--- | :--- | :--- |
| `F1` | Dev Menu | Asset spawner (primitives + runtime `.glb`/`.gltf`), **Filter Search**, **Save/Spawn Prefabs**, **Duplicate / Bring Here**, **Grid Snap (1m) + `R` 45° Rotate**, Select / Waypoint / Delete raycasts, Hostility & Movement Mode inspector, **Region Switcher**, Snapshots |
| `F2` | Feel & Triggers | **1-Click Feel Presets** (`Snappy`, `Heavy`, `Retro`, `Action`) + live sliders (`hitstop_ms`, `knockback`, `ragdoll_blend`, `turn_inertia`, `fluid_drag`) + Event Trigger dropdown table |
| `F3` | Story Graph & Cinema | `GraphEdit` node linker (cycles allowed), Dry-Run Validator, **Advance Story** live runner, **Dialogue Picker (`dialogues/`)**, camera capture, scrubber, 3D ghost paths, `"audio"` track playback, hot-reload |
| `F4` | Graphics & Camera | Live **`PS2`** / **`HIGH`** / **`WIREFRAME`** shader swapper + 1P/3P, Photo Mode, **Fullscreen**, and **FPS** toggles |
| `F6` | Command Console & WS | Live command history, Undo, raw JSON command execution, `StateRegistry` snapshot inspector, optional WebSocket bridge (`ws://127.0.0.1:8765`), and **LAN Co-op (`ENetMultiplayerPeer` `:24567`)** |
| `F7` | **Collab & Workspaces** | Store separate work layers in `state/workspaces/*.json`, diff vs `main`, 3-way merge (`abort_on_conflict`, `keep_both`, `theirs`, `ours`), and **Export AI Brief** (`bridge/collab_report.json`) |
| `F8` | **Files, Import & Game Setup** | **Import File(s) / Folder** (`FileDialog`) or **drag-and-drop** onto the window to auto-sort into the **active game's** folders, browse/open folders, spawn models/prefabs, and edit `game_config.json`. Press **`Tab`** for clean Play Mode. |
| `F10` | **Multi-Game Hub** | Create, switch, duplicate, open, or delete **isolated games** under `games/<game_slug>/` with starter templates (`sandbox`, `castle_rpg`, `cyber_action`, `blank`), **tailored folder needs** checkboxes, and **`Check Updates`**. |

> **Easy Navigation:** All menus are clickable buttons right in the top bar — no need to memorize F-keys! Press **`Ctrl+K`** anytime to open the Quick Action Palette and type commands like `ps2`, `photo`, `games`, `import`, `save`, `slam`, `play`, `fps`, `talk`, or `help`.

## Multi-Person & AI Collaboration (`./collab.sh` + `F7`)

### 1. Git Branch / Worktree Workflow (for Code & Team Repos)
```bash
./collab.sh start alex-castle              # creates isolated branch work/alex-castle
./collab.sh start ai-shaders --worktree    # optional separate folder for parallel AI agents
./collab.sh save "add castle gate"         # runs ./verify.sh, commits & pushes your branch
./collab.sh sync                           # pulls latest main into your branch safely
./collab.sh merge alex-castle              # merges into main (--no-ff), verifies, auto-rollbacks on fail
./collab.sh done alex-castle               # removes merged branch / worktree
./collab.sh json-status                    # machine-readable JSON status for AI agents
```

### 2. In-Engine Work Layers (`F7` — no Git needed for designers)
- Save your current world/triggers/story state as a named layer (`state/workspaces/<name>.json`).
- Load any teammate's layer to inspect without touching `main` (`state/region.json`).
- Click **`Diff vs Main`** to see added, modified, deleted, and conflicting entity IDs.
- Click **`Merge into Main`** (default `keep_both` never loses data; writes a safety backup to `state/snapshots/pre_merge_*.json` and report to `bridge/collab_report.json`).

## Asset Drop-In (Zero Editor Re-Import)

- `assets/models/*.glb|.gltf` — loaded dynamically at runtime via `GLTFDocument` (primitive fallback if missing/invalid)
- `assets/textures/high/*.png` & `assets/textures/ps2/*.png` — auto-falls back to nearest-neighbor `high/` or procedural checkerboard textures
- `assets/animations/` — scanned into the `F3` Cinema Runner clip dropdown
- `assets/audio/*.ogg|.wav|.mp3` — played by `"type": "audio"` tracks in `cutscenes/*.json`

## Controlling with JSON / Local LLMs

### Atomic File Bridge (`bridge/command_in.json` → `bridge/state_out.json`)
```bash
cat <<'EOF' > bridge/command_in.tmp
[
  {"cmd_id":"demo_1","action":"load_region","region_id":"castle_keep"},
  {"cmd_id":"demo_2","action":"set_graphics","preset":"ps2"},
  {"cmd_id":"demo_3","action":"teleport_entity","id":"player","pos":[0.0,0.5,4.0]}
]
EOF
mv bridge/command_in.tmp bridge/command_in.json
```

### WebSocket Bridge (`ws://127.0.0.1:8765`)
Click **`WS:8765 On`** in `F6` (or execute `{"action":"set_bridge_ws","enabled":true,"port":8765}`) and send any command JSON object or array. Each message replies with the updated `StateRegistry` snapshot JSON.

## Architecture
See [AGENTS.md](AGENTS.md) for the 5-layer dependency topology, locked Autoload contracts (`CommandBus`, `StateRegistry`, `EventBus`), and scoped rules in `.agents/rules/`.
