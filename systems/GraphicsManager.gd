class_name GraphicsManager
extends Node

const SHADER_PATH: String = "res://shaders/master_swap.gdshader"

const PRESET_PROFILES: Dictionary = {
	"potato": {
		"render_scale": 0.5,
		"texture_mode": "flat_fast",
		"view_distance": 55.0,
		"shadows_enabled": false,
		"ao_enabled": false,
		"glow_enabled": false,
		"fog_enabled": true,
		"fog_density": 0.032,
		"vertex_snap_res": 96.0,
		"color_depth": 16.0,
		"fps_cap": 30,
	},
	"ps2": {
		"render_scale": 0.75,
		"texture_mode": "ps2_nearest",
		"view_distance": 90.0,
		"shadows_enabled": false,
		"ao_enabled": false,
		"glow_enabled": false,
		"fog_enabled": true,
		"fog_density": 0.025,
		"vertex_snap_res": 160.0,
		"color_depth": 32.0,
		"fps_cap": 60,
	},
	"balanced": {
		"render_scale": 0.85,
		"texture_mode": "high_pbr",
		"view_distance": 130.0,
		"shadows_enabled": true,
		"ao_enabled": false,
		"glow_enabled": false,
		"fog_enabled": false,
		"fog_density": 0.008,
		"vertex_snap_res": 320.0,
		"color_depth": 64.0,
		"fps_cap": 60,
	},
	"high": {
		"render_scale": 1.0,
		"texture_mode": "high_pbr",
		"view_distance": 180.0,
		"shadows_enabled": true,
		"ao_enabled": true,
		"glow_enabled": true,
		"fog_enabled": false,
		"fog_density": 0.006,
		"vertex_snap_res": 320.0,
		"color_depth": 64.0,
		"fps_cap": 0,
	},
	"ultra": {
		"render_scale": 1.2,
		"texture_mode": "high_pbr",
		"view_distance": 300.0,
		"shadows_enabled": true,
		"ao_enabled": true,
		"glow_enabled": true,
		"fog_enabled": true,
		"fog_density": 0.004,
		"vertex_snap_res": 480.0,
		"color_depth": 128.0,
		"fps_cap": 0,
	},
}

var _shader: Shader = null
var _materials: Array[ShaderMaterial] = []
var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _default_sky: Sky = null

func setup(sun_light: DirectionalLight3D, world_env: WorldEnvironment) -> void:
	_sun_light = sun_light
	_world_env = world_env
	if _world_env != null and _world_env.environment != null:
		_default_sky = _world_env.environment.sky
	_shader = load(SHADER_PATH) as Shader
	CommandBus.graphics_preset_changed.connect(_on_graphics_preset_changed)
	CommandBus.skybox_changed.connect(apply_skybox)

func create_swappable_material(tex_base_name: String, tint: Color = Color.WHITE) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	if _shader != null:
		mat.shader = _shader
	var pair: Dictionary = AssetScanner.load_texture_pair(tex_base_name)
	mat.set_shader_parameter("albedo_high", pair["high"])
	mat.set_shader_parameter("albedo_ps2", pair["ps2"])
	mat.set_shader_parameter("tint_color", tint)
	if bool(pair.get("has_pbr", false)):
		if pair.get("normal") != null:
			mat.set_shader_parameter("normal_map", pair["normal"])
		if pair.get("roughness") != null:
			mat.set_shader_parameter("roughness_map", pair["roughness"])
		mat.set_shader_parameter("use_pbr_maps", true)
	else:
		mat.set_shader_parameter("use_pbr_maps", false)
	_apply_params_to_material(mat, StateRegistry.graphics)
	_materials.append(mat)
	return mat

