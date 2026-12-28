class_name AnimationStore
extends RefCounted

const ANIMATIONS_PATH: String = "res://state/animations.json"

const BASE_MOTIONS: Array[String] = [
	"bob",
	"bounce",
	"spin",
	"float",
	"swing",
	"shake",
	"pulse",
	"tilt",
	"sway",
	"hop",
]

const AXES: Array[String] = ["y", "x", "z"]

const DEFAULT_CLIPS: Array[Dictionary] = [
	{"id": "idle_procedural", "name": "Idle Breathe", "source": "procedural", "base_motion": "bob", "speed": 1.6, "amplitude": 0.06, "duration": 2.0, "axis": "y", "loop": true},
	{"id": "patrol_bob", "name": "Patrol March", "source": "procedural", "base_motion": "bob", "speed": 4.2, "amplitude": 0.14, "duration": 1.2, "axis": "y", "loop": true},
	{"id": "attack_swing", "name": "Attack Swing", "source": "procedural", "base_motion": "swing", "speed": 7.5, "amplitude": 0.45, "duration": 0.65, "axis": "x", "loop": false},
	{"id": "bounce_happy", "name": "Bounce Happy", "source": "procedural", "base_motion": "bounce", "speed": 5.2, "amplitude": 0.35, "duration": 1.1, "axis": "y", "loop": true},
	{"id": "spin_360", "name": "Spin 360", "source": "procedural", "base_motion": "spin", "speed": 2.4, "amplitude": 1.0, "duration": 2.5, "axis": "y", "loop": true},
	{"id": "float_hover", "name": "Float Hover", "source": "procedural", "base_motion": "float", "speed": 1.8, "amplitude": 0.28, "duration": 3.0, "axis": "y", "loop": true},
	{"id": "shake_alert", "name": "Shake Alert", "source": "procedural", "base_motion": "shake", "speed": 18.0, "amplitude": 0.16, "duration": 0.8, "axis": "x", "loop": false},
	{"id": "wave_pulse", "name": "Wave Pulse", "source": "procedural", "base_motion": "pulse", "speed": 3.2, "amplitude": 0.18, "duration": 1.8, "axis": "y", "loop": true},
	{"id": "tilt_salute", "name": "Tilt Salute", "source": "procedural", "base_motion": "tilt", "speed": 3.0, "amplitude": 0.3, "duration": 1.2, "axis": "z", "loop": false},
	{"id": "victory_jump", "name": "Victory Jump", "source": "procedural", "base_motion": "hop", "speed": 4.8, "amplitude": 0.85, "duration": 0.9, "axis": "y", "loop": false},
]

const SLOT_KEYS: Array[String] = ["idle", "move", "attack", "hit", "talk", "victory"]

static func slugify(raw: String) -> String:
	var s: String = raw.strip_edges().to_lower()
	var out: String = ""
	var prev_us: bool = false
	for i: int in range(s.length()):
		var ch: String = s[i]
		var code: int = ch.unicode_at(0)
		var is_alnum: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		if is_alnum:
			out += ch
			prev_us = false
		elif not prev_us and not out.is_empty():
			out += "_"
			prev_us = true
	return out.trim_suffix("_")

static func load_all() -> Array[Dictionary]:
	var raw: Variant = Persistence.read_json_safe(ANIMATIONS_PATH, {})
	var out: Array[Dictionary] = []
	if raw is Dictionary and (raw as Dictionary).has("clips") and (raw as Dictionary)["clips"] is Array:
		for item: Variant in ((raw as Dictionary)["clips"] as Array):
			if item is Dictionary:
				out.append(_normalize((item as Dictionary).duplicate(true)))
	if out.is_empty():
		for d: Dictionary in DEFAULT_CLIPS:
			out.append(d.duplicate(true))
		save_all(out)
	return out

static func save_all(clips: Array[Dictionary]) -> bool:
	return Persistence.write_json_atomic(ANIMATIONS_PATH, {"clips": clips})

