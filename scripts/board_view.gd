class_name IceBoardView
extends Control

signal animation_finished

const SLIDE_SECONDS_PER_TILE := 0.065
const MechanicCodecScript := preload("res://scripts/mechanic_codec.gd")

## Movement remains proportional to distance, but is animated as one continuous
## glide instead of easing separately into every cell along the path.
@export_range(0.01, 0.20, 0.005) var slide_seconds_per_tile := SLIDE_SECONDS_PER_TILE
## Generated art supplies material and sprite depth while procedural overlays
## remain authoritative for board state, motion, and interaction feedback.
@export var ice_surface_texture: Texture2D = preload("res://assets/art/board/ice-surface-v2.png")
@export_range(0.0, 0.75, 0.01) var ice_surface_opacity := 0.62
@export var powder_surface_texture: Texture2D = preload("res://assets/art/board/powder-surface-v1.png")
@export_range(0.0, 1.0, 0.01) var powder_surface_opacity := 0.88
@export var wall_surface_texture: Texture2D = preload("res://assets/art/board/wall-surface-v1.png")
@export_range(0.0, 1.0, 0.01) var wall_surface_opacity := 0.64
@export var blocker_texture: Texture2D = preload("res://assets/art/board/blocker-stone-v1.png")
@export var player_texture: Texture2D = preload("res://assets/art/board/player-token-v1.png")
@export var goal_texture: Texture2D = preload("res://assets/art/board/goal-beacon-v1.png")
@export var ridge_texture: Texture2D = preload("res://assets/art/mechanics/ridge-v1.png")
@export var current_texture: Texture2D = preload("res://assets/art/mechanics/current-v1.png")
@export var movable_block_texture: Texture2D = preload("res://assets/art/mechanics/movable-block-v1.png")
@export var fragile_fresh_texture: Texture2D = preload("res://assets/art/mechanics/fragile-fresh-v1.png")
@export var fragile_cracked_texture: Texture2D = preload("res://assets/art/mechanics/fragile-cracked-v1.png")
@export var fragile_breaking_texture: Texture2D = preload("res://assets/art/mechanics/fragile-breaking-v1.png")
@export var pressure_off_texture: Texture2D = preload("res://assets/art/mechanics/pressure-off-v1.png")
@export var pressure_on_texture: Texture2D = preload("res://assets/art/mechanics/pressure-on-v1.png")
@export var toggle_off_texture: Texture2D = preload("res://assets/art/mechanics/toggle-off-v1.png")
@export var toggle_on_texture: Texture2D = preload("res://assets/art/mechanics/toggle-on-v1.png")
@export var gate_closed_texture: Texture2D = preload("res://assets/art/mechanics/gate-closed-v1.png")
@export var gate_open_texture: Texture2D = preload("res://assets/art/mechanics/gate-open-v1.png")
@export var rune_texture: Texture2D = preload("res://assets/art/mechanics/rune-v1.png")
@export var rune_collected_texture: Texture2D = preload("res://assets/art/mechanics/rune-collected-v1.png")
@export var goal_seal_texture: Texture2D = preload("res://assets/art/mechanics/goal-seal-v1.png")
@export var whiteout_texture: Texture2D = preload("res://assets/art/mechanics/whiteout-v1.png")
@export var reduced_motion: bool:
	get:
		return _reduced_motion
	set(value):
		if _reduced_motion == value:
			return
		_reduced_motion = value
		set_process(not value)
		if value:
			_pulse = 0.0
		queue_redraw()

var board_model: IceBoardModel
var visual_player_position: Vector2:
	get:
		return _visual_player_position
	set(value):
		_visual_player_position = value
		queue_redraw()

var _visual_player_position := Vector2.ZERO
var _board_origin := Vector2.ZERO
var _cell_size := 0.0
var _pulse := 0.0
var _reduced_motion := false
var _active_tween: Tween
var _block_tween: Tween
var _animated_block_position := Vector2.ZERO:
	set(value):
		_animated_block_position = value
		queue_redraw()