func apply_skybox(fname: String) -> bool:
	if _world_env == null or _world_env.environment == null:
		return false
	if fname.is_empty() or fname == "procedural":
		if _default_sky != null:
			_world_env.environment.sky = _default_sky
		StateRegistry.graphics["skybox"] = "procedural"
		Persistence.save_graphics()
		return true
	var tex: Texture2D = AssetScanner.load_skybox_texture(fname)
	if tex == null:
		push_warning("GraphicsManager: skybox '%s' not found in %s" % [fname, AssetScanner.LIGHTING_DIR])
		return false
	var pano: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	pano.panorama = tex
	var sky: Sky = Sky.new()
	sky.sky_material = pano
	_world_env.environment.sky = sky
	StateRegistry.graphics["skybox"] = fname
	Persistence.save_graphics()
	return true

func apply_preset(preset: String) -> void:
	var gfx: Dictionary = StateRegistry.graphics
	var is_wire: bool = (preset == "wireframe")
	var profile: Dictionary = PRESET_PROFILES.get(preset, {}) as Dictionary

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if is_wire else Viewport.DEBUG_DRAW_DISABLED
		var rs: float = clampf(float(gfx.get("render_scale", profile.get("render_scale", 1.0))), 0.35, 1.35)
		vp.scaling_3d_scale = rs
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null:
			cam.far = clampf(float(gfx.get("view_distance", profile.get("view_distance", 180.0))), 30.0, 500.0)

	var shadows_on: bool = bool(gfx.get("shadows_enabled", profile.get("shadows_enabled", preset != "ps2" and preset != "potato")))
	if _sun_light != null:
		_sun_light.shadow_enabled = shadows_on
		_sun_light.shadow_blur = 2.0 if preset == "ultra" else (1.2 if preset == "high" else 0.5)

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ssao_enabled = bool(gfx.get("ao_enabled", profile.get("ao_enabled", preset == "high" or preset == "ultra")))
		env.glow_enabled = bool(gfx.get("glow_enabled", profile.get("glow_enabled", preset == "high" or preset == "ultra")))
		var fog_on: bool = bool(gfx.get("fog_enabled", profile.get("fog_enabled", preset == "ps2" or preset == "potato")))
		env.fog_enabled = fog_on
		env.fog_density = float(profile.get("fog_density", 0.025 if (preset == "ps2" or preset == "potato") else 0.006))

	Engine.max_fps = clampi(int(gfx.get("fps_cap", profile.get("fps_cap", 0))), 0, 240)

	for i: int in range(_materials.size() - 1, -1, -1):
		var mat: ShaderMaterial = _materials[i]
		if not is_instance_valid(mat):
			_materials.remove_at(i)
			continue
		_apply_params_to_material(mat, gfx)

func _apply_params_to_material(mat: ShaderMaterial, gfx: Dictionary) -> void:
	var preset: String = str(gfx.get("preset", "high"))
	var tex_mode: String = str(gfx.get("texture_mode", "auto"))
	var use_flat: bool = (tex_mode == "flat_fast") or (tex_mode == "auto" and preset == "potato")
	var use_ps2: bool = (tex_mode == "ps2_nearest") or (tex_mode == "auto" and (preset == "ps2" or preset == "potato"))
	mat.set_shader_parameter("use_flat_mode", use_flat)
	mat.set_shader_parameter("use_ps2_mode", use_ps2)
	mat.set_shader_parameter("vertex_snap_res", float(gfx.get("vertex_snap_res", 160.0)))
	mat.set_shader_parameter("color_depth", float(gfx.get("color_depth", 32.0)))
	mat.set_shader_parameter("roughness_override", 0.45 if preset == "ultra" else 0.65)

func _on_graphics_preset_changed(preset: String) -> void:
	apply_preset(preset)
	Persistence.save_graphics()

func apply_region_mood(mood: Dictionary) -> void:
	if _sun_light == null or mood.is_empty():
		return
	var col_raw: Variant = mood.get("light_color", null)
	if col_raw is Array and (col_raw as Array).size() >= 3:
		var c: Array = col_raw as Array
		_sun_light.light_color = Color(float(c[0]), float(c[1]), float(c[2]), 1.0)
	if mood.has("light_energy"):
		_sun_light.light_energy = clampf(float(mood["light_energy"]), 0.1, 4.0)
