extends Node3D

const FighterScript := preload("res://scripts/fighter.gd")
const AiScript := preload("res://scripts/ai_guardian.gd")
const CamScript := preload("res://scripts/camera_rig.gd")
const HudScript := preload("res://scripts/hud.gd")
const AudioScript := preload("res://scripts/audio_sfx.gd")
const VfxScript := preload("res://scripts/vfx_manager.gd")

const ARENA_RADIUS: float = 9.4
const ROUND_TIME_START: float = 99.0

var player: CharacterBody3D
var enemy: CharacterBody3D
var ai_ctrl: Node
var cam: Camera3D
var hud: CanvasLayer
var sfx: Node
var vfx: Node3D

# Referencias de entorno para cambiar calidad grafica en caliente
var _world_env: Environment
var _sun_light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var quality_index: int = 1 # 0 = BAJA, 1 = MEDIA, 2 = ALTA
const QUALITY_NAMES: Array[String] = ["BAJA", "MEDIA", "ALTA"]

var round_num: int = 1
var time_left: float = ROUND_TIME_START
var match_active: bool = false
var _hitstop_end_ms: int = 0
var _combo_count: int = 0
var _combo_window: float = 0.0
var _joy_vec: Vector2 = Vector2.ZERO
var _joy_sprint: bool = false

var _projectiles: Array[Dictionary] = []

func _ready() -> void:
	_setup_input_actions()
	_setup_environment()
	_build_arena()

	sfx = AudioScript.new()
	add_child(sfx)

	vfx = VfxScript.new()
	add_child(vfx)

	cam = CamScript.new()
	cam.fov = 50.0
	cam.current = true
	add_child(cam)

	# Jugador (cyan neon Arena Multiversal + carga opcional res://models/doom.glb)
	player = FighterScript.new()
	player.fighter_name = "DR. VANGUARD"
	player.is_player = true
	player.model_path = "res://models/doom.glb"
	player.primary_color = Color(0.06, 0.36, 0.50)
	player.armor_color = Color(0.56, 0.65, 0.74)
	player.glow_color = Color(0.33, 0.91, 1.0)
	player.arena_radius = ARENA_RADIUS - 0.55
	player.sfx = sfx
	player.vfx = vfx
	add_child(player)

	# Rival CPU · Guardian (magenta/rosa)
	enemy = FighterScript.new()
	enemy.fighter_name = "CPU · GUARDIAN"
	enemy.is_player = false
	enemy.model_path = "res://models/guardian.glb"
	enemy.primary_color = Color(0.46, 0.10, 0.28)
	enemy.armor_color = Color(0.26, 0.28, 0.38)
	enemy.glow_color = Color(1.0, 0.31, 0.64)
	enemy.arena_radius = ARENA_RADIUS - 0.55
	enemy.max_hp = 110.0
	enemy.sfx = sfx
	enemy.vfx = vfx
	add_child(enemy)

	cam.player_node = player
	cam.enemy_node = enemy

	ai_ctrl = AiScript.new()
	ai_ctrl.fighter = enemy
	ai_ctrl.target = player
	add_child(ai_ctrl)

	hud = HudScript.new()
	add_child(hud)

	player.hp_changed.connect(_on_player_hp)
	player.energy_changed.connect(func(c: float, m: float) -> void: hud.set_player_energy(c, m))
	player.attack_performed.connect(_on_attack_performed)
	player.nova_charging.connect(_on_nova_charging)
	player.action_feedback.connect(func(t: String, col: Color, p: Vector3) -> void: hud.spawn_floating_text(t, col, p))
	player.fighter_defeated.connect(_on_fighter_defeated)

	enemy.hp_changed.connect(_on_enemy_hp)
	enemy.energy_changed.connect(func(c: float, m: float) -> void: hud.set_enemy_energy(c, m))
	enemy.attack_performed.connect(_on_attack_performed)
	enemy.nova_charging.connect(_on_nova_charging)
	enemy.action_feedback.connect(func(t: String, col: Color, p: Vector3) -> void: hud.spawn_floating_text(t, col, p))
	enemy.fighter_defeated.connect(_on_fighter_defeated)

	hud.joystick.vector_changed.connect(func(v: Vector2, sp: bool) -> void:
		_joy_vec = v
		_joy_sprint = sp
	)
	hud.start_requested.connect(_start_match)
	hud.restart_requested.connect(_restart_from_zero)
	hud.next_round_requested.connect(_start_next_round)
	hud.pause_toggled.connect(_on_pause_toggled)
	hud.mute_toggled.connect(func(m: bool) -> void: sfx.set_muted(m))
	hud.quality_cycled.connect(_cycle_quality)
	hud.fullscreen_toggled.connect(_toggle_fullscreen)
	hud.dodge_pressed.connect(func() -> void:
		if match_active:
			player.try_dodge()
	)
	hud.attack_pressed.connect(_on_hud_attack)
	hud.skill_became_ready.connect(func(k: String) -> void:
		if match_active and (k == "K" or k == "L" or k == "ESQ"):
			sfx.play("ready", -13.0, 1.15 if k == "L" else 1.0, 90)
	)

	_apply_quality(quality_index)
	_reset_positions()

