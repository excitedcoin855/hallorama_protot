class_name ProjectLayout
extends RefCounted

const GAME_CONFIG_PATH: String = "res://state/game_config.json"

const DEFAULT_GAME_CONFIG: Dictionary = {
	"game_title": "Hallorama Protot",
	"start_region": "sandbox_01",
	"start_story_node": "m_01",
	"default_graphics": "high",
	"default_camera_mode": "third_person",
	"hide_editor_hud_on_play": false,
}

const CATEGORY_DIRS: Dictionary = {
	"models": "res://assets/models",
	"animations": "res://assets/animations",
	"textures_high": "res://assets/textures/high",
	"textures_ps2": "res://assets/textures/ps2",
	"lighting": "res://assets/lighting",
	"audio_sfx": "res://assets/audio/sfx",
	"audio_music": "res://assets/audio/music",
	"audio_dialogue": "res://assets/audio/dialogue",
	"ui": "res://assets/ui",
	"regions": "res://state/regions",
	"workspaces": "res://state/workspaces",
	"snapshots": "res://state/snapshots",
	"prefabs": "res://state/prefabs",
	"cutscenes": "res://cutscenes",
	"dialogues": "res://dialogues",
	"bridge": "res://bridge",
	"exports": "res://exports",
}

const FOLDER_NOTES: Dictionary = {
	"models": "Drop 3D models (.glb, .gltf) here. Buildings/worlds auto-generate trimesh collision. Optional collider_model supported for AI worlds (e.g. Marble).",
	"animations": "Drop animation clips (.glb, .gltf, .anim, .tres, .res) here for F3 Cinema.",
	"textures_high": "Drop PBR textures (.png, .jpg, .webp). Auto-pairs _albedo/_diff/_col, _normal/_nrm/_nor_gl, and _roughness/_rough/_orm.",
	"textures_ps2": "Drop low-res nearest-neighbor PS2 textures (.png, .jpg, .webp) here.",
	"lighting": "Drop HDRI or equirectangular sky panoramas (.hdr, .exr, .png, .jpg) from Poly Haven / Skybox AI here. Select live in F4.",
	"audio_sfx": "Drop sound effects (.ogg, .wav, .mp3) here.",
	"audio_music": "Drop background music tracks (.ogg, .wav, .mp3) here.",
	"audio_dialogue": "Drop voice / dialogue clips (.ogg, .wav, .mp3) here.",
	"ui": "Drop HUD icons, portraits, and title art (.png, .jpg, .webp, .svg) here.",
	"regions": "Playable region/biome JSON files. Switchable in F1.",
	"workspaces": "Separate teammate / AI JSON work layers. Managed in F7.",
	"snapshots": "Automatic pre-merge and F5 backup snapshots.",
	"prefabs": "Reusable entity/prop blueprint JSON files saved from F1.",
	"cutscenes": "Plain-text cutscene JSON timelines. Hot-reloaded by F3 CinemaRunner.",
	"dialogues": "Branching dialogue JSON files.",
	"bridge": "External LLM / tool bridge (command_in.json, state_out.json, collab_report.json).",
	"exports": "Packaged standalone game builds or shareable bundles.",
}

static func ensure_structure(write_notes: bool = true) -> Dictionary:
	var created: Array[String] = []
	var verified: int = 0
	for cat_v: Variant in CATEGORY_DIRS.keys():
		var cat: String = str(cat_v)
		var res_dir: String = str(CATEGORY_DIRS[cat])
		var abs_dir: String = Persistence.resolve_path(res_dir)
		var existed: bool = DirAccess.dir_exists_absolute(abs_dir)
		var err: int = DirAccess.make_dir_recursive_absolute(abs_dir)
		if err == OK or err == ERR_ALREADY_EXISTS:
			verified += 1
			if not existed:
				created.append(res_dir)
			if write_notes and FOLDER_NOTES.has(cat):
				var note_path: String = abs_dir.path_join("README.txt")
				if not FileAccess.file_exists(note_path):
					var f: FileAccess = FileAccess.open(note_path, FileAccess.WRITE)
					if f != null:
						f.store_string(str(FOLDER_NOTES[cat]) + "\n")
						f.flush()
						f.close()
	return {
		"ok": verified == CATEGORY_DIRS.size(),
		"verified_count": verified,
		"created": created,
	}

