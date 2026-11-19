extends Node3D

const DAMAGE := 10.0
const START_RANGE := 18.0
const JUMP_RANGE := 10.0
const MAX_BOLTS := 4
const THICK := 0.06
const LIFE := 1.0
const HIT_Y := 0.8
const CONE_DOT := 0.2
const MAT := preload("res://materials/lightning.tres")

var _life := LIFE

var _ready := false

func _process(delta: float) -> void:
	_life -= delta
	if not _ready:
		_ready = true
		_chain(get_tree().current_scene, global_position, -global_transform.basis.z)
	if _life <= 0.0:
		queue_free()

func _chain(cs: Node, origin: Vector3, fwd: Vector3) -> void:
	var prev: Vector3 = origin
	var seen: Array[CharacterBody3D] = []
	for i in range(MAX_BOLTS):
		var rng: float = START_RANGE
		if i > 0:
			rng = JUMP_RANGE
		var tgt: Variant = _pick(cs, prev, fwd, rng, seen, i == 0)
		if tgt == null:
			break
		seen.append(tgt)
		tgt.take_damage(DAMAGE)
		var at: Vector3 = tgt.global_position
		_bolt(prev, at + Vector3(0.0, HIT_Y, 0.0))
		prev = at

func _bolt(from_: Vector3, to_: Vector3) -> void:
	var seg: MeshInstance3D = MeshInstance3D.new()
	add_child(seg)
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	seg.mesh = cm
	seg.material_override = MAT
	seg.global_position = (from_ + to_) * 0.5
	var dirv: Vector3 = to_ - from_
	var ln: float = dirv.length()
	if ln < 0.001:
		return
	seg.global_basis = Basis(Quaternion(Vector3.UP, dirv / ln))
	seg.scale = Vector3(THICK, ln, THICK)
func _pick(cs: Node, from_: Vector3, fwd: Vector3, rng: float, seen: Array, cone: bool) -> CharacterBody3D:
	var best: CharacterBody3D = null
	var best_s: float = 1.0e18
	for c in cs.get_children():
		if not (c is CharacterBody3D):
			continue
		if str(c.name) == "Player" or not c.has_method("take_damage"):
			continue
		if seen.has(c):
			continue
		var to: Vector3 = c.global_position - from_
		var hd: float = to.length()
		if hd > rng:
			continue
		if cone and to.normalized().dot(fwd) < CONE_DOT:
			continue
		if hd < best_s:
			best_s = hd
			best = c
	return best
