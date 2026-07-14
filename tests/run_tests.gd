extends SceneTree

const BoardModelScript := preload("res://scripts/board_model.gd")
const LevelDataScript := preload("res://scripts/level_data.gd")
const LevelCatalogScript := preload("res://scripts/level_catalog.gd")
const LevelValidatorScript := preload("res://scripts/level_validator.gd")
const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")
const ProgressStoreScript := preload("res://scripts/progress_store.gd")
const SwipeInputScript := preload("res://scripts/swipe_input.gd")

var _failures := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_level_validation()
	_test_level_resource_contract()
	_test_puzzle_solver()
	_test_campaign_validation()
	_test_slide_and_goal_rules()
	_test_powder_rules()
	_test_advanced_mechanics()
	_test_blocked_move_and_undo()
	_test_swipe_classification()
	_test_pointer_event_flow()
	_test_progress_store()
	_test_progress_v2_stable_ids()
	_test_shipped_levels()

	if _failures > 0:
		printerr("FAILED: %d of %d checks failed." % [_failures, _checks])
		quit(1)
		return
	print("PASS: %d gameplay checks passed." % _checks)
	quit(0)


func _test_level_validation() -> void:
	var model: IceBoardModel = BoardModelScript.new()
	_check(not model.load_level({"grid": ["#####", "#S.G#", "####"]}), "rejects uneven row widths")
	_check(not model.load_level({"grid": ["#####", "#S.X#", "#####"]}), "rejects unknown tiles")
	_check(not model.load_level({"grid": ["#####", "#S..#", "#####"]}), "requires exactly one goal")
	_check(not model.load_level({"grid": ["#####", "#G..#", "#####"]}), "requires exactly one start")


func _test_level_resource_contract() -> void:
	var data = LevelDataScript.new()
	data.id = &"resource_test"
	data.display_name = "Resource Test"
	data.hint = "Typed data remains runtime-compatible."
	data.par_moves = 1
	data.solution = "R"
	data.grid = PackedStringArray(["#####", "#SG.#", "#####"])
	var level: Dictionary = data.to_dictionary()
	_check(level["id"] == "resource_test" and level["name"] == "Resource Test", "typed level data exposes runtime metadata")
	_check(level["grid"] is Array and level["grid"] == ["#####", "#SG.#", "#####"], "typed level data converts its grid for the board model")

	var catalog_level := LevelCatalogScript.level_at(0)
	(catalog_level["grid"] as Array)[0] = "changed"
	_check(LevelCatalogScript.level_at(0)["grid"][0] == "#####", "catalog callers cannot mutate the authored resource")


func _test_puzzle_solver() -> void:
	var one_move := {
		"grid": ["#####", "#S.G#", "#####"],
	}
	var one_move_metrics := PuzzleSolverScript.analyze(one_move)
	_check(bool(one_move_metrics["valid"]) and bool(one_move_metrics["solvable"]), "solver accepts a valid solvable board")
	_check(int(one_move_metrics["shortest_moves"]) == 1, "solver finds a one-move shortest route")
	_check(String(one_move_metrics["shortest_solution"]) == "R", "solver records a replayable shortest route")
	_check(int(one_move_metrics["shortest_solution_count"]) == 1, "solver counts unique shortest routes")
	_check(PuzzleSolverScript.solution_reaches_goal(one_move, "R"), "solver replays a valid recorded route")
	_check(not PuzzleSolverScript.solution_reaches_goal(one_move, "L"), "solver rejects a blocked recorded route")

	var unsolvable := {
		"grid": ["#####", "#S###", "###G#", "#####"],
	}
	var unsolvable_metrics := PuzzleSolverScript.analyze(unsolvable)
	_check(bool(unsolvable_metrics["valid"]) and not bool(unsolvable_metrics["solvable"]), "solver reports a valid but unsolvable board")
	_check(int(unsolvable_metrics["shortest_moves"]) == -1, "unsolvable boards have no shortest move count")

	var invalid_metrics := PuzzleSolverScript.analyze({"grid": ["#####", "#S..#", "#####"]})
	_check(not bool(invalid_metrics["valid"]) and not (invalid_metrics["errors"] as PackedStringArray).is_empty(), "solver preserves board validation errors")


