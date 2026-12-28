class_name AssetScanner
extends RefCounted

const MODELS_DIR: String = "res://assets/models"
const ANIMS_DIR: String = "res://assets/animations"
const AUDIO_DIR: String = "res://assets/audio"
const TEX_HIGH_DIR: String = "res://assets/textures/high"
const TEX_PS2_DIR: String = "res://assets/textures/ps2"
const LIGHTING_DIR: String = "res://assets/lighting"

const PRIMITIVE_MODELS: Array[String] = [
	"primitive_building_box",
	"primitive_npc_capsule",
	"primitive_fluid_zone",
	"primitive_sphere",
	"primitive_cylinder",
	"primitive_cone",
	"primitive_torus",
	"primitive_prism",
	"primitive_arch_pillar",
]

static var _cached_high_tex: Texture2D = null
static var _cached_ps2_tex: Texture2D = null

static func scan_models() -> Array[String]:
	var out: Array[String] = PRIMITIVE_MODELS.duplicate()
	var scanned: Array[String] = _list_with_exts(MODELS_DIR, [".glb", ".gltf"])
	for item: String in scanned:
		if not out.has(item):
			out.append(item)
	return out

static func scan_external_models() -> Array[String]:
	return _list_with_exts(MODELS_DIR, [".glb", ".gltf"])

static func is_primitive_model(model_name: String) -> bool:
	return PRIMITIVE_MODELS.has(model_name)

static func build_primitive_mesh(model_name: String, target_size: Vector3 = Vector3.ONE) -> Mesh:
	var sx: float = maxf(absf(target_size.x), 0.1)
	var sy: float = maxf(absf(target_size.y), 0.1)
	var sz: float = maxf(absf(target_size.z), 0.1)
	var r: float = maxf(sx, sz) * 0.5
	match model_name:
		"primitive_sphere":
			var sph: SphereMesh = SphereMesh.new()
			sph.radius = r
			sph.height = sy
			return sph
		"primitive_cylinder":
			var cyl: CylinderMesh = CylinderMesh.new()
			cyl.top_radius = r
			cyl.bottom_radius = r
			cyl.height = sy
			return cyl
		"primitive_cone":
			var cone: CylinderMesh = CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = r
			cone.height = sy
			return cone
		"primitive_torus":
			var tor: TorusMesh = TorusMesh.new()
			tor.outer_radius = maxf(r, 0.2)
			tor.inner_radius = maxf(r * 0.55, 0.08)
			return tor
		"primitive_prism":
			var pri: PrismMesh = PrismMesh.new()
			pri.size = Vector3(sx, sy, sz)
			return pri
		"primitive_arch_pillar":
			var pil: CylinderMesh = CylinderMesh.new()
			pil.top_radius = r * 0.85
			pil.bottom_radius = r
			pil.height = sy
			pil.radial_segments = 12
			return pil
		"primitive_npc_capsule":
			var cap: CapsuleMesh = CapsuleMesh.new()
			cap.radius = maxf(r * 0.85, 0.15)
			cap.height = maxf(sy, cap.radius * 2.1)
			return cap
		_:
			var box: BoxMesh = BoxMesh.new()
			box.size = Vector3(sx, sy, sz)
			return box

static func scan_texture_bases() -> Array[String]:
	var bases: Array[String] = ["building", "npc", "floor"]
	var suffixes: Array[String] = [
		"_albedo", "_diff", "_diffuse", "_col", "_color", "_basecolor",
		"_normal", "_nrm", "_nor_gl", "_nor",
		"_roughness", "_rough", "_orm", "_ps2",
	]
	for dir_path: String in [TEX_HIGH_DIR, TEX_PS2_DIR]:
		for fname: String in _list_with_exts(dir_path, [".png", ".jpg", ".jpeg", ".webp"]):
			var stem: String = fname.get_basename()
			var lower: String = stem.to_lower()
			for suf: String in suffixes:
				if lower.ends_with(suf):
					stem = stem.substr(0, stem.length() - suf.length())
					break
			if not stem.is_empty() and not bases.has(stem):
				bases.append(stem)
	return bases

static func scan_skyboxes() -> Array[String]:
	return _list_with_exts(LIGHTING_DIR, [".hdr", ".exr", ".png", ".jpg", ".jpeg", ".webp"])

static func load_skybox_texture(fname: String) -> Texture2D:
	if fname.is_empty():
		return null
	var res_path: String = "%s/%s" % [LIGHTING_DIR, fname]
	return _try_load_tex(res_path)

const BUILTIN_ANIMATIONS: Array[String] = [
	"idle_procedural",
	"patrol_bob",
	"attack_swing",
	"bounce_happy",
	"spin_360",
	"float_hover",
	"shake_alert",
	"wave_pulse",
	"tilt_salute",
	"victory_jump",
]

static func scan_imported_animations() -> Array[String]:
	return _list_with_exts(ANIMS_DIR, [".glb", ".gltf", ".anim", ".tres", ".res"])

static func scan_animations() -> Array[String]:
	var out: Array[String] = scan_imported_animations()
	for b: String in BUILTIN_ANIMATIONS:
		if not out.has(b):
			out.append(b)
	return out

