extends CharacterBody3D

signal hp_changed(current: float, maximum: float, damage_taken: float)
signal energy_changed(current: float, maximum: float)
signal action_feedback(text: String, color: Color, world_pos: Vector3)
signal attack_performed(kind: String, attacker: Node3D)
signal nova_charging(attacker: Node3D)
signal fighter_defeated(fighter: Node3D)

var fighter_name: String = "LUCHADOR"
var is_player: bool = true
var model_path: String = ""
var primary_color: Color = Color(0.08, 0.42, 0.56)
var armor_color: Color = Color(0.46, 0.54, 0.64)
var glow_color: Color = Color(0.33, 0.91, 1.0)
var arena_radius: float = 9.0

# Estadisticas base
var max_hp: float = 100.0
var hp: float = 100.0
var max_energy: float = 100.0
var energy: float = 100.0
var energy_regen: float = 20.0

var walk_speed: float = 5.6
var run_speed: float = 8.6
var dodge_speed: float = 14.8

# Costes de energia
const COST_RUN_PER_SEC: float = 11.0
const COST_DODGE: float = 18.0
const COST_J: float = 6.0
const COST_K: float = 22.0
const COST_L: float = 40.0

# Cooldowns EXACTOS solicitados (golpe normal = 1.0s, resto entre 3.0s y 5.0s)
const CD_J_MAX: float = 1.0
const CD_DODGE_MAX: float = 3.0
const CD_K_MAX: float = 3.5
const CD_L_MAX: float = 5.0

var cd_dodge: float = 0.0
var cd_j: float = 0.0
var cd_k: float = 0.0
var cd_l: float = 0.0

# Estado publico
var facing_target: Node3D = null
var move_input: Vector2 = Vector2.ZERO
var sprint_input: bool = false
var alive: bool = true
var using_glb: bool = false

var _action_lock: float = 0.0
var _dodge_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.FORWARD
var _afterimage_accum: float = 0.0
var _sprint_puff_accum: float = 0.0
var _invuln_timer: float = 0.0
var _hitstun_timer: float = 0.0
var _flash_timer: float = 0.0
var _flash_color: Color = Color(1.0, 0.96, 0.85)
var _combo_step: int = 0
var _combo_reset_timer: float = 0.0
var _anim_phase: float = 0.0

# Fases de ataque (anticipacion -> golpe -> recuperacion)
var _attack_swing_timer: float = 0.0
var _attack_swing_dur: float = 0.25
var _attack_swing_kind: String = ""
var _pending_nova_timer: float = 0.0

# Rig visual
var _visual_root: Node3D
var _body_pivot: Node3D
var _head_pivot: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _cape: Node3D
var _ground_aura: MeshInstance3D
var _flash_mats: Array[StandardMaterial3D] = []
var _orig_emissions: Array[float] = []
var _orig_emission_colors: Array[Color] = []
var _glb_anim: AnimationPlayer = null

# Inyectados por main.gd
var sfx: Node = null
var vfx: Node3D = null

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.85
	col.shape = cap
	col.position = Vector3(0.0, 0.925, 0.0)
	add_child(col)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	_build_ground_aura()
	_build_visual()
	hp = max_hp
	energy = max_energy

func reset_for_round(spawn_pos: Vector3, look_target: Node3D) -> void:
	alive = true
	hp = max_hp
	energy = max_energy
	cd_dodge = 0.0
	cd_j = 0.0
	cd_k = 0.0
	cd_l = 0.0
	_action_lock = 0.0
	_dodge_timer = 0.0
	_afterimage_accum = 0.0
	_sprint_puff_accum = 0.0
	_invuln_timer = 0.0
	_hitstun_timer = 0.0
	_flash_timer = 0.0
	_pending_nova_timer = 0.0
	_combo_step = 0
	_combo_reset_timer = 0.0
	_attack_swing_timer = 0.0
	_attack_swing_kind = ""
	velocity = Vector3.ZERO
	move_input = Vector2.ZERO
	sprint_input = false
	global_position = spawn_pos
	facing_target = look_target
	if _body_pivot != null:
		_body_pivot.position = Vector3.ZERO
		_body_pivot.rotation = Vector3.ZERO
	_face_target_immediate()
	_apply_flash(0.0)
	hp_changed.emit(hp, max_hp, 0.0)
	energy_changed.emit(energy, max_energy)

