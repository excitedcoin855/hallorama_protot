class_name GameManager
extends RefCounted

const ACTIVE_GAME_PATH: String = "res://state/active_game.json"
const GAMES_ROOT_RES: String = "res://games"

const TEMPLATES: Array[String] = ["sandbox", "castle_rpg", "cyber_action", "blank"]

const CORE_CATEGORIES: Array[String] = [
	"models",
	"textures_high",
	"textures_ps2",
	"regions",
	"snapshots",
	"bridge",
	"exports",
]

static func sanitize_slug(raw: String) -> String:
	var lower: String = raw.strip_edges().to_lower().replace(" ", "_")
	var out: String = ""
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
	return out

static func get_games_root_abs() -> String:
	return Persistence.resolve_root_path(GAMES_ROOT_RES)

static func get_game_dir_abs(slug: String) -> String:
	return get_games_root_abs().path_join(sanitize_slug(slug))

static func get_active_game() -> String:
	var abs_p: String = Persistence.resolve_root_path(ACTIVE_GAME_PATH)
	var data: Variant = Persistence.read_json_safe_abs(abs_p, {})
	if data is Dictionary:
		return sanitize_slug(str((data as Dictionary).get("active_game", "")))
	return ""

static func set_active_game(slug: String) -> bool:
	var clean: String = sanitize_slug(slug)
	if clean.is_empty():
		# Empty slug returns to root default workspace
		Persistence.active_game_slug = ""
		return Persistence.write_json_atomic_abs(
			Persistence.resolve_root_path(ACTIVE_GAME_PATH),
			{"active_game": "", "updated_at": int(Time.get_unix_time_from_system())}
		)
	var gdir: String = get_game_dir_abs(clean)
	if not DirAccess.dir_exists_absolute(gdir):
		return false
	Persistence.active_game_slug = clean
	return Persistence.write_json_atomic_abs(
		Persistence.resolve_root_path(ACTIVE_GAME_PATH),
		{"active_game": clean, "updated_at": int(Time.get_unix_time_from_system())}
	)

static func list_games() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var root_abs: String = get_games_root_abs()
	DirAccess.make_dir_recursive_absolute(root_abs)
	var dir: DirAccess = DirAccess.open(root_abs)
	if dir == null:
		return out
	var slugs: Array[String] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if dir.current_is_dir() and not fname.begins_with("."):
			slugs.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	slugs.sort()

	for slug: String in slugs:
		var gdir: String = root_abs.path_join(slug)
		var cfg: Variant = Persistence.read_json_safe_abs(gdir.path_join("state/game_config.json"), {})
		var cfg_d: Dictionary = cfg as Dictionary if cfg is Dictionary else {}
		var reg: Variant = Persistence.read_json_safe_abs(gdir.path_join("state/region.json"), {"entities": []})
		var ent_count: int = 0
		if reg is Dictionary and (reg as Dictionary).get("entities", []) is Array:
			ent_count = ((reg as Dictionary).get("entities", []) as Array).size()
		out.append({
			"slug": slug,
			"title": str(cfg_d.get("game_title", slug)),
			"template": str(cfg_d.get("template", "sandbox")),
			"entity_count": ent_count,
			"abs_dir": gdir,
			"needs": cfg_d.get("needs", {}),
		})
	return out