static func scan_audio() -> Array[String]:
	var out: Array[String] = _list_with_exts(AUDIO_DIR, [".ogg", ".wav", ".mp3"])
	for sub: String in ["sfx", "music", "dialogue"]:
		var sub_dir: String = "%s/%s" % [AUDIO_DIR, sub]
		for fname: String in _list_with_exts(sub_dir, [".ogg", ".wav", ".mp3"]):
			out.append("%s/%s" % [sub, fname])
	out.sort()
	return out

static func load_audio_stream(filename: String) -> AudioStream:
	if filename.is_empty():
		return null
	var candidates: Array[String] = [
		"%s/%s" % [AUDIO_DIR, filename],
		"%s/sfx/%s" % [AUDIO_DIR, filename],
		"%s/music/%s" % [AUDIO_DIR, filename],
		"%s/dialogue/%s" % [AUDIO_DIR, filename],
	]
	for res_path: String in candidates:
		if ResourceLoader.exists(res_path):
			var res: Resource = ResourceLoader.load(res_path)
			if res is AudioStream:
				return res as AudioStream
	return null

static func scan_textures_high() -> Array[String]:
	return _list_with_exts(TEX_HIGH_DIR, [".png", ".jpg", ".jpeg", ".webp"])

static func scan_textures_ps2() -> Array[String]:
	return _list_with_exts(TEX_PS2_DIR, [".png", ".jpg", ".jpeg", ".webp"])

static func load_texture_pair(base_name: String) -> Dictionary:
	var high_tex: Texture2D = _find_first_tex(TEX_HIGH_DIR, [
		base_name, base_name + "_albedo", base_name + "_diff", base_name + "_diffuse",
		base_name + "_col", base_name + "_color", base_name + "_basecolor",
	])
	var ps2_tex: Texture2D = _find_first_tex(TEX_PS2_DIR, [
		base_name, base_name + "_ps2", base_name + "_albedo", base_name + "_diff",
	])
	var normal_tex: Texture2D = _find_first_tex(TEX_HIGH_DIR, [
		base_name + "_normal", base_name + "_nrm", base_name + "_nor_gl", base_name + "_nor",
	])
	var rough_tex: Texture2D = _find_first_tex(TEX_HIGH_DIR, [
		base_name + "_roughness", base_name + "_rough", base_name + "_orm",
	])

	if high_tex == null:
		high_tex = get_fallback_high_texture()
	if ps2_tex == null:
		# Auto-fallback: shader samples albedo_ps2 with filter_nearest
		ps2_tex = high_tex if high_tex != get_fallback_high_texture() else get_fallback_ps2_texture()

	return {
		"high": high_tex,
		"ps2": ps2_tex,
		"normal": normal_tex,
		"roughness": rough_tex,
		"has_pbr": (normal_tex != null or rough_tex != null),
	}

static func _find_first_tex(res_dir: String, stems: Array[String]) -> Texture2D:
	for stem: String in stems:
		for ext: String in [".png", ".jpg", ".jpeg", ".webp"]:
			var tex: Texture2D = _try_load_tex("%s/%s%s" % [res_dir, stem, ext])
			if tex != null:
				return tex
	return null

static func get_fallback_high_texture() -> Texture2D:
	if _cached_high_tex != null:
		return _cached_high_tex
	var img: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y: int in range(128):
		for x: int in range(128):
			var gx: int = (x / 16) % 2
			var gy: int = (y / 16) % 2
			var border: bool = (x % 32 == 0 or y % 32 == 0)
			if border:
				img.set_pixel(x, y, Color(0.24, 0.27, 0.31, 1.0))
			elif gx == gy:
				img.set_pixel(x, y, Color(0.72, 0.75, 0.79, 1.0))
			else:
				img.set_pixel(x, y, Color(0.58, 0.62, 0.67, 1.0))
	img.generate_mipmaps()
	_cached_high_tex = ImageTexture.create_from_image(img)
	return _cached_high_tex

static func get_fallback_ps2_texture() -> Texture2D:
	if _cached_ps2_tex != null:
		return _cached_ps2_tex
	var img: Image = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y: int in range(32):
		for x: int in range(32):
			var gx: int = (x / 8) % 2
			var gy: int = (y / 8) % 2
			if gx == gy:
				img.set_pixel(x, y, Color(0.68, 0.66, 0.60, 1.0))
			else:
				img.set_pixel(x, y, Color(0.45, 0.44, 0.40, 1.0))
	_cached_ps2_tex = ImageTexture.create_from_image(img)
	return _cached_ps2_tex

static func _try_load_tex(res_path: String) -> Texture2D:
	var abs_path: String = Persistence.resolve_path(res_path)
	if not FileAccess.file_exists(abs_path):
		return null
	if ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var img: Image = Image.new()
	if img.load(abs_path) == OK:
		return ImageTexture.create_from_image(img)
	return null

static func _list_with_exts(res_dir: String, exts: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = Persistence.resolve_path(res_dir)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir():
			var lower: String = fname.to_lower()
			for ext: String in exts:
				if lower.ends_with(ext):
					out.append(fname)
					break
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out
