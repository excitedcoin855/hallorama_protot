class_name CinemaRunner
extends Node3D

signal playback_updated(current_time: float, duration: float, playing: bool)
signal cutscene_reloaded(cutscene_id: String)
signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String)

var playing: bool = false
var current_time: float = 0.0
var duration: float = 5.0
var active_cutscene_id: String = ""
var active_data: Dictionary = {}
var show_ghost_paths: bool = false

var _camera_rig: CameraRig = null
var _world_manager: WorldManager = null
var _player_ref: PlayerController = null
var _fired_events: Dictionary = {}
var _watch_timer: float = 0.0
var _cutscene_mtimes: Dictionary = {}
var _ghost_mesh_inst: MeshInstance3D = null
var _ghost_mesh: ImmediateMesh = null
var _ghost_mat: StandardMaterial3D = null
var _audio_player: AudioStreamPlayer = null

func setup(camera_rig: CameraRig, world_manager: WorldManager, player_ref: PlayerController) -> void:
	_camera_rig = camera_rig
	_world_manager = world_manager
	_player_ref = player_ref

	_ghost_mesh = ImmediateMesh.new()
	_ghost_mesh_inst = MeshInstance3D.new()
	_ghost_mesh_inst.mesh = _ghost_mesh
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.vertex_color_use_as_albedo = true
	_ghost_mesh_inst.material_override = _ghost_mat
	add_child(_ghost_mesh_inst)

	_audio_player = AudioStreamPlayer.new()
	_audio_player.name = "CinemaAudio"
	add_child(_audio_player)

	CommandBus.cutscene_requested.connect(play_cutscene)
	_scan_mtimes()

func _process(delta: float) -> void:
	_watch_timer += delta
	if _watch_timer >= 0.5:
		_watch_timer = 0.0
		_check_hot_reload()

	if show_ghost_paths:
		_draw_ghost_paths()

	if not playing:
		return

	current_time += delta
	_evaluate_at_time(current_time, true)
	playback_updated.emit(current_time, duration, playing)

	if current_time >= duration:
		var finished_id: String = active_cutscene_id
		stop_cutscene()
		cutscene_finished.emit(finished_id)

func load_cutscene(file_or_id: String) -> bool:
	var data: Dictionary = Persistence.load_cutscene(file_or_id)
	if data.is_empty():
		return false
	active_data = data
	active_cutscene_id = str(data.get("cutscene_id", file_or_id.trim_suffix(".json")))
	duration = maxf(float(data.get("duration", 5.0)), 0.1)
	current_time = 0.0
	_fired_events.clear()
	return true

func play_cutscene(file_or_id: String) -> void:
	if not load_cutscene(file_or_id):
		push_warning("CinemaRunner: cutscene '%s' not found or empty" % file_or_id)
		return
	playing = true
	current_time = 0.0
	_fired_events.clear()
	if _player_ref != null:
		_player_ref.set_frozen(true)
	if _world_manager != null:
		_world_manager.set_all_npcs_frozen(true)
	cutscene_started.emit(active_cutscene_id)
	_evaluate_at_time(0.0, true)
	playback_updated.emit(current_time, duration, playing)

func stop_cutscene() -> void:
	playing = false
	if _camera_rig != null:
		_camera_rig.set_cinema_override(false)
		_camera_rig.set_free_camera(false)
	if _player_ref != null:
		_player_ref.set_frozen(false)
	if _world_manager != null:
		_world_manager.set_all_npcs_frozen(false)
	if _audio_player != null and _audio_player.playing:
		_audio_player.stop()
	playback_updated.emit(current_time, duration, playing)

func scrub_to(t: float) -> void:
	playing = false
	current_time = clampf(t, 0.0, duration)
	if _player_ref != null:
		_player_ref.set_frozen(true)
	if _world_manager != null:
		_world_manager.set_all_npcs_frozen(true)
	_evaluate_at_time(current_time, false)
	playback_updated.emit(current_time, duration, false)

func set_ghost_paths(enabled: bool) -> void:
	show_ghost_paths = enabled
	if not enabled and _ghost_mesh != null:
		_ghost_mesh.clear_surfaces()

