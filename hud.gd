extends CanvasLayer

signal start_requested
signal restart_requested
signal next_round_requested
signal pause_toggled(paused: bool)
signal mute_toggled(muted: bool)
signal quality_cycled
signal fullscreen_toggled
signal dodge_pressed
signal attack_pressed(kind: String)
signal skill_became_ready(key_name: String)

const VirtualJoystickScript := preload("res://scripts/virtual_joystick.gd")
const SkillButtonScript := preload("res://scripts/skill_button.gd")

var joystick: Control
var btn_dodge: Button
var btn_j: Button
var btn_k: Button
var btn_l: Button

var _safe_margin: MarginContainer
var _hp1_bar: ProgressBar
var _hp1_ghost: ProgressBar
var _hp1_txt: Label
var _en1_bar: ProgressBar
var _hp2_bar: ProgressBar
var _hp2_ghost: ProgressBar
var _hp2_txt: Label
var _en2_bar: ProgressBar

var _round_lbl: Label
var _timer_lbl: Label
var _combo_lbl: Label
var _btn_mute: Button
var _btn_help: Button
var _btn_pause: Button
var _btn_full: Button
var _btn_quality_pause: Button
var _btn_quality_start: Button

var _start_overlay: Control
var _pause_overlay: Control
var _help_overlay: Control
var _credits_overlay: Control
var _end_overlay: Control
var _end_title: Label
var _end_sub: Label
var _btn_end_primary: Button
var _btn_end_retry: Button

var _floating_layer: Control
var _hp1_target: float = 100.0
var _hp2_target: float = 100.0
var _hp1_ghost_val: float = 100.0
var _hp2_ghost_val: float = 100.0
var _combo_timer: float = 0.0
var _is_muted: bool = false
var _end_won: bool = false

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	if _hp1_ghost_val > _hp1_target:
		_hp1_ghost_val = maxf(_hp1_target, _hp1_ghost_val - dt * 28.0)
		_hp1_ghost.value = _hp1_ghost_val
	else:
		_hp1_ghost_val = _hp1_target
		_hp1_ghost.value = _hp1_ghost_val

	if _hp2_ghost_val > _hp2_target:
		_hp2_ghost_val = maxf(_hp2_target, _hp2_ghost_val - dt * 28.0)
		_hp2_ghost.value = _hp2_ghost_val
	else:
		_hp2_ghost_val = _hp2_target
		_hp2_ghost.value = _hp2_ghost_val

	if _combo_timer > 0.0:
		_combo_timer -= dt
		if _combo_timer <= 0.0:
			_combo_lbl.visible = false

