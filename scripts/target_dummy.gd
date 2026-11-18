extends StaticBody3D
# Greybox target dummy: takes spell damage, sinks and despawns on death.

var health := 100.0

func take_damage(amount: float) -> void:
	health -= amount
	if health <= 0.0:
		die()

func die() -> void:
	var tw := create_tween()
	tw.tween_property(self, "position", position + Vector3(0.0, -1.5, 0.0), 0.4)
	tw.tween_callback(queue_free)