func _test_campaign_validation() -> void:
	var expected_ids := PackedStringArray([
		"first_glide",
		"goal_glide",
		"first_drift",
		"brake_line",
		"cold_corners",
		"crosswind",
		"northbound",
		"crystal_circuit",
		"switchback",
		"crystal_weave",
		"narrowing_orbit",
		"white_horizon",
	])
	_check(LevelCatalogScript.count() == 12, "campaign ships twelve ordered levels")
	_check(LevelCatalogScript.active_pack_id() == "foundation", "catalog loads the generated Foundation pack")
	_check(LevelCatalogScript.active_pack_name() == "Foundation Campaign", "catalog exposes generated pack metadata")
	_check(LevelCatalogScript.all_ids() == expected_ids, "campaign ids remain stable and ordered")
	_check(LevelCatalogScript.index_of_id("crystal_circuit") == 7, "catalog resolves a stable id to its current position")
	_check(LevelCatalogScript.index_of_id("missing") == -1, "catalog safely rejects an unknown id")
	_check(LevelCatalogScript.level_for_id("goal_glide")["name"] == "Goal Glide", "catalog resolves runtime data by stable id")
	_check(LevelCatalogScript.level_for_id("missing").is_empty(), "unknown ids do not return unrelated level data")

	var errors := LevelValidatorScript.validate_catalog(LevelCatalogScript.all_levels())
	_check(errors.is_empty(), "campaign metadata, grids, targets, and solutions pass authoring validation")
	_check(LevelValidatorScript.validate_catalog(LevelCatalogScript.all_data()).is_empty(), "catalog validator accepts generated pack resources directly")

	var duplicate := LevelCatalogScript.all_levels().slice(0, 2)
	duplicate[1]["id"] = duplicate[0]["id"]
	_check(not LevelValidatorScript.validate_catalog(duplicate).is_empty(), "catalog validator rejects duplicate stable ids")

	var bad_metadata := LevelCatalogScript.level_at(0)
	bad_metadata["id"] = "Not A Stable ID"
	bad_metadata["hint"] = ""
	bad_metadata["par_moves"] = 2
	_check(LevelValidatorScript.validate_level(bad_metadata).size() >= 3, "level validator reports independent metadata and target errors")


func _test_slide_and_goal_rules() -> void:
	var model: IceBoardModel = BoardModelScript.new()
	var loaded := model.load_level({"grid": [
		"#######",
		"#S..G.#",
		"#.....#",
		"#######",
	]})
	_check(loaded, "loads a valid rectangular level")
	var result := model.try_move(Vector2i.RIGHT)
	_check(result["moved"], "accepts a clear cardinal move")
	_check(model.player_position == Vector2i(4, 1), "goal stops a slide before the next wall")
	_check(model.complete, "entering the goal completes the level")
	_check(model.move_count == 1, "one slide counts as one move")
	var after_win := model.try_move(Vector2i.DOWN)
	_check(not after_win["moved"], "movement is locked after completion")


