extends Node3D

const DAMAGE := 25.0
const AOE_RADIUS := 3.0
const RANGE := 9.0
const FLIGHT := 0.6
const FLASH := 0.6
const ARC := 2.4
const MAT := preload("res://materials/firestorm.tres")

var _ready := false
var _exploded := false
var _t := 0.0
var _life := FLIGHT + FLASH + 1.0
var _from: Vector3 = Vector3.ZERO
var _to: Vector3 = Vector3.ZERO
var _orb: MeshInstance3D = null

func _process(delta: float) -> void:
	_life -= delta
	_t = minf(1.0, _t + delta / FLIGHT)
	if not _ready:
		_ready = true
		_setup()
	_orb.global_position = _arc_pos()
	_bomb()
	if _life <= 0.0:
		queue_free()

func _setup() -> void:
	_orb = MeshInstance3D.new()
	add_child(_orb)
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	_orb.mesh = sm
	_orb.material_override = MAT
	var cam: Transform3D = global_transform
	var fwd: Vector3 = -cam.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_from = cam.origin
	_to = _from + fwd * RANGE

func _arc_pos() -> Vector3:
	var p: Vector3 = _from.lerp(_to, _t)
	p.y += ARC * sin(_t * PI)
	return p

func _bomb() -> void:
	if _exploded or _t < 1.0:
		return
	_exploded = true
	_life = minf(_life, FLASH)
	var cs: Node = get_tree().current_scene
	for c in cs.get_children():
		if c is CharacterBody3D and str(c.name) != "Player" and c.has_method("take_damage"):
			if c.global_position.distance_to(_to) <= AOE_RADIUS:
				c.take_damage(DAMAGE * _dmg_mult())
	_explode_vfx()

func _dmg_mult() -> float:
	var pl: Variant = get_tree().current_scene.get_node("Player")
	if pl != null and pl.has_method("damage_multiplier"):
		return pl.damage_multiplier()
	return 1.0

func _explode_vfx() -> void:
	var fl: MeshInstance3D = MeshInstance3D.new()
	add_child(fl)
	var sm2: SphereMesh = SphereMesh.new()
	sm2.radius = 1.0
	sm2.height = 1.2
	fl.mesh = sm2
	fl.material_override = MAT
	fl.global_position = _to
	fl.scale = Vector3(AOE_RADIUS, 0.6, AOE_RADIUS)