var _animated_block_destination := Vector2i(-1, -1)
var _block_animation_active := false
var _pending_animation_tracks := 0
var _trail: PackedVector2Array = PackedVector2Array()
var _preview_path: Array[Vector2i] = []
var _preview_direction := Vector2i.ZERO
var _preview_strength := 0.0
var _preview_result: Dictionary = {}
var _board_style := StyleBoxFlat.new()
var whiteout_enabled := false
var _whiteout_reveal_seconds := 0.0
var _seen_cells: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(not reduced_motion)
	_board_style.bg_color = Color(0.02, 0.08, 0.12, 0.64)
	_board_style.border_color = Color(0.25, 0.72, 0.88, 0.62)
	_board_style.set_border_width_all(2)
	_board_style.set_corner_radius_all(24)
	_board_style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	_board_style.shadow_size = 12
	_board_style.shadow_offset = Vector2(0.0, 7.0)
	_board_style.anti_aliasing = true


func _process(delta: float) -> void:
	if reduced_motion:
		return
	_pulse = fmod(_pulse + delta, TAU)
	if _whiteout_reveal_seconds > 0.0:
		_whiteout_reveal_seconds = maxf(0.0, _whiteout_reveal_seconds - delta)
	queue_redraw()


func set_board(model: IceBoardModel) -> void:
	stop_animation()
	board_model = model
	clear_preview()
	visual_player_position = Vector2(model.player_position)
	_block_animation_active = false
	_animated_block_destination = Vector2i(-1, -1)
	_seen_cells.clear()
	_reveal_around(model.player_position)
	_whiteout_reveal_seconds = 1.5 if whiteout_enabled else 0.0
	queue_redraw()


func snap_to(position: Vector2i) -> void:
	stop_animation()
	visual_player_position = Vector2(position)
	_reveal_around(position)
	queue_redraw()


func set_whiteout_enabled(enabled: bool) -> void:
	whiteout_enabled = enabled
	_seen_cells.clear()
	if board_model != null:
		_reveal_around(board_model.player_position)
	_whiteout_reveal_seconds = 1.5 if enabled else 0.0
	queue_redraw()


func animate_result(result: Dictionary) -> void:
	stop_animation()
	clear_preview()
	var path: Array[Vector2i] = []
	path.assign(result.get("path", []))
	if path.is_empty():
		animation_finished.emit()
		return
	_trail.append(visual_player_position)
	for cell in path:
		_trail.append(Vector2(cell))
		_reveal_around(cell)
	var block_path := {}
	var raw_block_paths: Array = result.get("block_paths", [])
	if not raw_block_paths.is_empty() and raw_block_paths[0] is Dictionary:
		block_path = raw_block_paths[0]
		_block_animation_active = true
		_animated_block_position = Vector2(block_path.get("from", Vector2i.ZERO))
		_animated_block_destination = block_path.get("to", Vector2i(-1, -1))
	if reduced_motion:
		visual_player_position = Vector2(path.back())
		_block_animation_active = false
		_finish_animation()
		return

	var segments: Array = result.get("path_segments", [])
	if segments.is_empty():
		segments = [path]
	_active_tween = create_tween()
	_pending_animation_tracks = 1
	for raw_segment in segments:
		if raw_segment is not Array or (raw_segment as Array).is_empty():
			continue
		var segment: Array = raw_segment
		_active_tween.tween_property(
			self,
			"visual_player_position",
			Vector2(segment.back()),
			slide_seconds_per_tile * float(segment.size())
		).set_trans(Tween.TRANS_LINEAR)
	_active_tween.finished.connect(_on_animation_track_finished)
	if not block_path.is_empty():
		var block_cells: Array = block_path.get("path", [])
		_block_tween = create_tween()
		_pending_animation_tracks += 1
		_block_tween.tween_property(
			self,
			"_animated_block_position",
			Vector2(block_path.get("to", Vector2i.ZERO)),
			slide_seconds_per_tile * float(maxi(1, block_cells.size()))
		).set_trans(Tween.TRANS_LINEAR)
		_block_tween.finished.connect(_on_animation_track_finished)


func animate_path(path: Array[Vector2i]) -> void:
	animate_result({"path": path, "path_segments": [path]})


