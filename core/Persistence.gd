class_name Persistence
extends RefCounted

const REGION_PATH: String = "res://state/region.json"
const FEEL_PATH: String = "res://state/feel.json"
const GRAPHICS_PATH: String = "res://state/graphics.json"
const TRIGGERS_PATH: String = "res://state/triggers.json"
const STORY_GRAPH_PATH: String = "res://state/story_graph.json"
const CUTSCENES_DIR: String = "res://cutscenes"
const REGIONS_DIR: String = "res://state/regions"
const SNAPSHOTS_DIR: String = "res://state/snapshots"
const STATE_OUT_PATH: String = "res://bridge/state_out.json"
const SCOPED_PREFIXES: Array[String] = [
	"res://state/",
	"res://assets/",
	"res://cutscenes/",
	"res://dialogues/",
	"res://bridge/",
	"res://exports/",
]

static var active_game_slug: String = ""

static func get_base_dir() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir()
	return ProjectSettings.globalize_path("res://").trim_suffix("/")

static func resolve_root_path(res_path: String) -> String:
	if OS.has_feature("template") and res_path.begins_with("res://"):
		return get_base_dir().path_join(res_path.trim_prefix("res://"))
	return ProjectSettings.globalize_path(res_path)

static func resolve_path(res_path: String) -> String:
	var norm: String = res_path
	if not active_game_slug.is_empty() and norm.begins_with("res://"):
		# Keep global active_game pointer and engine icon at project root
		if norm != "res://state/active_game.json" and norm != "res://assets/icon.svg":
			for prefix: String in SCOPED_PREFIXES:
				var bare_prefix: String = prefix.trim_suffix("/")
				if norm.begins_with(prefix) or norm == bare_prefix:
					var rel: String = norm.trim_prefix("res://")
					return get_base_dir().path_join("games").path_join(active_game_slug).path_join(rel)
	return resolve_root_path(res_path)

static func write_json_atomic(res_path: String, data: Variant) -> bool:
	return write_json_atomic_abs(resolve_path(res_path), data)

static func write_json_atomic_abs(abs_path: String, data: Variant) -> bool:
	var parent_dir: String = abs_path.get_base_dir()
	var mk_err: int = DirAccess.make_dir_recursive_absolute(parent_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		push_warning("Persistence: could not create directory %s (err=%d)" % [parent_dir, mk_err])
		return false

	var tmp_path: String = abs_path + ".tmp"
	var text: String = JSON.stringify(data, "\t", false)
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("Persistence: failed to open temp file %s" % tmp_path)
		return false
	file.store_string(text)
	file.flush()
	file.close()

	var ren_err: int = DirAccess.rename_absolute(tmp_path, abs_path)
	if ren_err != OK:
		push_warning("Persistence: atomic rename failed %s -> %s (err=%d)" % [tmp_path, abs_path, ren_err])
		return false
	return true

static func read_json_safe(res_path: String, fallback: Variant = null) -> Variant:
	return read_json_safe_abs(resolve_path(res_path), fallback)

static func read_json_safe_abs(abs_path: String, fallback: Variant = null) -> Variant:
	if not FileAccess.file_exists(abs_path):
		return fallback
	var file: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if file == null:
		return fallback
	var raw: String = file.get_as_text()
	file.close()
	if raw.strip_edges().is_empty():
		return fallback
	var parser: JSON = JSON.new()
	var err: int = parser.parse(raw)
	if err != OK:
		push_warning("Persistence: invalid JSON in %s (line %d: %s)" % [abs_path, parser.get_error_line(), parser.get_error_message()])
		return fallback
	return parser.data

static func save_region_snapshot(path: String = REGION_PATH, backup: bool = true) -> bool:
	var data: Dictionary = StateRegistry.to_region_dict()
	var ok: bool = write_json_atomic(path, data)
	if ok and backup:
		var stamp: String = str(int(Time.get_unix_time_from_system()))
		write_json_atomic("%s/region_%s.json" % [SNAPSHOTS_DIR, stamp], data)
	return ok

static func load_region_snapshot(path: String = REGION_PATH) -> Dictionary:
	var data: Variant = read_json_safe(path, {"region_id": "sandbox_01", "entities": []})
	if data is Dictionary:
		return data as Dictionary
	return {"region_id": "sandbox_01", "entities": []}

static func list_regions() -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = resolve_path(REGIONS_DIR)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".json"):
			out.append(fname.trim_suffix(".json"))
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out

static func load_region_by_id(region_id: String) -> Dictionary:
	var fname: String = region_id if region_id.ends_with(".json") else region_id + ".json"
	var path: String = "%s/%s" % [REGIONS_DIR, fname]
	var data: Variant = read_json_safe(path, {})
	if data is Dictionary:
		return data as Dictionary
	return {}

static func save_feel() -> bool:
	return write_json_atomic(FEEL_PATH, StateRegistry.feel)

static func load_feel() -> Dictionary:
	var data: Variant = read_json_safe(FEEL_PATH, StateRegistry.DEFAULT_FEEL)
	if data is Dictionary:
		return data as Dictionary
	return StateRegistry.DEFAULT_FEEL.duplicate(true)

static func save_graphics() -> bool:
	return write_json_atomic(GRAPHICS_PATH, StateRegistry.graphics)

static func load_graphics() -> Dictionary:
	var data: Variant = read_json_safe(GRAPHICS_PATH, StateRegistry.DEFAULT_GRAPHICS)
	if data is Dictionary:
		return data as Dictionary
	return StateRegistry.DEFAULT_GRAPHICS.duplicate(true)

static func save_triggers() -> bool:
	return write_json_atomic(TRIGGERS_PATH, {"triggers": StateRegistry.triggers})

static func load_triggers() -> Array[Dictionary]:
	var data: Variant = read_json_safe(TRIGGERS_PATH, {"triggers": []})
	var out: Array[Dictionary] = []
	if data is Dictionary:
		var arr: Variant = (data as Dictionary).get("triggers", [])
		if arr is Array:
			for item: Variant in (arr as Array):
				if item is Dictionary:
					out.append((item as Dictionary).duplicate(true))
	return out

static func save_story_graph() -> bool:
	return write_json_atomic(STORY_GRAPH_PATH, StateRegistry.story_graph)

static func load_story_graph() -> Dictionary:
	var data: Variant = read_json_safe(STORY_GRAPH_PATH, {"nodes": []})
	if data is Dictionary:
		return data as Dictionary
	return {"nodes": []}

static func list_cutscenes() -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = resolve_path(CUTSCENES_DIR)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".json"):
			out.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out

static func load_cutscene(file_or_id: String) -> Dictionary:
	var fname: String = file_or_id if file_or_id.ends_with(".json") else file_or_id + ".json"
	var path: String = "%s/%s" % [CUTSCENES_DIR, fname]
	var data: Variant = read_json_safe(path, {})
	if data is Dictionary:
		return data as Dictionary
	return {}

static func save_cutscene(file_or_id: String, data: Dictionary) -> bool:
	var fname: String = file_or_id if file_or_id.ends_with(".json") else file_or_id + ".json"
	var path: String = "%s/%s" % [CUTSCENES_DIR, fname]
	return write_json_atomic(path, data)
