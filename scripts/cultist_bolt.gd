extends Node3D
# CultistBolt (M6 greybox): straight-flight projectile, damages the player on
# contact, then frees itself. Slow enough to dodge by moving.

const SPEED := 19.0
const DAMAGE := 15.0
const HIT_DIST := 0.95
const LIFETIME := 3.0

var _life := LIFETIME

func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	translate(-transform.basis.z * SPEED * delta)
	var pl: Variant = get_tree().current_scene.get_node("Player")
	if pl == null:
		return
	var eye: Variant = pl.global_position + Vector3(0.0, 1.1, 0.0)
	if global_position.distance_to(eye) < HIT_DIST:
		pl.take_damage(DAMAGE)
		queue_free()
