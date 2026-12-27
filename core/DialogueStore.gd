class_name DialogueStore
extends RefCounted

const DIALOGUES_DIR: String = "res://dialogues"

static func list_dialogues() -> Array[String]:
	var out: Array[String] = []
	var abs_dir: String = Persistence.resolve_path(DIALOGUES_DIR)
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

static func load_dialogue(file_or_id: String) -> Dictionary:
	var fname: String = file_or_id if file_or_id.ends_with(".json") else file_or_id + ".json"
	var data: Variant = Persistence.read_json_safe("%s/%s" % [DIALOGUES_DIR, fname], {})
	if data is Dictionary:
		return data as Dictionary
	return {}

static func save_dialogue(file_or_id: String, data: Dictionary) -> bool:
	var fname: String = file_or_id if file_or_id.ends_with(".json") else file_or_id + ".json"
	return Persistence.write_json_atomic("%s/%s" % [DIALOGUES_DIR, fname], data)
