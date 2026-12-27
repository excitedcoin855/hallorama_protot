---
trigger: model_decision
description: "Consult whenever creating, validating, or modifying JSON schemas in state/, bridge/, or cutscenes/, or when designing Phase 2 extension hooks."
---

# Canonical JSON Schemas & Phase 2 Extension Hooks

## 1. `bridge/command_in.json`
```json
[
  { "cmd_id": "001", "action": "set_graphics", "preset": "ps2" },
  { "cmd_id": "002", "action": "set_feel", "hitstop_ms": 65, "knockback": 18.0, "ragdoll_blend": 0.0, "turn_inertia": 8.0, "fluid_drag": 1.4 },
  { "cmd_id": "003", "action": "spawn_entity", "id": "guard_01", "category": "character", "model": "primitive_npc_capsule", "pos": [6.0, 0.0, -4.0], "rot_y": 90.0, "hostility": "neutral", "movement_mode": "patrol", "waypoints": [[6.0, 0.0, -4.0], [14.0, 0.0, -4.0]] },
  { "cmd_id": "004", "action": "add_trigger", "id": "trig_01", "enabled": true, "once": true, "when": "on_hit", "source": "player", "target": "guard_01", "condition": { "field": "impact_force", "op": "gte", "value": 5.0 }, "then": "set_hostility", "params": { "entity_id": "guard_01", "state": "hostile" } }
]
```

## 2. `bridge/state_out.json`
```json
{
  "timestamp": 1735001200,
  "graphics_preset": "ps2",
  "player": { "pos": [0.5, 0.0, 2.1], "vel": [0.0, 0.0, 0.0], "state": "IDLE", "in_fluid": false },
  "active_story_node": "m_01",
  "entities": [
    { "id": "guard_01", "category": "character", "pos": [6.0, 0.0, -4.0], "hostility": "neutral", "movement_mode": "patrol" }
  ],
  "recent_events": [
    { "event": "on_enter", "source": "player", "target": "zone_gate" }
  ]
}
```

## 3. `state/region.json`
```json
{
  "region_id": "sandbox_01",
  "entities": [
    { "id": "base_01", "category": "building", "model": "primitive_building_box", "pos": [12.0, 0.0, -8.0], "rot_y": 0.0, "scale": [4.0, 3.0, 4.0] },
    { "id": "pool_01", "category": "fluid", "model": "primitive_fluid_zone", "pos": [-6.0, 0.0, -5.0], "rot_y": 0.0, "scale": [6.0, 2.0, 6.0], "fluid_density": 1.0, "drag_coeff": 1.2 },
    { "id": "guard_01", "category": "character", "model": "primitive_npc_capsule", "pos": [6.0, 0.0, -4.0], "rot_y": 90.0, "hostility": "neutral", "movement_mode": "patrol", "waypoints": [[6.0, 0.0, -4.0], [14.0, 0.0, -4.0]] }
  ]
}
```

## 4. `state/story_graph.json` & `cutscenes/<id>.json`
```json
{
  "nodes": [
    { "id": "m_01", "type": "mission", "title": "Infiltrate Area", "pos": [100, 120], "next": ["cs_01"] },
    { "id": "cs_01", "type": "cutscene", "file": "cs_ambush.json", "pos": [420, 120], "next": ["m_01"] }
  ]
}
```
```json
{
  "cutscene_id": "cs_ambush",
  "duration": 6.0,
  "tracks": [
    { "type": "camera", "t_start": 0.0, "t_end": 3.0, "pos": [2.0, 2.5, 4.0], "look_at": "guard_01", "fov": 55.0 },
    { "type": "animation", "t_start": 0.2, "actor_id": "guard_01", "clip": "idle.glb", "speed": 1.0 },
    { "type": "event", "t_start": 3.5, "command": { "cmd_id": "cs_01_evt", "action": "set_hostility", "id": "guard_01", "state": "hostile" } }
  ]
}
```

## 5. Reserved Phase 2 Extension Hooks (Do Not Implement in v1, Keep Interfaces Compatible)
- `CameraRig.gd`: Reserve `freeze_and_orbit` (Photo Mode) and `perspective_mode` (`first_person | third_person`).
- `ImpactSystem.gd`: Reserve slots for martial arts blocks, parries, groundbreak impulses, and toggleable gore flags.
- `CinemaRunner.gd`: Reserve `"audio"` track type for dialogue and AI-modulated voice clips.
- `CommandBus.gd`: Keep all payloads strictly JSON-serializable so `ENetMultiplayerPeer` can replicate commands for self-hosted local multiplayer, directed NPC teams, teleportation, player-built defenses, and multi-biome regions.
