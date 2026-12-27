class_name CameraRig
extends Node3D

# Phase 2 Extension Hooks:
var perspective_mode: String = "third_person" # "first_person" | "third_person"
var freeze_and_orbit: bool = false

var target: Node3D = null
var yaw: float = 0.0
var pitch: float = -0.35
var follow_distance: float = 6.5
var follow_height: float = 2.4
var mouse_sensitivity: float = 0.003

var camera: Camera3D = null
var _spring_offset: Vector3 = Vector3.ZERO
var _spring_vel: Vector3 = Vector3.ZERO
var _cinema_override: bool = false
var _cinema_pos: Vector3 = Vector3.ZERO
var _cinema_look: Vector3 = Vector3.ZERO
var _cinema_fov: float = 70.0
var _free_cam_active: bool = false
var _free_cam_pos: Vector3 = Vector3.ZERO

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 70.0
	camera.near = 0.1
	camera.far = 500.0
	add_child(camera)
	camera.current = true
	CommandBus.camera_mode_changed.connect(_on_camera_mode_changed)
	CommandBus.photo_mode_changed.connect(_on_photo_mode_changed)
	perspective_mode = StateRegistry.camera_mode
	freeze_and_orbit = StateRegistry.photo_mode

func _on_camera_mode_changed(mode: String) -> void:
	perspective_mode = mode

func _on_photo_mode_changed(enabled: bool) -> void:
	freeze_and_orbit = enabled

func _unhandled_input(event: InputEvent) -> void:
	if _cinema_override:
		return
	if event is InputEventMouseButton and freeze_and_orbit:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			follow_distance = clampf(follow_distance - 0.6, 2.0, 22.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			follow_distance = clampf(follow_distance + 0.6, 2.0, 22.0)
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if DisplayServer.get_name() == "headless":
			return
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or freeze_and_orbit:
			yaw -= mm.relative.x * mouse_sensitivity
			pitch = clampf(pitch - mm.relative.y * mouse_sensitivity, -1.25, 0.75)

func _physics_process(delta: float) -> void:
	if camera == null:
		return

	# Damped spring camera punch update
	var stiffness: float = 180.0
	var damping: float = 16.0
	var force: Vector3 = -stiffness * _spring_offset - damping * _spring_vel
	_spring_vel += force * delta
	_spring_offset += _spring_vel * delta

	if _cinema_override:
		camera.global_position = _cinema_pos + _spring_offset
		if camera.global_position.distance_squared_to(_cinema_look) > 0.001:
			camera.look_at(_cinema_look, Vector3.UP)
		camera.fov = _cinema_fov
		return

	if _free_cam_active:
		camera.global_position = _free_cam_pos + _spring_offset
		camera.rotation = Vector3(pitch, yaw, 0.0)
		return

	if target == null:
		camera.global_position = Vector3(0.0, 5.0, 12.0) + _spring_offset
		camera.look_at(Vector3.ZERO, Vector3.UP)
		return

	var pivot: Vector3 = target.global_position + Vector3(0.0, follow_height, 0.0)
	if perspective_mode == "first_person":
		camera.global_position = pivot + _spring_offset
		camera.rotation = Vector3(pitch, yaw, 0.0)
	else:
		var rot_basis: Basis = Basis.from_euler(Vector3(pitch, yaw, 0.0))
		var desired_pos: Vector3 = pivot + rot_basis * Vector3(0.0, 0.0, follow_distance)
		desired_pos.y = maxf(desired_pos.y, 0.6)
		camera.global_position = camera.global_position.lerp(desired_pos, clampf(delta * 14.0, 0.0, 1.0)) + _spring_offset
		if camera.global_position.distance_squared_to(pivot) > 0.001:
			camera.look_at(pivot, Vector3.UP)
	camera.fov = 70.0

func apply_punch(direction: Vector3, strength: float = 0.35) -> void:
	var n: Vector3 = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.BACK
	_spring_vel += n * strength * 18.0

func set_cinema_override(active: bool, pos: Vector3 = Vector3.ZERO, look_target: Vector3 = Vector3.ZERO, fov: float = 55.0) -> void:
	_cinema_override = active
	_cinema_pos = pos
	_cinema_look = look_target
	_cinema_fov = fov

func set_free_camera(active: bool) -> void:
	_free_cam_active = active
	if active and camera != null:
		_free_cam_pos = camera.global_position

func get_camera() -> Camera3D:
	return camera

func get_flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()

func get_flat_right() -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()

func capture_snapshot() -> Dictionary:
	if camera == null:
		return {"pos": [0.0, 3.0, 6.0], "fov": 70.0}
	return {
		"pos": StateRegistry.vec3_to_arr(camera.global_position),
		"fov": snappedf(camera.fov, 0.1),
	}
