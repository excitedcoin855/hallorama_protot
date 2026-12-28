class_name ProceduralAnimator
extends Node

var entity_id: String = ""
var target_node: Node3D = null
var active_clip_id: String = ""
var active_clip_data: Dictionary = {}
var speed_mult: float = 1.0
var is_playing: bool = false

var _elapsed: float = 0.0
var _base_pos: Vector3 = Vector3.ZERO
var _base_rot: Vector3 = Vector3.ZERO
var _base_scale: Vector3 = Vector3.ONE
var _base_captured: bool = false
var _anim_player: AnimationPlayer = null

func setup(eid: String, visual_target: Node3D) -> void:
	entity_id = eid
	target_node = visual_target
	_capture_base()
	_find_anim_player(visual_target)
	CommandBus.entity_anim_requested.connect(_on_anim_requested)

func get_embedded_clips() -> Array[String]:
	var out: Array[String] = []
	if _anim_player != null:
		for n: StringName in _anim_player.get_animation_list():
			out.append(str(n))
	return out

func play_clip(clip_id: String, speed: float = 1.0, override_data: Dictionary = {}) -> void:
	_capture_base()
	active_clip_id = clip_id
	speed_mult = clampf(speed, 0.1, 8.0)
	_elapsed = 0.0

	if clip_id.is_empty() or clip_id == "(none)":
		stop()
		return

	# Check embedded AnimationPlayer inside imported GLB/GLTF first
	if _anim_player != null and _anim_player.has_animation(clip_id):
		is_playing = true
		active_clip_data = {}
		_anim_player.speed_scale = speed_mult
		_anim_player.play(clip_id)
		return

	if not override_data.is_empty():
		active_clip_data = override_data.duplicate(true)
	else:
		active_clip_data = AnimationStore.get_clip(clip_id)
		if active_clip_data.is_empty():
			# Graceful fallback for any unrecognized clip name
			active_clip_data = {
				"id": clip_id,
				"base_motion": "bob",
				"speed": 2.6,
				"amplitude": 0.15,
				"duration": 1.6,
				"axis": "y",
				"loop": false,
			}
	is_playing = true
	if get_parent() != null:
		get_parent().set_meta("external_anim_active", true)

func stop() -> void:
	is_playing = false
	active_clip_id = ""
	if get_parent() != null:
		get_parent().set_meta("external_anim_active", false)
	if _anim_player != null and _anim_player.is_playing():
		_anim_player.stop()
	_restore_base()

func _process(delta: float) -> void:
	if not is_playing or target_node == null or not is_instance_valid(target_node):
		return
	if active_clip_data.is_empty():
		return

	_elapsed += delta * speed_mult
	var dur: float = maxf(float(active_clip_data.get("duration", 1.5)), 0.1)
	var should_loop: bool = bool(active_clip_data.get("loop", true))
	if not should_loop and _elapsed >= dur:
		stop()
		return

	var spd: float = float(active_clip_data.get("speed", 2.0))
	var amp: float = float(active_clip_data.get("amplitude", 0.2))
	var motion: String = str(active_clip_data.get("base_motion", "bob"))
	var axis: String = str(active_clip_data.get("axis", "y"))
	var phase: float = _elapsed * spd

	var pos_off: Vector3 = Vector3.ZERO
	var rot_off: Vector3 = Vector3.ZERO
	var scl_mul: Vector3 = Vector3.ONE

	match motion:
		"bob":
			var b: float = sin(phase) * amp
			if axis == "x":
				pos_off.x = b
			elif axis == "z":
				pos_off.z = b
			else:
				pos_off.y = b
		"bounce":
			pos_off.y = absf(sin(phase)) * amp
			var squash: float = 1.0 - absf(cos(phase)) * minf(amp * 0.25, 0.2)
			scl_mul = Vector3(1.0 / maxf(squash, 0.6), squash, 1.0 / maxf(squash, 0.6))
		"hop":
			var u: float = clampf(_elapsed / dur, 0.0, 1.0)
			pos_off.y = sin(u * PI) * amp
			rot_off.y = u * PI * 2.0 * (0.25 if amp > 0.5 else 0.0)
		"spin":
			var ang: float = phase
			if axis == "x":
				rot_off.x = ang
			elif axis == "z":
				rot_off.z = ang
			else:
				rot_off.y = ang
		"float":
			pos_off.y = sin(phase) * amp + amp * 0.5
			rot_off.z = sin(phase * 0.6) * 0.06
		"swing":
			var sw: float = sin(phase) * amp
			if axis == "z":
				rot_off.z = sw
			elif axis == "y":
				rot_off.y = sw
			else:
				rot_off.x = sw
		"shake":
			var sh: float = sin(phase) * amp
			pos_off.x = sh
			pos_off.z = cos(phase * 1.3) * amp * 0.5
		"pulse":
			var p: float = 1.0 + sin(phase) * amp
			scl_mul = Vector3(p, p, p)
		"tilt":
			var tl: float = sin(minf(_elapsed / dur, 1.0) * PI) * amp
			if axis == "x":
				rot_off.x = tl
			elif axis == "y":
				rot_off.y = tl
			else:
				rot_off.z = tl
		"sway":
			rot_off.z = sin(phase) * amp
			pos_off.x = sin(phase) * amp * 0.3

	target_node.position = _base_pos + pos_off
	target_node.rotation = _base_rot + rot_off
	target_node.scale = _base_scale * scl_mul

func _on_anim_requested(eid: String, clip_name: String, speed: float) -> void:
	if eid == entity_id or eid == "*":
		play_clip(clip_name, speed)

func _capture_base() -> void:
	if _base_captured or target_node == null:
		return
	_base_pos = target_node.position
	_base_rot = target_node.rotation
	_base_scale = target_node.scale
	_base_captured = true

func _restore_base() -> void:
	if not _base_captured or target_node == null or not is_instance_valid(target_node):
		return
	target_node.position = _base_pos
	target_node.rotation = _base_rot
	target_node.scale = _base_scale

func _find_anim_player(node: Node) -> void:
	if node == null:
		return
	if node is AnimationPlayer:
		_anim_player = node as AnimationPlayer
		return
	for ch: Node in node.get_children():
		_find_anim_player(ch)
		if _anim_player != null:
			return
