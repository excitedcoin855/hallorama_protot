---
trigger: glob
globs: "ui/*.gd, systems/CinemaRunner.gd, systems/TriggerEvaluator.gd, systems/CameraRig.gd"
description: "Procedural F1-F6 UI panels, raycast Dev Menu, Trigger dropdowns, GraphEdit story linker with dry-run validator, real-time Cinema Runner, and Command Console."
---

# Functional UI, Triggers, Story Graph & Cinema Spec

## 1. Global UI Rules
- Use Godot's default dark theme (`PanelContainer`, `VBoxContainer`, `HBoxContainer`, `OptionButton`, `HSlider`, `Button`, `SpinBox`, `TextEdit`). Zero visual bloat; prioritize speed and readability.
- Manage menu visibility via a single router (`ui/MenuRouter.gd`) handling `F1`-`F6`. Enforce `MOUSE_FILTER_STOP` on panels and cursor capture toggling per `AGENTS.md`.

## 2. `F1` Dev Menu (`ui/DevMenu.gd`)
- Asset dropdown populated by `AssetScanner.gd` from `assets/models/` + always-available fallbacks (`primitive_building_box`, `primitive_npc_capsule`, `primitive_fluid_zone`).
- Mode buttons: `Spawn`, `Select`, `Add Waypoint`, `Delete`.
- Selected Entity Inspector: `Hostility` `OptionButton`, `Movement Mode` `OptionButton`, `Clear Waypoints`, `Save Snapshot (F5)`, `Reset Snapshot (F9)`.
- World raycast click handler aborts whenever `get_viewport().gui_get_hovered_control() != null`.
- Every mutation emits `CommandBus.execute(...)`.

## 3. `F2` Feel & Trigger Menu (`ui/FeelTriggerMenu.gd` + `systems/TriggerEvaluator.gd`)
- **Top Section (Feel Sliders):** Live `HSlider` controls for `hitstop_ms` (0-150), `knockback` (0-40), `ragdoll_blend` (0.0-1.0), `turn_inertia` (1.0-20.0), `fluid_drag` (0.0-5.0). Changing any slider dispatches `set_feel` and persists `state/feel.json`.
- **Bottom Section (Trigger Table):** `+ Add Trigger` creates a horizontal row: `[Enabled CheckBox] [When OptionButton] [Target] [Op/Value Condition] -> [Then OptionButton] [Value] [Remove]`.
- `TriggerEvaluator.gd` subscribes to `EventBus.gameplay_event`, evaluates enabled rules in `state/triggers.json` (respecting `once`), and dispatches resulting actions via `CommandBus.execute()`.

## 4. `F3` Story Graph & Cinema Menu (`ui/StoryCinemaMenu.gd` + `systems/CinemaRunner.gd`)
- **Left Pane (`GraphEdit`):** Create `Mission` and `Cutscene` `GraphNode` items. Support arbitrary directed wiring — including cyclic last-to-first edges. Save/load `state/story_graph.json`.
- **Dry-Run Graph Validator:** `"Check Graph"` button inspects `story_graph.json` against `StateRegistry` and `cutscenes/` to list:
  1. Orphaned nodes (no incoming links except entry node).
  2. Missing cutscene JSON files or unspawned `actor_id` references.
  3. Zero-delay infinite loops (cycles whose cutscene/delay durations sum to `0.0`).
- **Right Pane (Cinema Builder & Runner):**
  - Scans `assets/animations/` into a clip dropdown.
  - Controls: pick `actor_id`, pick clip, set `t_start`/`duration`, `"Capture Current Camera"` button, timeline scrubber slider, `"Toggle Ghost Paths"` (3D `ImmediateMesh` lines for NPC waypoints & camera rails), `Save JSON`, `Play` / `Stop`.
  - File watcher checks `cutscenes/*.json` `mtime` so external LLM edits hot-reload without restarting.

## 5. `F4` Graphics Menu (`ui/GraphicsMenu.gd`)
- Preset buttons for `PS2`, `High`, and `Wireframe` plus sliders for `vertex_snap_res` and `color_depth`.

## 6. `F6` Command Console (`ui/CommandConsole.gd`)
- Live scrollable log of `CommandBus` history, raw JSON command injector (`Execute JSON`), `Undo (Ctrl+Z)` button, and `Copy State Snapshot` button showing compact `StateRegistry.to_bridge_snapshot()`.