static func get_category_keys() -> Array[String]:
	var out: Array[String] = []
	for k: Variant in CATEGORY_DIRS.keys():
		out.append(str(k))
	out.sort()
	return out

static func classify_file(path: String) -> String:
	var fname: String = path.get_file().to_lower()
	var ext: String = fname.get_extension()
	match ext:
		"glb", "gltf":
			if fname.contains("anim") or fname.contains("walk") or fname.contains("idle") or fname.contains("run") or fname.contains("attack"):
				return "animations"
			return "models"
		"anim", "tres", "res":
			return "animations"
		"hdr", "exr":
			return "lighting"
		"png", "jpg", "jpeg", "webp":
			if fname.contains("hdri") or fname.contains("skybox") or fname.contains("panorama") or fname.contains("equirect"):
				return "lighting"
			if fname.contains("ps2") or fname.contains("lowres") or fname.contains("retro"):
				return "textures_ps2"
			if fname.contains("icon") or fname.contains("ui_") or fname.contains("portrait") or fname.contains("hud"):
				return "ui"
			return "textures_high"
		"svg":
			return "ui"
		"ogg", "wav", "mp3":
			if fname.contains("music") or fname.contains("bgm") or fname.contains("theme"):
				return "audio_music"
			if fname.contains("voice") or fname.contains("dlg") or fname.contains("dialogue"):
				return "audio_dialogue"
			return "audio_sfx"
		"json":
			if fname.begins_with("cs_") or fname.contains("cutscene"):
				return "cutscenes"
			if fname.begins_with("dlg_") or fname.contains("dialogue"):
				return "dialogues"
			if fname.begins_with("prefab_"):
				return "prefabs"
			if fname.begins_with("ws_") or fname.contains("workspace"):
				return "workspaces"
			if fname.contains("region") or fname.contains("map"):
				return "regions"
	return ""

static func sanitize_filename(raw_name: String) -> String:
	var base: String = raw_name.get_basename().strip_edges().to_lower().replace(" ", "_")
	var ext: String = raw_name.get_extension().to_lower()
	var clean_base: String = ""
	for i: int in range(base.length()):
		var ch: String = base.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			clean_base += ch
	if clean_base.is_empty():
		clean_base = "asset"
	if ext.is_empty():
		return clean_base
	return "%s.%s" % [clean_base, ext]

static func import_file(src_abs_path: String, category_override: String = "auto") -> Dictionary:
	if not FileAccess.file_exists(src_abs_path):
		return {"ok": false, "error": "file_not_found", "src": src_abs_path}
	var cat: String = category_override
	if cat.is_empty() or cat == "auto":
		cat = classify_file(src_abs_path)
	if cat.is_empty() or not CATEGORY_DIRS.has(cat):
		return {"ok": false, "error": "unsupported_file_type", "src": src_abs_path}

	var dest_res_dir: String = str(CATEGORY_DIRS[cat])
	var dest_abs_dir: String = Persistence.resolve_path(dest_res_dir)
	DirAccess.make_dir_recursive_absolute(dest_abs_dir)

	var clean_name: String = sanitize_filename(src_abs_path.get_file())
	var dest_abs_path: String = dest_abs_dir.path_join(clean_name)
	var counter: int = 2
	while FileAccess.file_exists(dest_abs_path):
		var stem: String = clean_name.get_basename()
		var ext: String = clean_name.get_extension()
		var candidate: String = "%s_%d.%s" % [stem, counter, ext] if not ext.is_empty() else "%s_%d" % [stem, counter]
		dest_abs_path = dest_abs_dir.path_join(candidate)
		counter += 1

	var final_name: String = dest_abs_path.get_file()
	var err: int = DirAccess.copy_absolute(src_abs_path, dest_abs_path)
	if err != OK:
		return {"ok": false, "error": "copy_failed_%d" % err, "src": src_abs_path}

	return {
		"ok": true,
		"category": cat,
		"filename": final_name,
		"dest_res_path": "%s/%s" % [dest_res_dir, final_name],
		"dest_abs_path": dest_abs_path,
	}