func _setup_input_actions() -> void:
	_register_keys("move_left", [KEY_A, KEY_LEFT])
	_register_keys("move_right", [KEY_D, KEY_RIGHT])
	_register_keys("move_up", [KEY_W, KEY_UP])
	_register_keys("move_down", [KEY_S, KEY_DOWN])
	_register_keys("run", [KEY_SHIFT])
	_register_keys("dodge", [KEY_SPACE])
	_register_keys("power_j", [KEY_J])
	_register_keys("power_k", [KEY_K])
	_register_keys("power_l", [KEY_L])

func _register_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)

func _setup_environment() -> void:
	_world_env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.06, 0.14)
	sky_mat.sky_horizon_color = Color(0.11, 0.19, 0.34)
	sky_mat.ground_bottom_color = Color(0.02, 0.04, 0.09)
	sky_mat.ground_horizon_color = Color(0.08, 0.14, 0.24)
	sky.sky_material = sky_mat
	_world_env.background_mode = Environment.BG_SKY
	_world_env.sky = sky
	_world_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_world_env.ambient_light_energy = 0.72
	_world_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_world_env.glow_intensity = 0.45
	_world_env.glow_bloom = 0.18

	var we := WorldEnvironment.new()
	we.environment = _world_env
	add_child(we)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-52, 28, 0)
	_sun_light.light_energy = 1.40
	_sun_light.light_color = Color(0.95, 0.97, 1.0)
	add_child(_sun_light)

	_rim_light = DirectionalLight3D.new()
	_rim_light.rotation_degrees = Vector3(-24, -152, 0)
	_rim_light.light_energy = 0.62
	_rim_light.light_color = Color(0.33, 0.88, 1.0)
	add_child(_rim_light)

func _cycle_quality() -> void:
	quality_index = (quality_index + 1) % QUALITY_NAMES.size()
	_apply_quality(quality_index)
	sfx.play("click", -8.0)

func _apply_quality(idx: int) -> void:
	var vp: Viewport = get_viewport()
	if idx == 0:
		# BAJA: maximo FPS en celulares modestos o modelos 3D muy pesados
		vp.scaling_3d_scale = 0.65
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.mesh_lod_threshold = 4.0
		_sun_light.shadow_enabled = false
		_rim_light.visible = false
		_world_env.glow_enabled = false
		_world_env.ambient_light_energy = 0.95
		vfx.vfx_level = 0
	elif idx == 1:
		# MEDIA: equilibrio recomendado para Android/iOS
		vp.scaling_3d_scale = 0.85
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.mesh_lod_threshold = 2.0
		_sun_light.shadow_enabled = true
		_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun_light.directional_shadow_max_distance = 18.0
		_rim_light.visible = true
		_world_env.glow_enabled = false
		_world_env.ambient_light_energy = 0.72
		vfx.vfx_level = 1
	else:
		# ALTA: PC o movil gama alta
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_2X
		vp.mesh_lod_threshold = 0.5
		_sun_light.shadow_enabled = true
		_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun_light.directional_shadow_max_distance = 26.0
		_rim_light.visible = true
		_world_env.glow_enabled = true
		_world_env.ambient_light_energy = 0.65
		vfx.vfx_level = 2

	hud.set_quality_label(QUALITY_NAMES[idx])