func _make_style(bg: Color, border: Color, radius: int = 12, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb

func _build_ui() -> void:
	_floating_layer = Control.new()
	_floating_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_floating_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_floating_layer)

	_safe_margin = MarginContainer.new()
	_safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_margin)

	var root_ctrl := Control.new()
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_child(root_ctrl)

	# --- BARRA SUPERIOR ---
	var top_hbox := HBoxContainer.new()
	top_hbox.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_hbox.custom_minimum_size = Vector2(0, 76)
	top_hbox.add_theme_constant_override("separation", 12)
	top_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(top_hbox)

	var p1_box := _create_fighter_bar(true)
	p1_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(p1_box)

	var center_panel := PanelContainer.new()
	center_panel.add_theme_stylebox_override("panel", _make_style(Color(0.05, 0.09, 0.17, 0.84), Color(0.33, 0.85, 1.0, 0.35), 14, 1))
	center_panel.custom_minimum_size = Vector2(196, 72)
	center_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_hbox.add_child(center_panel)

	var center_v := VBoxContainer.new()
	center_v.alignment = BoxContainer.ALIGNMENT_CENTER
	center_v.add_theme_constant_override("separation", 2)
	center_panel.add_child(center_v)

	_round_lbl = Label.new()
	_round_lbl.text = "ROUND 01 · VS IA"
	_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_lbl.add_theme_font_size_override("font_size", 11)
	_round_lbl.add_theme_color_override("font_color", Color(0.45, 0.90, 1.0))
	center_v.add_child(_round_lbl)

	_timer_lbl = Label.new()
	_timer_lbl.text = "99"
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_size_override("font_size", 24)
	_timer_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	center_v.add_child(_timer_lbl)

	var quick_row := HBoxContainer.new()
	quick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quick_row.add_theme_constant_override("separation", 4)
	center_v.add_child(quick_row)

	_btn_help = _make_icon_btn("?", "Ayuda")
	_btn_help.pressed.connect(func() -> void: _help_overlay.visible = true)
	quick_row.add_child(_btn_help)

	_btn_mute = _make_icon_btn("SFX", "Audio")
	_btn_mute.pressed.connect(_on_mute_clicked)
	quick_row.add_child(_btn_mute)

	_btn_full = _make_icon_btn("[ ]", "Pantalla completa")
	_btn_full.pressed.connect(func() -> void: fullscreen_toggled.emit())
	quick_row.add_child(_btn_full)

	_btn_pause = _make_icon_btn("II", "Pausa y Calidad")
	_btn_pause.pressed.connect(func() -> void: _set_paused(true))
	quick_row.add_child(_btn_pause)

	var p2_box := _create_fighter_bar(false)
	p2_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(p2_box)

	_combo_lbl = Label.new()
	_combo_lbl.text = "2 GOLPES!"
	_combo_lbl.visible = false
	_combo_lbl.add_theme_font_size_override("font_size", 22)
	_combo_lbl.add_theme_color_override("font_color", Color(0.34, 0.95, 1.0))
	_combo_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_combo_lbl.position = Vector2(20, 96)
	root_ctrl.add_child(_combo_lbl)

	# --- CONTROLES TACTILES ERGONOMICOS ---
	joystick = VirtualJoystickScript.new()
	joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joystick.offset_left = 18
	joystick.offset_bottom = -16
	joystick.offset_right = 178
	joystick.offset_top = -176
	root_ctrl.add_child(joystick)

	var right_cluster := Control.new()
	right_cluster.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_cluster.offset_left = -286
	right_cluster.offset_top = -236
	right_cluster.offset_right = -10
	right_cluster.offset_bottom = -10
	right_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(right_cluster)

	# Cooldowns mostrados en codigo: J = 1.0s | ESQ = 3.0s | K = 3.5s | L = 5.0s
	btn_j = _make_skill_btn("J", "GOLPE", 6.0, Color(0.33, 0.91, 1.0), Vector2(92, 92), Vector2(162, 122))
	btn_j.button_down.connect(func() -> void: attack_pressed.emit("J"))
	btn_j.became_ready.connect(func(k: String) -> void: skill_became_ready.emit(k))
	right_cluster.add_child(btn_j)

	btn_k = _make_skill_btn("K", "ORBE", 22.0, Color(0.28, 0.72, 1.0), Vector2(80, 80), Vector2(68, 132))
	btn_k.button_down.connect(func() -> void: attack_pressed.emit("K"))
	btn_k.became_ready.connect(func(k: String) -> void: skill_became_ready.emit(k))
	right_cluster.add_child(btn_k)

	btn_l = _make_skill_btn("L", "NOVA", 40.0, Color(1.0, 0.35, 0.66), Vector2(84, 84), Vector2(148, 22))
	btn_l.button_down.connect(func() -> void: attack_pressed.emit("L"))
	btn_l.became_ready.connect(func(k: String) -> void: skill_became_ready.emit(k))
	right_cluster.add_child(btn_l)

	btn_dodge = _make_skill_btn("ESQ", "DASH", 18.0, Color(0.76, 0.90, 1.0), Vector2(72, 72), Vector2(20, 48))
	btn_dodge.button_down.connect(func() -> void: dodge_pressed.emit())
	btn_dodge.became_ready.connect(func(k: String) -> void: skill_became_ready.emit(k))
	right_cluster.add_child(btn_dodge)

	_build_start_overlay()
	_build_pause_overlay()
	_build_help_overlay()
	_build_credits_overlay()
	_build_end_overlay()

