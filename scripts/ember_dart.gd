extends Area3D
# Ember Dart projectile: fast travel with a slight drop, damage on contact.
# Walls kill the dart; only bodies with take_damage() get hurt.

const SPEED := 28.0
const SINK := 2.2
const LIFETIME := 4.0
const DAMAGE := 34.0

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
