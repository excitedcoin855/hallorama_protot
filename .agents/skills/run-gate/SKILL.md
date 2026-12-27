---
name: run-gate
description: Executes one implementation phase (Phase 0 through Phase 4) of Hallorama Protot using Explore-Plan-Execute, strict headless verification via ./verify.sh, and atomic Git checkpoints. Use when building or advancing a project milestone.
---

# Hallorama Protot — Zero-Defect Gate Execution Skill

When invoked (e.g., `/run-gate 0`, `/run-gate 1`, ..., `/run-gate 4`), follow this exact loop:

## 1. Explore & Plan First (Mandatory)
- Inspect existing files in `core/`, `systems/`, `ui/`, and `state/`.
- Output a concise implementation plan listing exact files to create/edit, signals consumed/emitted, and edge cases. Wait for confirmation only if the plan deviates from `AGENTS.md`.

## 2. Phase Scope Matrix
- **Phase 0 (Kernel):** `project.godot` (Autoloads), minimal `scenes/main.tscn`, `core/CommandBus.gd`, `core/StateRegistry.gd`, `core/EventBus.gd`, `core/Persistence.gd`, `core/LLMBridge.gd`, initial valid JSON files in `state/` and `bridge/`.
  - *Verification:* Inject `[{"cmd_id":"t0","action":"set_graphics","preset":"ps2"}]` into `bridge/command_in.json`, run `./verify.sh`, confirm `bridge/state_out.json` updates with zero errors.
- **Phase 1 (Tactile Core):** `systems/PlayerController.gd`, `systems/CameraRig.gd`, `systems/ImpactSystem.gd`, `systems/FluidZone.gd`, `ui/FeelTriggerMenu.gd` (Feel sliders section + `F2` toggle).
  - *Verification:* Headless boot passes with test dummy and fluid zone present; `feel.json` updates cleanly via `CommandBus.execute()`.
- **Phase 2 (Sandbox World):** `core/AssetScanner.gd`, `systems/NPCEntity.gd`, `systems/WorldManager.gd`, `ui/DevMenu.gd` (`F1` spawner, hostility/movement dropdowns, waypoint clicker, `F5`/`F9` `region.json` snapshot save/load).
  - *Verification:* Spawning, hostility updates, and `region.json` round-trip serialize cleanly with `./verify.sh`.
- **Phase 3 (Visuals & Logic):** `shaders/master_swap.gdshader`, `systems/GraphicsManager.gd`, `ui/GraphicsMenu.gd` (`F4`), `systems/TriggerEvaluator.gd` + Trigger dropdown table in `F2`.
  - *Verification:* Shader compiles cleanly in headless import/run; `ps2`/`high`/`wireframe` fallback and `triggers.json` rule dispatch pass `./verify.sh`.
- **Phase 4 (Director & AI):** `ui/StoryCinemaMenu.gd` (`F3` `GraphEdit` + Dry-Run Validator), `systems/CinemaRunner.gd` (folder animation loader, JSON playback, file watcher, ghost paths), `ui/CommandConsole.gd` (`F6`).
  - *Verification:* Cyclic last-to-first `story_graph.json` validates with 0 dead links; multi-command end-to-end JSON batch runs cleanly through `./verify.sh` and `tests/smoke_test.gd`.

## 3. Execute & Verify Loop (Andon Cord)
1. Implement **only** the requested phase — do not pre-build future phases.
2. Run `./verify.sh` in the terminal.
3. If `./verify.sh` exits non-zero, read `/tmp/godot_parse.log`, `/tmp/godot_run.log`, and `/tmp/godot_smoke.log`, fix the root cause without altering `AGENTS.md` contracts, and re-run `./verify.sh`.
4. Once `./verify.sh` prints `GREEN LIGHT`, summarize what to touch-test live in the Godot viewport and propose the exact `git add -A && git commit -m "phase-X: <summary>"` command.
