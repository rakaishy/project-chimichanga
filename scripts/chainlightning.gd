extends Node3D

const DAMAGE := 10.0
const START_RANGE := 18.0
const JUMP_RANGE := 10.0
const MAX_BOLTS := 4
const THICK := 0.06
const LIFE := 1.0
const HIT_Y := 0.8
const CONE_DOT := 0.2

var _hits := 0
var _life := LIFE
var _last_hit: Vector3 = Vector3.ZERO
var _targets: Array[CharacterBody3D] = []

func _start() -> void:
	var cs := get_tree().current_scene
	var fwd: Vector3 = -global_transform.basis.z
	_collect_targets(cs, fwd)

func _collect_targets(cs: Node, fwd: Vector3) -> void:
	var prev: Vector3 = global_position
	for i in range(MAX_BOLTS):
		var rng := START_RANGE
		if i > 0:
			rng = JUMP_RANGE
		var best: CharacterBody3D = null
		var best_s := 1.0e18
		for c in cs.get_children():
			# player also has take_damage; exclude by node name
			if not (c is CharacterBody3D):
				continue
			if str(c.name) == "Player" or not c.has_method("take_damage"):
				# player guard continues below: skip
