extends Node3D

# 0 = BAJA, 1 = MEDIA, 2 = ALTA
var vfx_level: int = 1

func _make_fx_mat(col: Color, alpha: float = 0.92, double_sided: bool = false, glow_mult: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# En calidad baja evita multiplicador alto para look limpio sin bloom
	var scale_col: float = 1.0 if vfx_level == 0 else (1.15 if vfx_level == 1 else clampf(glow_mult * 0.75, 1.0, 1.8))
	m.albedo_color = Color(minf(col.r * scale_col, 1.0), minf(col.g * scale_col, 1.0), minf(col.b * scale_col, 1.0), alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func spawn_slash_arc(pos: Vector3, yaw: float, col: Color, tilt_z: float, size_mult: float = 1.0) -> void:
	var pivot := Node3D.new()
	pivot.global_position = pos
	pivot.rotation = Vector3(0.0, yaw, tilt_z)
	add_child(pivot)

	var arc := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92 * size_mult
	torus.outer_radius = 1.18 * size_mult
	torus.rings = 16 if vfx_level == 0 else 22
	torus.ring_segments = 4 if vfx_level == 0 else 6
	arc.mesh = torus
	arc.scale = Vector3(1.15, 0.22, 0.85)
	var mat := _make_fx_mat(col, 0.92, true, 2.2)
	arc.material_override = mat
	arc.rotation.y = -0.75
	pivot.add_child(arc)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(arc, "rotation:y", 1.15, 0.20)
	tw.tween_property(arc, "scale", Vector3(1.45 * size_mult, 0.08, 1.15 * size_mult), 0.20)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.20)
	tw.chain().tween_callback(pivot.queue_free)

func spawn_shockwave_ring(pos: Vector3, col: Color, target_scale: float, duration: float = 0.30, double_ring: bool = false) -> void:
	_single_ring(pos, col, target_scale, duration, 0.16)
	if double_ring and vfx_level >= 1:
		_single_ring(pos + Vector3(0.0, 0.08, 0.0), col.lightened(0.35), target_scale * 0.72, duration * 1.18, 0.10)

func _single_ring(pos: Vector3, col: Color, target_scale: float, duration: float, thickness: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.25, 0.92 - thickness)
	torus.outer_radius = 0.92
	torus.rings = 16 if vfx_level == 0 else 28
	torus.ring_segments = 4 if vfx_level == 0 else 6
	ring.mesh = torus
	var mat := _make_fx_mat(col, 0.90, true, 2.4)
	ring.material_override = mat
	ring.global_position = pos
	ring.scale = Vector3(0.22, 0.22, 0.22)
	add_child(ring)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(target_scale, 0.55, target_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(ring.queue_free)

func spawn_nova_pillar(pos: Vector3, col: Color) -> void:
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 1.65
	cyl.height = 6.2
	cyl.radial_segments = 12 if vfx_level == 0 else 20
	pillar.mesh = cyl
	var mat := _make_fx_mat(col.lightened(0.2), 0.58, true, 2.6)
	pillar.material_override = mat
	pillar.global_position = pos + Vector3(0.0, 3.0, 0.0)
	pillar.scale = Vector3(0.35, 1.0, 0.35)
	add_child(pillar)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(pillar, "scale", Vector3(2.8, 1.18, 2.8), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tw.chain().tween_callback(pillar.queue_free)

func spawn_sparks(pos: Vector3, col: Color, base_count: int = 8, spread: float = 2.6) -> void:
	var count: int = base_count
	if vfx_level == 0:
		count = maxi(3, int(base_count * 0.45))
	elif vfx_level == 2:
		count = int(base_count * 1.4)

	for i in range(count):
		var shard := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.11, 0.11, 0.30)
		shard.mesh = bm
		var mat := _make_fx_mat(col.lightened(randf_range(0.0, 0.45)), 0.95, false, 2.2)
		shard.material_override = mat
		shard.global_position = pos
		var ang: float = randf_range(0.0, TAU)
		var elev: float = randf_range(-0.25, 0.78)
		var dir := Vector3(cos(ang), elev, sin(ang)).normalized()
		add_child(shard)
		var up_v: Vector3 = Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.95 else Vector3.UP
		shard.look_at(pos + dir, up_v)

		var dist: float = randf_range(spread * 0.55, spread * 1.25)
		var dur: float = randf_range(0.20, 0.36)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(shard, "global_position", pos + dir * dist + Vector3(0.0, -0.35, 0.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(shard, "scale", Vector3(0.05, 0.05, 0.05), dur)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur)
		tw.chain().tween_callback(shard.queue_free)

func spawn_afterimage(pos: Vector3, yaw: float, col: Color) -> void:
	if vfx_level == 0:
		return
	var ghost := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.36
	cap.height = 1.68
	cap.radial_segments = 10
	cap.rings = 4
	ghost.mesh = cap
	var mat := _make_fx_mat(col, 0.42, false, 1.8)
	ghost.material_override = mat
	ghost.global_position = pos + Vector3(0.0, 0.90, 0.0)
	ghost.rotation.y = yaw
	add_child(ghost)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "scale", Vector3(0.82, 1.04, 0.82), 0.24)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tw.chain().tween_callback(ghost.queue_free)

func spawn_trail_orb(pos: Vector3, col: Color, radius: float = 0.18) -> void:
	var puff := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 8
	sph.rings = 4
	puff.mesh = sph
	var mat := _make_fx_mat(col, 0.56, false, 2.0)
	puff.material_override = mat
	puff.global_position = pos
	add_child(puff)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "scale", Vector3(0.12, 0.12, 0.12), 0.22)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.chain().tween_callback(puff.queue_free)

func spawn_charge_sphere(pos: Vector3, col: Color, dur: float = 0.18) -> void:
	var orb := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.95
	sph.height = 1.90
	sph.radial_segments = 12
	sph.rings = 6
	orb.mesh = sph
	var mat := _make_fx_mat(col.lightened(0.35), 0.48, true, 2.4)
	orb.material_override = mat
	orb.global_position = pos
	orb.scale = Vector3(2.2, 2.2, 2.2)
	add_child(orb)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3(0.15, 0.15, 0.15), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(mat, "albedo_color:a", 0.85, dur)
	tw.chain().tween_callback(orb.queue_free)
