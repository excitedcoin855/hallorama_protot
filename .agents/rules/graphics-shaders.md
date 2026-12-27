---
trigger: glob
globs: "shaders/*.gdshader, systems/GraphicsManager.gd, ui/GraphicsMenu.gd"
description: "Master shader specification, live PS2 vs High texture swapping, and automatic fallback rules."
---

# Live Graphics & Master Shader Spec

## 1. Master Shader (`shaders/master_swap.gdshader`)
- `shader_type spatial;`
- Expose uniforms:
  - `uniform sampler2D albedo_high : source_color, filter_linear_mipmap_anisotropic;`
  - `uniform sampler2D albedo_ps2 : source_color, filter_nearest;`
  - `uniform sampler2D normal_map : hint_normal;`
  - `uniform sampler2D roughness_map : hint_default_white;`
  - `uniform vec4 tint_color : source_color = vec4(1.0);`
  - `uniform bool use_ps2_mode = false;`
  - `uniform bool use_pbr_maps = false;`
  - `uniform float vertex_snap_res = 160.0;`
  - `uniform float color_depth = 32.0;`
- In `vertex()`: when `use_ps2_mode` is `true`, quantize clip-space coordinates to `vertex_snap_res` and project back to model space so Godot lighting, fog, and shadows remain consistent across renderers.
- In `fragment()`:
  - **PS2 Mode:** Sample `albedo_ps2` (nearest-neighbor), quantize RGB channels to `color_depth` steps (16-bit banding), set `ROUGHNESS = 1.0`, bypass normal map.
  - **High Mode:** Sample `albedo_high`, apply `normal_map` and `roughness_map` when `use_pbr_maps` is enabled.

## 2. Live Swapper (`systems/GraphicsManager.gd`)
- Maintain a registry of all active `ShaderMaterial` instances assigned to spawned meshes and world geometry.
- Listen to `CommandBus.graphics_preset_changed(preset: String)`.
- **`"ps2"`:** Set `use_ps2_mode = true`, disable `DirectionalLight3D.shadow_enabled`, disable SSAO/SDFGI on `WorldEnvironment`.
- **`"high"`:** Set `use_ps2_mode = false`, enable dynamic shadows and ambient occlusion.
- **`"wireframe"`:** Toggle `get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME` (reset to `DEBUG_DRAW_DISABLED` on other presets).
- **Auto-Fallback Rule:** When binding a model texture, look for `assets/textures/ps2/<name>.png`. If missing, bind `assets/textures/high/<name>.png` (or a procedural checkerboard `ImageTexture`) into `albedo_ps2` so the shader's `filter_nearest` sampler automatically pixelates it — never leave a mesh untextured or pink.
- Persist active preset to `res://state/graphics.json` via `Persistence.write_json_atomic()`.
