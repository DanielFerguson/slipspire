class_name IceLevelValidator
extends RefCounted

## Authoring-time checks for individual puzzles and ordered campaign packs.

const BoardModelScript := preload("res://scripts/board_model.gd")
const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")

const MIN_BOARD_SIZE := 3
const MAX_BOARD_SIZE := 10


static func validate_catalog(levels: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	var ids := {}
	for index in range(levels.size()):
		var level := _as_dictionary(levels[index])
		var prefix := "Level %d" % (index + 1)
		var id := String(level.get("id", ""))
		if ids.has(id) and not id.is_empty():
			errors.append("%s repeats level id '%s'." % [prefix, id])
		ids[id] = true
		for error in validate_level(level):
			errors.append("%s: %s" % [prefix, error])
	return errors


static func validate_level(level: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var id := String(level.get("id", ""))
	var display_name := String(level.get("name", ""))
	var hint := String(level.get("hint", ""))
	var solution := String(level.get("solution", ""))
	var par_moves := int(level.get("par_moves", 0)) if level.get("par_moves", 0) is int else 0

	if id.is_empty():
		errors.append("Missing id.")
	elif not id.is_valid_identifier() or id != id.to_lower():
		errors.append("Id must use lowercase snake_case characters.")
	if display_name.strip_edges().is_empty():
		errors.append("Missing display name.")
	if hint.strip_edges().is_empty():
		errors.append("Missing hint.")
	if par_moves < 1:
		errors.append("Target moves must be a positive integer.")
	if solution.is_empty():
		errors.append("Missing recorded solution.")
	for index in range(solution.length()):
		if not solution.substr(index, 1) in ["R", "L", "D", "U"]:
			errors.append("Recorded solution contains an unknown direction.")
			break

	var model: IceBoardModel = BoardModelScript.new()
	if not model.load_level(level):
		for model_error in model.validation_errors:
			errors.append(model_error)
		return errors
	if model.width < MIN_BOARD_SIZE or model.height < MIN_BOARD_SIZE:
		errors.append("Board must be at least %dx%d." % [MIN_BOARD_SIZE, MIN_BOARD_SIZE])
	if model.width > MAX_BOARD_SIZE or model.height > MAX_BOARD_SIZE:
		errors.append("Board must be at most %dx%d for mobile readability." % [MAX_BOARD_SIZE, MAX_BOARD_SIZE])

	var analysis := PuzzleSolverScript.analyze(level)
	if not bool(analysis["solvable"]):
		errors.append("Board is not solvable.")
	elif int(analysis["shortest_moves"]) != par_moves:
		errors.append(
			"Target is %d moves, but the shortest route is %d."
			% [par_moves, int(analysis["shortest_moves"])]
		)
	if solution.length() != par_moves:
		errors.append("Recorded solution length must match the target move count.")
	elif not PuzzleSolverScript.solution_reaches_goal(level, solution):
		errors.append("Recorded solution does not reach the goal in the target move count.")
	return errors


static func _as_dictionary(level: Variant) -> Dictionary:
	if level is Dictionary:
		return (level as Dictionary).duplicate(true)
	if level != null and level.has_method("to_dictionary"):
		return level.to_dictionary()
	return {}