func _build_arena() -> void:
	var floor_mi := MeshInstance3D.new()
	var floor_cyl := CylinderMesh.new()
	floor_cyl.top_radius = ARENA_RADIUS
	floor_cyl.bottom_radius = ARENA_RADIUS + 0.85
	floor_cyl.height = 0.8
	floor_cyl.radial_segments = 32
	floor_mi.mesh = floor_cyl
	floor_mi.position = Vector3(0.0, -0.4, 0.0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.09, 0.13, 0.22)
	floor_mat.roughness = 0.42
	floor_mat.metallic = 0.35
	floor_mi.material_override = floor_mat
	add_child(floor_mi)

	# Cuadricula sutil en el suelo (da sensacion de movimiento sin marear)
	var grid_mat := StandardMaterial3D.new()
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_mat.albedo_color = Color(0.22, 0.48, 0.72, 0.34)
	grid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for r in [3.2, 6.2]:
		var g_ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r - 0.06
		tm.outer_radius = r + 0.06
		tm.rings = 32
		tm.ring_segments = 4
		g_ring.mesh = tm
		g_ring.position = Vector3(0.0, 0.025, 0.0)
		g_ring.material_override = grid_mat
		add_child(g_ring)

	# Anillo perimetral cyan/magenta
	var ring_mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = ARENA_RADIUS - 0.18
	ring.outer_radius = ARENA_RADIUS + 0.08
	ring.rings = 32
	ring.ring_segments = 6
	ring_mi.mesh = ring
	ring_mi.position = Vector3(0.0, 0.04, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(0.33, 0.91, 1.0)
	ring_mi.material_override = ring_mat
	add_child(ring_mi)

	# Columnas perimetrales
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.12, 0.17, 0.28)
	pillar_mat.metallic = 0.50
	pillar_mat.roughness = 0.38

	var cap_cyan := StandardMaterial3D.new()
	cap_cyan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cap_cyan.albedo_color = Color(0.33, 0.91, 1.0)
	var cap_pink := StandardMaterial3D.new()
	cap_pink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cap_pink.albedo_color = Color(1.0, 0.31, 0.64)

	for i in range(8):
		var ang: float = float(i) * TAU / 8.0 + PI * 0.125
		var p_pos := Vector3(cos(ang) * (ARENA_RADIUS + 0.92), 0.0, sin(ang) * (ARENA_RADIUS + 0.92))
		var h: float = 4.2 if i % 2 == 0 else 2.9
		var col_mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.84, h, 0.84)
		col_mi.mesh = box
		col_mi.material_override = pillar_mat
		col_mi.position = p_pos + Vector3(0.0, h * 0.5 - 0.3, 0.0)
		col_mi.rotation.y = -ang
		add_child(col_mi)

		var beacon := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.90, 0.18, 0.90)
		beacon.mesh = bm
		beacon.material_override = cap_cyan if i % 2 == 0 else cap_pink
		beacon.position = p_pos + Vector3(0.0, h - 0.32, 0.0)
		beacon.rotation.y = -ang
		add_child(beacon)

func _on_pause_toggled(paused: bool) -> void:
	if paused:
		_clear_hitstop()
	get_tree().paused = paused

func _trigger_hitstop(duration_ms: int) -> void:
	var target_end: int = Time.get_ticks_msec() + duration_ms
	if target_end > _hitstop_end_ms:
		_hitstop_end_ms = target_end
	Engine.time_scale = 0.22