func _evaluate_at_time(t: float, fire_events: bool) -> void:
	var tracks: Variant = active_data.get("tracks", [])
	if not (tracks is Array):
		return
	var cam_applied: bool = false
	for i: int in range((tracks as Array).size()):
		var tr_v: Variant = (tracks as Array)[i]
		if not (tr_v is Dictionary):
			continue
		var tr: Dictionary = tr_v as Dictionary
		var t_type: String = str(tr.get("type", ""))
		var t_start: float = float(tr.get("t_start", 0.0))
		var t_end: float = float(tr.get("t_end", duration))

		if t_type == "camera" and t >= t_start and t <= t_end and _camera_rig != null:
			var span: float = maxf(t_end - t_start, 0.001)
			var u: float = clampf((t - t_start) / span, 0.0, 1.0)
			var ease_u: float = u * u * (3.0 - 2.0 * u) if bool(tr.get("smooth", true)) else u
			var cam_start: Vector3 = StateRegistry.arr_to_vec3(tr.get("pos", [2.0, 2.5, 6.0]))
			var cam_end: Vector3 = StateRegistry.arr_to_vec3(tr.get("pos_end", tr.get("pos", [2.0, 2.5, 6.0])))
			var cam_pos: Vector3 = cam_start.lerp(cam_end, ease_u)
			var shake_amt: float = float(tr.get("shake", 0.0))
			if shake_amt > 0.0 and fire_events:
				cam_pos += Vector3(sin(t * 37.0), cos(t * 43.0), sin(t * 29.0)) * shake_amt
			var look_raw: Variant = tr.get("look_at", [0.0, 1.0, 0.0])
			var look_pos: Vector3 = Vector3.ZERO
			if look_raw is String and _world_manager != null:
				look_pos = _world_manager.get_entity_position(str(look_raw)) + Vector3(0.0, 1.0, 0.0)
			else:
				look_pos = StateRegistry.arr_to_vec3(look_raw)
			var fov_start: float = float(tr.get("fov", 55.0))
			var fov_end: float = float(tr.get("fov_end", fov_start))
			var fov: float = lerpf(fov_start, fov_end, ease_u)
			_camera_rig.set_cinema_override(true, cam_pos, look_pos, fov)
			cam_applied = true
		elif t_type == "animation" and t >= t_start and fire_events:
			var key: String = "anim_%d" % i
			if not _fired_events.has(key) and _world_manager != null:
				_fired_events[key] = true
				var actor: Node3D = _world_manager.get_entity_node(str(tr.get("actor_id", "")))
				if actor is NPCEntity:
					(actor as NPCEntity).play_clip(str(tr.get("clip", "idle_procedural")), float(tr.get("speed", 1.0)))
		elif t_type == "event" and t >= t_start and fire_events:
			var ekey: String = "evt_%d" % i
			if not _fired_events.has(ekey):
				_fired_events[ekey] = true
				var cmd_raw: Variant = tr.get("command", {})
				if cmd_raw is Dictionary:
					CommandBus.execute((cmd_raw as Dictionary).duplicate(true))
		elif t_type == "audio" and t >= t_start and fire_events:
			var akey: String = "audio_%d" % i
			if not _fired_events.has(akey) and _audio_player != null:
				_fired_events[akey] = true
				var stream: AudioStream = AssetScanner.load_audio_stream(str(tr.get("file", "")))
				if stream != null and DisplayServer.get_name() != "headless":
					_audio_player.stream = stream
					_audio_player.volume_db = float(tr.get("volume_db", 0.0))
					_audio_player.play()
		elif t_type == "dialogue" and t >= t_start and fire_events:
			var dkey: String = "dlg_%d" % i
			if not _fired_events.has(dkey):
				_fired_events[dkey] = true
				var did: String = str(tr.get("file", tr.get("dialogue_id", "")))
				if not did.is_empty():
					CommandBus.execute({"action": "play_dialogue", "dialogue_id": did})

	if not cam_applied and _camera_rig != null and playing:
		_camera_rig.set_cinema_override(false)

func _draw_ghost_paths() -> void:
	if _ghost_mesh == null:
		return
	_ghost_mesh.clear_surfaces()
	var has_segments: bool = false
	_ghost_mesh.surface_begin(Mesh.PRIMITIVE_LINES)

	# NPC patrol waypoint rails (cyan)
	for ent: Dictionary in StateRegistry.get_entity_list():
		var wps: Variant = ent.get("waypoints", [])
		if wps is Array and (wps as Array).size() >= 2:
			var arr: Array = wps as Array
			for i: int in range(arr.size()):
				var p1: Vector3 = StateRegistry.arr_to_vec3(arr[i]) + Vector3(0.0, 0.35, 0.0)
				var p2: Vector3 = StateRegistry.arr_to_vec3(arr[(i + 1) % arr.size()]) + Vector3(0.0, 0.35, 0.0)
				_ghost_mesh.surface_set_color(Color(0.2, 0.9, 1.0))
				_ghost_mesh.surface_add_vertex(p1)
				_ghost_mesh.surface_add_vertex(p2)
				has_segments = true

	# Cutscene camera track rails (gold)
	var tracks: Variant = active_data.get("tracks", [])
	if tracks is Array:
		var cam_points: Array[Vector3] = []
		for tr_v: Variant in (tracks as Array):
			if tr_v is Dictionary and str((tr_v as Dictionary).get("type", "")) == "camera":
				cam_points.append(StateRegistry.arr_to_vec3((tr_v as Dictionary).get("pos", Vector3.ZERO)))
		for j: int in range(cam_points.size() - 1):
			_ghost_mesh.surface_set_color(Color(1.0, 0.82, 0.18))
			_ghost_mesh.surface_add_vertex(cam_points[j])
			_ghost_mesh.surface_add_vertex(cam_points[j + 1])
			has_segments = true

	if has_segments:
		_ghost_mesh.surface_end()
	else:
		_ghost_mesh.clear_surfaces()

func _scan_mtimes() -> void:
	for fname: String in Persistence.list_cutscenes():
		var abs_path: String = Persistence.resolve_path("%s/%s" % [Persistence.CUTSCENES_DIR, fname])
		_cutscene_mtimes[fname] = FileAccess.get_modified_time(abs_path)

func _check_hot_reload() -> void:
	for fname: String in Persistence.list_cutscenes():
		var abs_path: String = Persistence.resolve_path("%s/%s" % [Persistence.CUTSCENES_DIR, fname])
		var mtime: int = FileAccess.get_modified_time(abs_path)
		if _cutscene_mtimes.get(fname, -1) != mtime:
			_cutscene_mtimes[fname] = mtime
			if active_cutscene_id + ".json" == fname:
				load_cutscene(fname)
				cutscene_reloaded.emit(active_cutscene_id)
