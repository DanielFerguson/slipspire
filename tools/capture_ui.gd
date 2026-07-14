extends SceneTree

## Renders a deterministic UI screen to PNG for design review without touching
## the player's real progress. Example:
## godot --path . --script res://tools/capture_ui.gd -- --screen=gameplay --output=/tmp/slipspire.png
## Add --source=content/candidates/<batch>/<candidate>.ice to review an
## unpublished authored board through the real gameplay presentation.
## A rendering display is required; the capture window closes automatically.

const MainScene := preload("res://scenes/main.tscn")
const LevelSourceScript := preload("res://scripts/ice_level_source.gd")
const LevelCatalogScript := preload("res://scripts/level_catalog.gd")
const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")
const TEST_PROGRESS_PATH := "user://__slipspire_capture_progress.json"


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var options := _parse_options()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(int(options.width), int(options.height))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	root.add_child(viewport)

	var main := MainScene.instantiate()
	var capture_key := "%s_%s" % [String(options.screen), String(options.pack)]
	if not String(options.source).is_empty():
		capture_key += "_source"
	if String(options.whiteout).to_lower() == "true":
		capture_key += "_whiteout"
	var capture_progress_path := TEST_PROGRESS_PATH + "_" + capture_key.validate_filename()
	main.progress.save_path = capture_progress_path
	viewport.add_child(main)
	await process_frame
	main._on_sound_toggled(false)
	main._on_haptics_toggled(false)

	match String(options.screen):
		"gameplay":
			if String(options.source).is_empty():
				var pack_id := String(options.pack)
				if pack_id.is_empty():
					pack_id = "foundation"
				if not LevelCatalogScript.has_pack(pack_id):
					printerr("Unknown capture pack '%s'." % pack_id)
					_remove_test_progress(capture_progress_path)
					quit(1)
					return
				main.current_pack_id = pack_id
				var level_index := clampi(
					int(options.level) - 1,
					0,
					LevelCatalogScript.count(pack_id) - 1
				)
				if String(options.whiteout).to_lower() == "true":
					var level_id := LevelCatalogScript.id_at(level_index, pack_id)
					main.progress.record_completion_by_id(level_id, 1, true)
					main.progress.set_setting("whiteout_challenge", true)
				main._load_level(level_index)
			elif not _load_source_level(main, String(options.source)):
				_remove_test_progress(capture_progress_path)
				quit(1)
				return
			main._set_app_screen(main.AppScreen.PLAYING)
			main._hide_tutorial()
		"tutorial":
			main._on_reduced_motion_toggled(true)
			main._on_level_selected(0, "foundation")
		"courses":
			main._show_level_select()
			if not String(options.pack).is_empty():
				main._on_chapter_selected(String(options.pack))
		"settings":
			main._show_settings()
		"completion":
			main._on_reduced_motion_toggled(true)
			main._on_level_selected(0, "foundation")
			main._on_swiped(Vector2i.RIGHT)
		_:
			main._show_home(false)
	if String(options.dpad).to_lower() == "true":
		main._on_control_pad_toggled(true)
	var preview_directions := {
		"left": Vector2i.LEFT,
		"right": Vector2i.RIGHT,
		"up": Vector2i.UP,
		"down": Vector2i.DOWN,
	}
	var preview_name := String(options.preview).to_lower()
	if preview_directions.has(preview_name):
		main._on_swipe_preview_changed(preview_directions[preview_name], 1.0)

	await process_frame
	await process_frame
	if int(options.settle_ms) > 0:
		await create_timer(float(options.settle_ms) / 1000.0).timeout
	var image := viewport.get_texture().get_image()
	if image == null:
		printerr("UI capture requires a rendering display; run this tool without --headless.")
		_remove_test_progress(capture_progress_path)
		quit(1)
		return
	var save_error := image.save_png(String(options.output))
	if save_error != OK:
		printerr("Could not save UI capture: %s" % error_string(save_error))
		quit(1)
		return
	print("Saved %s UI capture to %s (%dx%d)." % [options.screen, options.output, options.width, options.height])
	_remove_test_progress(capture_progress_path)
	quit(0)


func _parse_options() -> Dictionary:
	var result := {
		"screen": "home",
		"output": "/tmp/slipspire-ui.png",
		"width": 720,
		"height": 1280,
		"level": 12,
		"dpad": "false",
		"preview": "",
		"source": "",
		"pack": "",
		"whiteout": "false",
		"settle_ms": 0,
	}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--") or "=" not in argument:
			continue
		var parts := argument.trim_prefix("--").split("=", true, 1)
		var key := String(parts[0]).replace("-", "_") if parts.size() == 2 else ""
		if parts.size() != 2 or not result.has(key):
			continue
		if key in ["width", "height", "level", "settle_ms"]:
			result[key] = maxi(1, int(parts[1]))
		else:
			result[key] = parts[1]
	return result


func _load_source_level(main: Control, source_path: String) -> bool:
	var resolved_path := source_path
	if not resolved_path.is_absolute_path() and "://" not in resolved_path:
		resolved_path = "res://" + resolved_path.trim_prefix("./")
	var parsed := LevelSourceScript.parse_level_file(resolved_path)
	if not bool(parsed["valid"]):
		for error in parsed["errors"]:
			printerr("Could not load candidate source: %s" % error)
		return false
	var source: Dictionary = parsed["source"]
	var level := {
		"id": String(source["id"]),
		"name": String(source["name"]),
		"hint": String(source["hint"]),
		"grid": Array(source["grid"]),
		"ridges": Array(source.get("ridges", [])),
		"currents": Array(source.get("currents", [])),
		"blocks": Array(source.get("blocks", [])),
		"pressure_switches": Array(source.get("pressure_switches", [])),
		"toggle_switches": Array(source.get("toggle_switches", [])),
		"gates": Array(source.get("gates", [])),
		"runes": Array(source.get("runes", [])),
		"goal_requires": Array(source.get("goal_requires", [])),
		"whiteout": bool(source.get("whiteout", false)),
	}
	var analysis := PuzzleSolverScript.analyze(level)
	if not bool(analysis["valid"]) or not bool(analysis["solvable"]):
		printerr("Could not load candidate source: board is invalid or unsolvable.")
		return false
	level["par_moves"] = int(analysis["shortest_moves"])
	level["solution"] = String(analysis["shortest_solution"])
	if not main.board.load_level(level):
		printerr("Could not load candidate source: %s" % "; ".join(main.board.validation_errors))
		return false
	main.current_level_index = 0
	main.current_level = level
	main.state = main.GameState.READY
	main.win_overlay.hide()
	main.hint_label.text = String(level["hint"])
	main.board_view.set_board(main.board)
	main._refresh_hud()
	main.level_label.text = "CANDIDATE REVIEW"
	main.gameplay_eyebrow.text = "UNPUBLISHED COURSE"
	return true


func _remove_test_progress(progress_path := TEST_PROGRESS_PATH) -> void:
	for path in [progress_path, progress_path + ".bak", progress_path + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