static func create_game(raw_name: String, template: String = "sandbox", needs: Dictionary = {}) -> Dictionary:
	var slug: String = sanitize_slug(raw_name)
	if slug.is_empty():
		return {"ok": false, "error": "empty_game_name"}
	var gdir: String = get_game_dir_abs(slug)
	if DirAccess.dir_exists_absolute(gdir):
		return {"ok": false, "error": "game_already_exists", "slug": slug}

	var tpl: String = template if TEMPLATES.has(template) else "sandbox"
	var eff_needs: Dictionary = {
		"animations": bool(needs.get("animations", tpl != "blank")),
		"audio": bool(needs.get("audio", true)),
		"cutscenes": bool(needs.get("cutscenes", tpl == "castle_rpg" or tpl == "sandbox")),
		"dialogues": bool(needs.get("dialogues", tpl == "castle_rpg")),
		"prefabs": bool(needs.get("prefabs", true)),
		"workspaces": bool(needs.get("workspaces", true)),
		"ui": bool(needs.get("ui", true)),
	}

	# Build tailored category list for this individual game
	var cats: Array[String] = CORE_CATEGORIES.duplicate()
	if bool(eff_needs["animations"]):
		cats.append("animations")
	if bool(eff_needs["audio"]):
		cats.append("audio_sfx")
		cats.append("audio_music")
		cats.append("audio_dialogue")
	if bool(eff_needs["cutscenes"]):
		cats.append("cutscenes")
	if bool(eff_needs["dialogues"]):
		cats.append("dialogues")
	if bool(eff_needs["prefabs"]):
		cats.append("prefabs")
	if bool(eff_needs["workspaces"]):
		cats.append("workspaces")
	if bool(eff_needs["ui"]):
		cats.append("ui")

	for cat: String in cats:
		var rel: String = str(ProjectLayout.CATEGORY_DIRS[cat]).trim_prefix("res://")
		var abs_cat: String = gdir.path_join(rel)
		DirAccess.make_dir_recursive_absolute(abs_cat)
		if ProjectLayout.FOLDER_NOTES.has(cat):
			var note_f: FileAccess = FileAccess.open(abs_cat.path_join("README.txt"), FileAccess.WRITE)
			if note_f != null:
				note_f.store_string("[%s] %s\n" % [raw_name, str(ProjectLayout.FOLDER_NOTES[cat])])
				note_f.flush()
				note_f.close()

	# Seed template JSON data strictly inside games/<slug>/
	var seed_region: Dictionary = _build_template_region(tpl, slug)
	var seed_feel: Dictionary = _build_template_feel(tpl)
	var seed_gfx: Dictionary = {
		"preset": "ps2" if tpl == "cyber_action" else "high",
		"vertex_snap_res": 160.0,
		"color_depth": 32.0,
	}
	var seed_story: Dictionary = _build_template_story(tpl)
	var game_cfg: Dictionary = {
		"game_title": raw_name.strip_edges(),
		"slug": slug,
		"template": tpl,
		"needs": eff_needs,
		"created_at": int(Time.get_unix_time_from_system()),
		"start_region": str(seed_region.get("region_id", "main_01")),
		"start_story_node": "m_01",
		"default_graphics": str(seed_gfx["preset"]),
		"default_camera_mode": "third_person",
		"hide_editor_hud_on_play": false,
	}

	Persistence.write_json_atomic_abs(gdir.path_join("state/game_config.json"), game_cfg)
	Persistence.write_json_atomic_abs(gdir.path_join("state/region.json"), seed_region)
	Persistence.write_json_atomic_abs(gdir.path_join("state/regions/%s.json" % str(seed_region["region_id"])), seed_region)
	Persistence.write_json_atomic_abs(gdir.path_join("state/feel.json"), seed_feel)
	Persistence.write_json_atomic_abs(gdir.path_join("state/graphics.json"), seed_gfx)
	Persistence.write_json_atomic_abs(gdir.path_join("state/triggers.json"), {"triggers": []})
	Persistence.write_json_atomic_abs(gdir.path_join("state/story_graph.json"), seed_story)
	Persistence.write_json_atomic_abs(gdir.path_join("bridge/command_in.json"), [])
	Persistence.write_json_atomic_abs(gdir.path_join("bridge/state_out.json"), {})
	Persistence.write_json_atomic_abs(gdir.path_join("bridge/collab_report.json"), {})

	if bool(eff_needs["cutscenes"]):
		var cs_intro: Dictionary = {
			"cutscene_id": "cs_intro",
			"duration": 4.0,
			"tracks": [
				{"type": "camera", "t_start": 0.0, "t_end": 4.0, "pos": [4.0, 4.0, 10.0], "look_at": [0.0, 1.0, 0.0], "fov": 55.0}
			],
		}
		Persistence.write_json_atomic_abs(gdir.path_join("cutscenes/cs_intro.json"), cs_intro)

	return {
		"ok": true,
		"slug": slug,
		"title": raw_name.strip_edges(),
		"template": tpl,
		"folders_created": cats.size(),
		"abs_dir": gdir,
	}