func _create_fighter_bar(is_p1: bool) -> PanelContainer:
	var card := PanelContainer.new()
	var accent: Color = Color(0.33, 0.91, 1.0) if is_p1 else Color(1.0, 0.31, 0.64)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.05, 0.09, 0.16, 0.80), Color(accent.r, accent.g, accent.b, 0.32), 12, 1))
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)

	var header := HBoxContainer.new()
	v.add_child(header)

	var name_lbl := Label.new()
	name_lbl.text = "DR. VANGUARD" if is_p1 else "CPU · GUARDIAN"
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", accent)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not is_p1:
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var hp_txt := Label.new()
	hp_txt.text = "100"
	hp_txt.custom_minimum_size = Vector2(40, 0)
	hp_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_p1 else HORIZONTAL_ALIGNMENT_LEFT
	hp_txt.add_theme_font_size_override("font_size", 14)
	hp_txt.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	if is_p1:
		header.add_child(name_lbl)
		header.add_child(hp_txt)
	else:
		header.add_child(hp_txt)
		header.add_child(name_lbl)

	var hp_wrap := Control.new()
	hp_wrap.custom_minimum_size = Vector2(0, 14)
	v.add_child(hp_wrap)

	var ghost := ProgressBar.new()
	ghost.show_percentage = false
	ghost.max_value = 100.0
	ghost.value = 100.0
	ghost.set_anchors_preset(Control.PRESET_FULL_RECT)
	ghost.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	ghost.add_theme_stylebox_override("background", _make_style(Color(0.08, 0.12, 0.20, 0.92), Color(0.35, 0.45, 0.58, 0.24), 6, 1))
	ghost.add_theme_stylebox_override("fill", _make_style(Color(1.0, 0.80, 0.34, 0.86), Color(0, 0, 0, 0), 6, 0))
	hp_wrap.add_child(ghost)

	var hp_bar := ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	hp_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	hp_bar.add_theme_stylebox_override("background", _make_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 6, 0))
	hp_bar.add_theme_stylebox_override("fill", _make_style(accent, Color(0, 0, 0, 0), 6, 0))
	hp_wrap.add_child(hp_bar)

	var en_bar := ProgressBar.new()
	en_bar.show_percentage = false
	en_bar.custom_minimum_size = Vector2(0, 8)
	en_bar.max_value = 100.0
	en_bar.value = 100.0
	en_bar.fill_mode = ProgressBar.FILL_BEGIN_TO_END if is_p1 else ProgressBar.FILL_END_TO_BEGIN
	en_bar.add_theme_stylebox_override("background", _make_style(Color(0.06, 0.10, 0.16, 0.90), Color(0.25, 0.45, 0.65, 0.22), 4, 1))
	en_bar.add_theme_stylebox_override("fill", _make_style(Color(0.32, 0.94, 0.68) if is_p1 else Color(1.0, 0.64, 0.36), Color(0, 0, 0, 0), 4, 0))
	v.add_child(en_bar)

	if is_p1:
		_hp1_bar = hp_bar
		_hp1_ghost = ghost
		_hp1_txt = hp_txt
		_en1_bar = en_bar
	else:
		_hp2_bar = hp_bar
		_hp2_ghost = ghost
		_hp2_txt = hp_txt
		_en2_bar = en_bar

	return card

func _make_skill_btn(key_txt: String, title_txt: String, cost: float, accent: Color, sz: Vector2, pos: Vector2) -> Button:
	var b: Button = SkillButtonScript.new()
	b.key_label = key_txt
	b.title_label = title_txt
	b.energy_cost = cost
	b.accent = accent
	b.custom_minimum_size = sz
	b.size = sz
	b.position = pos
	return b

func _make_icon_btn(label_txt: String, tip: String) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(38, 24)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	b.add_theme_stylebox_override("normal", _make_style(Color(0.10, 0.16, 0.28, 0.92), Color(0.45, 0.72, 0.94, 0.38), 6, 1))
	b.add_theme_stylebox_override("hover", _make_style(Color(0.16, 0.26, 0.44, 0.96), Color(0.65, 0.88, 1.0, 0.62), 6, 1))
	b.add_theme_stylebox_override("pressed", _make_style(Color(0.14, 0.56, 0.66, 0.96), Color(0.45, 0.96, 1.0, 0.85), 6, 1))
	return b

