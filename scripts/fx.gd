extends RefCounted
# Static VFX helpers shared by enemies: one-shot particle bursts built in
# code so no extra scenes are needed. Parented to the enemy, so the burst
# frees with its parent.

static func burst(parent: Node3D, color: Color, count: int, life: float = 0.8) -> void:
	var p: GPUParticles3D = GPUParticles3D.new()
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 70.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.0, -5.0, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	p.process_material = pm
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, 0.08)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	mesh.material = mat
	p.draw_pass_1 = mesh
	parent.add_child(p)
	p.position = Vector3(0.0, 0.25, 0.0)
	p.restart()
