extends Node3D

# WaveDirector: runs the room's ghoul waves from SpawnPoints and frees the
# room gate when the last wave clears. Greybox drives ghouls only; rooms 2-4
# hook in at M7-M8.

const WAVES := 5
const PER_WAVE := [2, 2, 3, 3, 4]
const SPAWN_GAP := 0.9
const WAVE_GAP := 4.0
const START_DELAY := 2.5

var _wave := -1
var _to_spawn := 0
var _timer := START_DELAY
var _state := 0
var _spawn_i := 0
var _alive: Array = []
var _spawn_points: Variant = null

func _physics_process(delta: float) -> void:
	_prune_alive()
	_timer -= delta
	if _state == 0:
		if _timer <= 0.0:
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
	_to_spawn = PER_WAVE[_wave]
	_state = 1
	# beat between waves; the first wave starts right away after START_DELAY
	_timer = WAVE_GAP if _wave > 0 else 0.0


func _spawn_one() -> void:
	if _spawn_points == null:
		_spawn_points = get_node("../SpawnPoints")
		# SpawnPoints is our sibling under the room root: path lookup via the
		# parent ("../SpawnPoints"). A bare get_node() searched our subtree.
		if _spawn_points == null:
			return
	var kids: Array = _spawn_points.get_children()
	if kids.is_empty():
		return
	var pt: Variant = kids[_spawn_i % kids.size()]
	_spawn_i += 1
	var sp: Variant = pt.global_position
	var g = preload("res://scenes/ghoul.tscn").instantiate()
	g.global_position = Vector3(sp)
	get_tree().current_scene.add_child(g)
	_alive.append(g)


func _open_gate() -> void:
	# Entry Crypt exit: the north gate slab is freed once waves clear.
	# GateEnd stays closed until the later rooms are wired at M7.
	var gate: Variant = get_node("../Gates/GateNorth")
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