func _test_powder_rules() -> void:
	var level := {
		"grid": [
			"#######",
			"#S.P.G#",
			"#######",
		],
	}
	var model: IceBoardModel = BoardModelScript.new()
	_check(model.load_level(level), "powder is accepted as authored terrain")
	_check(not model.is_blocked(Vector2i(3, 1)), "powder remains traversable")

	var first_slide := model.try_move(Vector2i.RIGHT)
	_check(
		first_slide["path"] == [Vector2i(2, 1), Vector2i(3, 1)],
		"entering powder ends the slide on that tile"
	)
	_check(
		model.player_position == Vector2i(3, 1)
		and model.move_count == 1
		and not model.complete,
		"a powder landing is an ordinary incomplete move"
	)

	var undone := model.undo_move()
	_check(
		undone["moved"]
		and model.player_position == model.start_position
		and model.move_count == 0,
		"undo restores the position and move count before a powder landing"
	)
	_check(
		model.try_move(Vector2i.RIGHT)["to"] == Vector2i(3, 1),
		"static powder produces the same landing when revisited"
	)
	var second_slide := model.try_move(Vector2i.RIGHT)
	_check(
		second_slide["path"] == [Vector2i(4, 1), Vector2i(5, 1)]
		and model.complete
		and model.move_count == 2,
		"a later move departs powder normally and can reach the goal"
	)

	var metrics := PuzzleSolverScript.analyze(level)
	_check(
		int(metrics["shortest_moves"]) == 2
		and String(metrics["shortest_solution"]) == "RR"
		and int(metrics["shortest_solution_count"]) == 1,
		"the real solver treats powder as a deterministic stopping state"
	)

	var consecutive: IceBoardModel = BoardModelScript.new()
	consecutive.load_level({"grid": ["#######", "#SPPG.#", "#######"]})
	consecutive.try_move(Vector2i.RIGHT)
	var next_powder := consecutive.try_move(Vector2i.RIGHT)
	_check(
		next_powder["to"] == Vector2i(3, 1) and not consecutive.complete,
		"consecutive powder tiles stop one entry at a time"
	)

	var goal_first: IceBoardModel = BoardModelScript.new()
	goal_first.load_level({"grid": ["#######", "#S.GP.#", "#######"]})
	goal_first.try_move(Vector2i.RIGHT)
	_check(
		goal_first.complete and goal_first.player_position == Vector2i(3, 1),
		"the goal still completes immediately when powder lies beyond it"
	)


