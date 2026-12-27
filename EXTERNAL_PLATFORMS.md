# External Platforms & LLM 3D World Guide

Hallorama Protot uses Godot 4's native **glTF 2.0 (`.glb` / `.gltf`)**, **PBR image sets**, and **equirectangular HDRI skyboxes** so you can mix assets from almost any platform without touching the Godot Editor.

| What You're Importing | Best Source / Platform | Recommended Format | Where to Drop (or drag onto window) | What Hallorama Protot Does Automatically |
| :--- | :--- | :--- | :--- | :--- |
| **Characters & NPCs** | Blender, Mixamo (convert FBX→GLB in Blender), Meshy, Tripo, Quaternius | `.glb` | `assets/models/` | Listed in **`F1`** Spawner & **`F1 → Character Templates`** with custom HP, speed, tint, dialogue, and scale |
| **Places / LLM 3D Worlds** | Blender, Sketchfab, World Labs Marble (**High-Quality Mesh + Collider Mesh GLB**) | `.glb` (optional `collider_model` GLB) | `assets/models/` | Auto-generates **static trimesh collision** so you can walk on floors, stairs, and hills immediately (`collision: "trimesh" \| "convex" \| "box"`) |
| **Animations** | Mixamo, Blender, Quaternius | `.glb` / `.gltf` / `.anim` | `assets/animations/` | Auto-scanned into **`F3 → Cutscenes`** clip dropdown |
| **High-Res PBR Textures** | Poly Haven, ambientCG, Blender | `.png` / `.jpg` / `.webp` | `assets/textures/high/` | Auto-pairs `_albedo`/`_diff`/`_col`/`_basecolor`, `_normal`/`_nrm`/`_nor_gl`, and `_roughness`/`_rough`/`_orm` into `master_swap.gdshader` |
| **Retro PS2 Textures** | Downscaled PNGs (or automatic) | `.png` | `assets/textures/ps2/` | Falls back automatically to nearest-neighbor downscaled `high/` textures if omitted |
| **Lighting & Skies (HDRI)** | Poly Haven, Blockade Labs Skybox AI | `.hdr` / `.exr` / equirect `.png`/`.jpg` | `assets/lighting/` | Select live in **`F4 → Skybox / HDRI`** (applies `PanoramaSkyMaterial`) |
| **Sound, Music & Voice** | Freesound, Suno/Udio, ElevenLabs, local TTS | `.ogg` / `.wav` / `.mp3` | `assets/audio/{sfx,music,dialogue}/` | Played by `"type": "audio"` tracks in **`F3 → Cutscenes`** |

## Using an LLM-Built 3D World + Separate Collider Mesh (e.g., Marble / Meshy)
If your world generator gives you a detailed visual mesh **and** a simpler physics collider mesh, place both `.glb` files in `assets/models/` and send this JSON via `bridge/command_in.json` (or `F6` Console / WebSocket `ws://127.0.0.1:8765`):

```json
[
  {
    "cmd_id": "world_01",
    "action": "spawn_entity",
    "id": "ai_courtyard",
    "category": "building",
    "model": "courtyard_visual.glb",
    "collider_model": "courtyard_collider.glb",
    "pos": [0.0, 0.0, 0.0],
    "scale": [1.0, 1.0, 1.0]
  },
  {
    "cmd_id": "phys_01",
    "action": "set_world_physics",
    "preset": "earth",
    "gravity": 18.0,
    "time_scale": 1.0
  },
  {
    "cmd_id": "sky_01",
    "action": "set_skybox",
    "skybox": "sunset_4k.hdr"
  }
]
```

## Impact Effects (Potato → Ultra)
`ImpactVFX.gd` automatically spawns hit bursts (`CPUParticles3D`) and floating 3D damage / `KO!` numbers on every hit/kill, scaling particle counts automatically: **6** (`POTATO`), **14** (`PS2`/`BALANCED`), **24** (`HIGH`), **40** (`ULTRA`).
