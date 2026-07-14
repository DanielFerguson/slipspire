extends SceneTree

## Headless course authoring report.
##
## Foundation only (shipping default):
##   godot --headless --path . --script res://tools/report_levels.gd
## Every published and preview pack:
##   godot --headless --path . --script res://tools/report_levels.gd -- --all
## One explicit pack:
##   godot --headless --path . --script res://tools/report_levels.gd -- --pack=ridges

const LevelCatalogScript := preload("res://scripts/level_catalog.gd")
const LevelValidatorScript := preload("res://scripts/level_validator.gd")
const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	var pack_ids := PackedStringArray([LevelCatalogScript.DEFAULT_PACK_ID])
	if "--all" in arguments:
		pack_ids = LevelCatalogScript.all_pack_ids()
	else:
		for argument in arguments:
			if String(argument).begins_with("--pack="):
				var pack_id := String(argument).trim_prefix("--pack=")
				if not LevelCatalogScript.has_pack(pack_id):
					printerr("ERROR: Unknown pack '%s'." % pack_id)
					quit(2)
					return
				pack_ids = PackedStringArray([pack_id])
			elif argument != "--all":
				printerr("ERROR: Unknown report argument '%s'." % argument)
				quit(2)
				return

	var errors := PackedStringArray()
	var total := 0
	var all_levels: Array = []
	for pack_id in pack_ids:
		var levels := LevelCatalogScript.all_levels(pack_id)
		all_levels.append_array(levels)
		total += levels.size()
		print(
			"\n[%s] %s (%s)"
			% [
				String(pack_id),
				LevelCatalogScript.pack_name(pack_id),
				LevelCatalogScript.pack_status(pack_id),
			]
		)
		print("#  id                         size   par  states  branch  opt  traps  route")
		for index in range(levels.size()):
			var level: Dictionary = levels[index]
			var grid: Array = level["grid"]
			var metrics := PuzzleSolverScript.analyze(level)
			print(
				"%02d %-26s %2dx%-2d %4d %7d %7.2f %4d %6d  %s"
				% [
					index + 1,
					String(level["id"]),
					String(grid[0]).length(),
					grid.size(),
					int(metrics["shortest_moves"]),
					int(metrics["reachable_states"]),
					float(metrics["average_branching"]),
					int(metrics["shortest_solution_count"]),
					int(metrics["trap_states"]),
					String(metrics["shortest_solution"]),
				]
			)
		for error in LevelValidatorScript.validate_catalog(levels):
			errors.append("%s: %s" % [String(pack_id), error])

	# A combined validation pass enforces globally unique IDs in addition to each
	# pack's local authoring guarantees.
	for error in LevelValidatorScript.validate_catalog(all_levels):
		if String(error).contains("repeats level id"):
			errors.append("global: %s" % error)

	if errors.is_empty():
		print("\nPASS: %d courses across %d pack(s) are valid." % [total, pack_ids.size()])
		quit(0)
		return
	for error in errors:
		printerr("ERROR: %s" % error)
	quit(1)