func _make_primary_btn(label_txt: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(180, 44)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color(0.97, 0.99, 1.0))
	b.add_theme_stylebox_override("normal", _make_style(bg, bg.lightened(0.32), 10, 2))
	b.add_theme_stylebox_override("hover", _make_style(bg.lightened(0.10), bg.lightened(0.45), 10, 2))
	b.add_theme_stylebox_override("pressed", _make_style(bg.darkened(0.12), bg.lightened(0.45), 10, 2))
	return b

func _make_backdrop() -> ColorRect:
	var cr := ColorRect.new()
	cr.set_anchors_preset(Control.PRESET_FULL_RECT)
	cr.color = Color(0.03, 0.05, 0.11, 0.72)
	return cr

func _build_start_overlay() -> void:
	_start_overlay = _make_backdrop()
	add_child(_start_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(450, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.05, 0.10, 0.19, 0.95), Color(0.33, 0.91, 1.0, 0.65), 18, 2))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	card.add_child(v)

	var badge := Label.new()
	badge.text = "ARENA 3D v2 · PROTOTIPO MOVIL VS IA"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 12)
	badge.add_theme_color_override("font_color", Color(0.33, 0.91, 1.0))
	v.add_child(badge)

	var title := Label.new()
	title.text = "DUELO DE GUARDIANES"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	v.add_child(title)

	var info := Label.new()
	info.text = "Izquierda: joystick virtual (inclina a fondo para correr).\nDerecha: J (1s combo) · ESQ (3s dash) · K (3.5s orbe) · L (5s nova).\nPC: WASD · SHIFT · ESPACIO · J / K / L."
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 13)
	info.add_theme_color_override("font_color", Color(0.82, 0.89, 0.97))
	v.add_child(info)

	var play_btn := _make_primary_btn("JUGAR", Color(0.08, 0.56, 0.68))
	play_btn.pressed.connect(func() -> void:
		_start_overlay.visible = false
		start_requested.emit()
	)
	v.add_child(play_btn)

	_btn_quality_start = _make_primary_btn("CALIDAD: MEDIA", Color(0.14, 0.24, 0.38))
	_btn_quality_start.custom_minimum_size = Vector2(180, 36)
	_btn_quality_start.add_theme_font_size_override("font_size", 13)
	_btn_quality_start.pressed.connect(func() -> void: quality_cycled.emit())
	v.add_child(_btn_quality_start)

	var credits_btn := _make_primary_btn("CREDITOS (CC-BY-4.0)", Color(0.12, 0.18, 0.30))
	credits_btn.custom_minimum_size = Vector2(180, 32)
	credits_btn.add_theme_font_size_override("font_size", 12)
	credits_btn.pressed.connect(func() -> void: _credits_overlay.visible = true)
	v.add_child(credits_btn)

func _build_pause_overlay() -> void:
	_pause_overlay = _make_backdrop()
	_pause_overlay.visible = false
	add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(330, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.11, 0.20, 0.96), Color(0.45, 0.78, 1.0, 0.55), 16, 2))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	card.add_child(v)

	var t := Label.new()
	t.text = "PAUSA"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	v.add_child(t)

	var resume_b := _make_primary_btn("REANUDAR", Color(0.08, 0.56, 0.68))
	resume_b.pressed.connect(func() -> void: _set_paused(false))
	v.add_child(resume_b)

	_btn_quality_pause = _make_primary_btn("CALIDAD: MEDIA", Color(0.18, 0.30, 0.48))
	_btn_quality_pause.pressed.connect(func() -> void: quality_cycled.emit())
	v.add_child(_btn_quality_pause)

	var retry_b := _make_primary_btn("REINICIAR", Color(0.24, 0.26, 0.42))
	retry_b.pressed.connect(func() -> void:
		_set_paused(false)
		restart_requested.emit()
	)
	v.add_child(retry_b)

	var cred_b := _make_primary_btn("CREDITOS", Color(0.14, 0.20, 0.32))
	cred_b.pressed.connect(func() -> void: _credits_overlay.visible = true)
	v.add_child(cred_b)