static func get_clip(clip_id: String) -> Dictionary:
	for c: Dictionary in load_all():
		if str(c.get("id", "")) == clip_id:
			return c.duplicate(true)
	return {}

static func upsert_clip(data: Dictionary) -> Dictionary:
	var clip: Dictionary = _normalize(data.duplicate(true))
	var list: Array[Dictionary] = load_all()
	var found: bool = false
	for i: int in range(list.size()):
		if str(list[i].get("id", "")) == str(clip["id"]):
			list[i] = clip
			found = true
			break
	if not found:
		list.append(clip)
	var ok: bool = save_all(list)
	return {"ok": ok, "clip": clip}

static func duplicate_clip(clip_id: String, new_name: String = "") -> Dictionary:
	var src: Dictionary = get_clip(clip_id)
	if src.is_empty():
		return {"ok": false, "error": "Clip not found"}
	var label: String = new_name.strip_edges()
	if label.is_empty():
		label = "%s Copy" % str(src.get("name", clip_id))
	var base_id: String = "anim_" + slugify(label)
	var nid: String = base_id
	var list: Array[Dictionary] = load_all()
	var idx: int = 2
	while _has_id(list, nid):
		nid = "%s_%d" % [base_id, idx]
		idx += 1
	src["id"] = nid
	src["name"] = label
	list.append(src)
	var ok: bool = save_all(list)
	return {"ok": ok, "clip": src}

static func delete_clip(clip_id: String) -> bool:
	var list: Array[Dictionary] = load_all()
	var kept: Array[Dictionary] = []
	var removed: bool = false
	for c: Dictionary in list:
		if str(c.get("id", "")) == clip_id:
			removed = true
		else:
			kept.append(c)
	if not removed:
		return false
	return save_all(kept)

static func list_all_available_clip_ids(extra_clips: Array[String] = []) -> Array[String]:
	var out: Array[String] = []
	for imp: String in AssetScanner.scan_imported_animations():
		if not out.has(imp):
			out.append(imp)
	for c: Dictionary in load_all():
		var cid: String = str(c.get("id", ""))
		if not cid.is_empty() and not out.has(cid):
			out.append(cid)
	for b: String in AssetScanner.BUILTIN_ANIMATIONS:
		if not out.has(b):
			out.append(b)
	for ex: String in extra_clips:
		if not ex.is_empty() and not out.has(ex):
			out.append(ex)
	return out

static func default_entity_set() -> Dictionary:
	return {
		"idle": "idle_procedural",
		"move": "patrol_bob",
		"attack": "attack_swing",
		"hit": "shake_alert",
		"talk": "tilt_salute",
		"victory": "victory_jump",
		"custom": [],
	}

static func _normalize(raw: Dictionary) -> Dictionary:
	var nm: String = str(raw.get("name", "Custom Anim")).strip_edges()
	if nm.is_empty():
		nm = "Custom Anim"
	var cid: String = str(raw.get("id", "")).strip_edges()
	if cid.is_empty():
		cid = "anim_" + slugify(nm)
	var motion: String = str(raw.get("base_motion", "bob"))
	if not BASE_MOTIONS.has(motion):
		motion = "bob"
	var axis: String = str(raw.get("axis", "y"))
	if not AXES.has(axis):
		axis = "y"
	return {
		"id": cid,
		"name": nm,
		"source": str(raw.get("source", "procedural")),
		"file": str(raw.get("file", "")),
		"base_motion": motion,
		"speed": clampf(float(raw.get("speed", 2.0)), 0.2, 30.0),
		"amplitude": clampf(float(raw.get("amplitude", 0.25)), 0.02, 4.0),
		"duration": clampf(float(raw.get("duration", 1.5)), 0.2, 20.0),
		"axis": axis,
		"loop": bool(raw.get("loop", true)),
	}

static func _has_id(list: Array[Dictionary], cid: String) -> bool:
	for c: Dictionary in list:
		if str(c.get("id", "")) == cid:
			return true
	return false