func animate_bump(direction: Vector2i) -> void:
	stop_animation()
	clear_preview()
	if reduced_motion:
		_finish_animation()
		return

	var origin := visual_player_position
	var target := origin + Vector2(direction) * 0.13
	_active_tween = create_tween()
	_active_tween.tween_property(self, "visual_player_position", target, 0.06).set_trans(Tween.TRANS_SINE)
	_active_tween.tween_property(self, "visual_player_position", origin, 0.10).set_trans(Tween.TRANS_BACK)
	_active_tween.finished.connect(_finish_animation)


func stop_animation() -> void:
	if is_instance_valid(_active_tween):
		_active_tween.kill()
	if is_instance_valid(_block_tween):
		_block_tween.kill()
	_active_tween = null
	_block_tween = null
	_pending_animation_tracks = 0
	_block_animation_active = false
	_animated_block_destination = Vector2i(-1, -1)
	_trail.clear()


func preview_direction(direction: Vector2i, strength: float) -> void:
	_preview_direction = direction
	_preview_strength = clampf(strength, 0.0, 1.0)
	_preview_path.clear()
	_preview_result.clear()
	if board_model != null:
		_preview_result = board_model.preview_move(direction)
		_preview_path.assign(_preview_result.get("path", []))
	queue_redraw()


func clear_preview() -> void:
	_preview_path.clear()
	_preview_result.clear()
	_preview_direction = Vector2i.ZERO
	_preview_strength = 0.0
	queue_redraw()


func _finish_animation() -> void:
	_active_tween = null
	_block_tween = null
	_pending_animation_tracks = 0
	_block_animation_active = false
	_animated_block_destination = Vector2i(-1, -1)
	_trail.clear()
	queue_redraw()
	animation_finished.emit()


func _on_animation_track_finished() -> void:
	_pending_animation_tracks -= 1
	if _pending_animation_tracks <= 0:
		_finish_animation()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if board_model == null or board_model.grid.is_empty():
		return
	_update_metrics()
	if _cell_size <= 0.0:
		return

	var board_rect := Rect2(
		_board_origin,
		Vector2(board_model.width, board_model.height) * _cell_size
	)
	var frame_grow := clampf(_cell_size * 0.22, 9.0, 16.0)
	draw_style_box(_board_style, board_rect.grow(frame_grow))

	# Terrain is rendered first so motion feedback can sit on the ice while all
	# gameplay objects remain crisp above it.
	for y in range(board_model.height):
		for x in range(board_model.width):
			var cell := Vector2i(x, y)
			var tile := board_model.tile_at(cell)
			var rect := _cell_rect(cell)
			if tile == "#":
				_draw_wall(rect, cell)
			elif tile == " ":
				_draw_void(rect, cell)
			elif tile == IceBoardModel.POWDER_TILE:
				_draw_powder(rect, cell)
			elif tile == IceBoardModel.FRAGILE_TILE:
				_draw_fragile(rect, cell)
			else:
				_draw_ice(rect, cell)

	_draw_mechanism_links()
	_draw_ridges()
	_draw_preview()
	_draw_trail()
	for y in range(board_model.height):
		for x in range(board_model.width):
			var cell := Vector2i(x, y)
			var tile := board_model.tile_at(cell)
			var rect := _cell_rect(cell)
			if tile == "S":
				_draw_start(rect)
			elif tile == "G":
				_draw_goal(rect)
			elif tile == "O":
				_draw_crystal(rect)
			_draw_overlays(cell, rect)
	for block_position in board_model.block_positions:
		if _block_animation_active and block_position == _animated_block_destination:
			continue
		_draw_cell_texture(movable_block_texture, _cell_rect(block_position), 1.04)
	if _block_animation_active:
		var block_rect := Rect2(
			_board_origin + _animated_block_position * _cell_size,
			Vector2.ONE * _cell_size
		)
		_draw_cell_texture(movable_block_texture, block_rect, 1.04)
	if whiteout_enabled and _whiteout_reveal_seconds <= 0.0:
		_draw_whiteout()
	_draw_player(_cell_center(visual_player_position))


