extends Camera3D

var player_node: Node3D = null
var enemy_node: Node3D = null
var orbit_angle: float = 0.0
var preview_orbit: bool = true

# Ajustes para seguimiento comodo y sin mareos
const BASE_DISTANCE: float = 8.9
const MAX_DISTANCE: float = 10.9
const BASE_HEIGHT: float = 4.55
const MAX_HEIGHT: float = 5.35
const ENEMY_PULL_WEIGHT: float = 0.28
const MAX_ENEMY_PULL: float = 2.45
const MAX_SIDE_BIAS: float = 1.05

var _smooth_focus: Vector3 = Vector3(0.0, 1.25, 0.0)
var _smooth_dist: float = BASE_DISTANCE
var _smooth_height: float = BASE_HEIGHT
var _smooth_side_x: float = 0.0
var _smooth_pos: Vector3 = Vector3(0.0, 4.55, 9.0)
var _initialized: bool = false
var _shake: float = 0.0

func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 0.55)

func snap_to_combat() -> void:
	if player_node == null:
		return
	var p_pos: Vector3 = player_node.global_position
	_smooth_focus = p_pos + Vector3(0.0, 1.25, 0.0)
	_smooth_dist = BASE_DISTANCE
	_smooth_height = BASE_HEIGHT
	_smooth_side_x = 0.0
	_smooth_pos = _smooth_focus + Vector3(0.0, _smooth_height, _smooth_dist)
	global_position = _smooth_pos
	_initialized = true
	look_at(_smooth_focus, Vector3.UP)

func _physics_process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if player_node == null:
		return

	# Decay rapido y micro-shake en h_offset/v_offset (no rompe look_at ni angulo!)
	_shake = maxf(0.0, _shake - dt * 3.8)
	if _shake > 0.01:
		h_offset = randf_range(-1.0, 1.0) * _shake * 0.22
		v_offset = randf_range(-1.0, 1.0) * _shake * 0.16
	else:
		h_offset = 0.0
		v_offset = 0.0

	var p_pos: Vector3 = player_node.global_position
	var e_pos: Vector3 = enemy_node.global_position if enemy_node != null else p_pos

	if not _initialized:
		_smooth_focus = (p_pos + e_pos) * 0.5 + Vector3(0.0, 1.25, 0.0)
		_smooth_pos = _smooth_focus + Vector3(0.0, BASE_HEIGHT, BASE_DISTANCE)
		global_position = _smooth_pos
		_initialized = true

	if preview_orbit:
		# Orbita tranquila solo en la pantalla inicial antes de jugar
		orbit_angle += dt * 0.20
		var mid: Vector3 = (p_pos + e_pos) * 0.5 + Vector3(0.0, 1.25, 0.0)
		var desired_preview: Vector3 = mid + Vector3(sin(orbit_angle) * 7.8, 3.3, cos(orbit_angle) * 7.8)
		var k_p: float = 1.0 - exp(-3.5 * dt)
		_smooth_focus = _smooth_focus.lerp(mid, k_p)
		_smooth_pos = _smooth_pos.lerp(desired_preview, k_p)
		global_position = _smooth_pos
		if global_position.distance_squared_to(_smooth_focus) > 0.04:
			look_at(_smooth_focus, Vector3.UP)
		return

	# --- MODO COMBATE ESTABLE ---
	# 1) Sigue principalmente al jugador; el rival solo jala levemente el encuadre (con tope)
	var to_enemy: Vector3 = e_pos - p_pos
	to_enemy.y = 0.0
	var span: float = to_enemy.length()
	var pull: Vector3 = to_enemy * ENEMY_PULL_WEIGHT
	if pull.length() > MAX_ENEMY_PULL:
		pull = pull.normalized() * MAX_ENEMY_PULL
	var target_focus: Vector3 = p_pos + pull + Vector3(0.0, 1.28, 0.0)

	# 2) Zoom con zona muerta (entre 0 y 6.2m NO cambia la distancia: cero mareo!)
	var excess_span: float = maxf(0.0, span - 6.2)
	var zoom_t: float = clampf(excess_span / 6.8, 0.0, 1.0)
	var target_dist: float = lerpf(BASE_DISTANCE, MAX_DISTANCE, zoom_t)
	var target_height: float = lerpf(BASE_HEIGHT, MAX_HEIGHT, zoom_t)

	# 3) Micro-sesgo lateral suavizado (+-1.05m maximo): JAMAS gira 180 grados!
	var target_side_x: float = clampf(to_enemy.x * 0.14, -MAX_SIDE_BIAS, MAX_SIDE_BIAS)

	var k_focus: float = 1.0 - exp(-4.8 * dt)
	var k_zoom: float = 1.0 - exp(-1.8 * dt)
	var k_pos: float = 1.0 - exp(-4.2 * dt)

	_smooth_focus = _smooth_focus.lerp(target_focus, k_focus)
	_smooth_dist = lerpf(_smooth_dist, target_dist, k_zoom)
	_smooth_height = lerpf(_smooth_height, target_height, k_zoom)
	_smooth_side_x = lerpf(_smooth_side_x, target_side_x, k_zoom)

	# Siempre desde el lado +Z mirando hacia -Z: los controles del joystick nunca se invierten
	var desired_pos: Vector3 = Vector3(
		_smooth_focus.x + _smooth_side_x,
		_smooth_focus.y + _smooth_height - 1.28,
		_smooth_focus.z + _smooth_dist
	)
	_smooth_pos = _smooth_pos.lerp(desired_pos, k_pos)
	global_position = _smooth_pos

	if global_position.distance_squared_to(_smooth_focus) > 0.04:
		look_at(_smooth_focus, Vector3.UP)
