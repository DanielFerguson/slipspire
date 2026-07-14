extends SceneTree

const BoardViewScript := preload("res://scripts/board_view.gd")
const BoardModelScript := preload("res://scripts/board_model.gd")
const SwipeInputScript := preload("res://scripts/swipe_input.gd")

var _failures := 0
var _checks := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_axis_confidence()
	_test_reduced_motion()
	_test_generated_surface_contract()
	_test_mechanic_art_contract()
	_test_powder_route_preview()
	_test_block_motion_contract()

	if _failures == 0:
		print("PASS: %d input polish checks passed." % _checks)
		quit(0)
	else:
		push_error("FAIL: %d input polish check(s) failed." % _failures)
		quit(1)


func _test_axis_confidence() -> void:
	_check(
		SwipeInputScript.direction_from_drag(
			Vector2.ZERO,
			Vector2(90.0, 30.0),
			44.0,
			1.25
		) == Vector2i.RIGHT,
		"a confident dominant axis is accepted"
	)
	_check(
		SwipeInputScript.direction_from_drag(
			Vector2.ZERO,
			Vector2(80.0, 70.0),
			44.0,
			1.25
		) == Vector2i.ZERO,
		"a near-diagonal drag is treated as ambiguous"
	)
	_check(
		SwipeInputScript.direction_from_drag(
			Vector2.ZERO,
			Vector2(80.0, 70.0),
			44.0,
			1.0
		) == Vector2i.RIGHT,
		"axis confidence remains configurable"
	)


func _test_reduced_motion() -> void:
	var board_view: IceBoardView = BoardViewScript.new()
	root.add_child(board_view)
	board_view.reduced_motion = true
	_check(not board_view.is_processing(), "reduced motion disables decorative frame updates")
	board_view.visual_player_position = Vector2(1.0, 1.0)
	var completion_count: Array[int] = [0]
	board_view.animation_finished.connect(func() -> void: completion_count[0] += 1)

	board_view.animate_path([
		Vector2i(2, 1),
		Vector2i(3, 1),
		Vector2i(4, 1),
	])
	_check(
		board_view.visual_player_position == Vector2(4.0, 1.0),
		"reduced motion snaps a slide to its destination"
	)
	_check(completion_count[0] == 1, "reduced motion still completes the gameplay transition")
	board_view.queue_free()


func _test_powder_route_preview() -> void:
	var model: IceBoardModel = BoardModelScript.new()
	model.load_level({"grid": ["#######", "#S.P.G#", "#######"]})
	var board_view: IceBoardView = BoardViewScript.new()
	root.add_child(board_view)
	board_view.set_board(model)
	board_view.preview_direction(Vector2i.RIGHT, 1.0)
	_check(
		board_view._preview_path == [Vector2i(2, 1), Vector2i(3, 1)],
		"the route preview ends at the first powder tile"
	)
	board_view.queue_free()


func _test_block_motion_contract() -> void:
	var model: IceBoardModel = BoardModelScript.new()
	model.load_level({
		"grid": ["#######", "#S....#", "#...G.#", "#######"],
		"blocks": ["3,1"],
	})
	var board_view: IceBoardView = BoardViewScript.new()
	root.add_child(board_view)
	board_view.set_board(model)
	board_view.preview_direction(Vector2i.RIGHT, 1.0)
	_check(
		(board_view._preview_result.get("block_paths", []) as Array).size() == 1,
		"block preview exposes the same destination path as the canonical transition"
	)
	var result := model.try_move(Vector2i.RIGHT)
	board_view.animate_result(result)
	_check(
		board_view._block_animation_active
		and board_view._animated_block_position == Vector2(3, 1)
		and board_view._animated_block_destination == Vector2i(5, 1),
		"player and movable block animation begin from the transition's authored paths"
	)
	board_view.stop_animation()
	_check(not board_view._block_animation_active, "interrupting animation clears transient block presentation")
	board_view.queue_free()


func _test_generated_surface_contract() -> void:
	var board_view: IceBoardView = BoardViewScript.new()
	_check(
		board_view.ice_surface_texture != null
		and board_view.powder_surface_texture != null
		and board_view.wall_surface_texture != null,
		"the generated board material set is available to the renderer"
	)
	_check(
		board_view.blocker_texture != null
		and board_view.player_texture != null
		and board_view.goal_texture != null,
		"the generated board sprite set is available to the renderer"
	)
	_check(
		board_view.ice_surface_opacity >= 0.40 and board_view.ice_surface_opacity <= 0.75,
		"generated ice art stays inside the richer readability range"
	)
	_check(
		board_view.powder_surface_opacity > board_view.ice_surface_opacity
		and board_view.powder_surface_opacity <= 1.0
		and board_view.wall_surface_opacity <= 1.0,
		"generated Powder and wall materials stay inside their presentation contract"
	)
	board_view.queue_free()


func _test_mechanic_art_contract() -> void:
	var board_view: IceBoardView = BoardViewScript.new()
	_check(
		board_view.ridge_texture != null
		and board_view.current_texture != null
		and board_view.movable_block_texture != null,
		"directional and shifting mechanics have production raster assets"
	)
	_check(
		board_view.fragile_fresh_texture != null
		and board_view.fragile_cracked_texture != null
		and board_view.fragile_breaking_texture != null,
		"all three fragile-ice states have visible production assets"
	)
	_check(
		board_view.pressure_off_texture != null
		and board_view.pressure_on_texture != null
		and board_view.toggle_off_texture != null
		and board_view.toggle_on_texture != null,
		"pressure and persistent switches expose both logical states"
	)
	_check(
		board_view.gate_closed_texture != null
		and board_view.gate_open_texture != null
		and board_view.rune_texture != null
		and board_view.rune_collected_texture != null
		and board_view.goal_seal_texture != null,
		"gate, rune, and goal-seal states have visible production assets"
	)
	_check(board_view.whiteout_texture != null, "Whiteout has an explicit generated fog asset")
	var production_textures: Array[Texture2D] = [
		board_view.ridge_texture,
		board_view.current_texture,
		board_view.movable_block_texture,
		board_view.fragile_fresh_texture,
		board_view.fragile_cracked_texture,
		board_view.fragile_breaking_texture,
		board_view.pressure_off_texture,
		board_view.pressure_on_texture,
		board_view.toggle_off_texture,
		board_view.toggle_on_texture,
		board_view.gate_closed_texture,
		board_view.gate_open_texture,
		board_view.rune_texture,
		board_view.rune_collected_texture,
		board_view.goal_seal_texture,
		board_view.whiteout_texture,
	]
	var production_textures_valid := true
	for texture: Texture2D in production_textures:
		if (
			not texture.resource_path.begins_with("res://assets/art/mechanics/")
			or not texture.resource_path.ends_with(".png")
			or texture.get_size().x < 256.0
			or texture.get_size().y < 256.0
		):
			production_textures_valid = false
	_check(
		production_textures_valid,
		"every advanced mechanic state uses a production PNG rather than a prototype SVG"
	)
	var model: IceBoardModel = BoardModelScript.new()
	model.load_level({"grid": ["#####", "#S.G#", "#####"], "whiteout": true})
	root.add_child(board_view)
	board_view.set_whiteout_enabled(true)
	board_view.set_board(model)
	_check(board_view.whiteout_enabled and board_view._whiteout_reveal_seconds > 0.0, "Whiteout begins with a fair full-board reveal")
	board_view.queue_free()


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	push_error(description)