func _test_advanced_mechanics() -> void:
	var ridge_model: IceBoardModel = BoardModelScript.new()
	_check(ridge_model.load_level({
		"grid": ["#######", "#S...G#", "#######"],
		"ridges": ["3,1,R"],
	}), "directional ridge records load")
	var ridge_move := ridge_model.try_move(Vector2i.RIGHT)
	_check(
		ridge_move["to"] == Vector2i(3, 1)
		and (ridge_move["events"] as Array).any(func(event: Dictionary) -> bool: return event["type"] == "ridge_stop"),
		"a ridge stops travel only from its authored high side"
	)
	var reverse_ridge_state := ridge_model.current_state()
	reverse_ridge_state["player"] = Vector2i(5, 1)
	_check(
		ridge_model.transition_from(reverse_ridge_state, Vector2i.LEFT)["to"] == Vector2i(1, 1),
		"the low side of a one-way ridge remains traversable"
	)

	var current_level := {
		"grid": ["#####", "#S..#", "#O..#", "#G..#", "#####"],
		"currents": ["3,1,D"],
	}
	var current_model: IceBoardModel = BoardModelScript.new()
	_check(current_model.load_level(current_level), "directional current records load")
	var current_move := current_model.try_move(Vector2i.RIGHT)
	_check(
		current_move["to"] == Vector2i(3, 3)
		and (current_move["path_segments"] as Array).size() == 2,
		"a current bends one move into a truthful multi-segment path"
	)
	var current_metrics := PuzzleSolverScript.analyze(current_level)
	_check(
		int(current_metrics["shortest_moves"]) == 2
		and PuzzleSolverScript.solution_reaches_goal(current_level, "RL"),
		"the complete-state solver follows current turns"
	)

	var block_model: IceBoardModel = BoardModelScript.new()
	_check(block_model.load_level({
		"grid": ["#######", "#S...G#", "#######"],
		"blocks": ["3,1"],
	}), "movable block records load")
	var push := block_model.try_move(Vector2i.RIGHT)
	_check(
		push["to"] == Vector2i(3, 1)
		and block_model.block_positions == [Vector2i(4, 1)]
		and (push["block_paths"] as Array).size() == 1,
		"impact slides a movable block and stops the player in its former cell"
	)
	block_model.undo_move()
	_check(
		block_model.player_position == block_model.start_position
		and block_model.block_positions == [Vector2i(3, 1)],
		"undo restores both player and block positions"
	)

	var fracture_model: IceBoardModel = BoardModelScript.new()
	_check(fracture_model.load_level({
		"grid": ["########", "#S.FP.G#", "########"],
	}), "fragile ice loads as visible terrain")
	fracture_model.try_move(Vector2i.RIGHT)
	_check(fracture_model.is_fragile_cracked(Vector2i(3, 1)), "crossing fresh fragile ice cracks it after the move")
	var fall := fracture_model.try_move(Vector2i.LEFT)
	_check(bool(fall["failed"]) and fall["failure_reason"] == "fragile_break", "crossing cracked ice triggers a deterministic fall")
	fracture_model.reset()
	_check(not fracture_model.is_fragile_cracked(Vector2i(3, 1)), "a fall/reset restores every fragile tile to fresh")

	var pressure_model: IceBoardModel = BoardModelScript.new()
	_check(pressure_model.load_level({
		"grid": ["#######", "#S....#", "#.....#", "#..G..#", "#######"],
		"pressure_switches": ["a@5,1"],
		"gates": ["a@3,2"],
	}), "linked pressure-switch and gate records load")
	pressure_model.try_move(Vector2i.RIGHT)
	_check(pressure_model.gate_is_open("a"), "landing on a pressure switch opens its linked gate")
	pressure_model.try_move(Vector2i.LEFT)
	_check(not pressure_model.gate_is_open("a"), "leaving a pressure switch closes its linked gate after the move")

	var toggle_model: IceBoardModel = BoardModelScript.new()
	_check(toggle_model.load_level({
		"grid": ["#######", "#S....#", "#.....#", "#..G..#", "#######"],
		"toggle_switches": ["a@3,1"],
		"gates": ["a@3,2"],
	}), "linked persistent-switch and gate records load")
	toggle_model.try_move(Vector2i.RIGHT)
	_check(toggle_model.gate_is_open("a"), "crossing a persistent switch toggles its gate until reset")
	toggle_model.undo_move()
	_check(not toggle_model.gate_is_open("a"), "undo restores persistent mechanism state")

	var seal_level := {
		"grid": ["#######", "#S..G.#", "#######"],
		"runes": ["sun@3,1"],
		"goal_requires": ["sun"],
	}
	var seal_model: IceBoardModel = BoardModelScript.new()
	_check(seal_model.load_level(seal_level), "rune and goal-seal records load")
	var seal_move := seal_model.try_move(Vector2i.RIGHT)
	_check(
		bool(seal_move["won"]) and "sun" in seal_model.collected_runes,
		"collecting the required rune activates the goal during the same move"
	)


func _test_blocked_move_and_undo() -> void:
	var model: IceBoardModel = BoardModelScript.new()
	model.load_level({"grid": [
		"#######",
		"#SO...#",
		"#....G#",
		"#######",
	]})
	var blocked := model.try_move(Vector2i.RIGHT)
	_check(not blocked["moved"], "a neighbouring obstacle blocks movement")
	_check(model.move_count == 0, "a blocked direction does not count as a move")
	_check(not model.can_undo(), "a blocked direction does not create undo history")

	var moved := model.try_move(Vector2i.DOWN)
	_check(moved["moved"], "another direction can still move after a blocked attempt")
	_check(model.player_position == Vector2i(1, 2), "slide stops immediately before the boundary")
	var undone := model.undo_move()
	_check(undone["moved"], "undo succeeds after a valid move")
	_check(model.player_position == model.start_position, "undo restores the previous position")
	_check(model.move_count == 0, "undo restores the previous move count")