func _build_help_overlay() -> void:
	_help_overlay = _make_backdrop()
	_help_overlay.visible = false
	add_child(_help_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.11, 0.20, 0.96), Color(0.33, 0.91, 1.0, 0.58), 16, 2))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var t := Label.new()
	t.text = "OBJETIVO Y PODERES"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(0.33, 0.91, 1.0))
	v.add_child(t)

	var body := Label.new()
	body.text = "Derrota a CPU · GUARDIAN antes de que termine el reloj.\n• J (1.0 s · 6 en.): Combo 3 golpes con tajo de energia.\n• ESQ (3.0 s · 18 en.): Dash con rastro e invulnerabilidad.\n• K (3.5 s · 22 en.): Orbe guiado con explosion.\n• L (5.0 s · 40 en.): Nova expansiva con pilar de luz.\n\nUsa PAUSA (II) -> CALIDAD para cambiar BAJA / MEDIA / ALTA."
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color(0.84, 0.90, 0.97))
	v.add_child(body)

	var close_b := _make_primary_btn("CERRAR", Color(0.14, 0.44, 0.62))
	close_b.pressed.connect(func() -> void: _help_overlay.visible = false)
	v.add_child(close_b)

func _build_credits_overlay() -> void:
	_credits_overlay = _make_backdrop()
	_credits_overlay.visible = false
	add_child(_credits_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(430, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.11, 0.20, 0.98), Color(0.95, 0.72, 0.30, 0.62), 16, 2))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	var t := Label.new()
	t.text = "CREDITOS Y LICENCIAS"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", Color(1.0, 0.84, 0.44))
	v.add_child(t)

	var body := Label.new()
	body.text = "Modelo 3D externo opcional (res://models/doom.glb):\n\"D.r Doom\" por photon (that one larry) en Sketchfab.\nLicencia: CC-BY-4.0 (mantener esta atribucion visible).\n\nNota: Antes de publicar comercialmente en Google Play o App Store, sustituye modelos con marca registrada por disenos originales."
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	v.add_child(body)

	var close_b := _make_primary_btn("CERRAR", Color(0.32, 0.38, 0.48))
	close_b.pressed.connect(func() -> void: _credits_overlay.visible = false)
	v.add_child(close_b)

func _build_end_overlay() -> void:
	_end_overlay = _make_backdrop()
	_end_overlay.visible = false
	add_child(_end_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 0)
	card.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.11, 0.20, 0.96), Color(0.33, 0.91, 1.0, 0.65), 18, 2))
	center.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)

	_end_title = Label.new()
	_end_title.text = "VICTORIA"
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.add_theme_font_size_override("font_size", 32)
	_end_title.add_theme_color_override("font_color", Color(0.33, 0.95, 1.0))
	v.add_child(_end_title)

	_end_sub = Label.new()
	_end_sub.text = "Round 01 completado"
	_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_sub.add_theme_font_size_override("font_size", 14)
	_end_sub.add_theme_color_override("font_color", Color(0.84, 0.90, 0.97))
	v.add_child(_end_sub)

	_btn_end_primary = _make_primary_btn("SIGUIENTE ROUND", Color(0.08, 0.56, 0.68))
	_btn_end_primary.pressed.connect(func() -> void:
		_end_overlay.visible = false
		if _end_won:
			next_round_requested.emit()
		else:
			restart_requested.emit()
	)
	v.add_child(_btn_end_primary)

	_btn_end_retry = _make_primary_btn("REINICIAR", Color(0.18, 0.28, 0.42))
	_btn_end_retry.pressed.connect(func() -> void:
		_end_overlay.visible = false
		restart_requested.emit()
	)
	v.add_child(_btn_end_retry)

func _apply_safe_area() -> void:
	var left_pad: int = 16
	var right_pad: int = 16
	var top_pad: int = 12
	var bottom_pad: int = 12
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen: Vector2i = DisplayServer.screen_get_size()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if safe.size.x > 0 and screen.x > 0 and screen.y > 0 and vp_size.x > 0.0:
		var sx: float = vp_size.x / float(screen.x)
		var sy: float = vp_size.y / float(screen.y)
		left_pad = maxi(left_pad, mini(72, int(safe.position.x * sx) + 8))
		top_pad = maxi(top_pad, mini(48, int(safe.position.y * sy) + 8))
		right_pad = maxi(right_pad, mini(72, int((screen.x - safe.end.x) * sx) + 8))
		bottom_pad = maxi(bottom_pad, mini(48, int((screen.y - safe.end.y) * sy) + 8))
	_safe_margin.add_theme_constant_override("margin_left", left_pad)
	_safe_margin.add_theme_constant_override("margin_right", right_pad)
	_safe_margin.add_theme_constant_override("margin_top", top_pad)
	_safe_margin.add_theme_constant_override("margin_bottom", bottom_pad)

