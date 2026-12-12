extends CharacterBody3D
# Ghoul: melee chaser (M5 greybox). Walks at the player, lunges when close,
# hits on contact. Dies at 0 health via the dart's take_damage path.

const SPEED := 3.1
const LUNGE_SPEED := 7.2
const LUNGE_MIN := 2.2
const LUNGE_MAX := 5.5
const LUNGE_CD := 2.4
const TOUCH_DIST := 1.7
const TOUCH_CD := 1.1
const TOUCH_DAMAGE := 12.0
const HEALTH := 40.0
const GRAVITY := 24.0
const HEALTH_DROP := 0.22
const BOOST_DROP := 0.16
const FALL_T := 0.45
const HOLD_T := 0.55
const SINK_T := 0.5
const FX := preload("res://scripts/fx.gd")
const PICKUP := preload("res://scripts/pickup.gd")

var health := HEALTH
var _dying := false
var _die_t := 0.0
var _die_basis: Basis = Basis.IDENTITY
var _spawn_t := -1.0
var _lunge_cd := 0.0
var _lunge_t := 0.0
var _touch_cd := 0.0
var _slow_t := 0.0
var _slow_f := 1.0

func _physics_process(delta: float) -> void:
	if _dying:
		_die_anim(delta)
		return
	if _spawn_t < 0.0:
		_spawn_t = 0.0
		FX.burst(self, Color(0.55, 0.75, 0.35), 22)
	elif _spawn_t < 0.35:
		_spawn_t += delta
		scale = Vector3.ONE * lerpf(0.35, 1.0, minf(1.0, _spawn_t / 0.35))
	_lunge_cd = maxf(0.0, _lunge_cd - delta)
	_touch_cd = maxf(0.0, _touch_cd - delta)
	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_f = 1.0
	if health <= 0.0:
		_start_death()
		return
	var pl: Variant = get_tree().current_scene.get_node("Player")
	if pl == null:
		return
	# face the player (yaw only): local -Z forward
	var pp: Vector3 = pl.global_position
	# dynamic player pos: cast to Vector3 so the analyzer can infer
	var to := pp - global_position
	to.y = 0.0
	if to.length() > 0.02:
		look_at(global_position + to, Vector3.UP)
	# lunge burst when in the band and cooldown is up
	if _lunge_cd <= 0.0 and to.length() < LUNGE_MAX and to.length() > LUNGE_MIN:
		_lunge_t = 0.42
		_lunge_cd = LUNGE_CD
	var spd := SPEED
	if _lunge_t > 0.0:
		_lunge_t -= delta
		spd = LUNGE_SPEED
	# frost slow multiplier
	spd = spd * _slow_f
	velocity.x = move_toward(velocity.x, -transform.basis.z.x * spd, spd * 3.2 * delta)
	velocity.z = move_toward(velocity.z, -transform.basis.z.z * spd, spd * 3.2 * delta)
	# gravity keeps the capsule on the floor
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# contact damage on touch, cooldown-gated
	if _touch_cd <= 0.0 and pl.global_position.distance_to(global_position) < TOUCH_DIST:
		_touch_cd = TOUCH_CD
		pl.take_damage(TOUCH_DAMAGE)
	# fell out of the world: clamp under the floor
	if global_position.y < -30.0:
		global_position = Vector3(global_position.x, 0.5, global_position.z)

func take_damage(amount: float) -> void:
	if _dying:
		return
	health -= amount
	if health <= 0.0:
		_start_death()

func _start_death() -> void:
	_dying = true
	_die_t = 0.0
	_die_basis = basis
	velocity = Vector3.ZERO
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	FX.burst(self, Color(0.55, 0.75, 0.35), 26)
	_maybe_drop()

func _maybe_drop() -> void:
	var cs: Node = get_tree().current_scene
	var at: Vector3 = global_position
	if randf() < HEALTH_DROP:
		PICKUP.spawn(cs, at, "health")
	if randf() < BOOST_DROP:
		PICKUP.spawn(cs, at, "boost")

func _die_anim(delta: float) -> void:
	_die_t += delta
	if _die_t <= FALL_T:
		var k: float = _die_t / FALL_T
		var e: float = k * k * (3.0 - 2.0 * k)
		basis = _die_basis * Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5 * e)
	elif _die_t <= FALL_T + HOLD_T:
		pass
	else:
		global_position.y -= 2.4 * delta
		if _die_t >= FALL_T + HOLD_T + SINK_T:
			queue_free()

func apply_slow(f: float, secs: float) -> void:
	# re-slow: keep the stronger factor and the longer timer
	if _slow_t <= 0.0:
		_slow_f = f
	else:
		_slow_f = minf(_slow_f, f)
	_slow_t = maxf(_slow_t, secs)