func _clear_hitstop() -> void:
	_hitstop_end_ms = 0
	Engine.time_scale = 1.0

func _start_match() -> void:
	round_num = 1
	_begin_round()

func _restart_from_zero() -> void:
	round_num = 1
	_begin_round()

func _start_next_round() -> void:
	round_num += 1
	_begin_round()

func _begin_round() -> void:
	_clear_hitstop()
	_clear_projectiles()
	_combo_count = 0
	_combo_window = 0.0
	time_left = ROUND_TIME_START
	_reset_positions()
	hud.reset_cooldown_ui()
	match_active = true
	cam.preview_orbit = false
	cam.snap_to_combat()
	ai_ctrl.enabled = true
	ai_ctrl.round_difficulty = 0.85 + float(round_num - 1) * 0.22
	hud.set_round(round_num)
	hud.set_timer(time_left)
	hud.hide_end_screen()
	sfx.play("round_start", -4.0)

func _reset_positions() -> void:
	enemy.max_hp = 100.0 + float(round_num) * 15.0
	player.reset_for_round(Vector3(-2.8, 0.0, 0.0), enemy)
	enemy.reset_for_round(Vector3(2.8, 0.0, 0.0), player)

func _clear_projectiles() -> void:
	for proj in _projectiles:
		var node: Node = proj["node"]
		if is_instance_valid(node):
			node.queue_free()
	_projectiles.clear()

func _on_hud_attack(kind: String) -> void:
	if not match_active:
		return
	if kind == "J":
		player.try_attack_j()
	elif kind == "K":
		player.try_attack_k()
	elif kind == "L":
		player.try_attack_l()

func _process(delta: float) -> void:
	# Hitstop controlado por reloj real (Time.get_ticks_msec) -> nunca congela cooldowns ni se atasca
	if _hitstop_end_ms > 0 and Time.get_ticks_msec() >= _hitstop_end_ms:
		_clear_hitstop()

	if not match_active:
		hud.update_skill_cooldowns(player)
		return

	var inv_scale: float = 1.0 / maxf(Engine.time_scale, 0.08)
	var real_dt: float = minf(delta * inv_scale, 0.05)

	var kb_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var combined: Vector2 = _joy_vec if _joy_vec.length_squared() > 0.01 else kb_vec
	player.move_input = combined
	player.sprint_input = _joy_sprint or Input.is_action_pressed("run")

	if Input.is_action_just_pressed("dodge"):
		player.try_dodge()
	if Input.is_action_just_pressed("power_j"):
		player.try_attack_j()
	if Input.is_action_just_pressed("power_k"):
		player.try_attack_k()
	if Input.is_action_just_pressed("power_l"):
		player.try_attack_l()

	if _combo_window > 0.0:
		_combo_window -= real_dt
		if _combo_window <= 0.0:
			_combo_count = 0

	time_left = maxf(0.0, time_left - real_dt)
	hud.set_timer(time_left)
	hud.update_skill_cooldowns(player)

	# Separacion suave entre luchadores
	var sep: Vector3 = enemy.global_position - player.global_position
	sep.y = 0.0
	var d: float = sep.length()
	if d > 0.001 and d < 1.08:
		var push: Vector3 = (sep / d) * ((1.08 - d) * 0.5)
		player.global_position -= push
		enemy.global_position += push

	_update_projectiles(minf(delta, 0.05))

	if time_left <= 0.0:
		_finish_by_timeout()

func _on_nova_charging(attacker: Node3D) -> void:
	vfx.spawn_charge_sphere(attacker.global_position + Vector3(0.0, 1.15, 0.0), attacker.glow_color, 0.18)
	vfx.spawn_shockwave_ring(attacker.global_position + Vector3(0.0, 0.08, 0.0), attacker.glow_color.lightened(0.25), 2.1, 0.20, false)

