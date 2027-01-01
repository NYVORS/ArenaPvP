extends Button

signal became_ready(key_name: String)

var key_label: String = "J"
var title_label: String = "GOLPE"
var energy_cost: float = 0.0
var accent: Color = Color(0.33, 0.91, 1.0)

var cd_ratio: float = 0.0
var cd_seconds: float = 0.0
var is_cooling: bool = false
var has_energy: bool = true
var is_held: bool = false

var _was_cooling: bool = false
var _last_tenth: int = -1
var _ready_pulse: float = 0.0

func _ready() -> void:
	text = ""
	action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	flat = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	button_down.connect(_on_down)
	button_up.connect(_on_up)

func _process(delta: float) -> void:
	if _ready_pulse > 0.0:
		_ready_pulse = maxf(0.0, _ready_pulse - delta * 2.8)
		queue_redraw()

func _on_down() -> void:
	if not disabled:
		is_held = true
		queue_redraw()

func _on_up() -> void:
	if is_held:
		is_held = false
		queue_redraw()

func force_reset() -> void:
	cd_ratio = 0.0
	cd_seconds = 0.0
	is_cooling = false
	_was_cooling = false
	_last_tenth = -1
	has_energy = true
	is_held = false
	_ready_pulse = 0.0
	disabled = false
	queue_redraw()

func update_state(ratio: float, seconds: float, enough_energy: bool) -> void:
	var new_sec: float = maxf(seconds, 0.0)
	var new_cooling: bool = new_sec > 0.001
	var new_ratio: float = clampf(ratio, 0.0, 1.0) if new_cooling else 0.0
	var new_tenth: int = int(ceilf(new_sec * 10.0)) if new_cooling else 0

	# Detecta transicion a LISTO para forzar limpieza total y pulso visual
	if _was_cooling and not new_cooling:
		_ready_pulse = 1.0
		became_ready.emit(key_label)

	var needs_redraw: bool = (
		new_cooling != is_cooling
		or new_tenth != _last_tenth
		or enough_energy != has_energy
		or absf(new_ratio - cd_ratio) > 0.004
	)

	cd_seconds = new_sec if new_cooling else 0.0
	cd_ratio = new_ratio
	is_cooling = new_cooling
	_was_cooling = new_cooling
	_last_tenth = new_tenth
	has_energy = enough_energy

	var should_disable: bool = is_cooling or not has_energy
	disabled = should_disable
	# Evita el bug de boton hundido cuando disabled=true corta button_up en Godot
	if should_disable and is_held:
		is_held = false
		needs_redraw = true

	if needs_redraw:
		queue_redraw()

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.46
	var usable: bool = not is_cooling and has_energy
	var scale_boost: float = 0.91 if is_held else 1.0
	var draw_r: float = r * scale_boost

	# Halo sutil al terminar recarga
	if _ready_pulse > 0.01:
		var halo_r: float = r + (1.0 - _ready_pulse) * 10.0
		draw_arc(center, halo_r, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, _ready_pulse * 0.78), 3.2, true)

	# Fondo circular
	var bg: Color = Color(0.06, 0.11, 0.20, 0.84) if usable else Color(0.05, 0.07, 0.12, 0.74)
	if is_held and usable:
		bg = Color(accent.r * 0.40, accent.g * 0.40, accent.b * 0.40, 0.95)
	draw_circle(center, draw_r, bg)

	# Relleno radial de cooldown tipo reloj
	if is_cooling:
		var steps: int = 24
		var end_angle: float = -PI * 0.5 + TAU * cd_ratio
		var pts := PackedVector2Array()
		pts.append(center)
		for i in range(steps + 1):
			var a: float = lerpf(-PI * 0.5, end_angle, float(i) / float(steps))
			pts.append(center + Vector2(cos(a), sin(a)) * (draw_r - 2.0))
		draw_colored_polygon(pts, Color(0.02, 0.03, 0.07, 0.68))
		draw_arc(center, draw_r - 1.5, -PI * 0.5, end_angle, 28, Color(0.98, 0.64, 0.24, 0.90), 3.8, true)

	# Anillo exterior
	var ring_col: Color = accent if usable else Color(0.45, 0.50, 0.58, 0.40)
	if not has_energy and not is_cooling:
		ring_col = Color(0.96, 0.34, 0.42, 0.62)
	draw_arc(center, draw_r, 0.0, TAU, 40, ring_col, 3.0 if usable else 2.0, true)

	var font: Font = get_theme_default_font()
	if font == null:
		return

	if is_cooling:
		var shown_sec: float = maxf(0.1, ceilf(cd_seconds * 10.0) / 10.0)
		var sec_txt: String = "%.1f" % shown_sec
		var sz_cd: int = maxi(16, int(draw_r * 0.46))
		var tw_cd: float = font.get_string_size(sec_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, sz_cd).x
		draw_string(font, Vector2(center.x - tw_cd * 0.5, center.y + sz_cd * 0.34), sec_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz_cd, Color(1.0, 0.92, 0.72))
	else:
		var k_sz: int = maxi(16, int(draw_r * 0.42))
		var t_sz: int = maxi(11, int(draw_r * 0.24))
		var col_k: Color = Color(0.97, 0.99, 1.0) if usable else Color(0.62, 0.66, 0.74)
		var col_t: Color = accent.lightened(0.24) if usable else Color(0.54, 0.58, 0.66)
		var tw_k: float = font.get_string_size(key_label, HORIZONTAL_ALIGNMENT_CENTER, -1, k_sz).x
		var tw_t: float = font.get_string_size(title_label, HORIZONTAL_ALIGNMENT_CENTER, -1, t_sz).x
		draw_string(font, Vector2(center.x - tw_k * 0.5, center.y + 2.0), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, k_sz, col_k)
		draw_string(font, Vector2(center.x - tw_t * 0.5, center.y + t_sz + 5.0), title_label, HORIZONTAL_ALIGNMENT_LEFT, -1, t_sz, col_t)

	# Coste de energia superior
	if energy_cost > 0.0:
		var c_txt: String = str(int(energy_cost))
		var c_sz: int = 11
		var cw: float = font.get_string_size(c_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, c_sz).x
		var badge_pos := Vector2(center.x, center.y - draw_r + 3.0)
		draw_circle(badge_pos, 9.5, Color(0.08, 0.14, 0.24, 0.94))
		draw_arc(badge_pos, 9.5, 0.0, TAU, 16, Color(0.32, 0.80, 1.0, 0.88) if has_energy else Color(0.96, 0.36, 0.38, 0.90), 1.4, true)
		draw_string(font, Vector2(badge_pos.x - cw * 0.5, badge_pos.y + 4.0), c_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, c_sz, Color(0.86, 0.96, 1.0) if has_energy else Color(1.0, 0.58, 0.58))