func _build_ground_aura() -> void:
	# Aro/sombra en el suelo: siempre visible incluso en CALIDAD BAJA sin sombras reales
	_ground_aura = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.68
	disc.bottom_radius = 0.72
	disc.height = 0.03
	disc.radial_segments = 20
	_ground_aura.mesh = disc
	_ground_aura.position = Vector3(0.0, 0.02, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(glow_color.r, glow_color.g, glow_color.b, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_aura.material_override = mat
	add_child(_ground_aura)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.66
	torus.outer_radius = 0.74
	torus.rings = 24
	torus.ring_segments = 4
	ring.mesh = torus
	ring.position = Vector3(0.0, 0.03, 0.0)
	var r_mat := StandardMaterial3D.new()
	r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	r_mat.albedo_color = Color(glow_color.r, glow_color.g, glow_color.b, 0.85)
	r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = r_mat
	add_child(ring)

func _build_visual() -> void:
	# Carga .glb local si existe; mientras tanto usa el personaje articulado mejorado
	if model_path != "" and ResourceLoader.exists(model_path):
		var packed: Resource = load(model_path)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			_visual_root.add_child(inst)
			_normalize_glb_scale(inst)
			_optimize_glb_materials(inst)
			_glb_anim = _find_anim_player(inst)
			_body_pivot = inst as Node3D
			using_glb = true
			return
	_build_procedural_fighter()

func _normalize_glb_scale(root_node: Node) -> void:
	var aabb := AABB()
	var first: bool = true
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var b: AABB = mi.get_aabb()
			if first:
				aabb = b
				first = false
			else:
				aabb = aabb.merge(b)
		for c in n.get_children():
			stack.append(c)
	if not first and aabb.size.y > 0.05 and root_node is Node3D:
		var target_h: float = 1.92
		var s: float = target_h / aabb.size.y
		(root_node as Node3D).scale = Vector3(s, s, s)
		(root_node as Node3D).position.y = -aabb.position.y * s

func _optimize_glb_materials(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n
			var is_cape: bool = mi.name.to_lower().find("cape") >= 0 or mi.name.to_lower().find("cloak") >= 0
			if mi.mesh != null:
				for s_idx in range(mi.mesh.get_surface_count()):
					var orig: Material = mi.get_active_material(s_idx)
					if orig is StandardMaterial3D:
						var dup: StandardMaterial3D = orig.duplicate() as StandardMaterial3D
						dup.cull_mode = BaseMaterial3D.CULL_DISABLED if is_cape else BaseMaterial3D.CULL_BACK
						mi.set_surface_override_material(s_idx, dup)
						_flash_mats.append(dup)
						_orig_emissions.append(dup.emission_energy_multiplier if dup.emission_enabled else 0.0)
						_orig_emission_colors.append(dup.emission)
		for c in n.get_children():
			stack.append(c)

func _find_anim_player(root_node: Node) -> AnimationPlayer:
	if root_node is AnimationPlayer:
		return root_node as AnimationPlayer
	for c in root_node.get_children():
		var found: AnimationPlayer = _find_anim_player(c)
		if found != null:
			return found
	return null

func _make_mat(col: Color, metallic: float, rough: float, emit_power: float = 0.0, double_sided: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emit_power > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_power
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash_mats.append(m)
	_orig_emissions.append(emit_power)
	_orig_emission_colors.append(col)
	return m

func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _build_procedural_fighter() -> void:
	_body_pivot = Node3D.new()
	_visual_root.add_child(_body_pivot)

	var mat_armor := _make_mat(armor_color, 0.68, 0.30)
	var mat_cloth := _make_mat(primary_color, 0.05, 0.78)
	var mat_cape := _make_mat(primary_color.darkened(0.20), 0.06, 0.80, 0.0, true)
	var mat_glow := _make_mat(glow_color, 0.22, 0.18, 2.2)
	var mat_dark := _make_mat(Color(0.08, 0.10, 0.15), 0.42, 0.52)

	# Torso estilizado + cinturon de energia
	var torso := BoxMesh.new()
	torso.size = Vector3(0.64, 0.64, 0.36)
	_add_part(_body_pivot, torso, mat_armor, Vector3(0.0, 1.20, 0.0))

	var belt := BoxMesh.new()
	belt.size = Vector3(0.66, 0.10, 0.40)
	_add_part(_body_pivot, belt, mat_dark, Vector3(0.0, 0.90, 0.0))

	var buckle := BoxMesh.new()
	buckle.size = Vector3(0.18, 0.10, 0.06)
	_add_part(_body_pivot, buckle, mat_glow, Vector3(0.0, 0.90, -0.20))

	var tunic := BoxMesh.new()
	tunic.size = Vector3(0.60, 0.28, 0.38)
	_add_part(_body_pivot, tunic, mat_cloth, Vector3(0.0, 0.74, 0.0))

	# Nucleo de energia en el pecho
	var core := CylinderMesh.new()
	core.top_radius = 0.095
	core.bottom_radius = 0.095
	core.height = 0.06
	_add_part(_body_pivot, core, mat_glow, Vector3(0.0, 1.24, -0.19), Vector3(PI * 0.5, 0.0, 0.0))

	# Cabeza + capucha + visor luminoso
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 1.56, 0.0)
	_body_pivot.add_child(_head_pivot)

	var head := SphereMesh.new()
	head.radius = 0.19
	head.height = 0.38
	_add_part(_head_pivot, head, mat_armor, Vector3(0.0, 0.14, 0.0))

	var hood := CylinderMesh.new()
	hood.top_radius = 0.22
	hood.bottom_radius = 0.28
	hood.height = 0.34
	_add_part(_head_pivot, hood, mat_cloth, Vector3(0.0, 0.17, 0.06), Vector3(-0.22, 0.0, 0.0))

	var visor := BoxMesh.new()
	visor.size = Vector3(0.24, 0.055, 0.06)
	_add_part(_head_pivot, visor, mat_glow, Vector3(0.0, 0.16, -0.17))

	# Hombreras angulares
	var pauldron := SphereMesh.new()
	pauldron.radius = 0.17
	pauldron.height = 0.26
	_add_part(_body_pivot, pauldron, mat_armor, Vector3(-0.42, 1.44, 0.0))
	_add_part(_body_pivot, pauldron, mat_armor, Vector3(0.42, 1.44, 0.0))
	var trim := BoxMesh.new()
	trim.size = Vector3(0.18, 0.04, 0.22)
	_add_part(_body_pivot, trim, mat_glow, Vector3(-0.43, 1.55, 0.0))
	_add_part(_body_pivot, trim, mat_glow, Vector3(0.43, 1.55, 0.0))

	# Capa trasera (unico material double-sided)
	_cape = Node3D.new()
	_cape.position = Vector3(0.0, 1.48, 0.21)
	_body_pivot.add_child(_cape)
	var cape_mesh := BoxMesh.new()
	cape_mesh.size = Vector3(0.78, 1.22, 0.04)
	_add_part(_cape, cape_mesh, mat_cape, Vector3(0.0, -0.60, 0.06))

	# Brazos con guanteletes de energia
	var arm_mesh := CapsuleMesh.new()
	arm_mesh.radius = 0.095
	arm_mesh.height = 0.56
	var fist := SphereMesh.new()
	fist.radius = 0.12
	fist.height = 0.24

	_arm_l = Node3D.new()
	_arm_l.position = Vector3(-0.44, 1.38, 0.0)
	_body_pivot.add_child(_arm_l)
	_add_part(_arm_l, arm_mesh, mat_armor, Vector3(0.0, -0.25, 0.0))
	_add_part(_arm_l, fist, mat_glow, Vector3(0.0, -0.54, -0.02))

	_arm_r = Node3D.new()
	_arm_r.position = Vector3(0.44, 1.38, 0.0)
	_body_pivot.add_child(_arm_r)
	_add_part(_arm_r, arm_mesh, mat_armor, Vector3(0.0, -0.25, 0.0))
	_add_part(_arm_r, fist, mat_glow, Vector3(0.0, -0.54, -0.02))

	# Piernas y botas blindadas
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.115
	leg_mesh.height = 0.68
	var boot_mesh := BoxMesh.new()
	boot_mesh.size = Vector3(0.21, 0.17, 0.34)

	_leg_l = Node3D.new()
	_leg_l.position = Vector3(-0.18, 0.72, 0.0)
	_body_pivot.add_child(_leg_l)
	_add_part(_leg_l, leg_mesh, mat_dark, Vector3(0.0, -0.34, 0.0))
	_add_part(_leg_l, boot_mesh, mat_armor, Vector3(0.0, -0.64, -0.05))

	_leg_r = Node3D.new()
	_leg_r.position = Vector3(0.18, 0.72, 0.0)
	_body_pivot.add_child(_leg_r)
	_add_part(_leg_r, leg_mesh, mat_dark, Vector3(0.0, -0.34, 0.0))
	_add_part(_leg_r, boot_mesh, mat_armor, Vector3(0.0, -0.64, -0.05))

func _physics_process(delta: float) -> void:
	# Usa delta sin escala de hitstop para los temporizadores de cooldown (siempre exactos!)
	var inv_scale: float = 1.0 / maxf(Engine.time_scale, 0.08)
	var real_dt: float = minf(delta * inv_scale, 0.05)
	var dt: float = minf(delta, 0.05)

	cd_dodge = maxf(0.0, cd_dodge - real_dt)
	cd_j = maxf(0.0, cd_j - real_dt)
	cd_k = maxf(0.0, cd_k - real_dt)
	cd_l = maxf(0.0, cd_l - real_dt)

	_action_lock = maxf(0.0, _action_lock - dt)
	_invuln_timer = maxf(0.0, _invuln_timer - dt)
	_hitstun_timer = maxf(0.0, _hitstun_timer - dt)
	_attack_swing_timer = maxf(0.0, _attack_swing_timer - dt)

	if _combo_reset_timer > 0.0:
		_combo_reset_timer -= dt
		if _combo_reset_timer <= 0.0:
			_combo_step = 0

	# Disparo diferido de la Onda L tras breve carga dramatica
	if _pending_nova_timer > 0.0:
		_pending_nova_timer -= dt
		if _pending_nova_timer <= 0.0 and alive:
			if sfx != null:
				sfx.play("nova_boom", -3.0, randf_range(0.96, 1.04))
			attack_performed.emit("L", self)

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - dt)
		_apply_flash(_flash_timer / 0.16)

	if not alive:
		velocity = Vector3.ZERO
		if _body_pivot != null:
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, PI * 0.46, dt * 6.5)
			_body_pivot.position.y = lerpf(_body_pivot.position.y, -0.06, dt * 6.5)
		return

	# Movimiento
	var h_vel: Vector3 = Vector3.ZERO
	var sprinting: bool = false
	if _dodge_timer > 0.0:
		_dodge_timer = maxf(0.0, _dodge_timer - dt)
		h_vel = _dodge_dir * dodge_speed
		_afterimage_accum -= dt
		if _afterimage_accum <= 0.0:
			_afterimage_accum = 0.065
			if vfx != null:
				vfx.spawn_afterimage(global_position, rotation.y, glow_color)
	elif _hitstun_timer > 0.0:
		h_vel = Vector3(velocity.x, 0.0, velocity.z) * pow(0.07, dt)
	elif _action_lock <= 0.0 and _pending_nova_timer <= 0.0:
		var move_dir: Vector3 = _compute_world_move(move_input)
		if move_dir.length_squared() > 0.01:
			sprinting = sprint_input and energy > 3.0
			var spd: float = run_speed if sprinting else walk_speed
			h_vel = move_dir * spd
			if sprinting:
				_spend_energy(COST_RUN_PER_SEC * dt)
				_sprint_puff_accum -= dt
				if _sprint_puff_accum <= 0.0:
					_sprint_puff_accum = 0.16
					if vfx != null:
						vfx.spawn_trail_orb(global_position + Vector3(0.0, 0.12, 0.0), glow_color, 0.12)
			else:
				_regen_energy(energy_regen * 0.78 * dt)
		else:
			_regen_energy(energy_regen * dt)
	else:
		_regen_energy(energy_regen * 0.30 * dt)

	velocity.x = h_vel.x
	velocity.z = h_vel.z
	velocity.y = 0.0
	move_and_slide()

	# Limite circular de la arena
	var flat := Vector2(global_position.x, global_position.z)
	if flat.length() > arena_radius:
		flat = flat.normalized() * arena_radius
		global_position.x = flat.x
		global_position.z = flat.y
	global_position.y = 0.0

	# Orientacion suave hacia el oponente
	if _dodge_timer <= 0.0 and facing_target != null and is_instance_valid(facing_target):
		var target_pos: Vector3 = facing_target.global_position
		target_pos.y = global_position.y
		var diff: Vector3 = target_pos - global_position
		if diff.length_squared() > 0.01:
			var desired_yaw: float = atan2(-diff.x, -diff.z)
			rotation.y = lerp_angle(rotation.y, desired_yaw, dt * 11.0)
	elif _dodge_timer > 0.0 and _dodge_dir.length_squared() > 0.01:
		var dodge_yaw: float = atan2(-_dodge_dir.x, -_dodge_dir.z)
		rotation.y = lerp_angle(rotation.y, dodge_yaw, dt * 14.0)

	_update_procedural_anim(dt, Vector2(velocity.x, velocity.z).length(), sprinting)

func _compute_world_move(input_vec: Vector2) -> Vector3:
	if input_vec.length_squared() < 0.005:
		return Vector3.ZERO
	# Al tener camara fija en +Z mirando -Z, el movimiento siempre se siente natural e intuitivo
	var dir := Vector3(input_vec.x, 0.0, input_vec.y)
	return dir.normalized() if dir.length_squared() > 0.001 else Vector3.ZERO

func _face_target_immediate() -> void:
	if facing_target != null and is_instance_valid(facing_target):
		var diff: Vector3 = facing_target.global_position - global_position
		diff.y = 0.0
		if diff.length_squared() > 0.01:
			rotation.y = atan2(-diff.x, -diff.z)

func _spend_energy(amount: float) -> bool:
	if energy < amount:
		return false
	energy = maxf(0.0, energy - amount)
	energy_changed.emit(energy, max_energy)
	return true

func _regen_energy(amount: float) -> void:
	if energy >= max_energy:
		return
	energy = minf(max_energy, energy + amount)
	energy_changed.emit(energy, max_energy)

func try_dodge() -> bool:
	if not alive or _hitstun_timer > 0.0 or cd_dodge > 0.0 or _pending_nova_timer > 0.0:
		return false
	if not _spend_energy(COST_DODGE):
		_notify_no_energy()
		return false
	var dir: Vector3 = _compute_world_move(move_input)
	if dir.length_squared() < 0.05:
		if facing_target != null and is_instance_valid(facing_target):
			var away: Vector3 = global_position - facing_target.global_position
			away.y = 0.0
			dir = away.normalized() if away.length_squared() > 0.01 else global_transform.basis.z
		else:
			dir = global_transform.basis.z
	_dodge_dir = dir
	_dodge_timer = 0.24
	_afterimage_accum = 0.0
	_invuln_timer = 0.40
	_action_lock = 0.22
	cd_dodge = CD_DODGE_MAX
	_trigger_flash(Color(0.60, 0.96, 1.0), 0.14)
	if sfx != null:
		sfx.play("dodge", -5.5, randf_range(0.95, 1.08))
	if vfx != null:
		vfx.spawn_shockwave_ring(global_position + Vector3(0.0, 0.12, 0.0), Color(0.50, 0.92, 1.0), 1.65, 0.24, false)
	action_feedback.emit("ESQUIVA", Color(0.50, 0.94, 1.0), global_position + Vector3(0.0, 2.25, 0.0))
	return true

func try_attack_j() -> bool:
	if not alive or _hitstun_timer > 0.0 or _action_lock > 0.0 or cd_j > 0.0 or _pending_nova_timer > 0.0:
		return false
	if not _spend_energy(COST_J):
		_notify_no_energy()
		return false
	_combo_step = (_combo_step % 3) + 1
	_combo_reset_timer = 2.8
	# Siempre 1.0s exacto de cooldown para el golpe normal
	cd_j = CD_J_MAX
	_attack_swing_dur = 0.26 if _combo_step < 3 else 0.34
	_attack_swing_timer = _attack_swing_dur
	_attack_swing_kind = "J" + str(_combo_step)
	_action_lock = 0.22 if _combo_step < 3 else 0.30
	# Avance suave hacia el rival
	if facing_target != null and is_instance_valid(facing_target):
		var to_t: Vector3 = facing_target.global_position - global_position
		to_t.y = 0.0
		if to_t.length() > 1.25:
			global_position += to_t.normalized() * (0.48 if _combo_step < 3 else 0.65)
	if sfx != null:
		var snd: String = "swing_1" if _combo_step == 1 else ("swing_2" if _combo_step == 2 else "swing_heavy")
		sfx.play(snd, -5.5, randf_range(0.95, 1.06))
	attack_performed.emit(_attack_swing_kind, self)
	return true

func try_attack_k() -> bool:
	if not alive or _hitstun_timer > 0.0 or _action_lock > 0.0 or cd_k > 0.0 or _pending_nova_timer > 0.0:
		return false
	if not _spend_energy(COST_K):
		_notify_no_energy()
		return false
	cd_k = CD_K_MAX
	_attack_swing_dur = 0.34
	_attack_swing_timer = _attack_swing_dur
	_attack_swing_kind = "K"
	_action_lock = 0.30
	_trigger_flash(glow_color.lightened(0.25), 0.14)
	if sfx != null:
		sfx.play("orb_cast", -4.5, randf_range(0.94, 1.06))
	attack_performed.emit("K", self)
	return true

func try_attack_l() -> bool:
	if not alive or _hitstun_timer > 0.0 or _action_lock > 0.0 or cd_l > 0.0 or _pending_nova_timer > 0.0:
		return false
	if not _spend_energy(COST_L):
		_notify_no_energy()
		return false
	cd_l = CD_L_MAX
	_attack_swing_dur = 0.56
	_attack_swing_timer = _attack_swing_dur
	_attack_swing_kind = "L"
	_action_lock = 0.48
	_pending_nova_timer = 0.18
	_trigger_flash(Color(1.0, 0.85, 0.42), 0.22)
	if sfx != null:
		sfx.play("nova_charge", -4.0, randf_range(0.97, 1.04))
	nova_charging.emit(self)
	return true

func _notify_no_energy() -> void:
	if is_player:
		if sfx != null:
			sfx.play("error", -9.0)
		action_feedback.emit("SIN ENERGIA", Color(1.0, 0.46, 0.44), global_position + Vector3(0.0, 2.2, 0.0))

func take_damage(amount: float, knock_dir: Vector3, knock_force: float, stun: float) -> bool:
	if not alive:
		return false
	if _invuln_timer > 0.0:
		if sfx != null:
			sfx.play("evade", -5.5, randf_range(0.96, 1.08))
		action_feedback.emit("ESQUIVADO!", Color(0.50, 0.96, 1.0), global_position + Vector3(0.0, 2.30, 0.0))
		return false
	hp = maxf(0.0, hp - amount)
	_hitstun_timer = maxf(_hitstun_timer, stun)
	_trigger_flash(Color(1.0, 0.96, 0.86), 0.16)
	var flat_dir := Vector3(knock_dir.x, 0.0, knock_dir.z)
	if flat_dir.length_squared() > 0.001:
		flat_dir = flat_dir.normalized()
		velocity = flat_dir * knock_force
	hp_changed.emit(hp, max_hp, amount)
	var dmg_col: Color = Color(1.0, 0.90, 0.34) if amount >= 18.0 else Color(1.0, 0.48, 0.42)
	action_feedback.emit("-" + str(int(roundf(amount))), dmg_col, global_position + Vector3(randf_range(-0.32, 0.32), 2.18, 0.0))
	if hp <= 0.0:
		alive = false
		_pending_nova_timer = 0.0
		fighter_defeated.emit(self)
	return true

func _trigger_flash(col: Color, duration: float) -> void:
	_flash_color = col
	_flash_timer = duration
	_apply_flash(1.0)

func _apply_flash(intensity: float) -> void:
	for i in range(_flash_mats.size()):
		var m: StandardMaterial3D = _flash_mats[i]
		if intensity > 0.01:
			m.emission_enabled = true
			m.emission = _flash_color
			m.emission_energy_multiplier = 2.4 * intensity
		else:
			var orig_e: float = _orig_emissions[i]
			if orig_e > 0.0:
				m.emission_enabled = true
				m.emission = _orig_emission_colors[i]
				m.emission_energy_multiplier = orig_e
			else:
				m.emission_enabled = false
				m.emission_energy_multiplier = 0.0

func _update_procedural_anim(dt: float, speed: float, sprinting: bool) -> void:
	var moving: bool = speed > 0.45
	_anim_phase += dt * (12.0 if sprinting else (8.0 if moving else 2.6))

	if using_glb:
		if _glb_anim != null:
			if _attack_swing_timer > 0.0 and _glb_anim.has_animation("attack"):
				_play_glb_if_needed("attack")
			elif _dodge_timer > 0.0 and _glb_anim.has_animation("dodge"):
				_play_glb_if_needed("dodge")
			elif moving and _glb_anim.has_animation("run"):
				_play_glb_if_needed("run")
			elif _glb_anim.has_animation("idle"):
				_play_glb_if_needed("idle")
		if _body_pivot != null:
			_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, -0.16 if sprinting else 0.0, dt * 10.0)
		return

	if _body_pivot == null:
		return

	# Respiracion/rebote y aura sutil en el suelo
	var bob: float = absf(sin(_anim_phase)) * (0.10 if moving else 0.032)
	if _pending_nova_timer > 0.0:
		bob = 0.28 + sin(_anim_phase * 3.0) * 0.04
	_body_pivot.position.y = lerpf(_body_pivot.position.y, bob, dt * 14.0)

	if _ground_aura != null:
		var pulse: float = 1.0 + sin(_anim_phase * 1.4) * 0.05
		_ground_aura.scale = Vector3(pulse, 1.0, pulse)

	var lean_x: float = -0.24 if sprinting else (-0.09 if moving else 0.0)
	var twist_y: float = 0.0
	if _dodge_timer > 0.0:
		lean_x = -0.56
	elif _hitstun_timer > 0.0:
		lean_x = 0.34
		twist_y = sin(_anim_phase * 4.0) * 0.14

	var leg_swing: float = sin(_anim_phase) * (0.76 if sprinting else (0.50 if moving else 0.0))
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, leg_swing, dt * 14.0)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -leg_swing, dt * 14.0)

	var cape_flare: float = -(0.16 + (0.68 if sprinting else (0.34 if moving else 0.0)) + sin(_anim_phase * 0.85) * 0.10)
	if _dodge_timer > 0.0:
		cape_flare = -1.05
	elif _pending_nova_timer > 0.0:
		cape_flare = -0.88
	_cape.rotation.x = lerpf(_cape.rotation.x, cape_flare, dt * 11.0)

	# Curvas de ataque fluidas (anticipacion -> impacto -> recuperacion)
	if _attack_swing_timer > 0.0:
		var p: float = 1.0 - (_attack_swing_timer / maxf(_attack_swing_dur, 0.01))
		var strike_curve: float = sin(p * PI)
		if _attack_swing_kind == "J1":
			_arm_r.rotation.x = lerpf(0.2, 1.75, strike_curve)
			_arm_l.rotation.x = lerpf(0.25, -0.55, strike_curve)
			twist_y = -0.52 * strike_curve
			lean_x = -0.22 * strike_curve
		elif _attack_swing_kind == "J2":
			_arm_l.rotation.x = lerpf(0.2, 1.82, strike_curve)
			_arm_r.rotation.x = lerpf(0.25, -0.55, strike_curve)
			twist_y = 0.56 * strike_curve
			lean_x = -0.25 * strike_curve
		elif _attack_swing_kind == "J3":
			_arm_r.rotation.x = lerpf(0.2, 2.05, strike_curve)
			_arm_l.rotation.x = lerpf(0.2, 1.88, strike_curve)
			lean_x = -0.36 * strike_curve
		elif _attack_swing_kind == "K":
			_arm_r.rotation.x = lerpf(0.2, 1.72, strike_curve)
			_arm_l.rotation.x = lerpf(0.2, 1.56, strike_curve)
			lean_x = -0.26 * strike_curve
		elif _attack_swing_kind == "L":
			if p < 0.35:
				# Fase carga
				var c: float = p / 0.35
				_arm_r.rotation.x = lerpf(0.3, 2.65, c)
				_arm_l.rotation.x = lerpf(0.3, 2.65, c)
				lean_x = 0.22 * c
			else:
				# Fase descarga
				var r_t: float = (p - 0.35) / 0.65
				_arm_r.rotation.x = lerpf(2.65, 0.72, r_t)
				_arm_l.rotation.x = lerpf(2.65, 0.72, r_t)
				lean_x = lerpf(-0.34, 0.0, r_t)
	else:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -leg_swing * 0.65 + 0.26, dt * 12.0)
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, leg_swing * 0.65 + 0.26, dt * 12.0)

	_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, lean_x, dt * 14.0)
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, twist_y, dt * 16.0)
	if _head_pivot != null:
		_head_pivot.rotation.y = lerpf(_head_pivot.rotation.y, -twist_y * 0.65, dt * 14.0)

func _play_glb_if_needed(anim_name: String) -> void:
	if _glb_anim != null and _glb_anim.current_animation != anim_name:
		_glb_anim.play(anim_name)
