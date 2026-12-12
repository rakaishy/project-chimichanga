extends CharacterBody3D
# Cultist: ranged caster (M6 greybox). Holds a fight band, strafes, lead-shots.

const SPEED := 2.3
const GRAVITY := 24.0
const HEALTH := 30.0
const CAST_RANGE := 20.0
const CAST_CD := 2.3
const MIN_DIST := 7.0
const MAX_DIST := 13.0
const BOLT_Y := 1.25
const LEAD := 0.3
const HEALTH_DROP := 0.22
const BOOST_DROP := 0.16
const FALL_T := 0.45
const HOLD_T := 0.55
const SINK_T := 0.5
const FX := preload("res://scripts/fx.gd")
const PICKUP := preload("res://scripts/pickup.gd")

var health := HEALTH
var _cast_cd := 1.2
var _dying := false
var _die_t := 0.0
var _die_basis: Basis = Basis.IDENTITY
var _spawn_t := -1.0
var _strafe := 1.0
var _strafe_timer := 0.0
var _slow_t := 0.0
var _slow_f := 1.0

func _physics_process(delta: float) -> void:
	if _dying:
		_die_anim(delta)
		return
	if _spawn_t < 0.0:
		_spawn_t = 0.0
		FX.burst(self, Color(0.7, 0.25, 0.2), 22)
	elif _spawn_t < 0.35:
		_spawn_t += delta
		scale = Vector3.ONE * lerpf(0.35, 1.0, minf(1.0, _spawn_t / 0.35))
	_cast_cd = maxf(0.0, _cast_cd - delta)
	_strafe_timer -= delta
	_slow_t -= delta
	if _slow_t <= 0.0:
		_slow_f = 1.0
	if _strafe_timer <= 0.0:
		_strafe_timer = 2.6
		_strafe = -_strafe
	if health <= 0.0:
		_start_death()
		return
	var pl: Variant = get_tree().current_scene.get_node("Player")
	if pl == null:
		return
	var to: Vector3 = pl.global_position - global_position
	to.y = 0.0
	var dist: float = to.length()
	if dist > 0.02:
		look_at(global_position + to, Vector3.UP)
	var wish := Vector3.ZERO
	if dist > MAX_DIST:
		wish = to.normalized() * SPEED
	elif dist < MIN_DIST:
		wish = -to.normalized() * SPEED
	else:
		wish = to.cross(Vector3.UP).normalized() * SPEED * _strafe
	wish = wish * _slow_f
	velocity.x = move_toward(velocity.x, wish.x, SPEED * 3.2 * delta)
	velocity.z = move_toward(velocity.z, wish.z, SPEED * 3.2 * delta)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if _cast_cd <= 0.0 and dist < CAST_RANGE:
		_cast_cd = CAST_CD
		var org := global_position + Vector3(0.0, BOLT_Y, 0.0)
		var tgt: Vector3 = pl.global_position + pl.velocity * LEAD
		tgt.y = org.y
		var b = preload("res://scenes/cultist_bolt.tscn").instantiate()
		b.global_position = org
		if tgt.distance_to(org) > 0.5:
			b.look_at(tgt, Vector3.UP)
		get_tree().current_scene.add_child(b)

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
	FX.burst(self, Color(0.7, 0.25, 0.2), 26)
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
