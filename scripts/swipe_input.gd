class_name SwipeInput
extends Node

signal swiped(direction: Vector2i)
## Optional presentation hook. Gameplay does not depend on these signals, but a
## view can use them to preview a confidently classified swipe while dragging.
signal swipe_preview_changed(direction: Vector2i, strength: float)
signal swipe_preview_cleared

@export var minimum_swipe_distance := 44.0
@export_range(0.0, 0.15, 0.005) var viewport_swipe_fraction := 0.045
## A value above 1 creates an ambiguity band around diagonals. For example,
## 1.25 requires the dominant axis to be at least 25% larger than the other.
@export_range(1.0, 2.0, 0.05) var axis_confidence_ratio := 1.25

var gestures_enabled: bool:
	get:
		return _gestures_enabled
	set(value):
		_gestures_enabled = value
		if not value:
			_cancel_active_gesture()

var _active_touch_id := -1
var _touch_start := Vector2.ZERO
var _mouse_start := Vector2.ZERO
var _mouse_dragging := false
var _last_touch_time_ms := -1000
var _gestures_enabled := true
var _preview_active := false


static func direction_from_drag(
	start: Vector2,
	finish: Vector2,
	minimum_distance: float = 44.0,
	minimum_axis_confidence: float = 1.25
) -> Vector2i:
	var delta := finish - start
	if delta.length() < minimum_distance:
		return Vector2i.ZERO

	var horizontal_distance := absf(delta.x)
	var vertical_distance := absf(delta.y)
	var dominant_distance := maxf(horizontal_distance, vertical_distance)
	var secondary_distance := minf(horizontal_distance, vertical_distance)
	if dominant_distance < secondary_distance * maxf(1.0, minimum_axis_confidence):
		return Vector2i.ZERO

	if horizontal_distance > vertical_distance:
		return Vector2i.RIGHT if delta.x > 0.0 else Vector2i.LEFT
	return Vector2i.DOWN if delta.y > 0.0 else Vector2i.UP


func _input(event: InputEvent) -> void:
	# Movement keys are handled before the GUI so arrow keys continue to work
	# after a Button has received keyboard focus. Accepted movement keys are
	# consumed to avoid also shifting the focus highlight; while gameplay is
	# locked, they are left for completion-overlay focus navigation instead.
	if event is InputEventKey and event.pressed and not event.echo:
		if gestures_enabled:
			_handle_keyboard(event)
		return

	if not gestures_enabled:
		return

	if event is InputEventScreenTouch:
		_handle_touch(event)
		return

	if event is InputEventScreenDrag:
		if event.index == _active_touch_id:
			_update_preview(_touch_start, event.position)
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Some mobile platforms synthesize mouse events from touch. Ignore those
		# events briefly even if the project-level emulation setting is changed.
		if Time.get_ticks_msec() - _last_touch_time_ms < 500:
			return
		if event.pressed:
			if _point_hits_excluded_control(event.position):
				_mouse_dragging = false
				return
			_mouse_dragging = true
			_mouse_start = event.position
		elif _mouse_dragging:
			_mouse_dragging = false
			_emit_drag(_mouse_start, event.position)
		return

	if event is InputEventMouseMotion and _mouse_dragging:
		_update_preview(_mouse_start, event.position)


func _handle_touch(event: InputEventScreenTouch) -> void:
	_last_touch_time_ms = Time.get_ticks_msec()
	if event.pressed and _active_touch_id == -1:
		if _point_hits_excluded_control(event.position):
			return
		_active_touch_id = event.index
		_touch_start = event.position
	elif not event.pressed and event.index == _active_touch_id:
		_active_touch_id = -1
		if event.canceled:
			_clear_preview()
			return
		_emit_drag(_touch_start, event.position)


func _emit_drag(start: Vector2, finish: Vector2) -> void:
	var threshold := _effective_minimum_distance()
	var direction := direction_from_drag(
		start,
		finish,
		threshold,
		axis_confidence_ratio
	)
	_clear_preview()
	if direction != Vector2i.ZERO:
		swiped.emit(direction)


func _update_preview(start: Vector2, current: Vector2) -> void:
	var threshold := _effective_minimum_distance()
	var direction := direction_from_drag(
		start,
		current,
		threshold,
		axis_confidence_ratio
	)
	if direction == Vector2i.ZERO:
		_clear_preview()
		return

	_preview_active = true
	var strength := clampf((current - start).length() / (threshold * 2.0), 0.0, 1.0)
	swipe_preview_changed.emit(direction, strength)


func _clear_preview() -> void:
	if not _preview_active:
		return
	_preview_active = false
	swipe_preview_cleared.emit()


func _effective_minimum_distance() -> float:
	var viewport_size := get_viewport().get_visible_rect().size
	var responsive_threshold := minf(viewport_size.x, viewport_size.y) * viewport_swipe_fraction
	return maxf(minimum_swipe_distance, responsive_threshold)


func _point_hits_excluded_control(position: Vector2) -> bool:
	for node: Node in get_tree().get_nodes_in_group("swipe_exclusion"):
		if node is Control and node.is_visible_in_tree() and node.get_global_rect().has_point(position):
			return true
	return false


func _handle_keyboard(event: InputEventKey) -> void:
	var code: Key = event.physical_keycode
	if code == KEY_NONE:
		code = event.keycode
	match code:
		KEY_W, KEY_UP:
			swiped.emit(Vector2i.UP)
		KEY_S, KEY_DOWN:
			swiped.emit(Vector2i.DOWN)
		KEY_A, KEY_LEFT:
			swiped.emit(Vector2i.LEFT)
		KEY_D, KEY_RIGHT:
			swiped.emit(Vector2i.RIGHT)
		_:
			return
	get_viewport().set_input_as_handled()


func _cancel_active_gesture() -> void:
	_active_touch_id = -1
	_mouse_dragging = false
	_clear_preview()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_cancel_active_gesture()
