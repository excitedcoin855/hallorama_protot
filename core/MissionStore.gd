class_name MissionStore
extends RefCounted

const MISSIONS_PATH: String = "res://state/missions.json"

const CONDITION_TYPES: Array[String] = [
	"on_dialogue",
	"on_kill",
	"on_hit",
	"on_enter",
	"reach_pos",
	"on_mission_state",
	"custom_event",
]

const DEFAULT_MISSIONS: Array[Dictionary] = [
	{
		"id": "msn_gate_intro",
		"title": "Meet the Gate Guard",
		"description": "Watch the opening camera sweep, then approach guard_01 and press E to talk.",
		"intro_cutscene": "cs_cinematic_intro.json",
		"outro_cutscene": "",
		"next_mission": "msn_spar_guard",
		"conditions": [
			{
				"type": "on_dialogue",
				"target": "dlg_guard_intro.json",
				"count": 1,
				"radius": 4.0,
				"label": "Talk to guard_01 (press E)",
			}
		],
		"on_complete_command": {},
	},
	{
		"id": "msn_spar_guard",
		"title": "Hold Your Ground",
		"description": "Hit guard_01 to trigger the ambush scene, or complete via the mission panel.",
		"intro_cutscene": "",
		"outro_cutscene": "cs_ambush.json",
		"next_mission": "",
		"conditions": [
			{
				"type": "on_hit",
				"target": "guard_01",
				"count": 1,
				"radius": 4.0,
				"label": "Land 1 hit on guard_01",
			}
		],
		"on_complete_command": {},
	},
]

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
	var raw: Variant = Persistence.read_json_safe(MISSIONS_PATH, {})
	var out: Array[Dictionary] = []
	if raw is Dictionary and (raw as Dictionary).has("missions") and (raw as Dictionary)["missions"] is Array:
		for item: Variant in ((raw as Dictionary)["missions"] as Array):
			if item is Dictionary:
				out.append(_normalize((item as Dictionary).duplicate(true)))
	if out.is_empty():
		for m: Dictionary in DEFAULT_MISSIONS:
			out.append(m.duplicate(true))
		save_all(out)
	return out

static func save_all(missions: Array[Dictionary]) -> bool:
	return Persistence.write_json_atomic(MISSIONS_PATH, {"missions": missions})

static func get_mission(mission_id: String) -> Dictionary:
	for m: Dictionary in load_all():
		if str(m.get("id", "")) == mission_id:
			return m.duplicate(true)
	return {}

static func upsert_mission(data: Dictionary) -> Dictionary:
	var msn: Dictionary = _normalize(data.duplicate(true))
	var list: Array[Dictionary] = load_all()
	var found: bool = false
	for i: int in range(list.size()):
		if str(list[i].get("id", "")) == str(msn["id"]):
			list[i] = msn
			found = true
			break
	if not found:
		list.append(msn)
	var ok: bool = save_all(list)
	return {"ok": ok, "mission": msn}

static func duplicate_mission(mission_id: String, new_title: String = "") -> Dictionary:
	var src: Dictionary = get_mission(mission_id)
	if src.is_empty():
		return {"ok": false, "error": "Mission not found"}
	var label: String = new_title.strip_edges()
	if label.is_empty():
		label = "%s Copy" % str(src.get("title", mission_id))
	var base_id: String = "msn_" + slugify(label)
	var nid: String = base_id
	var list: Array[Dictionary] = load_all()
	var idx: int = 2
	while _has_id(list, nid):
		nid = "%s_%d" % [base_id, idx]
		idx += 1
	src["id"] = nid
	src["title"] = label
	list.append(src)
	var ok: bool = save_all(list)
	return {"ok": ok, "mission": src}

static func delete_mission(mission_id: String) -> bool:
	var list: Array[Dictionary] = load_all()
	var kept: Array[Dictionary] = []
	var removed: bool = false
	for m: Dictionary in list:
		if str(m.get("id", "")) == mission_id:
			removed = true
		else:
			kept.append(m)
	if not removed:
		return false
	return save_all(kept)

static func map_cutscene(mission_id: String, slot: String, cutscene_file: String) -> bool:
	if slot != "intro_cutscene" and slot != "outro_cutscene":
		return false
	var msn: Dictionary = get_mission(mission_id)
	if msn.is_empty():
		return false
	msn[slot] = cutscene_file
	var res: Dictionary = upsert_mission(msn)
	return bool(res.get("ok", false))

static func list_cutscene_mappings(cutscene_file: String) -> Array[String]:
	var mapped: Array[String] = []
	var norm: String = cutscene_file.strip_edges()
	if norm.is_empty():
		return mapped
	for m: Dictionary in load_all():
		var mid: String = str(m.get("id", ""))
		if str(m.get("intro_cutscene", "")) == norm:
			mapped.append("%s (Intro)" % mid)
		if str(m.get("outro_cutscene", "")) == norm:
			mapped.append("%s (Outro)" % mid)
	return mapped

static func _normalize(raw: Dictionary) -> Dictionary:
	var title: String = str(raw.get("title", "New Mission")).strip_edges()
	if title.is_empty():
		title = "New Mission"
	var mid: String = str(raw.get("id", "")).strip_edges()
	if mid.is_empty():
		mid = "msn_" + slugify(title)
	var conds: Array = []
	var cond_raw: Variant = raw.get("conditions", [])
	if cond_raw is Array:
		for c_v: Variant in (cond_raw as Array):
			if c_v is Dictionary:
				var cd: Dictionary = c_v as Dictionary
				var ctype: String = str(cd.get("type", "on_hit"))
				var target: String = str(cd.get("target", ""))
				var cnt: int = maxi(int(cd.get("count", 1)), 1)
				var rad: float = maxf(float(cd.get("radius", 4.0)), 0.5)
				var lbl: String = str(cd.get("label", "")).strip_edges()
				if lbl.is_empty():
					lbl = "%s -> %s" % [ctype, target if not target.is_empty() else "any"]
				var norm_c: Dictionary = {
					"type": ctype,
					"target": target,
					"count": cnt,
					"radius": rad,
					"label": lbl,
				}
				if cd.has("pos"):
					norm_c["pos"] = cd["pos"]
				conds.append(norm_c)
	var on_cmd: Variant = raw.get("on_complete_command", {})
	return {
		"id": mid,
		"title": title,
		"description": str(raw.get("description", "")),
		"intro_cutscene": str(raw.get("intro_cutscene", "")),
		"outro_cutscene": str(raw.get("outro_cutscene", "")),
		"next_mission": str(raw.get("next_mission", "")),
		"conditions": conds,
		"on_complete_command": (on_cmd as Dictionary).duplicate(true) if on_cmd is Dictionary else {},
	}

static func _has_id(list: Array[Dictionary], mid: String) -> bool:
	for m: Dictionary in list:
		if str(m.get("id", "")) == mid:
			return true
	return false