func _set_paused(paused: bool) -> void:
	_pause_overlay.visible = paused
	joystick.reset_input()
	pause_toggled.emit(paused)

func _on_mute_clicked() -> void:
	_is_muted = not _is_muted
	_btn_mute.text = "OFF" if _is_muted else "SFX"
	mute_toggled.emit(_is_muted)

func set_quality_label(preset_name: String) -> void:
	var txt: String = "CALIDAD: " + preset_name
	if _btn_quality_pause != null:
		_btn_quality_pause.text = txt
	if _btn_quality_start != null:
		_btn_quality_start.text = txt

func reset_cooldown_ui() -> void:
	btn_dodge.force_reset()
	btn_j.force_reset()
	btn_k.force_reset()
	btn_l.force_reset()

func set_round(round_num: int) -> void:
	_round_lbl.text = "ROUND %02d · VS IA" % round_num

func set_timer(seconds_left: float) -> void:
	_timer_lbl.text = "%02d" % maxi(0, int(ceilf(seconds_left)))

func set_player_hp(cur: float, max_v: float) -> void:
	_hp1_bar.max_value = max_v
	_hp1_ghost.max_value = max_v
	_hp1_bar.value = cur
	_hp1_target = cur
	_hp1_txt.text = str(int(ceilf(cur)))

func set_player_energy(cur: float, max_v: float) -> void:
	_en1_bar.max_value = max_v
	_en1_bar.value = cur

func set_enemy_hp(cur: float, max_v: float) -> void:
	_hp2_bar.max_value = max_v
	_hp2_ghost.max_value = max_v
	_hp2_bar.value = cur
	_hp2_target = cur
	_hp2_txt.text = str(int(ceilf(cur)))

func set_enemy_energy(cur: float, max_v: float) -> void:
	_en2_bar.max_value = max_v
	_en2_bar.value = cur

func update_skill_cooldowns(p: CharacterBody3D) -> void:
	if p == null:
		return
	btn_dodge.update_state(p.cd_dodge / p.CD_DODGE_MAX, p.cd_dodge, p.energy >= p.COST_DODGE)
	btn_j.update_state(p.cd_j / p.CD_J_MAX, p.cd_j, p.energy >= p.COST_J)
	btn_k.update_state(p.cd_k / p.CD_K_MAX, p.cd_k, p.energy >= p.COST_K)
	btn_l.update_state(p.cd_l / p.CD_L_MAX, p.cd_l, p.energy >= p.COST_L)

func show_combo(count: int) -> void:
	if count >= 2:
		_combo_lbl.text = "%d GOLPES!" % count
		_combo_lbl.visible = true
		_combo_timer = 2.6

func show_end_screen(won: bool, title_txt: String, sub_txt: String) -> void:
	_end_won = won
	_end_title.text = title_txt
	_end_title.add_theme_color_override("font_color", Color(0.33, 0.95, 1.0) if won else Color(1.0, 0.36, 0.56))
	_end_sub.text = sub_txt
	_btn_end_primary.text = "SIGUIENTE ROUND" if won else "REVANCHA"
	_btn_end_retry.visible = won
	_end_overlay.visible = true
	joystick.reset_input()

func hide_end_screen() -> void:
	_end_overlay.visible = false

func spawn_floating_text(txt: String, col: Color, world_pos: Vector3) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos):
		return
	var sp: Vector2 = cam.unproject_position(world_pos)
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", col)
	lbl.position = sp - Vector2(30, 12)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floating_layer.add_child(lbl)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 46.0, 0.62)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.62)
	tw.chain().tween_callback(lbl.queue_free)
