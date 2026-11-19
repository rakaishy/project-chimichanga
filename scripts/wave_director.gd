extends Node3D

# WaveDirector: runs the room's ghoul waves from SpawnPoints and frees the
# room gate when the last wave clears. One instance per room: the per-instance
# config below (spawn_group/wait_gate/open_south/open_gate) chains the four rooms.

const WAVES := 5
const SPAWN_TABLE := [
	["ghoul", "ghoul"],
	["ghoul", "cultist"],
	["ghoul", "cultist", "ghoul"],
	["cultist", "ghoul", "cultist"],
	["ghoul", "ghoul", "cultist", "cultist"],
]
const SPAWN_GAP := 0.9
const WAVE_GAP := 4.0
const START_DELAY := 2.5

@export var spawn_group := "SpawnPoints"
@export var wait_gate := ""
@export var open_south := ""
@export var open_gate := "Gates/GateNorth"

var _wave := -1
var _to_spawn := 0
var _timer := START_DELAY
var _state := 0
var _spawn_i := 0
var _in_wave := 0
var _alive: Array = []
var _spawn_points: Variant = null

func _physics_process(delta: float) -> void:
	_prune_alive()
	_timer -= delta
	if _state == 0:
		# chained rooms: stay idle until the previous director frees its gate
		if _timer <= 0.0:
			if not _room_open():
				return
			_open_south()
			_next_wave()
	elif _state == 1:
		if _timer <= 0.0:
			_spawn_one()
			_to_spawn -= 1
			_timer = SPAWN_GAP
			if _to_spawn <= 0:
				_state = 2
	elif _state == 2:
		if _alive_count() == 0:
			_next_wave()


func _next_wave() -> void:
	_wave += 1
	if _wave >= WAVES:
		_open_gate()
		_state = 3
		return
	_to_spawn = SPAWN_TABLE[_wave].size()
	_in_wave = 0
	_state = 1
	# beat between waves; the first wave starts right away after START_DELAY
	_timer = WAVE_GAP if _wave > 0 else 0.0


func _spawn_one() -> void:
	if _spawn_points == null:
		_spawn_points = get_node("../" + spawn_group)
		# SpawnPoints is our sibling under the room root: path lookup via the
		# parent ("../SpawnPoints"). A bare get_node() searched our subtree.
		if _spawn_points == null:
			return
	var kids: Array = _spawn_points.get_children()
	if kids.is_empty():
		return
	var pt: Variant = kids[_spawn_i % kids.size()]
	_spawn_i += 1
	var table: Array = SPAWN_TABLE[_wave]
	var key: String = table[_in_wave % table.size()]
	_in_wave += 1
	var scene_res: Variant = preload("res://scenes/ghoul.tscn")
	if key == "cultist":
		scene_res = preload("res://scenes/cultist.tscn")
	var e = scene_res.instantiate()
	# in-tree first: setting global_position on a free node prints
	# a C++ error (get_global_transform on !is_inside_tree), and the debugger
	# treats that print as a break that freezes the MCP game loop.
	get_tree().current_scene.add_child(e)
	e.global_position = Vector3(pt.global_position)
	_alive.append(e)


func _room_open() -> bool:
	# chained rooms: wait until the previous room's exit gate is freed
	# a freed gate is gone from the tree, so get_node returns null
	if wait_gate == "":
		return true
	return get_node("../" + wait_gate) == null


func _open_south() -> void:
	# this room's south door opens as its waves start; runs once because
	# _state leaves 0 right after the caller. Entry Crypt has no south gate.
	if open_south == "":
		return
	var g: Variant = get_node("../" + open_south)
	if g != null:
		(g as Object).queue_free()


func _open_gate() -> void:
	# Room exit: free this instance's open_gate slab once its waves clear.
	# Entry frees GateNorth; the Armory frees GateArmNorth; chains in order.
	var gate: Variant = get_node("../" + open_gate)
	# GateNorth is our sibling subtree: parent-relative path, since a bare
	# get_node searched our own empty subtree.
	if gate != null:
		(gate as Object).queue_free()


func _prune_alive() -> void:
	var keep: Array = []
	for n in _alive:
		if is_instance_valid(n):
			keep.append(n)
	_alive = keep


func _alive_count() -> int:
	_prune_alive()
	# a freed ghoul is invalid; a living ghoul is in the tree
	var n := 0
	for e in _alive:
		if is_instance_valid(e) and (e as Object).is_inside_tree():
			n += 1
	return n
