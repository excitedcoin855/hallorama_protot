class_name GraphicsManager
extends Node

const SHADER_PATH: String = "res://shaders/master_swap.gdshader"

var _shader: Shader = null
var _materials: Array[ShaderMaterial] = []
var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null

func setup(sun_light: DirectionalLight3D, world_env: WorldEnvironment) -> void:
	_sun_light = sun_light
	_world_env = world_env
	_shader = load(SHADER_PATH) as Shader
	CommandBus.graphics_preset_changed.connect(_on_graphics_preset_changed)

func create_swappable_material(tex_base_name: String, tint: Color = Color.WHITE) -> ShaderMaterial:
	var mat: ShaderMaterial = ShaderMaterial.new()
	if _shader != null:
		mat.shader = _shader
	var pair: Dictionary = AssetScanner.load_texture_pair(tex_base_name)
	mat.set_shader_parameter("albedo_high", pair["high"])
	mat.set_shader_parameter("albedo_ps2", pair["ps2"])
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("use_pbr_maps", false)
	_apply_params_to_material(mat, StateRegistry.graphics)
	_materials.append(mat)
	return mat

func apply_preset(preset: String) -> void:
	var is_ps2: bool = (preset == "ps2")
	var is_wire: bool = (preset == "wireframe")

	var vp: Viewport = get_viewport()
	if vp != null:
		vp.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME if is_wire else Viewport.DEBUG_DRAW_DISABLED

	if _sun_light != null:
		_sun_light.shadow_enabled = (not is_ps2)

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ssao_enabled = (preset == "high")
		env.glow_enabled = (preset == "high")
		if is_ps2:
			env.fog_enabled = true
			env.fog_density = 0.025
		else:
			env.fog_enabled = false

	for i: int in range(_materials.size() - 1, -1, -1):
		var mat: ShaderMaterial = _materials[i]
		if not is_instance_valid(mat):
			_materials.remove_at(i)
			continue
		_apply_params_to_material(mat, StateRegistry.graphics)

func _apply_params_to_material(mat: ShaderMaterial, gfx: Dictionary) -> void:
	var preset: String = str(gfx.get("preset", "high"))
	mat.set_shader_parameter("use_ps2_mode", preset == "ps2")
	mat.set_shader_parameter("vertex_snap_res", float(gfx.get("vertex_snap_res", 160.0)))
	mat.set_shader_parameter("color_depth", float(gfx.get("color_depth", 32.0)))

func _on_graphics_preset_changed(preset: String) -> void:
	apply_preset(preset)
	Persistence.save_graphics()
