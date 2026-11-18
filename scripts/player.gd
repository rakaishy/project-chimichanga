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
const MANA_MAX := 100.0
const MANA_COST := 18.0
const MANA_REGEN := 22.0
const HP_MAX := 100.0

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
var _mana := MANA_MAX
var _hp := HP_MAX
var _mana_bar: ProgressBar = null
var _cd_bar: ProgressBar = null
var _vig := 0.0
var _vig_rect: ColorRect = null

func _process(delta: float) -> void:
	# lazy fetch: an instanced scene's children may not exist at _init,
	# so resolve them on the first processed frame instead.
	if _pitch_node == null:
		_pitch_node = get_node("Pitch")
		_camera = get_node("Pitch/Camera")
		_mana_bar = get_node("Hud/ManaBar")
		_cd_bar = get_node("Hud/CdBar")
		_vig_rect = get_node("Hud/Vignette")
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
	# HUD readouts: ProgressBar.ratio is the visible display property
	# (fetch done in the lazy block above; guard for HUD-less builds)
	# mana fraction and cooldown readiness, both 0..1
	# cd ratio: 1.0 = ready, 0.0 = just cast
	if _mana_bar != null:
		_mana_bar.ratio = _mana / MANA_MAX
	if _cd_bar != null:
		_cd_bar.ratio = 1.0 - _cast_cd / CAST_CD
	# damage vignette: decay heat, push it to the shader uniform
	if _vig > 0.0:
		_vig = maxf(0.0, _vig - delta * 1.6)
	if _vig_rect != null:
		(_vig_rect.material as ShaderMaterial).set_shader_parameter("flash", _vig)

func _physics_process(delta: float) -> void:
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_cast_cd = maxf(0.0, _cast_cd - delta)
	# mana regenerates when the cast cooldown is up
	if _cast_cd <= 0.0:
		_mana = minf(MANA_MAX, _mana + MANA_REGEN * delta)
	if _cast_cd <= 0.0 and Input.is_action_just_pressed("cast") and _mana >= MANA_COST:
		_cast_cd = CAST_CD
		_mana -= MANA_COST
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
func take_damage(amount: float) -> void:
	_hp -= amount
	_vig = 1.0
	if _hp <= 0.0:
		_respawn()

func _respawn() -> void:
	_hp = HP_MAX
	_cast_cd = 0.0
	_dash_t = 0.0
	_dash_cd = 0.0
	_dash_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	var sp: Variant = get_tree().current_scene.get_node("PlayerSpawn")
	if sp != null:
		# PlayerSpawn sits on the floor at y=0; the capsule center is 0.9 up
		global_position = sp.global_position + Vector3(0.0, 1.2, 0.0)
	_yaw = 0.0
	_pitch_v = 0.0