func _on_attack_performed(kind: String, attacker: Node3D) -> void:
	var target: CharacterBody3D = enemy if attacker == player else player
	if target == null or not is_instance_valid(target):
		return
	var diff: Vector3 = target.global_position - attacker.global_position
	diff.y = 0.0
	var dist: float = diff.length()
	var dir: Vector3 = diff.normalized() if dist > 0.01 else -attacker.global_transform.basis.z

	if kind.begins_with("J"):
		var tilt: float = 0.35 if kind == "J1" else (-0.35 if kind == "J2" else 0.0)
		var s_mult: float = 1.28 if kind == "J3" else 1.0
		vfx.spawn_slash_arc(attacker.global_position + Vector3(0.0, 1.25, 0.0) + dir * 0.72, attacker.rotation.y, attacker.glow_color, tilt, s_mult)

		var reach: float = 2.95 if kind == "J3" else 2.75
		var dmg: float = 14.0 if kind == "J3" else 9.0
		var knock: float = 7.8 if kind == "J3" else 3.4
		if dist <= reach:
			var hit_ok: bool = target.take_damage(dmg, dir, knock, 0.26 if kind == "J3" else 0.14)
			if hit_ok:
				sfx.play("hit_finisher" if kind == "J3" else "hit_light", -3.8, randf_range(0.95, 1.06))
				cam.add_shake(0.30 if kind == "J3" else 0.12)
				var hit_pos: Vector3 = target.global_position + Vector3(0.0, 1.2, 0.0)
				vfx.spawn_shockwave_ring(hit_pos, attacker.glow_color, 1.35 if kind == "J3" else 0.85, 0.22, kind == "J3")
				vfx.spawn_sparks(hit_pos, attacker.glow_color, 12 if kind == "J3" else 7, 2.8 if kind == "J3" else 1.9)
				if attacker == player:
					_register_player_hit()
				if kind == "J3":
					_trigger_hitstop(55)
	elif kind == "K":
		_spawn_orb(attacker, target, dir)
	elif kind == "L":
		var origin: Vector3 = attacker.global_position + Vector3(0.0, 0.15, 0.0)
		vfx.spawn_nova_pillar(attacker.global_position, attacker.glow_color)
		vfx.spawn_shockwave_ring(origin, attacker.glow_color, 5.2, 0.44, true)
		vfx.spawn_sparks(attacker.global_position + Vector3(0.0, 1.0, 0.0), attacker.glow_color, 16, 4.4)
		cam.add_shake(0.45)
		if dist <= 4.95:
			var hit_ok: bool = target.take_damage(26.0, dir, 10.8, 0.36)
			if hit_ok:
				_trigger_hitstop(65)
				if attacker == player:
					_register_player_hit()

func _spawn_orb(attacker: Node3D, target: CharacterBody3D, dir: Vector3) -> void:
	var root_orb := Node3D.new()
	root_orb.global_position = attacker.global_position + Vector3(0.0, 1.25, 0.0) + dir * 0.9

	var core := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.28
	sph.height = 0.56
	sph.radial_segments = 12
	sph.rings = 6
	core.mesh = sph
	var mat_core := StandardMaterial3D.new()
	mat_core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_core.albedo_color = attacker.glow_color.lightened(0.45)
	core.material_override = mat_core
	root_orb.add_child(core)

	var halo := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.44
	hs.height = 0.88
	hs.radial_segments = 12
	hs.rings = 6
	halo.mesh = hs
	var mat_halo := StandardMaterial3D.new()
	mat_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_halo.albedo_color = Color(attacker.glow_color.r, attacker.glow_color.g, attacker.glow_color.b, 0.42)
	mat_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.material_override = mat_halo
	root_orb.add_child(halo)

	add_child(root_orb)
	vfx.spawn_shockwave_ring(root_orb.global_position, attacker.glow_color, 1.15, 0.20, false)

	_projectiles.append({
		"node": root_orb,
		"dir": dir,
		"speed": 13.0,
		"life": 1.65,
		"trail": 0.0,
		"target": target,
		"attacker": attacker,
		"color": attacker.glow_color
	})

