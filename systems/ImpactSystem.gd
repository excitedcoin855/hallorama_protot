class_name ImpactSystem
extends Node

# Phase 2/3 Extension Flags
var allow_parry: bool = true
var allow_groundbreak: bool = true
var gore_enabled: bool = false

var hitstop_ms: float = 55.0
var knockback: float = 18.0
var ragdoll_blend: float = 0.0

var _camera_rig: CameraRig = null
var _world_manager: Node = null
var _hitstop_active: bool = false
var _hitstop_end_msec: int = 0

func setup(camera_rig: CameraRig, world_manager: Node) -> void:
	_camera_rig = camera_rig
	_world_manager = world_manager
	_apply_feel(StateRegistry.feel)

func _ready() -> void:
	CommandBus.feel_updated.connect(_apply_feel)
	CommandBus.groundbreak_requested.connect(_on_groundbreak_requested)
	EventBus.gameplay_event.connect(_on_gameplay_event)

func _process(_delta: float) -> void:
	if _hitstop_active and Time.get_ticks_msec() >= _hitstop_end_msec:
		_hitstop_active = false
		Engine.time_scale = 1.0

func _exit_tree() -> void:
	if _hitstop_active:
		Engine.time_scale = 1.0
		_hitstop_active = false

func _apply_feel(params: Dictionary) -> void:
	hitstop_ms = clampf(float(params.get("hitstop_ms", hitstop_ms)), 0.0, 150.0)
	knockback = clampf(float(params.get("knockback", knockback)), 0.0, 40.0)
	ragdoll_blend = clampf(float(params.get("ragdoll_blend", ragdoll_blend)), 0.0, 1.0)

func _on_gameplay_event(event_name: String, source_id: String, target_id: String, payload: Dictionary) -> void:
	if event_name != "on_hit":
		return
	trigger_impact(target_id, payload, source_id)

func _on_groundbreak_requested(pos_arr: Array, radius: float, force: float) -> void:
	if not allow_groundbreak:
		return
	var center: Vector3 = StateRegistry.arr_to_vec3(pos_arr)
	if _camera_rig != null:
		_camera_rig.apply_punch(Vector3.DOWN, 0.95)
	if _world_manager != null and _world_manager.has_method("apply_radial_impulse"):
		_world_manager.call("apply_radial_impulse", center, radius, force)

func trigger_impact(target_id: String, payload: Dictionary, source_id: String = "player") -> void:
	# Stage 1: Vector Capture
	var raw_vec: Variant = payload.get("vector", [0.0, 0.0, -1.0])
	var impact_vec: Vector3 = StateRegistry.arr_to_vec3(raw_vec, Vector3.FORWARD)
	if impact_vec.length_squared() < 0.0001:
		impact_vec = Vector3.FORWARD
	impact_vec = impact_vec.normalized()
	var force_mag: float = maxf(float(payload.get("impact_force", 1.0)), 0.1)
	var parry_mult: float = 1.65 if (allow_parry and bool(payload.get("parried", false))) else 1.0

	# Stage 2: Hitstop (real-time msec guard so Engine.time_scale always recovers)
	if hitstop_ms > 0.0 and DisplayServer.get_name() != "headless":
		_hitstop_active = true
		_hitstop_end_msec = Time.get_ticks_msec() + int(round(hitstop_ms * parry_mult))
		Engine.time_scale = 0.05

	# Stage 3: Camera Punch
	if _camera_rig != null:
		_camera_rig.apply_punch(-impact_vec, clampf(force_mag * 0.12 * parry_mult, 0.15, 1.1))

	# Stage 4: Physical Recoil + Damage
	if _world_manager != null and _world_manager.has_method("apply_knockback"):
		var impulse: Vector3 = impact_vec * knockback * clampf(force_mag * 0.25, 0.4, 2.0) * parry_mult
		impulse.y = maxf(impulse.y, 2.5)
		_world_manager.call("apply_knockback", target_id, impulse, ragdoll_blend)
	if _world_manager != null and _world_manager.has_method("apply_damage"):
		var dmg: float = force_mag * 4.0 * parry_mult
		_world_manager.call("apply_damage", target_id, dmg, source_id)
