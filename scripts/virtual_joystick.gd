extends Control

signal vector_changed(vec: Vector2, is_sprinting: bool)

var output: Vector2 = Vector2.ZERO
var is_sprinting: bool = false
var active: bool = true

var _touch_index: int = -1
var _knob_offset: Vector2 = Vector2.ZERO
var _max_radius: float = 58.0
var _sprint_threshold: float = 0.84
var _dead_zone: float = 0.14

func _ready() -> void:
	custom_minimum_size = Vector2(156, 156)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_update_metrics)
	_update_metrics()

func _update_metrics() -> void:
	var min_dim: float = minf(size.x, size.y)
	if min_dim > 20.0:
		_max_radius = min_dim * 0.37

func reset_input() -> void:
	_touch_index = -1
	_knob_offset = Vector2.ZERO
	output = Vector2.ZERO
	is_sprinting = false
	vector_changed.emit(output, is_sprinting)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree():
		if _touch_index != -1:
			reset_input()
		return
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed:
			if _touch_index == -1 and _is_inside_zone(ev.position):
				_touch_index = ev.index
				_update_knob(ev.position)
		else:
			if ev.index == _touch_index:
				reset_input()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _touch_index:
			_update_knob(drag.position)

func _is_inside_zone(screen_pos: Vector2) -> bool:
	var local_pos: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_pos
	var center: Vector2 = size * 0.5
	return local_pos.distance_to(center) <= maxf(size.x, size.y) * 0.72

func _update_knob(screen_pos: Vector2) -> void:
	var local_pos: Vector2 = get_global_transform_with_canvas().affine_inverse() * screen_pos
	var center: Vector2 = size * 0.5
	var delta: Vector2 = local_pos - center
	var dist: float = delta.length()
	if dist > _max_radius:
		delta = delta / dist * _max_radius
		dist = _max_radius
	_knob_offset = delta
	var mag: float = dist / maxf(_max_radius, 1.0)
	if mag < _dead_zone:
		output = Vector2.ZERO
		is_sprinting = false
	else:
		var scaled: float = (mag - _dead_zone) / (1.0 - _dead_zone)
		output = delta.normalized() * clampf(scaled, 0.0, 1.0)
		is_sprinting = mag >= _sprint_threshold
	vector_changed.emit(output, is_sprinting)
	queue_redraw()

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var outer_r: float = _max_radius + 14.0
	draw_circle(center, outer_r, Color(0.04, 0.08, 0.16, 0.56))
	var ring_col: Color = Color(0.33, 0.94, 0.85, 0.92) if is_sprinting else Color(0.42, 0.74, 0.96, 0.48)
	draw_arc(center, outer_r, 0.0, TAU, 48, ring_col, 3.0 if is_sprinting else 2.2, true)
	draw_arc(center, _max_radius * _sprint_threshold, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.16), 1.4, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var p: Vector2 = center + d * (_max_radius * 0.78)
		draw_circle(p, 3.2, Color(0.75, 0.88, 1.0, 0.36))
	var knob_pos: Vector2 = center + _knob_offset
	var knob_col: Color = Color(0.30, 0.92, 0.86, 0.92) if is_sprinting else Color(0.84, 0.93, 1.0, 0.85)
	draw_circle(knob_pos, 26.0, Color(0.06, 0.12, 0.22, 0.80))
	draw_circle(knob_pos, 22.0, knob_col)
	draw_circle(knob_pos, 10.0, Color(1.0, 1.0, 1.0, 0.45))