func _update_metrics() -> void:
	var padding := clampf(minf(size.x, size.y) * 0.035, 12.0, 24.0)
	var available := Vector2(maxf(0.0, size.x - padding * 2.0), maxf(0.0, size.y - padding * 2.0))
	_cell_size = floorf(minf(
		available.x / float(board_model.width),
		available.y / float(board_model.height)
	))
	var board_size := Vector2(board_model.width, board_model.height) * _cell_size
	_board_origin = ((size - board_size) * 0.5).round()


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(_board_origin + Vector2(cell) * _cell_size, Vector2.ONE * _cell_size)


func _cell_center(cell: Vector2) -> Vector2:
	return _board_origin + (cell + Vector2(0.5, 0.5)) * _cell_size


func _draw_wall(rect: Rect2, cell: Vector2i) -> void:
	var alternating := (cell.x + cell.y) % 2 == 0
	var color := Color("102b41") if alternating else Color("0c2539")
	draw_rect(rect.grow(0.5), color, true)
	_draw_board_texture(wall_surface_texture, rect.grow(0.5), cell, wall_surface_opacity)
	var rim := Color("4b8297")
	var shade := Color(0.01, 0.06, 0.10, 0.72)
	if _is_traversable(cell + Vector2i.UP):
		draw_line(rect.position + Vector2(2.0, 2.0), Vector2(rect.end.x - 2.0, rect.position.y + 2.0), rim, 3.0, true)
	if _is_traversable(cell + Vector2i.LEFT):
		draw_line(rect.position + Vector2(2.0, 2.0), Vector2(rect.position.x + 2.0, rect.end.y - 2.0), rim, 3.0, true)
	if _is_traversable(cell + Vector2i.DOWN):
		draw_line(Vector2(rect.position.x + 2.0, rect.end.y - 1.5), rect.end - Vector2(2.0, 1.5), shade, 3.0, true)
	if _is_traversable(cell + Vector2i.RIGHT):
		draw_line(Vector2(rect.end.x - 1.5, rect.position.y + 2.0), rect.end - Vector2(1.5, 2.0), shade, 3.0, true)


func _draw_void(rect: Rect2, cell: Vector2i) -> void:
	draw_rect(rect.grow(0.5), Color("061421"), true)
	_draw_board_texture(wall_surface_texture, rect.grow(0.5), cell, wall_surface_opacity * 0.42)


func _is_traversable(cell: Vector2i) -> bool:
	return board_model.tile_at(cell) not in ["#", " "]


func _draw_ice(rect: Rect2, cell: Vector2i) -> void:
	var alternating := (cell.x + cell.y) % 2 == 0
	var color := Color("b9edfa") if alternating else Color("aee5f3")
	draw_rect(rect.grow(-1.0), color, true)
	_draw_board_texture(ice_surface_texture, rect.grow(-1.0), cell, ice_surface_opacity)
	draw_line(rect.position + Vector2(1.0, 1.0), Vector2(rect.end.x - 1.0, rect.position.y + 1.0), Color(1.0, 1.0, 1.0, 0.36), 1.5, true)
	draw_line(rect.position + Vector2(1.0, 1.0), Vector2(rect.position.x + 1.0, rect.end.y - 1.0), Color(1.0, 1.0, 1.0, 0.25), 1.5, true)
	draw_line(Vector2(rect.position.x + 1.0, rect.end.y - 1.0), rect.end - Vector2(1.0, 1.0), Color(0.13, 0.53, 0.67, 0.34), 1.5, true)
	draw_line(Vector2(rect.end.x - 1.0, rect.position.y + 1.0), rect.end - Vector2(1.0, 1.0), Color(0.13, 0.53, 0.67, 0.28), 1.5, true)

	# Sparse glints keep the ice alive without turning the grid into wallpaper.
	if (cell.x * 3 + cell.y * 5) % 5 == 0:
		var inset := _cell_size * 0.20
		draw_line(
			rect.position + Vector2(inset, rect.size.y - inset * 0.70),
			rect.position + Vector2(rect.size.x - inset * 0.62, inset),
			Color(1.0, 1.0, 1.0, 0.58),
			maxf(1.5, _cell_size * 0.032),
			true
		)
	if (cell.x + cell.y * 2) % 4 == 0:
		draw_circle(rect.position + Vector2(rect.size.x * 0.72, rect.size.y * 0.72), maxf(1.1, _cell_size * 0.026), Color(0.15, 0.57, 0.72, 0.30), true, -1.0, true)