static func import_folder_recursive(src_dir_abs: String, category_override: String = "auto") -> Dictionary:
	var imported: Array[Dictionary] = []
	var skipped: Array[String] = []
	_walk_and_import(src_dir_abs, category_override, imported, skipped)
	return {
		"ok": true,
		"imported_count": imported.size(),
		"skipped_count": skipped.size(),
		"imported": imported,
		"skipped": skipped,
	}

static func _walk_and_import(dir_abs: String, category_override: String, imported: Array[Dictionary], skipped: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_abs)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not fname.begins_with("."):
			var full: String = dir_abs.path_join(fname)
			if dir.current_is_dir():
				_walk_and_import(full, category_override, imported, skipped)
			else:
				var res: Dictionary = import_file(full, category_override)
				if bool(res.get("ok", false)):
					imported.append(res)
				else:
					skipped.append(full)
		fname = dir.get_next()
	dir.list_dir_end()

static func list_category_files(category: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var targets: Array[String] = []
	if category == "all" or category.is_empty():
		targets = get_category_keys()
	elif CATEGORY_DIRS.has(category):
		targets = [category]
	for cat: String in targets:
		var res_dir: String = str(CATEGORY_DIRS[cat])
		var abs_dir: String = Persistence.resolve_path(res_dir)
		var dir: DirAccess = DirAccess.open(abs_dir)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and not fname.begins_with(".") and fname != "README.txt":
				var full: String = abs_dir.path_join(fname)
				var size_b: int = 0
				var f: FileAccess = FileAccess.open(full, FileAccess.READ)
				if f != null:
					size_b = f.get_length()
					f.close()
				out.append({
					"name": fname,
					"category": cat,
					"res_path": "%s/%s" % [res_dir, fname],
					"abs_path": full,
					"size_bytes": size_b,
				})
			fname = dir.get_next()
		dir.list_dir_end()
	return out

static func save_prefab(prefab_name: String, entity_data: Dictionary) -> Dictionary:
	var clean: String = sanitize_filename(prefab_name).get_basename()
	if clean.is_empty():
		return {"ok": false, "error": "empty_prefab_name"}
	var path: String = "%s/%s.json" % [str(CATEGORY_DIRS["prefabs"]), clean]
	var data: Dictionary = entity_data.duplicate(true)
	data.erase("id")
	var ok: bool = Persistence.write_json_atomic(path, data)
	return {"ok": ok, "name": clean, "path": path}

static func load_prefab(prefab_name: String) -> Dictionary:
	var clean: String = sanitize_filename(prefab_name).get_basename()
	var path: String = "%s/%s.json" % [str(CATEGORY_DIRS["prefabs"]), clean]
	var data: Variant = Persistence.read_json_safe(path, {})
	if data is Dictionary:
		return data as Dictionary
	return {}

static func list_prefabs() -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in list_category_files("prefabs"):
		var n: String = str(item.get("name", ""))
		if n.ends_with(".json"):
			out.append(n.trim_suffix(".json"))
	out.sort()
	return out

static func load_game_config() -> Dictionary:
	var raw: Variant = Persistence.read_json_safe(GAME_CONFIG_PATH, DEFAULT_GAME_CONFIG)
	var cfg: Dictionary = DEFAULT_GAME_CONFIG.duplicate(true)
	if raw is Dictionary:
		for k: Variant in (raw as Dictionary).keys():
			cfg[k] = (raw as Dictionary)[k]
	return cfg

static func save_game_config(cfg: Dictionary) -> bool:
	return Persistence.write_json_atomic(GAME_CONFIG_PATH, cfg)
