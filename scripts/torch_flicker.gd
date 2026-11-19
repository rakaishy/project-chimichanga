extends Node3D
# M9: candle/torch flicker. Attached to each torch root node (or the torch
# scene root, so every instance flickers). Reads the authored light_energy
# once as the base value, then animates energy and flame scale.

var _light: OmniLight3D = null
var _flame: MeshInstance3D = null
var _base_energy: float = 0.0
var _target: float = 1.0
var _speed: float = 6.0

func _setup() -> void:
	for c in get_children():
		if c is OmniLight3D:
			_light = c
			_base_energy = _light.light_energy
			_speed = randf_range(4.0, 8.0)
		elif c is MeshInstance3D and String(c.name) == "flame":
			_flame = c

func _process(dt: float) -> void:
	if _light == null:
		_setup()
	if _light == null:
		return
	_target = lerp(_target, randf_range(0.7, 1.25), clampf(dt * _speed, 0.0, 1.0))
	_light.light_energy = _base_energy * _target
	if _flame != null:
		_flame.scale = Vector3(1.0, 0.85 + 0.3 * _target, 1.0)