func _update_projectiles(dt: float) -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		var p: Dictionary = _projectiles[i]
		var node: Node3D = p["node"]
		if not is_instance_valid(node):
			_projectiles.remove_at(i)
			continue

		var target: CharacterBody3D = p["target"]
		var dir: Vector3 = p["dir"]
		# Guiado suave lateral para que el orbe K sea satisfactorio en celular
		if target != null and is_instance_valid(target) and target.alive:
			var to_t: Vector3 = target.global_position + Vector3(0.0, 1.25, 0.0) - node.global_position
			to_t.y = 0.0
			if to_t.length_squared() > 0.2:
				dir = dir.lerp(to_t.normalized(), dt * 2.2).normalized()
				p["dir"] = dir

		var spd: float = float(p["speed"])
		node.global_position += dir * spd * dt
		p["life"] = float(p["life"]) - dt

		var trail_t: float = float(p["trail"]) - dt
		if trail_t <= 0.0:
			p["trail"] = 0.045
			vfx.spawn_trail_orb(node.global_position, p["color"], 0.19)
		else:
			p["trail"] = trail_t

		var attacker: Node3D = p["attacker"]
		var hit_dist: float = Vector2(node.global_position.x - target.global_position.x, node.global_position.z - target.global_position.z).length()
		if hit_dist < 1.0:
			var hit_ok: bool = target.take_damage(17.0, dir, 6.8, 0.24)
			sfx.play("orb_explode", -3.5, randf_range(0.95, 1.06))
			vfx.spawn_shockwave_ring(node.global_position, p["color"], 2.1, 0.30, true)
			vfx.spawn_sparks(node.global_position, p["color"], 12, 3.0)
			if hit_ok:
				cam.add_shake(0.28)
				if attacker == player:
					_register_player_hit()
			node.queue_free()
			_projectiles.remove_at(i)
		elif float(p["life"]) <= 0.0:
			vfx.spawn_shockwave_ring(node.global_position, p["color"], 1.1, 0.20, false)
			node.queue_free()
			_projectiles.remove_at(i)

func _register_player_hit() -> void:
	_combo_count += 1
	_combo_window = 2.8
	hud.show_combo(_combo_count)

func _on_player_hp(cur: float, max_v: float, _dmg: float) -> void:
	hud.set_player_hp(cur, max_v)

func _on_enemy_hp(cur: float, max_v: float, _dmg: float) -> void:
	hud.set_enemy_hp(cur, max_v)

func _on_fighter_defeated(who: Node3D) -> void:
	if not match_active:
		return
	match_active = false
	ai_ctrl.enabled = false
	_clear_hitstop()
	vfx.spawn_shockwave_ring(who.global_position + Vector3(0.0, 0.6, 0.0), who.glow_color, 4.0, 0.50, true)
	vfx.spawn_sparks(who.global_position + Vector3(0.0, 1.0, 0.0), who.glow_color, 18, 4.0)
	if who == enemy:
		sfx.play("victory", -3.0)
		hud.show_end_screen(true, "VICTORIA", "Has derrotado a CPU · GUARDIAN (Round %02d)." % round_num)
	else:
		sfx.play("defeat", -3.0)
		hud.show_end_screen(false, "DERROTA", "CPU · GUARDIAN domino el Round %02d." % round_num)

func _finish_by_timeout() -> void:
	match_active = false
	ai_ctrl.enabled = false
	_clear_hitstop()
	var p_pct: float = player.hp / maxf(player.max_hp, 1.0)
	var e_pct: float = enemy.hp / maxf(enemy.max_hp, 1.0)
	if p_pct >= e_pct:
		sfx.play("victory", -3.0)
		hud.show_end_screen(true, "VICTORIA", "Tiempo agotado · mayor vida restante.")
	else:
		sfx.play("defeat", -3.0)
		hud.show_end_screen(false, "DERROTA", "Tiempo agotado · el Guardian conservo mas vida.")

func _toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