func _draw_board_texture(texture: Texture2D, rect: Rect2, cell: Vector2i, opacity: float) -> void:
	if texture == null or opacity <= 0.0:
		return
	var texture_size := texture.get_size()
	var board_size := Vector2(maxi(1, board_model.width), maxi(1, board_model.height))
	var source_cell_size := texture_size / board_size
	var source_rect := Rect2(Vector2(cell) * source_cell_size, source_cell_size)
	draw_texture_rect_region(
		texture,
		rect,
		source_rect,
		Color(1.0, 1.0, 1.0, opacity),
		false,
		true
	)


func _draw_powder(rect: Rect2, cell: Vector2i) -> void:
	# Powder remains recognisable without colour: a matte drift and six-spoke
	# mark distinguish it from glossy ice even on compact boards.
	_draw_ice(rect, cell)
	var inset := _cell_size * 0.08
	var powder_rect := rect.grow(-inset)
	draw_rect(powder_rect, Color(0.94, 0.99, 1.0, 0.72), true)
	_draw_board_texture(powder_surface_texture, powder_rect, cell, powder_surface_opacity)
	draw_rect(powder_rect, Color(0.32, 0.67, 0.78, 0.40), false, maxf(1.5, _cell_size * 0.025), true)

	var center := rect.get_center()
	var radius := _cell_size * 0.22
	var flake_color := Color("4b8da3")
	var flake_highlight := Color(1.0, 1.0, 1.0, 0.88)
	var stroke := maxf(1.8, _cell_size * 0.036)
	for angle in [0.0, PI / 3.0, PI * 2.0 / 3.0]:
		var axis := Vector2.RIGHT.rotated(angle)
		draw_line(center - axis * radius, center + axis * radius, flake_color, stroke, true)
		draw_line(
			center - axis * radius * 0.72,
			center + axis * radius * 0.72,
			flake_highlight,
			maxf(1.0, stroke * 0.42),
			true
		)
	draw_circle(center, maxf(1.8, _cell_size * 0.042), flake_color, true, -1.0, true)


func _draw_fragile(rect: Rect2, cell: Vector2i) -> void:
	_draw_ice(rect, cell)
	var texture := fragile_fresh_texture
	if board_model.failed and board_model.player_position == cell:
		texture = fragile_breaking_texture
	elif board_model.is_fragile_cracked(cell):
		texture = fragile_cracked_texture
	_draw_cell_texture(texture, rect, 0.92)


func _draw_overlays(cell: Vector2i, rect: Rect2) -> void:
	if board_model.currents.has(cell):
		_draw_rotated_cell_texture(current_texture, rect, board_model.currents[cell], 0.72)
	if board_model.pressure_switches.has(cell):
		var pressure_group := String(board_model.pressure_switches[cell])
		_draw_cell_texture(
			pressure_on_texture if pressure_group in board_model.pressure_groups else pressure_off_texture,
			rect,
			0.84
		)
	if board_model.toggle_switches.has(cell):
		var toggle_group := String(board_model.toggle_switches[cell])
		_draw_cell_texture(
			toggle_on_texture if toggle_group in board_model.toggled_gate_groups else toggle_off_texture,
			rect,
			0.82
		)
	if board_model.gates.has(cell):
		var gate_group := String(board_model.gates[cell])
		_draw_cell_texture(
			gate_open_texture if board_model.gate_is_open(gate_group) else gate_closed_texture,
			rect,
			0.94
		)
	if board_model.runes.has(cell):
		var rune_id := String(board_model.runes[cell])
		_draw_cell_texture(
			rune_collected_texture if rune_id in board_model.collected_runes else rune_texture,
			rect,
			0.78
		)
	if cell == board_model.goal_position and not board_model.goal_is_active():
		_draw_cell_texture(goal_seal_texture, rect, 0.82)


