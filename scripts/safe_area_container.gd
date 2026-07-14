class_name SafeAreaContainer
extends MarginContainer

## Adds platform-reported display cutout/home-indicator insets to the scene's
## comfortable base padding. Desktop windows retain only the base margins.

@export var base_left := 28
@export var base_top := 34
@export var base_right := 28
@export var base_bottom := 28


func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)


func _apply_safe_area() -> void:
	var extra := Rect2i()
	if OS.has_feature("mobile"):
		extra = _scaled_safe_insets()

	add_theme_constant_override("margin_left", base_left + extra.position.x)
	add_theme_constant_override("margin_top", base_top + extra.position.y)
	add_theme_constant_override("margin_right", base_right + extra.size.x)
	add_theme_constant_override("margin_bottom", base_bottom + extra.size.y)


func _scaled_safe_insets() -> Rect2i:
	var screen_size := DisplayServer.screen_get_size()
	var safe_rect := DisplayServer.get_display_safe_area()
	var viewport_size := get_viewport().get_visible_rect().size
	if screen_size.x <= 0 or screen_size.y <= 0 or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return Rect2i()

	var scale := Vector2(
		viewport_size.x / float(screen_size.x),
		viewport_size.y / float(screen_size.y)
	)
	var left := maxi(0, roundi(float(safe_rect.position.x) * scale.x))
	var top := maxi(0, roundi(float(safe_rect.position.y) * scale.y))
	var right_pixels := maxi(0, screen_size.x - safe_rect.end.x)
	var bottom_pixels := maxi(0, screen_size.y - safe_rect.end.y)
	var right := maxi(0, roundi(float(right_pixels) * scale.x))
	var bottom := maxi(0, roundi(float(bottom_pixels) * scale.y))
	return Rect2i(left, top, right, bottom)