func _test_swipe_classification() -> void:
	_check(
		SwipeInputScript.direction_from_drag(Vector2.ZERO, Vector2(20, 10), 44.0) == Vector2i.ZERO,
		"short drags are ignored"
	)
	_check(
		SwipeInputScript.direction_from_drag(Vector2.ZERO, Vector2(90, 30), 44.0) == Vector2i.RIGHT,
		"horizontal dominant drag resolves right"
	)
	_check(
		SwipeInputScript.direction_from_drag(Vector2.ZERO, Vector2(-70, 25), 44.0) == Vector2i.LEFT,
		"horizontal dominant drag resolves left"
	)
	_check(
		SwipeInputScript.direction_from_drag(Vector2.ZERO, Vector2(20, -80), 44.0) == Vector2i.UP,
		"vertical dominant drag resolves up"
	)
	_check(
		SwipeInputScript.direction_from_drag(Vector2.ZERO, Vector2(-15, 80), 44.0) == Vector2i.DOWN,
		"vertical dominant drag resolves down"
	)


func _test_pointer_event_flow() -> void:
	var swipe: SwipeInput = SwipeInputScript.new()
	root.add_child(swipe)
	var emitted: Array[Vector2i] = []
	swipe.swiped.connect(func(direction: Vector2i) -> void: emitted.append(direction))

	var mouse_press := InputEventMouseButton.new()
	mouse_press.button_index = MOUSE_BUTTON_LEFT
	mouse_press.pressed = true
	mouse_press.position = Vector2(20, 20)
	var mouse_release := InputEventMouseButton.new()
	mouse_release.button_index = MOUSE_BUTTON_LEFT
	mouse_release.pressed = false
	mouse_release.position = Vector2(100, 25)
	swipe._input(mouse_press)
	swipe._input(mouse_release)
	_check(emitted == [Vector2i.RIGHT], "mouse press/release events emit one dominant-axis swipe")

	var excluded_button := Button.new()
	excluded_button.position = Vector2.ZERO
	excluded_button.size = Vector2(140, 70)
	excluded_button.add_to_group("swipe_exclusion")
	root.add_child(excluded_button)
	swipe._input(mouse_press)
	swipe._input(mouse_release)
	_check(emitted.size() == 1, "a drag beginning on a UI action does not move the player")

	var touch_press := InputEventScreenTouch.new()
	touch_press.index = 7
	touch_press.pressed = true
	touch_press.position = Vector2(200, 100)
	var touch_release := InputEventScreenTouch.new()
	touch_release.index = 7
	touch_release.pressed = false
	touch_release.position = Vector2(205, 190)
	swipe._input(touch_press)
	swipe._input(touch_release)
	_check(emitted.size() == 2 and emitted.back() == Vector2i.DOWN, "touch press/release events emit one swipe")

	var canceled_press := InputEventScreenTouch.new()
	canceled_press.index = 8
	canceled_press.pressed = true
	canceled_press.position = Vector2(200, 100)
	var canceled_release := InputEventScreenTouch.new()
	canceled_release.index = 8
	canceled_release.pressed = false
	canceled_release.canceled = true
	canceled_release.position = Vector2(205, 190)
	swipe._input(canceled_press)
	swipe._input(canceled_release)
	_check(emitted.size() == 2, "a canceled touch does not emit a swipe")

	var locked_press := InputEventScreenTouch.new()
	locked_press.index = 9
	locked_press.pressed = true
	locked_press.position = Vector2(200, 100)
	var locked_release := InputEventScreenTouch.new()
	locked_release.index = 9
	locked_release.pressed = false
	locked_release.position = Vector2(205, 190)
	swipe.gestures_enabled = false
	swipe._input(locked_press)
	swipe.gestures_enabled = true
	swipe._input(locked_release)
	_check(emitted.size() == 2, "a touch begun while gestures are locked cannot become a later move")

	var interrupted_press := InputEventScreenTouch.new()
	interrupted_press.index = 10
	interrupted_press.pressed = true
	interrupted_press.position = Vector2(200, 100)
	var interrupted_release := InputEventScreenTouch.new()
	interrupted_release.index = 10
	interrupted_release.pressed = false
	interrupted_release.position = Vector2(205, 190)
	swipe._input(interrupted_press)
	swipe._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	swipe._input(interrupted_release)
	_check(emitted.size() == 2, "focus loss cancels an active touch")

	var key_event := InputEventKey.new()
	key_event.pressed = true
	key_event.physical_keycode = KEY_LEFT
	swipe._input(key_event)
	_check(emitted.size() == 3 and emitted.back() == Vector2i.LEFT, "movement keys are handled in the pre-GUI input stage")
	swipe.gestures_enabled = false
	swipe._input(key_event)
	_check(emitted.size() == 3, "movement keys remain available to UI focus while gameplay is locked")

	excluded_button.free()
	swipe.free()