func _draw_ridges() -> void:
	for ridge_key: String in board_model.ridges:
		var parsed := MechanicCodecScript.parse_directional(ridge_key)
		if not bool(parsed.get("valid", false)):
			continue
		var cell: Vector2i = parsed["position"]
		var direction: Vector2i = parsed["direction"]
		var rect := _cell_rect(cell)
		rect.position += Vector2(direction) * _cell_size * 0.24
		_draw_rotated_cell_texture(ridge_texture, rect, direction, 0.70)


func _draw_mechanism_links() -> void:
	for switch_collection: Dictionary in [board_model.pressure_switches, board_model.toggle_switches]:
		for switch_position: Vector2i in switch_collection:
			var group := String(switch_collection[switch_position])
			for gate_position: Vector2i in board_model.gates:
				if String(board_model.gates[gate_position]) != group:
					continue
				draw_line(
					_cell_center(Vector2(switch_position)),
					_cell_center(Vector2(gate_position)),
					Color(1.0, 0.82, 0.35, 0.18),
					maxf(1.0, _cell_size * 0.025),
					true
				)


func _draw_cell_texture(texture: Texture2D, rect: Rect2, scale := 1.0, modulate := Color.WHITE) -> void:
	if texture == null:
		return
	var size := rect.size * scale
	draw_texture_rect(texture, Rect2(rect.get_center() - size * 0.5, size), false, modulate)


func _draw_rotated_cell_texture(texture: Texture2D, rect: Rect2, direction: Vector2i, scale := 1.0) -> void:
	if texture == null:
		return
	var angle := 0.0
	match direction:
		Vector2i.RIGHT:
			angle = PI * 0.5
		Vector2i.DOWN:
			angle = PI
		Vector2i.LEFT:
			angle = -PI * 0.5
	var size := rect.size * scale
	draw_set_transform(rect.get_center(), angle, Vector2.ONE)
	draw_texture_rect(texture, Rect2(-size * 0.5, size), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_whiteout() -> void:
	var current := Vector2i(roundi(visual_player_position.x), roundi(visual_player_position.y))
	_reveal_around(current)
	for y in range(board_model.height):
		for x in range(board_model.width):
			var cell := Vector2i(x, y)
			if absi(cell.x - current.x) + absi(cell.y - current.y) <= 1:
				continue
			var remembered := _seen_cells.has(cell)
			var opacity := 0.48 if remembered else 0.90
			_draw_cell_texture(whiteout_texture, _cell_rect(cell).grow(0.8), 1.03, Color(1, 1, 1, opacity))


func _reveal_around(center: Vector2i) -> void:
	if board_model == null:
		return
	for y in range(maxi(0, center.y - 1), mini(board_model.height, center.y + 2)):
		for x in range(maxi(0, center.x - 1), mini(board_model.width, center.x + 2)):
			var cell := Vector2i(x, y)
			if absi(cell.x - center.x) + absi(cell.y - center.y) <= 1:
				_seen_cells[cell] = true


func _draw_start(rect: Rect2) -> void:
	var center := rect.get_center()
	var radius := _cell_size * 0.25
	draw_arc(center, radius, 0.0, TAU, 28, Color(0.2, 0.52, 0.65, 0.34), 3.0, true)
	draw_arc(center, radius * 0.58, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.45), 2.0, true)


func _draw_goal(rect: Rect2) -> void:
	var center := rect.get_center()
	var pulse_scale := 1.0 if reduced_motion else 1.0 + sin(_pulse * 2.5) * 0.06
	var radius := _cell_size * 0.28 * pulse_scale
	draw_circle(center, radius * 1.42, Color(0.2, 1.0, 0.72, 0.18), true, -1.0, true)
	if goal_texture == null:
		draw_circle(center, radius, Color("22d8a0"), true, -1.0, true)
		return
	var size := Vector2.ONE * _cell_size * 0.98 * pulse_scale
	draw_texture_rect(goal_texture, Rect2(center - size * 0.5, size), false)


