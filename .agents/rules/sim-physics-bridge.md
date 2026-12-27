---
trigger: glob
globs: "core/*.gd, systems/PlayerController.gd, systems/ImpactSystem.gd, systems/FluidZone.gd, systems/NPCEntity.gd, systems/WorldManager.gd"
description: "Simulation physics, 4-stage hit-impact pipeline, fluid drag math, NPC AI dispositions, and crash-proof atomic LLM bridge rules."
---

# Simulation, Physics & LLM Bridge Spec

## 1. Player Locomotion & Combat (`systems/PlayerController.gd`)
- Implement `CharacterBody3D` with explicit states: `IDLE`, `MOVE`, `AIR`, `FLUID`, `ATTACK`.
- Drive horizontal velocity with configurable acceleration, deceleration, and `turn_inertia` (smooth directional lerp with momentum preservation and skid drag on sharp reversals).
- Keep movement hooks clean for future first-person / third-person camera toggling (`perspective_mode`).
- Melee attack uses a `PhysicsRayQueryParameters3D` / short-range sweep capturing impact point, normal, and relative velocity, then emits `EventBus.gameplay_event("on_hit", "player", target_id, {"impact_force": ..., "vector": ...})`.
- Report compact pose telemetry (`pos`, `vel`, `state`, `in_fluid`) to `StateRegistry` every physics tick (throttled in `LLMBridge` output).

## 2. 4-Stage Hit-Impact Pipeline (`systems/ImpactSystem.gd`)
All parameters read from `state/feel.json` and update live on `CommandBus.feel_updated`:
1. **Vector Capture:** Compute normalized impact vector and force magnitude.
2. **Hitstop:** Temporarily scale `Engine.time_scale = 0.05` using a real-time timer (`ignore_time_scale = true`) for `hitstop_ms` (0-150 ms, default 55 ms).
3. **Camera Punch:** Trigger damped spring offset on `CameraRig.gd` along the impact vector.
4. **Physical Recoil:** Apply directional impulse (`knockback`) to target velocity; store `ragdoll_blend` (`0.0` to `1.0`, default `0.0` in v1 until rigged meshes are present).

## 3. Lightweight Fluid Mechanics (`systems/FluidZone.gd`)
- Extend `Area3D`. Track overlapping `CharacterBody3D` bodies.
- Each `_physics_process(delta)`: compute submerged depth ratio for upward buoyancy and apply velocity-squared drag:
  `F_d = 0.5 * fluid_density * speed^2 * drag_coeff * area` (scaled by global `fluid_drag`).
- Emit `EventBus.gameplay_event("on_enter", actor_id, entity_id, {"depth_ratio": ...})` on entry. Do not use heavy particle fluid solvers.

## 4. NPC Entities (`systems/NPCEntity.gd`)
- Store `entity_id: String`, `hostility: String`, `movement_mode: String` (`static | guard_look | patrol | follow`), and `waypoints: Array[Vector3]`.
- Listen to `CommandBus.hostility_changed`, `CommandBus.movement_mode_changed`, and `CommandBus.waypoints_updated` filtered by `entity_id`.
- `hostile`: pursue player using direct steering (with `NavigationAgent3D` hook ready when a navmesh is baked).
- `neutral`: follow waypoints when in `patrol` mode or look around / idle.
- `friendly` / `attracted`: orient toward or follow player without attacking.
- Report position/state changes to `StateRegistry` so `LLMBridge` stays strictly Layer 5.

## 5. Crash-Proof LLM Bridge (`core/LLMBridge.gd`)
- Poll `res://bridge/command_in.json` every `0.2` seconds via `FileAccess.get_modified_time()`.
- Guard against partial writes: skip if file is missing, `0` bytes, or fails JSON parsing. External writers should use atomic Linux rename (`write command_in.tmp && mv command_in.tmp command_in.json`).
- Accept either a JSON `Array` of command `Dictionary` objects or a single command `Dictionary` object; dispatch each via `CommandBus.execute()`.
- Write compact telemetry to `res://bridge/state_out.json` on key events and throttled every `0.5` seconds via `Persistence.write_json_atomic()`.
- Design transport cleanly so polling can later swap to `WebSocketPeer` on `127.0.0.1:8765` without touching `CommandBus.gd`.