func _test_progress_store() -> void:
	var test_path := "user://__ice_gym_progress_test.json"
	_remove_progress_files(test_path)

	var empty_store: ProgressStore = ProgressStoreScript.new()
	empty_store.save_path = test_path
	empty_store.load_progress(3)
	_check(
		empty_store.current_level == 0 and empty_store.unlocked_count == 1 and empty_store.best_moves.is_empty(),
		"missing progress starts with safe defaults"
	)

	var corrupt_file := FileAccess.open(test_path, FileAccess.WRITE)
	corrupt_file.store_string(JSON.stringify({
		"version": 1,
		"current_level": {"unexpected": true},
		"unlocked_count": [3],
		"best_moves": {"0": [5], "1": 7, "outside": 2, "9": 4},
	}))
	corrupt_file.close()
	var corrupt_store: ProgressStore = ProgressStoreScript.new()
	corrupt_store.save_path = test_path
	corrupt_store.load_progress(3)
	_check(corrupt_store.current_level == 0 and corrupt_store.unlocked_count == 1, "type-corrupt progress fields fall back safely")
	_check(corrupt_store.best_for(0) == 0 and corrupt_store.best_for(1) == 7, "invalid scores are ignored while valid scores survive")

	corrupt_store.record_completion(0, 5, 3)
	_check(corrupt_store.current_level == 1 and corrupt_store.unlocked_count == 2, "completion advances and unlocks progress")
	var reloaded_store: ProgressStore = ProgressStoreScript.new()
	reloaded_store.save_path = test_path
	reloaded_store.load_progress(3)
	_check(reloaded_store.current_level == 1 and reloaded_store.best_for(0) == 5, "saved progress survives a reload")
	reloaded_store.record_completion(0, 7, 3)
	_check(reloaded_store.best_for(0) == 5, "a slower replay does not replace the best score")
	reloaded_store.record_completion(0, 4, 3)
	_check(reloaded_store.best_for(0) == 4, "a faster replay replaces the best score")

	_remove_progress_files(test_path)


