class_name PlayerController
extends CharacterBody3D

enum PlayerState { IDLE, MOVE, AIR, FLUID, ATTACK, PARRY }

var state: PlayerState = PlayerState.IDLE
var move_speed: float = 8.5
var jump_velocity: float = 6.5
var gravity: float = 18.0
var turn_inertia: float = 8.0
var in_fluid: bool = false
var frozen: bool = false
var attack_cooldown: float = 0.0
var attack_range: float = 3.2
var parry_window: float = 0.0
var hp: float = 100.0
var max_hp: float = 100.0
var spawn_pos: Vector3 = Vector3(0.0, 0.1, 6.0)

var _camera_rig: CameraRig = null
var _mesh_instance: MeshInstance3D = null
var _visor_instance: MeshInstance3D = null
var _swing_visual_timer: float = 0.0

func setup(camera_rig: CameraRig) -> void:
	_camera_rig = camera_rig
	set_meta("entity_id", "player")
	collision_layer = 1
	collision_mask = 1

	var col: CollisionShape3D = CollisionShape3D.new()
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0.0, 0.9, 0.0)
	add_child(col)

	_mesh_instance = MeshInstance3D.new()
	var mesh: CapsuleMesh = CapsuleMesh.new()
	mesh.radius = 0.4
	mesh.height = 1.8
	_mesh_instance.mesh = mesh
	_mesh_instance.position = Vector3(0.0, 0.9, 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.68, 0.96, 1.0)
	mat.roughness = 0.4
	_mesh_instance.material_override = mat
	add_child(_mesh_instance)

	# Forward visor marker so facing direction is clear in viewport
	_visor_instance = MeshInstance3D.new()
	var vbox: BoxMesh = BoxMesh.new()
	vbox.size = Vector3(0.45, 0.16, 0.22)
	_visor_instance.mesh = vbox
	_visor_instance.position = Vector3(0.0, 1.45, -0.34)
	var vmat: StandardMaterial3D = StandardMaterial3D.new()
	vmat.albedo_color = Color(0.95, 0.98, 1.0, 1.0)
	_visor_instance.material_override = vmat
	add_child(_visor_instance)

	global_position = spawn_pos
	CommandBus.feel_updated.connect(_on_feel_updated)
	CommandBus.camera_mode_changed.connect(_on_camera_mode_changed)
	CommandBus.photo_mode_changed.connect(_on_photo_mode_changed)
	_on_camera_mode_changed(StateRegistry.camera_mode)
	_on_feel_updated(StateRegistry.feel)

func _on_camera_mode_changed(mode: String) -> void:
	var show_body: bool = (mode != "first_person")
	if _mesh_instance != null:
		_mesh_instance.visible = show_body
	if _visor_instance != null:
		_visor_instance.visible = show_body

func _on_photo_mode_changed(enabled: bool) -> void:
	set_frozen(enabled)

func _on_feel_updated(params: Dictionary) -> void:
	turn_inertia = clampf(float(params.get("turn_inertia", turn_inertia)), 1.0, 20.0)

func set_in_fluid(active: bool) -> void:
	in_fluid = active

func set_frozen(active: bool) -> void:
	frozen = active

func take_damage(amount: float, source_id: String = "enemy") -> bool:
	if amount <= 0.0:
		return false
	if parry_window > 0.0:
		# Perfect parry blocks damage and reflects stagger back to attacker
		parry_window = 0.0
		var fwd: Vector3 = _camera_rig.get_flat_forward() if _camera_rig != null else -global_transform.basis.z.normalized()
		EventBus.emit_event("on_hit", "player", source_id, {
			"impact_force": 8.0,
			"vector": StateRegistry.vec3_to_arr(fwd),
			"parried": true,
		})
		return false
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		EventBus.emit_event("on_kill", source_id, "player", {"final_damage": amount})
		respawn()
		return true
	_report_telemetry()
	return false

func respawn() -> void:
	hp = max_hp
	velocity = Vector3.ZERO
	global_position = spawn_pos
	_report_telemetry()

