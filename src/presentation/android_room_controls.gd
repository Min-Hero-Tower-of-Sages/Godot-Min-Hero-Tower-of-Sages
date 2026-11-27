class_name AndroidRoomControls
extends Control

signal interact_requested

const FONT := preload("res://content/base/fonts/BurbinCasual.ttf")
const PAD_CELL := 46.0
const PAD_SIZE := Vector2(PAD_CELL * 3.0, PAD_CELL * 3.0)
const INTERACT_SIZE := Vector2(116.0, 52.0)
const DIRECTIONS := {
	&"move_up": Vector2.UP,
	&"move_down": Vector2.DOWN,
	&"move_left": Vector2.LEFT,
	&"move_right": Vector2.RIGHT,
}

var _pad := Rect2()
var _interact := Rect2()
var _pad_finger := -1
var _interact_finger := -1
var _direction := &""
var _interact_available := false
var _plate := StyleBoxFlat.new()

static func enabled() -> bool:
	return OS.has_feature("android") or "--touch-controls" in OS.get_cmdline_user_args()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plate.set_border_width_all(2)
	_plate.set_corner_radius_all(9)
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility_changed)
	_layout()

func _layout() -> void:
	var safe := Rect2(Vector2.ZERO, size)
	if OS.has_feature("android"):
		var screen_safe := Rect2(DisplayServer.get_display_safe_area())
		var viewport_safe := get_viewport().get_screen_transform().affine_inverse() * screen_safe
		if safe.intersects(viewport_safe):
			safe = safe.intersection(viewport_safe)
	_pad = Rect2(Vector2(safe.position.x + 16.0, safe.end.y - PAD_SIZE.y - 16.0), PAD_SIZE)
	_interact = Rect2(Vector2(safe.end.x - INTERACT_SIZE.x - 16.0, safe.end.y - 112.0), INTERACT_SIZE)
	queue_redraw()

func set_interaction_available(available: bool) -> void:
	if _interact_available == available:
		return
	_interact_available = available
	queue_redraw()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE]:
		_release_touches()

func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_release_touches()

func _release_touches() -> void:
	_pad_finger = -1
	_interact_finger = -1
	_set_direction(&"")
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var point: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		if event.index == _pad_finger and (not event.pressed or event.canceled):
			_pad_finger = -1
			_set_direction(&"")
		elif event.index == _interact_finger and (not event.pressed or event.canceled):
			_interact_finger = -1
			queue_redraw()
			get_viewport().set_input_as_handled()
			if not event.canceled and _interact_available and _interact.has_point(point):
				interact_requested.emit()
			return
		elif event.pressed and _pad_finger == -1 and _pad.has_point(point):
			_pad_finger = event.index
			_update_direction(point)
		elif event.pressed and _interact_finger == -1 and _interact.has_point(point):
			_interact_finger = event.index
			queue_redraw()
		else:
			return
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _pad_finger:
			_update_direction(get_global_transform_with_canvas().affine_inverse() * event.position)
		elif event.index != _interact_finger:
			return
		get_viewport().set_input_as_handled()

func _update_direction(point: Vector2) -> void:
	var offset := point - _pad.get_center()
	if not _pad.grow(30.0).has_point(point) or offset.length_squared() < 20.0 * 20.0:
		_set_direction(&"")
	elif absf(offset.x) > absf(offset.y):
		_set_direction(&"move_left" if offset.x < 0.0 else &"move_right")
	else:
		_set_direction(&"move_up" if offset.y < 0.0 else &"move_down")

func _set_direction(action: StringName) -> void:
	if action == _direction:
		return
	if not _direction.is_empty():
		Input.action_release(_direction)
	_direction = action
	if not _direction.is_empty():
		Input.action_press(_direction)
	queue_redraw()

func _draw() -> void:
	var cell_size := Vector2.ONE * PAD_CELL
	var middle := _pad.get_center()
	draw_circle(middle, 31.0, Color8(19, 24, 34, 170))
	for action in DIRECTIONS:
		var direction: Vector2 = DIRECTIONS[action]
		var center := middle + direction * PAD_CELL
		var active: bool = _direction == action
		_draw_plate(Rect2(center - cell_size * 0.5, cell_size).grow(-2.0), active, true)
		var side := direction.orthogonal()
		draw_colored_polygon(PackedVector2Array([
			center + direction * 9.0, center - direction * 5.0 + side * 8.0,
			center - direction * 5.0 - side * 8.0,
		]), Color8(254, 232, 155) if active else Color8(240, 244, 250))
	_draw_plate(_interact, _interact_available and _interact_finger >= 0, _interact_available)
	const TEXT := "Interact"
	const TEXT_SIZE := 22
	var width := FONT.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TEXT_SIZE).x
	var baseline := (FONT.get_ascent(TEXT_SIZE) - FONT.get_descent(TEXT_SIZE)) * 0.5
	draw_string(FONT, _interact.get_center() + Vector2(-width * 0.5, baseline), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, TEXT_SIZE, Color8(255, 243, 189) if _interact_available else Color8(197, 205, 216))

func _draw_plate(rect: Rect2, pressed: bool, available: bool) -> void:
	_plate.bg_color = Color8(78, 87, 109, 230) if pressed else Color8(30, 37, 50, 205 if available else 150)
	_plate.border_color = Color8(227, 192, 107) if pressed else Color8(126, 143, 166, 235 if available else 160)
	draw_style_box(_plate, rect)