func _test_progress_v2_stable_ids() -> void:
	var test_path := "user://__ice_gym_progress_v2_test.json"
	_remove_progress_files(test_path)

	var legacy_file := FileAccess.open(test_path, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify({
		"version": 1,
		"current_level": 1,
		"unlocked_count": 2,
		"best_moves": {"0": 5, "1": 7},
	}))
	legacy_file.close()

	var migrated: ProgressStore = ProgressStoreScript.new()
	migrated.save_path = test_path
	migrated.load_progress(3, ["alpha", "beta", "gamma"])
	_check(migrated.current_level_id == "beta", "v1 migration maps the current index to a stable id")
	_check(migrated.best_for_id("alpha") == 5 and migrated.best_for_id("beta") == 7, "v1 migration maps scores to stable ids")
	_check(migrated.is_completed_id("alpha") and migrated.is_completed_id("beta"), "migrated scores infer completed levels")
	var migrated_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(test_path))
	_check(int(migrated_json.get("version", 0)) == 2, "v1 progress is immediately rewritten in the stable-id format")

	_check(migrated.record_completion_by_id("alpha", 4, true), "id completion persists a valid result")
	_check(migrated.has_clean_solve_id("alpha"), "clean-solve status is tracked separately from move count")
	_check(not migrated.record_completion_by_id("unknown", 4, true), "unknown ids cannot create progress records")
	_check(migrated.set_setting(&"reduced_motion", true), "known accessibility settings persist")
	_check(not migrated.set_setting(&"unknown_setting", true), "unknown settings are rejected")

	var reordered: ProgressStore = ProgressStoreScript.new()
	reordered.save_path = test_path
	reordered.load_progress(4, ["tutorial", "alpha", "beta", "gamma"])
	_check(reordered.current_level_id == "beta", "inserting a level preserves the current course by id")
	_check(reordered.is_unlocked_id("tutorial"), "a newly inserted first tutorial is automatically unlocked")
	_check(reordered.best_for_id("alpha") == 4 and reordered.best_for_id("beta") == 7, "inserting a level preserves scores by id")
	_check(reordered.has_clean_solve_id("alpha"), "inserting a level preserves clean-solve awards by id")
	_check(bool(reordered.get_setting(&"reduced_motion")), "saved settings survive a campaign reorder")

	var unknown_file := FileAccess.open(test_path, FileAccess.WRITE)
	unknown_file.store_string(JSON.stringify({
		"version": 2,
		"current_level_id": "alpha",
		"unlocked_level_ids": ["tutorial", "alpha", "removed"],
		"completed_level_ids": ["alpha", "removed"],
		"best_moves_by_id": {"alpha": 4, "removed": 1},
		"clean_solve_level_ids": ["alpha", "removed"],
		"settings": {"sound_enabled": "yes", "haptics_enabled": false},
	}))
	unknown_file.close()
	var cleaned: ProgressStore = ProgressStoreScript.new()
	cleaned.save_path = test_path
	cleaned.load_progress(2, ["tutorial", "alpha"])
	_check("removed" not in cleaned.get_unlocked_level_ids() and cleaned.best_for_id("removed") == 0, "removed and unknown ids are ignored safely")
	_check(bool(cleaned.get_setting(&"sound_enabled")) and not bool(cleaned.get_setting(&"haptics_enabled")), "invalid setting types fall back while valid booleans load")

	_remove_progress_files(test_path)


func _test_shipped_levels() -> void:
	var previous_target := 0
	for index in range(LevelCatalogScript.count()):
		var level := LevelCatalogScript.level_at(index)
		var model: IceBoardModel = BoardModelScript.new()
		_check(model.load_level(level), "level %d has valid grid data" % (index + 1))
		var metrics := PuzzleSolverScript.analyze(level)
		var shortest := int(metrics["shortest_moves"])
		_check(bool(metrics["solvable"]), "level %d is solvable" % (index + 1))
		_check(shortest == int(level["par_moves"]), "level %d target matches its shortest route" % (index + 1))
		_check(PuzzleSolverScript.solution_reaches_goal(level, String(level["solution"])), "level %d recorded solution reaches the goal" % (index + 1))
		_check(int(metrics["reachable_states"]) > 1, "level %d exposes more than its starting state" % (index + 1))
		_check(int(level["par_moves"]) >= previous_target, "level %d does not reverse the target-move curve" % (index + 1))
		if String(level["id"]) != "first_drift":
			_check(int(metrics["shortest_solution_count"]) == 1, "level %d has one shortest solution" % (index + 1))
		previous_target = int(level["par_moves"])


func _remove_progress_files(path: String) -> void:
	for candidate in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % description)
