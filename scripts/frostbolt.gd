extends Area3D
# Frostbolt projectile: fast flat travel, damage plus a movement slow
# on bodies that implement apply_slow(). Walls sink the bolt.

const SPEED := 26.0
const SINK := 1.2
const LIFETIME := 4.5
const DAMAGE := 12.0
const SLOW_F := 0.45
const SLOW_T := 2.5

var _life := 0.0

func _physics_process(delta: float) -> void:
	_life += delta
	if _life > LIFETIME:
		queue_free()
		return
	global_transform.origin -= global_transform.basis.z * SPEED * delta
	global_transform.origin.y -= SINK * delta
	for b in get_overlapping_bodies():
		if b.has_method("take_damage"):
			b.take_damage(DAMAGE * _dmg_mult())
			if b.has_method("apply_slow"):
				b.apply_slow(SLOW_F, SLOW_T)
			queue_free()
			return
		elif b is StaticBody3D:
			queue_free()
			return

func _dmg_mult() -> float:
	var pl: Variant = get_tree().current_scene.get_node("Player")
	if pl != null and pl.has_method("damage_multiplier"):
		return pl.damage_multiplier()
	return 1.0