func _draw_crystal(rect: Rect2) -> void:
	var center := rect.get_center() + Vector2(0.0, _cell_size * 0.04)
	var radius := _cell_size * 0.30
	draw_circle(
		center + Vector2(0.0, radius * 0.74),
		radius * 0.92,
		Color(0.02, 0.12, 0.19, 0.28),
		true,
		-1.0,
		true
	)
	if blocker_texture == null:
		draw_circle(center, radius, Color("397fc7"), true, -1.0, true)
		return
	var size := Vector2.ONE * _cell_size * 1.04
	draw_texture_rect(blocker_texture, Rect2(center - size * 0.5, size), false)


func _draw_preview() -> void:
	if _preview_direction == Vector2i.ZERO or board_model == null:
		return
	var alpha := 0.42 + _preview_strength * 0.42
	if _preview_path.is_empty():
		var blocked_center := _cell_center(Vector2(board_model.player_position)) + Vector2(_preview_direction) * _cell_size * 0.32
		var cross := _cell_size * 0.10
		var blocked_color := Color(0.77, 0.20, 0.36, alpha)
		draw_line(blocked_center - Vector2(cross, cross), blocked_center + Vector2(cross, cross), blocked_color, maxf(3.0, _cell_size * 0.06), true)
		draw_line(blocked_center + Vector2(cross, -cross), blocked_center + Vector2(-cross, cross), blocked_color, maxf(3.0, _cell_size * 0.06), true)
		return
	var points := PackedVector2Array([_cell_center(Vector2(board_model.player_position))])
	for cell in _preview_path:
		points.append(_cell_center(Vector2(cell)))
	var track := Color(0.04, 0.38, 0.48, alpha)
	var core := Color(0.88, 0.99, 1.0, alpha * 0.86)
	draw_polyline(points, track, maxf(6.0, _cell_size * 0.11), true)
	draw_polyline(points, core, maxf(2.0, _cell_size * 0.036), true)
	draw_circle(points[-1], maxf(5.0, _cell_size * 0.12), track, false, maxf(2.0, _cell_size * 0.035), true)
	for raw_block_path in _preview_result.get("block_paths", []):
		if raw_block_path is not Dictionary:
			continue
		var block_path: Dictionary = raw_block_path
		var block_points := PackedVector2Array([
			_cell_center(Vector2(block_path.get("from", Vector2i.ZERO)))
		])
		for cell: Vector2i in block_path.get("path", []):
			block_points.append(_cell_center(Vector2(cell)))
		if block_points.size() > 1:
			draw_polyline(
				block_points,
				Color(0.67, 0.49, 1.0, alpha),
				maxf(4.0, _cell_size * 0.07),
				true
			)
		var destination: Vector2i = block_path.get("to", Vector2i.ZERO)
		_draw_cell_texture(
			movable_block_texture,
			_cell_rect(destination),
			0.88,
			Color(1.0, 1.0, 1.0, alpha * 0.78)
		)


func _draw_trail() -> void:
	if _trail.size() < 2:
		return
	var points := PackedVector2Array()
	for cell in _trail:
		points.append(_cell_center(cell))
	draw_polyline(points, Color(0.03, 0.34, 0.46, 0.72), maxf(7.0, _cell_size * 0.12), true)
	draw_polyline(points, Color(0.93, 1.0, 1.0, 0.70), maxf(2.0, _cell_size * 0.038), true)
	draw_circle(points[-1], maxf(5.0, _cell_size * 0.12), Color(0.03, 0.34, 0.46, 0.78), false, maxf(2.0, _cell_size * 0.038), true)


func _draw_player(center: Vector2) -> void:
	var radius := _cell_size * 0.31
	var bob := 0.0 if reduced_motion else sin(_pulse * 3.4) * _cell_size * 0.018
	center.y += bob
	draw_circle(
		center + Vector2(0.0, radius * 0.82),
		radius * 0.92,
		Color(0.01, 0.08, 0.12, 0.30),
		true,
		-1.0,
		true
	)
	draw_circle(center, radius * 1.27, Color(0.25, 0.88, 0.98, 0.16), true, -1.0, true)
	if player_texture == null:
		draw_circle(center, radius, Color("57bfe5"), true, -1.0, true)
		return
	var size := Vector2.ONE * _cell_size * 1.10
	draw_texture_rect(player_texture, Rect2(center - size * 0.5, size), false)