func _physics_process(delta: float) -> void:
	if attack_cooldown > 0.0:
		attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if parry_window > 0.0:
		parry_window = maxf(0.0, parry_window - delta)
	if _swing_visual_timer > 0.0:
		_swing_visual_timer = maxf(0.0, _swing_visual_timer - delta)
		if _mesh_instance != null:
			_mesh_instance.scale = Vector3(1.12, 0.92, 1.12)
	elif parry_window > 0.0 and _mesh_instance != null:
		_mesh_instance.scale = Vector3(0.95, 1.05, 0.95)
	elif _mesh_instance != null:
		_mesh_instance.scale = Vector3.ONE

	if frozen:
		velocity = Vector3.ZERO
		_report_telemetry()
		return

	# Gravity
	if not is_on_floor():
		var grav_mult: float = 0.45 if in_fluid else 1.0
		velocity.y -= gravity * grav_mult * delta

	var input_vec: Vector2 = _read_move_input()
	var wish_dir: Vector3 = Vector3.ZERO
	if _camera_rig != null:
		var fwd: Vector3 = _camera_rig.get_flat_forward()
		var right: Vector3 = _camera_rig.get_flat_right()
		wish_dir = (right * input_vec.x + fwd * input_vec.y)
		if wish_dir.length_squared() > 1.0:
			wish_dir = wish_dir.normalized()

	var target_vel: Vector3 = wish_dir * (move_speed * (0.65 if in_fluid else 1.0))
	var current_h: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var response: float = turn_inertia
	# Skid deceleration on sharp reversal
	if current_h.length() > 1.0 and wish_dir.length() > 0.1:
		var align: float = current_h.normalized().dot(wish_dir.normalized())
		if align < -0.35:
			response = turn_inertia * 0.65

	var blended_h: Vector3 = current_h.lerp(target_vel, clampf(response * delta, 0.0, 1.0))
	velocity.x = blended_h.x
	velocity.z = blended_h.z

	if InputMap.has_action("jump") and Input.is_action_just_pressed("jump") and (is_on_floor() or in_fluid):
		velocity.y = jump_velocity * (0.75 if in_fluid else 1.0)

	if InputMap.has_action("parry") and Input.is_action_just_pressed("parry") and not _is_ui_blocking():
		parry_window = 0.35
		state = PlayerState.PARRY

	if InputMap.has_action("attack") and Input.is_action_just_pressed("attack") and attack_cooldown <= 0.0 and not _is_ui_blocking():
		perform_attack()

	if wish_dir.length_squared() > 0.02:
		var target_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_inertia * delta, 0.0, 1.0))

	move_and_slide()
	_update_state(wish_dir)
	_report_telemetry()

func perform_attack() -> void:
	attack_cooldown = 0.35
	_swing_visual_timer = 0.12
	state = PlayerState.ATTACK

	var fwd: Vector3 = -global_transform.basis.z.normalized()
	if _camera_rig != null:
		fwd = _camera_rig.get_flat_forward()
	var origin: Vector3 = global_position + Vector3(0.0, 1.1, 0.0)
	var target_pos: Vector3 = origin + fwd * attack_range

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, target_pos)
	query.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit.get("collider", null)
		var target_id: String = "world"
		if collider is Node:
			target_id = str((collider as Node).get_meta("entity_id", (collider as Node).name))
		var hit_pos: Vector3 = hit.get("position", target_pos)
		EventBus.emit_event("on_hit", "player", target_id, {
			"impact_force": 6.5,
			"vector": StateRegistry.vec3_to_arr(fwd),
			"pos": StateRegistry.vec3_to_arr(hit_pos),
			"parried": parry_window > 0.0,
		})

func _read_move_input() -> Vector2:
	if DisplayServer.get_name() == "headless":
		return Vector2.ZERO
	var x: float = 0.0
	var y: float = 0.0
	if Input.is_action_pressed("move_right"):
		x += 1.0
	if Input.is_action_pressed("move_left"):
		x -= 1.0
	if Input.is_action_pressed("move_forward"):
		y += 1.0
	if Input.is_action_pressed("move_back"):
		y -= 1.0
	return Vector2(x, y)

func _is_ui_blocking() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	return vp.gui_get_hovered_control() != null

func _update_state(wish_dir: Vector3) -> void:
	if _swing_visual_timer > 0.0:
		state = PlayerState.ATTACK
	elif parry_window > 0.0:
		state = PlayerState.PARRY
	elif in_fluid:
		state = PlayerState.FLUID
	elif not is_on_floor():
		state = PlayerState.AIR
	elif wish_dir.length_squared() > 0.04 or Vector2(velocity.x, velocity.z).length() > 0.3:
		state = PlayerState.MOVE
	else:
		state = PlayerState.IDLE

func get_state_name() -> String:
	match state:
		PlayerState.IDLE:
			return "IDLE"
		PlayerState.MOVE:
			return "MOVE"
		PlayerState.AIR:
			return "AIR"
		PlayerState.FLUID:
			return "FLUID"
		PlayerState.ATTACK:
			return "ATTACK"
		PlayerState.PARRY:
			return "PARRY"
	return "IDLE"

func _report_telemetry() -> void:
	StateRegistry.update_player_telemetry(global_position, velocity, get_state_name(), in_fluid, hp, max_hp)
