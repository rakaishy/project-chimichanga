extends Area3D
# Drop pickup built in code (no scene file): a health orb or a damage-boost
# orb. Enemies roll drops via Pickup.spawn(); the player applies the effect
# through apply_pickup(kind).

@export var kind: String = "health"
var _t := 0.0
var _mesh: MeshInstance3D = null

func _ready() -> void:
	var col: CollisionShape3D = CollisionShape3D.new()
	var sh: SphereShape3D = SphereShape3D.new()
	sh.radius = 0.5
	col.shape = sh
	add_child(col)
	_mesh = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	_mesh.mesh = sm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	if kind == "boost":
		mat.albedo_color = Color(1.0, 0.55, 0.15)
		mat.emission = Color(1.0, 0.45, 0.1)
	else:
		mat.albedo_color = Color(0.35, 0.95, 0.5)
		mat.emission = Color(0.25, 0.9, 0.45)
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 2.2
	_mesh.material_override = mat
	_mesh.position = Vector3(0.0, 0.7, 0.0)
	add_child(_mesh)
	body_entered.connect(_on_body)

func _process(delta: float) -> void:
	_t += delta
	rotation.y += 2.4 * delta
	if _mesh != null:
		_mesh.position.y = 0.7 + sin(_t * 3.0) * 0.12

func _on_body(b: Node) -> void:
	if b.has_method("apply_pickup"):
		b.apply_pickup(kind)
		queue_free()

static func spawn(cs: Node, pos: Vector3, which: String) -> Variant:
	var pk: Area3D = Area3D.new()
	pk.set_script(load("res://scripts/pickup.gd"))
	pk.set("kind", which)
	cs.add_child(pk)
	pk.global_position = pos
	return pk