static func delete_game(slug: String) -> bool:
	var clean: String = sanitize_slug(slug)
	if clean.is_empty():
		return false
	var gdir: String = get_game_dir_abs(clean)
	if not DirAccess.dir_exists_absolute(gdir):
		return false
	if get_active_game() == clean:
		set_active_game("")
	return _remove_dir_recursive(gdir)

static func duplicate_game(src_slug: String, new_name: String) -> Dictionary:
	var src_clean: String = sanitize_slug(src_slug)
	var dst_clean: String = sanitize_slug(new_name)
	if src_clean.is_empty() or dst_clean.is_empty():
		return {"ok": false, "error": "invalid_slug"}
	var src_dir: String = get_game_dir_abs(src_clean)
	var dst_dir: String = get_game_dir_abs(dst_clean)
	if not DirAccess.dir_exists_absolute(src_dir):
		return {"ok": false, "error": "source_not_found"}
	if DirAccess.dir_exists_absolute(dst_dir):
		return {"ok": false, "error": "target_exists"}
	_copy_dir_recursive(src_dir, dst_dir)
	var cfg_path: String = dst_dir.path_join("state/game_config.json")
	var cfg: Variant = Persistence.read_json_safe_abs(cfg_path, {})
	if cfg is Dictionary:
		var d: Dictionary = cfg as Dictionary
		d["game_title"] = new_name.strip_edges()
		d["slug"] = dst_clean
		Persistence.write_json_atomic_abs(cfg_path, d)
	return {"ok": true, "slug": dst_clean, "abs_dir": dst_dir}

static func _copy_dir_recursive(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	var dir: DirAccess = DirAccess.open(src)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var s_full: String = src.path_join(fname)
			var d_full: String = dst.path_join(fname)
			if dir.current_is_dir():
				_copy_dir_recursive(s_full, d_full)
			else:
				DirAccess.copy_absolute(s_full, d_full)
		fname = dir.get_next()
	dir.list_dir_end()

static func _remove_dir_recursive(path: String) -> bool:
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return false
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = path.path_join(fname)
			if dir.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = dir.get_next()
	dir.list_dir_end()
	return DirAccess.remove_absolute(path) == OK

static func _build_template_region(tpl: String, slug: String) -> Dictionary:
	match tpl:
		"castle_rpg":
			var d: Dictionary = Persistence.read_json_safe_abs(Persistence.resolve_root_path("res://state/regions/castle_keep.json"), {})
			if d is Dictionary and not (d as Dictionary).is_empty():
				return d as Dictionary
		"cyber_action":
			var d2: Dictionary = Persistence.read_json_safe_abs(Persistence.resolve_root_path("res://state/regions/cyber_alley.json"), {})
			if d2 is Dictionary and not (d2 as Dictionary).is_empty():
				return d2 as Dictionary
		"blank":
			return {"region_id": "%s_start" % slug, "entities": []}
	var d3: Dictionary = Persistence.read_json_safe_abs(Persistence.resolve_root_path("res://state/regions/sandbox_01.json"), {"region_id": "sandbox_01", "entities": []})
	return d3 as Dictionary if d3 is Dictionary else {"region_id": "sandbox_01", "entities": []}

static func _build_template_feel(tpl: String) -> Dictionary:
	match tpl:
		"cyber_action":
			return {"hitstop_ms": 40.0, "knockback": 24.0, "ragdoll_blend": 0.0, "turn_inertia": 14.0, "fluid_drag": 1.2}
		"castle_rpg":
			return {"hitstop_ms": 75.0, "knockback": 16.0, "ragdoll_blend": 0.0, "turn_inertia": 7.0, "fluid_drag": 1.6}
	return StateRegistry.DEFAULT_FEEL.duplicate(true)

static func _build_template_story(tpl: String) -> Dictionary:
	if tpl == "blank":
		return {"nodes": [{"id": "m_01", "type": "mission", "title": "Opening", "pos": [100, 120], "next": []}]}
	return {
		"nodes": [
			{"id": "m_01", "type": "mission", "title": "Start Mission", "pos": [80, 120], "next": ["cs_01"]},
			{"id": "cs_01", "type": "cutscene", "title": "Intro Scene", "file": "cs_intro.json", "pos": [420, 120], "next": ["m_01"]},
		]
	}
