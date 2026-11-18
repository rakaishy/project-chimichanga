extends CharacterBody3D
# Boomer-shooter FPS controller: full air control, sprint, dash, view bob, FOV punch.

const WALK := 7.0
const SPRINT := 10.5
const ACCEL := 70.0
const JUMP_V := 6.2
const GRAVITY := 24.0
const SENS := 0.0030
const FOV_BASE := 75.0
const FOV_SPRINT := 82.0
const DASH_DUR := 0.18
const DASH_CD := 0.9
const DASH_DIST := 3.2
const EYE := 1.62

# spell slot 1: Ember Dart (mana cost arrives with the HUD milestone)
const CAST_CD := 0.45
const DART_SCENE := "res://scenes/ember_dart.tscn"

var _yaw := 0.0
var _pitch_v := 0.0
var _bob := 0.0
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector3.ZERO
var _pitch_node: Node3D = null
var _camera: Camera3D = null
var _dart_scene: PackedScene = null
var _cast_cd := 0.0

func _process(delta: float) -> void:
	# lazy fetch: an instanced scene's children may not exist at _init,
	# so resolve them on the first processed frame instead.
	if _pitch_node == null:
		_pitch_node = get_node("Pitch")
		_camera = get_node("Pitch/Camera")
		_pitch_node.position = Vector3(0.0, EYE, 0.0)
	if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	# mouse look: motion delta from the Input singleton (Godot 4.7 API)
	var md := Input.get_last_mouse_velocity()
	_yaw -= md.x * SENS
	_pitch_v = clampf(_pitch_v - md.y * SENS, -1.45, 1.45)
	rotation.y = _yaw
	_pitch_node.rotation.x = _pitch_v
	# FOV punch while sprinting
	var want_fov := FOV_BASE
	if Input.is_action_pressed("sprint"):
		want_fov = FOV_SPRINT
	_camera.fov = lerpf(_camera.fov, want_fov, 8.0 * delta)
	# view bob (visual only; collision unchanged)
	var hspd := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspd > 0.5:
		_bob += delta * hspd * 1.15
		_camera.position.y = sin(_bob) * 0.045
		_camera.position.x = sin(_bob * 0.5) * 0.03
	else:
		_camera.position = _camera.position.lerp(Vector3.ZERO, minf(1.0, 12.0 * delta))

func _physics_process(delta: float) -> void:
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_cast_cd = maxf(0.0, _cast_cd - delta)
	if _cast_cd <= 0.0 and Input.is_action_just_pressed("cast"):
		_cast_cd = CAST_CD
		_spawn_dart()
	# local input vector: -Z is forward
	var dir := Vector3(
		(Input.get_action_strength("move_right") - Input.get_action_strength("move_left")),
		0.0,
		(Input.get_action_strength("move_backward") - Input.get_action_strength("move_forward")))
	if dir.length() > 1.0:
		dir = dir.normalized()
	# world wish direction: body basis already carries the yaw
	var wish := transform.basis * dir
	# dash burst
	if _dash_cd <= 0.0 and Input.is_action_just_pressed("dash"):
		if wish.length() > 0.05:
			_dash_dir = wish.normalized()
		else:
			_dash_dir = -transform.basis.z
		_dash_dir.y = 0.0
		_dash_dir = _dash_dir.normalized()
		_dash_t = DASH_DUR
		_dash_cd = DASH_CD
	var target := Vector3.ZERO
	if _dash_t > 0.0:
		_dash_t -= delta
		var spd := DASH_DIST / DASH_DUR
		target = _dash_dir * spd
	else:
		var speed := WALK
		if Input.is_action_pressed("sprint"):
			speed = SPRINT
		target = wish * speed
	# boomer-shooter feel: same control in air as on the ground
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)
	if is_on_floor():
		velocity.y = 0.0
		if Input.is_action_pressed("jump"):
			velocity.y = JUMP_V
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# fell out of the world: clamp under the floor
	if global_position.y < -30.0:
		global_position = Vector3(global_position.x, 0.5, global_position.z)

func _spawn_dart() -> void:
	if _dart_scene == null:
		_dart_scene = load(DART_SCENE)
	var dart := _dart_scene.instantiate()
	get_tree().current_scene.add_child(dart)
	var cam := _camera.global_transform
	dart.global_transform = Transform3D(cam.basis, cam.origin - cam.basis.z * 0.6)
