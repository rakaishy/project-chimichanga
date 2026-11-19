extends Area3D

# WinTrigger: victory chamber inside the Sanctum alcove behind the final gate
# (WaveDirector4 frees the gate after wave 5). get_overlapping_bodies polling:
# the Area3D vs CharacterBody3D pattern is proven by frostbolt.
# Fires Player.show_victory() once per run.

var _won := false

func _physics_process(_delta: float) -> void:
	if _won:
		return
	for b in get_overlapping_bodies():
		# player instance under the Main root is named "Player"
		if b is CharacterBody3D and b.get_name() == "Player":
			_won = true
			var pl: Variant = get_tree().current_scene.get_node("Player")
			if pl != null:
				pl.show_victory()
			return
