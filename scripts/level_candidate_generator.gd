class_name IceLevelCandidateGenerator
extends RefCounted

## Deterministic, solver-filtered candidate generation for offline authoring.
##
## This script never reads from or writes to the campaign catalog. Callers receive
## plain dictionaries and decide where, if anywhere, candidate content is staged.

const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")
const BoardModelScript := preload("res://scripts/board_model.gd")
const MechanicCodecScript := preload("res://scripts/mechanic_codec.gd")

const SCHEMA_VERSION := 1
const GENERATOR_VERSION := "2.0.0"
const DEFAULT_ATTEMPTS_MULTIPLIER := 20
const MIN_BOARD_SIZE := 5
const MAX_BOARD_SIZE := 10
const MECHANIC_CLASSIC := "classic"
const MECHANIC_POWDER := "powder"
const MECHANIC_RIDGES := "ridges"
const MECHANIC_CURRENTS := "currents"
const MECHANIC_BLOCKS := "blocks"
const MECHANIC_FRACTURE := "fracture"
const MECHANIC_MECHANISMS := "mechanisms"
const MECHANICS := [
	MECHANIC_CLASSIC,
	MECHANIC_POWDER,
	MECHANIC_RIDGES,
	MECHANIC_CURRENTS,
	MECHANIC_BLOCKS,
	MECHANIC_FRACTURE,
	MECHANIC_MECHANISMS,
]
const MECHANISM_MODES := ["pressure", "toggle", "seal", "combined"]
const POWDER_TILE := BoardModelScript.POWDER_TILE
const DEFAULT_MIN_POWDER_TILES := 1
const DEFAULT_MAX_POWDER_TILES := 3
const DEFAULT_MIN_SOLUTION_POWDER_STOPS := 1
const DEFAULT_MIN_MECHANIC_FEATURES := 1
const DEFAULT_MAX_MECHANIC_FEATURES := 3
const DEFAULT_MIN_SOLUTION_MECHANIC_EVENTS := 1


static func generate(raw_config: Dictionary = {}) -> Dictionary:
	var config := normalize_config(raw_config)
	var requested_count := int(config["requested_count"])
	var attempt_limit := requested_count * int(config["attempts_multiplier"])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(config["seed"])

	var accepted: Array[Dictionary] = []
	var fingerprints := {}
	var rejections := {
		"invalid": 0,
		"powder_capacity": 0,
		"mechanic_capacity": 0,
		"unsolvable": 0,
		"target_moves": 0,
		"optimal_routes": 0,
		"traps": 0,
		"powder_usage": 0,
		"mechanic_usage": 0,
		"duplicate": 0,
	}
	var attempts := 0

	while attempts < attempt_limit:
		attempts += 1
		var mechanic := String(config["mechanic"])
		var uses_powder := mechanic == MECHANIC_POWDER
		# Keep the classic call path byte-stable. In particular, do not consume an
		# extra RNG value merely to decide that zero Powder tiles should be placed.
		var generated := _random_candidate(config, rng)
		var grid: Array = generated.get("grid", [])
		if grid.is_empty():
			var capacity_reason := "powder_capacity" if uses_powder else ("mechanic_capacity" if mechanic != MECHANIC_CLASSIC else "invalid")
			if not rejections.has(capacity_reason):
				rejections[capacity_reason] = 0
			rejections[capacity_reason] = int(rejections[capacity_reason]) + 1
			continue
		var analysis := PuzzleSolverScript.analyze(generated)
		var rejection := _rejection_reason(analysis, config)
		if not rejection.is_empty():
			rejections[rejection] = int(rejections[rejection]) + 1
			continue
		var features := _feature_metrics(generated, analysis, config)
		if (
			uses_powder
			and int(features["selected_solution_powder_stops"])
			< int(config["min_solution_powder_stops"])
		):
			rejections["powder_usage"] = int(rejections["powder_usage"]) + 1
			continue
		if (
			mechanic not in [MECHANIC_CLASSIC, MECHANIC_POWDER]
			and int(features["selected_solution_mechanic_events"])
			< int(config["min_solution_mechanic_events"])
		):
			rejections["mechanic_usage"] = int(rejections.get("mechanic_usage", 0)) + 1
			continue

		var fingerprint := canonical_level_fingerprint(generated)
		if fingerprints.has(fingerprint):
			rejections["duplicate"] = int(rejections["duplicate"]) + 1
			continue
		fingerprints[fingerprint] = true

		var metrics := _plain_metrics(analysis)
		var rank_components := _rank_components(metrics, features)
		accepted.append({
			"attempt": attempts,
			"fingerprint": fingerprint,
			"grid": grid,
			"mechanics": _mechanic_fields(generated),
			"metrics": metrics,
			"features": features,
			"rank_components": rank_components,
			"rank_score": int(rank_components["total"]),
		})

	accepted.sort_custom(_candidate_precedes)
	var survivor_count := accepted.size()
	var survivor_shortfall := maxi(0, requested_count - survivor_count)
	var warnings: Array[String] = []
	if survivor_shortfall > 0:
		warnings.append(
			"Only %d unique candidates survived the hard filters; %d more were requested."
			% [survivor_count, survivor_shortfall]
		)
	while accepted.size() > requested_count:
		accepted.pop_back()
	var batch_id := String(config["batch_id"])
	var padding := maxi(3, str(maxi(1, requested_count)).length())
	for index in range(accepted.size()):
		var candidate := accepted[index]
		var ordinal := index + 1
		var suffix := String.num_int64(ordinal).pad_zeros(padding)
		var candidate_id := "%s_%s" % [batch_id, suffix]
		candidate["rank"] = ordinal
		candidate["id"] = candidate_id
		candidate["name"] = "Candidate %s" % suffix
		candidate["hint"] = "Generated candidate; requires human curation."
		candidate["source_path"] = "content/candidates/%s/%s.ice" % [batch_id, candidate_id]
		accepted[index] = candidate

	return {
		"schema_version": SCHEMA_VERSION,
		"generator_version": GENERATOR_VERSION,
		"batch_id": batch_id,
		"seed": int(config["seed"]),
		"config": config,
		"requested_count": requested_count,
		"survivor_count": survivor_count,
		"survivor_shortfall": survivor_shortfall,
		"accepted_count": accepted.size(),
		"attempt_limit": attempt_limit,
		"attempts": attempts,
		"complete": accepted.size() == requested_count,
		"rejections": rejections,
		"warnings": warnings,
		"candidates": accepted,
	}


static func normalize_config(raw_config: Dictionary = {}) -> Dictionary:
	var requested_count := maxi(0, _config_int(raw_config, "requested_count", "count", 10))
	var attempts_multiplier := maxi(
		1,
		_config_int(
			raw_config,
			"attempts_multiplier",
			"attempt_multiplier",
			DEFAULT_ATTEMPTS_MULTIPLIER
		)
	)
	var min_width := clampi(_config_int(raw_config, "min_width", "width_min", 5), MIN_BOARD_SIZE, MAX_BOARD_SIZE)
	var max_width := clampi(_config_int(raw_config, "max_width", "width_max", 10), MIN_BOARD_SIZE, MAX_BOARD_SIZE)
	var min_height := clampi(_config_int(raw_config, "min_height", "height_min", 5), MIN_BOARD_SIZE, MAX_BOARD_SIZE)
	var max_height := clampi(_config_int(raw_config, "max_height", "height_max", 10), MIN_BOARD_SIZE, MAX_BOARD_SIZE)
	if min_width > max_width:
		var old_min_width := min_width
		min_width = max_width
		max_width = old_min_width
	if min_height > max_height:
		var old_min_height := min_height
		min_height = max_height
		max_height = old_min_height

	var min_target_moves := maxi(1, _config_int(raw_config, "min_target_moves", "min_moves", 1))
	var max_target_moves := maxi(1, _config_int(raw_config, "max_target_moves", "max_moves", 15))
	if min_target_moves > max_target_moves:
		var old_min_moves := min_target_moves
		min_target_moves = max_target_moves
		max_target_moves = old_min_moves

	var min_crystals := maxi(
		0,
		_config_int(
			raw_config,
			"min_crystals",
			"min_obstacles",
			1
		)
	)
	var max_crystals := maxi(
		0,
		_config_int(
			raw_config,
			"max_crystals",
			"max_obstacles",
			12
		)
	)
	if min_crystals > max_crystals:
		var old_min_crystals := min_crystals
		min_crystals = max_crystals
		max_crystals = old_min_crystals

	var mechanic := String(raw_config.get("mechanic", MECHANIC_CLASSIC)).strip_edges().to_lower()
	if mechanic not in MECHANICS:
		# The CLI rejects unknown values. Direct API callers still receive a safe,
		# non-Powder configuration instead of an unrecognised generation mode.
		mechanic = MECHANIC_CLASSIC
	var min_powder_tiles := 0
	var max_powder_tiles := 0
	var min_solution_powder_stops := 0
	if mechanic == MECHANIC_POWDER:
		min_powder_tiles = maxi(
			1,
			_config_int(
				raw_config,
				"min_powder_tiles",
				"min_powder",
				DEFAULT_MIN_POWDER_TILES
			)
		)
		max_powder_tiles = maxi(
			1,
			_config_int(
				raw_config,
				"max_powder_tiles",
				"max_powder",
				DEFAULT_MAX_POWDER_TILES
			)
		)
		if min_powder_tiles > max_powder_tiles:
			var old_min_powder_tiles := min_powder_tiles
			min_powder_tiles = max_powder_tiles
			max_powder_tiles = old_min_powder_tiles
		min_solution_powder_stops = maxi(
			1,
			_config_int(
				raw_config,
				"min_solution_powder_stops",
				"min_powder_stops",
				DEFAULT_MIN_SOLUTION_POWDER_STOPS
			)
		)

	var seed := _config_int(raw_config, "seed", "generator_seed", 1)
	var min_mechanic_features := maxi(1, _config_int(raw_config, "min_mechanic_features", "min_features", DEFAULT_MIN_MECHANIC_FEATURES))
	var max_mechanic_features := maxi(1, _config_int(raw_config, "max_mechanic_features", "max_features", DEFAULT_MAX_MECHANIC_FEATURES))
	if min_mechanic_features > max_mechanic_features:
		var old_min_features := min_mechanic_features
		min_mechanic_features = max_mechanic_features
		max_mechanic_features = old_min_features
	var mechanism_mode := String(raw_config.get("mechanism_mode", "pressure")).strip_edges().to_lower()
	if mechanism_mode not in MECHANISM_MODES:
		mechanism_mode = "pressure"
	var explicit_batch_id := String(raw_config.get("batch_id", "")).strip_edges()
	var config := {
		"seed": seed,
		"requested_count": requested_count,
		"attempts_multiplier": attempts_multiplier,
		"min_width": min_width,
		"max_width": max_width,
		"min_height": min_height,
		"max_height": max_height,
		"min_target_moves": min_target_moves,
		"max_target_moves": max_target_moves,
		"min_crystals": min_crystals,
		"max_crystals": max_crystals,
		"mechanic": mechanic,
		"min_powder_tiles": min_powder_tiles,
		"max_powder_tiles": max_powder_tiles,
		"min_solution_powder_stops": min_solution_powder_stops,
		"min_mechanic_features": min_mechanic_features,
		"max_mechanic_features": max_mechanic_features,
		"min_solution_mechanic_events": maxi(1, _config_int(raw_config, "min_solution_mechanic_events", "min_mechanic_events", DEFAULT_MIN_SOLUTION_MECHANIC_EVENTS)),
		"mechanism_mode": mechanism_mode,
		"whiteout": bool(raw_config.get("whiteout", false)),
		"require_unique_optimal": bool(raw_config.get("require_unique_optimal", raw_config.get("unique_optimal", true))),
		"max_traps": int(raw_config.get("max_traps", 0)),
	}
	config["batch_id"] = (
		_sanitize_id(explicit_batch_id)
		if not explicit_batch_id.is_empty()
		else _default_batch_id(config)
	)
	return config


static func serialize_candidate(candidate: Dictionary, generator_seed: int) -> String:
	var metrics: Dictionary = candidate.get("metrics", {})
	var features: Dictionary = candidate.get("features", {})
	var mechanic := String(features.get("mechanic", MECHANIC_CLASSIC))
	var tags := "generated" if mechanic == MECHANIC_CLASSIC else "generated, %s" % mechanic
	var mechanics: Dictionary = candidate.get("mechanics", {})
	var advanced := String(features.get("mechanic", MECHANIC_CLASSIC)) not in [MECHANIC_CLASSIC, MECHANIC_POWDER] or bool(mechanics.get("whiteout", false))
	var lines := PackedStringArray([
		"schema: %s" % ("ice-level/2" if advanced else "ice-level/1"),
		"id: %s" % String(candidate.get("id", "")),
		"name: %s" % String(candidate.get("name", "")),
		"hint: %s" % String(candidate.get("hint", "Generated candidate; requires human curation.")),
		"status: candidate",
		"tags: %s" % tags,
		"expect_moves: %d" % int(metrics.get("shortest_moves", -1)),
		"expect_optimal_routes: %d" % int(metrics.get("shortest_solution_count", 0)),
		"expect_max_traps: %d" % int(metrics.get("trap_states", 0)),
		"generator_seed: %d" % generator_seed,
	])
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes"]:
		var values: Array = mechanics.get(key, [])
		if not values.is_empty():
			lines.append("%s: %s" % [key, "; ".join(PackedStringArray(values))])
	var required: Array = mechanics.get("goal_requires", [])
	if not required.is_empty():
		lines.append("goal_requires: %s" % ", ".join(PackedStringArray(required)))
	if bool(mechanics.get("whiteout", false)):
		lines.append("whiteout: true")
	lines.append("---")
	for row in candidate.get("grid", []):
		lines.append(String(row))
	return "\n".join(lines) + "\n"


static func canonical_fingerprint(grid: Array) -> String:
	var canonical := ""
	var transformed := _copy_grid(grid)
	for _rotation in range(4):
		for variant: Array[String] in [transformed, _reflect_horizontally(transformed)]:
			var serialized := "\n".join(PackedStringArray(variant))
			if canonical.is_empty() or serialized < canonical:
				canonical = serialized
		transformed = _rotate_clockwise(transformed)
	return canonical.sha256_text()


static func canonical_level_fingerprint(level: Dictionary) -> String:
	var canonical := ""
	var transformed := _copy_level(level)
	for _rotation in range(4):
		for variant: Dictionary in [transformed, _reflect_level_horizontally(transformed)]:
			var serialized := _serialize_level_shape(variant)
			if canonical.is_empty() or serialized < canonical:
				canonical = serialized
		transformed = _rotate_level_clockwise(transformed)
	return canonical.sha256_text()


static func _random_candidate(config: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var mechanic := String(config["mechanic"])
	var grid := _random_powder_grid(config, rng) if mechanic == MECHANIC_POWDER else _random_grid(config, rng)
	if grid.is_empty():
		return {}
	var level := {"grid": grid}
	if mechanic not in [MECHANIC_CLASSIC, MECHANIC_POWDER]:
		level.merge(_random_mechanic_overlays(grid, config, rng), true)
		if int(_mechanic_feature_count(level, mechanic)) < int(config["min_mechanic_features"]):
			return {}
	if bool(config.get("whiteout", false)):
		level["whiteout"] = true
	return level


static func _random_mechanic_overlays(grid: Array, config: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var mechanic := String(config["mechanic"])
	var open_cells := _cells_with_tile(grid, ".")
	_shuffle(open_cells, rng)
	var feature_count := rng.randi_range(
		int(config["min_mechanic_features"]),
		int(config["max_mechanic_features"])
	)
	if open_cells.size() < feature_count:
		return {}
	match mechanic:
		MECHANIC_RIDGES:
			var candidates: Array[String] = []
			for cell in open_cells:
				for direction in BoardModelScript.CARDINAL_DIRECTIONS:
					var other: Vector2i = cell + direction
					if _grid_tile(grid, other) in [".", "S", "G", "P", "F"]:
						candidates.append("%d,%d,%s" % [cell.x, cell.y, _direction_code(direction)])
			_shuffle_strings(candidates, rng)
			if candidates.size() < feature_count:
				return {}
			return {"ridges": candidates.slice(0, feature_count)}
		MECHANIC_CURRENTS:
			var records: Array[String] = []
			for index in range(feature_count):
				var direction: Vector2i = BoardModelScript.CARDINAL_DIRECTIONS[rng.randi_range(0, 3)]
				records.append("%d,%d,%s" % [open_cells[index].x, open_cells[index].y, _direction_code(direction)])
			return {"currents": records}
		MECHANIC_BLOCKS:
			var block_records: Array[String] = []
			for index in range(mini(feature_count, 2)):
				block_records.append("%d,%d" % [open_cells[index].x, open_cells[index].y])
			return {"blocks": block_records}
		MECHANIC_FRACTURE:
			var fractured := _copy_grid(grid)
			for index in range(feature_count):
				fractured[open_cells[index].y] = _replace_tile(fractured[open_cells[index].y], open_cells[index].x, "F")
			return {"grid": fractured}
		MECHANIC_MECHANISMS:
			return _random_mechanism_overlays(open_cells, config, rng)
	return {}


static func _random_mechanism_overlays(open_cells: Array[Vector2i], config: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var mode := String(config.get("mechanism_mode", "pressure"))
	var feature_count := int(config["min_mechanic_features"])
	if mode == "seal":
		var rune_count := mini(maxi(1, feature_count), mini(3, open_cells.size()))
		var rune_records: Array[String] = []
		var required: Array[String] = []
		for index in range(rune_count):
			var group := "rune_%d" % (index + 1)
			rune_records.append("%s@%d,%d" % [group, open_cells[index].x, open_cells[index].y])
			required.append(group)
		return {"runes": rune_records, "goal_requires": required}
	if mode == "combined":
		if open_cells.size() < 5:
			return {}
		return {
			"pressure_switches": ["pressure@%d,%d" % [open_cells[0].x, open_cells[0].y]],
			"toggle_switches": ["toggle@%d,%d" % [open_cells[1].x, open_cells[1].y]],
			"gates": [
				"pressure@%d,%d" % [open_cells[2].x, open_cells[2].y],
				"toggle@%d,%d" % [open_cells[3].x, open_cells[3].y],
			],
			"runes": ["rune_1@%d,%d" % [open_cells[4].x, open_cells[4].y]],
			"goal_requires": ["rune_1"],
		}
	if open_cells.size() < 2:
		return {}
	var switch_key := "pressure_switches" if mode == "pressure" else "toggle_switches"
	return {
		switch_key: ["a@%d,%d" % [open_cells[0].x, open_cells[0].y]],
		"gates": ["a@%d,%d" % [open_cells[1].x, open_cells[1].y]],
	}


static func _random_grid(config: Dictionary, rng: RandomNumberGenerator) -> Array[String]:
	var width := rng.randi_range(int(config["min_width"]), int(config["max_width"]))
	var height := rng.randi_range(int(config["min_height"]), int(config["max_height"]))
	var interior: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			interior.append(Vector2i(x, y))
	_shuffle(interior, rng)

	var available_for_crystals := maxi(0, interior.size() - 2)
	var min_crystals := int(config["min_crystals"])
	if available_for_crystals < min_crystals:
		return []
	var max_crystals := mini(int(config["max_crystals"]), available_for_crystals)
	var crystal_count := rng.randi_range(min_crystals, max_crystals)

	var tiles: Array[Array] = []
	for y in range(height):
		var row: Array[String] = []
		for x in range(width):
			row.append("#" if x == 0 or y == 0 or x == width - 1 or y == height - 1 else ".")
		tiles.append(row)

	for index in range(crystal_count):
		_set_tile(tiles, interior[index], "O")
	_set_tile(tiles, interior[crystal_count], "S")
	_set_tile(tiles, interior[crystal_count + 1], "G")

	var grid: Array[String] = []
	for row: Array in tiles:
		grid.append("".join(PackedStringArray(row)))
	return grid


static func _random_powder_grid(config: Dictionary, rng: RandomNumberGenerator) -> Array[String]:
	var width := rng.randi_range(int(config["min_width"]), int(config["max_width"]))
	var height := rng.randi_range(int(config["min_height"]), int(config["max_height"]))
	var interior: Array[Vector2i] = []
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			interior.append(Vector2i(x, y))
	_shuffle(interior, rng)

	var available_for_features := maxi(0, interior.size() - 2)
	var min_crystals := int(config["min_crystals"])
	var min_powder_tiles := int(config["min_powder_tiles"])
	if available_for_features < min_crystals + min_powder_tiles:
		return []
	var max_powder_tiles := mini(
		int(config["max_powder_tiles"]),
		available_for_features - min_crystals
	)
	if max_powder_tiles < min_powder_tiles:
		return []
	var powder_count := rng.randi_range(min_powder_tiles, max_powder_tiles)
	var max_crystals := mini(
		int(config["max_crystals"]),
		available_for_features - powder_count
	)
	if max_crystals < min_crystals:
		return []
	var crystal_count := rng.randi_range(min_crystals, max_crystals)

	var tiles: Array[Array] = []
	for y in range(height):
		var row: Array[String] = []
		for x in range(width):
			row.append("#" if x == 0 or y == 0 or x == width - 1 or y == height - 1 else ".")
		tiles.append(row)

	var next_index := 0
	for _index in range(crystal_count):
		_set_tile(tiles, interior[next_index], "O")
		next_index += 1
	for _index in range(powder_count):
		_set_tile(tiles, interior[next_index], POWDER_TILE)
		next_index += 1
	_set_tile(tiles, interior[next_index], "S")
	next_index += 1
	_set_tile(tiles, interior[next_index], "G")

	var grid: Array[String] = []
	for row: Array in tiles:
		grid.append("".join(PackedStringArray(row)))
	return grid


static func _rejection_reason(analysis: Dictionary, config: Dictionary) -> String:
	if not bool(analysis.get("valid", false)):
		return "invalid"
	if not bool(analysis.get("solvable", false)):
		return "unsolvable"
	var shortest_moves := int(analysis.get("shortest_moves", -1))
	if shortest_moves < int(config["min_target_moves"]) or shortest_moves > int(config["max_target_moves"]):
		return "target_moves"
	if bool(config["require_unique_optimal"]) and int(analysis.get("shortest_solution_count", 0)) != 1:
		return "optimal_routes"
	var max_traps := int(config["max_traps"])
	if max_traps >= 0 and int(analysis.get("trap_states", 0)) > max_traps:
		return "traps"
	return ""


static func _plain_metrics(analysis: Dictionary) -> Dictionary:
	return {
		"shortest_moves": int(analysis["shortest_moves"]),
		"shortest_solution": String(analysis["shortest_solution"]),
		"shortest_solution_count": int(analysis["shortest_solution_count"]),
		"reachable_states": int(analysis["reachable_states"]),
		"legal_transitions": int(analysis["legal_transitions"]),
		"average_branching": float(analysis["average_branching"]),
		"trap_states": int(analysis["trap_states"]),
		"terminal_dead_ends": int(analysis["terminal_dead_ends"]),
		"max_distance": int(analysis["max_distance"]),
	}


static func _feature_metrics(level: Dictionary, analysis: Dictionary, config: Dictionary) -> Dictionary:
	var mechanic := String(config["mechanic"])
	var grid: Array = level.get("grid", [])
	var powder_tile_count := _count_tile(grid, POWDER_TILE)
	var powder_stops := 0
	var used_powder_tiles := {}
	var mechanic_events := 0
	var mechanic_event_positions := {}
	if bool(analysis.get("solvable", false)):
		var replay := PuzzleSolverScript.replay(level, String(analysis.get("shortest_solution", "")))
		if bool(replay.get("valid", false)):
			for event: Dictionary in replay.get("events", []):
				var event_type := String(event.get("type", ""))
				if event_type == "powder_stop":
					powder_stops += 1
					used_powder_tiles[event.get("position", Vector2i.ZERO)] = true
				if event_type in _event_types_for_mechanic(mechanic):
					mechanic_events += 1
					if event.has("position"):
						mechanic_event_positions[event["position"]] = true
	var unique_powder_tiles := used_powder_tiles.size()
	var mechanic_feature_count := _mechanic_feature_count(level, mechanic)
	return {
		"mechanic": mechanic,
		"powder_tile_count": powder_tile_count,
		"selected_solution_powder_stops": powder_stops,
		"selected_solution_unique_powder_tiles": unique_powder_tiles,
		"unused_powder_tiles": maxi(0, powder_tile_count - unique_powder_tiles),
		"mechanic_feature_count": mechanic_feature_count,
		"selected_solution_mechanic_events": mechanic_events,
		"selected_solution_unique_mechanic_positions": mechanic_event_positions.size(),
		"unused_mechanic_features": maxi(0, mechanic_feature_count - mechanic_event_positions.size()),
	}


static func _rank_components(metrics: Dictionary, features: Dictionary) -> Dictionary:
	var shortest_moves := int(metrics["shortest_moves"]) * 10000
	var reachable_states := int(metrics["reachable_states"]) * 100
	var max_distance := int(metrics["max_distance"]) * 10
	var average_branching := int(round(float(metrics["average_branching"]) * 100.0))
	var trap_penalty := -int(metrics["trap_states"]) * 1000
	var terminal_dead_end_penalty := -int(metrics["terminal_dead_ends"]) * 500
	var multiple_optimal_penalty := -maxi(
		0,
		int(metrics["shortest_solution_count"]) - 1
	) * 250
	var powder_use := 0
	var unused_powder_penalty := 0
	var mechanic_use := 0
	var unused_mechanic_penalty := 0
	if String(features.get("mechanic", MECHANIC_CLASSIC)) == MECHANIC_POWDER:
		# Reward mechanic-bearing routes, not raw Powder density. An unused tile is
		# a stronger negative signal than another repeated stop is a positive one.
		powder_use = (
			int(features["selected_solution_unique_powder_tiles"]) * 2500
			+ int(features["selected_solution_powder_stops"]) * 250
		)
		unused_powder_penalty = -int(features["unused_powder_tiles"]) * 3000
	elif String(features.get("mechanic", MECHANIC_CLASSIC)) != MECHANIC_CLASSIC:
		mechanic_use = (
			int(features["selected_solution_unique_mechanic_positions"]) * 2500
			+ int(features["selected_solution_mechanic_events"]) * 250
		)
		unused_mechanic_penalty = -int(features["unused_mechanic_features"]) * 3000
	var total := (
		shortest_moves
		+ reachable_states
		+ max_distance
		+ average_branching
		+ trap_penalty
		+ terminal_dead_end_penalty
		+ multiple_optimal_penalty
		+ powder_use
		+ unused_powder_penalty
		+ mechanic_use
		+ unused_mechanic_penalty
	)
	return {
		"shortest_moves": shortest_moves,
		"reachable_states": reachable_states,
		"max_distance": max_distance,
		"average_branching": average_branching,
		"trap_penalty": trap_penalty,
		"terminal_dead_end_penalty": terminal_dead_end_penalty,
		"multiple_optimal_penalty": multiple_optimal_penalty,
		"powder_use": powder_use,
		"unused_powder_penalty": unused_powder_penalty,
		"mechanic_use": mechanic_use,
		"unused_mechanic_penalty": unused_mechanic_penalty,
		"total": total,
	}


static func _candidate_precedes(left: Dictionary, right: Dictionary) -> bool:
	var left_score := int(left["rank_score"])
	var right_score := int(right["rank_score"])
	if left_score != right_score:
		return left_score > right_score
	var left_moves := int((left["metrics"] as Dictionary)["shortest_moves"])
	var right_moves := int((right["metrics"] as Dictionary)["shortest_moves"])
	if left_moves != right_moves:
		return left_moves > right_moves
	return String(left["fingerprint"]) < String(right["fingerprint"])


static func _default_batch_id(config: Dictionary) -> String:
	var signature := "%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s|%d|%s|%d|%d|%d|%d|%d|%d|%s|%s" % [
		GENERATOR_VERSION,
		int(config["seed"]),
		int(config["requested_count"]),
		int(config["attempts_multiplier"]),
		int(config["min_width"]),
		int(config["max_width"]),
		int(config["min_height"]),
		int(config["max_height"]),
		int(config["min_target_moves"]),
		int(config["max_target_moves"]),
		int(config["min_crystals"]),
		int(config["max_crystals"]),
		str(bool(config["require_unique_optimal"])),
		int(config["max_traps"]),
		String(config["mechanic"]),
		int(config["min_powder_tiles"]),
		int(config["max_powder_tiles"]),
		int(config["min_solution_powder_stops"]),
		int(config["min_mechanic_features"]),
		int(config["max_mechanic_features"]),
		int(config["min_solution_mechanic_events"]),
		String(config["mechanism_mode"]),
		str(bool(config["whiteout"])),
	]
	var seed_token := "n%d" % absi(int(config["seed"])) if int(config["seed"]) < 0 else str(int(config["seed"]))
	return "batch_%s_%s" % [seed_token, signature.sha256_text().substr(0, 8)]


static func _sanitize_id(value: String) -> String:
	var output := ""
	var previous_was_separator := false
	for index in range(value.length()):
		var character := value.substr(index, 1).to_lower()
		if character in "abcdefghijklmnopqrstuvwxyz0123456789":
			output += character
			previous_was_separator = false
		elif not output.is_empty() and not previous_was_separator:
			output += "_"
			previous_was_separator = true
	output = output.trim_suffix("_")
	if output.is_empty():
		return "batch"
	if output.substr(0, 1) in "0123456789":
		output = "batch_" + output
	return output


static func _config_int(config: Dictionary, primary: String, alias: String, fallback: int) -> int:
	if config.has(primary):
		return int(config[primary])
	if config.has(alias):
		return int(config[alias])
	return fallback


static func _shuffle(values: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var temporary := values[index]
		values[index] = values[other]
		values[other] = temporary


static func _set_tile(tiles: Array[Array], position: Vector2i, tile: String) -> void:
	var row: Array = tiles[position.y]
	row[position.x] = tile
	tiles[position.y] = row


static func _count_tile(grid: Array, tile: String) -> int:
	var count := 0
	for raw_row in grid:
		var row := String(raw_row)
		for index in range(row.length()):
			if row.substr(index, 1) == tile:
				count += 1
	return count


static func _mechanic_fields(level: Dictionary) -> Dictionary:
	var result := {}
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes", "goal_requires"]:
		var values: Array = level.get(key, [])
		if not values.is_empty():
			result[key] = values.duplicate()
	if bool(level.get("whiteout", false)):
		result["whiteout"] = true
	return result


static func _mechanic_feature_count(level: Dictionary, mechanic: String) -> int:
	match mechanic:
		MECHANIC_POWDER:
			return _count_tile(level.get("grid", []), POWDER_TILE)
		MECHANIC_RIDGES:
			return (level.get("ridges", []) as Array).size()
		MECHANIC_CURRENTS:
			return (level.get("currents", []) as Array).size()
		MECHANIC_BLOCKS:
			return (level.get("blocks", []) as Array).size()
		MECHANIC_FRACTURE:
			return _count_tile(level.get("grid", []), BoardModelScript.FRAGILE_TILE)
		MECHANIC_MECHANISMS:
			return (
				(level.get("pressure_switches", []) as Array).size()
				+ (level.get("toggle_switches", []) as Array).size()
				+ (level.get("gates", []) as Array).size()
				+ (level.get("runes", []) as Array).size()
			)
	return 0


static func _event_types_for_mechanic(mechanic: String) -> Array[String]:
	match mechanic:
		MECHANIC_RIDGES:
			return ["ridge_stop"]
		MECHANIC_CURRENTS:
			return ["current_turn"]
		MECHANIC_BLOCKS:
			return ["block_push"]
		MECHANIC_FRACTURE:
			return ["fragile_cross", "fragile_crack"]
		MECHANIC_MECHANISMS:
			return ["pressure_on", "toggle", "gate_cross", "rune_collect", "sealed_goal"]
	return []


static func _cells_with_tile(grid: Array, tile: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(grid.size()):
		var row := String(grid[y])
		for x in range(row.length()):
			if row.substr(x, 1) == tile:
				cells.append(Vector2i(x, y))
	return cells


static func _grid_tile(grid: Array, position: Vector2i) -> String:
	if position.y < 0 or position.y >= grid.size():
		return " "
	var row := String(grid[position.y])
	if position.x < 0 or position.x >= row.length():
		return " "
	return row.substr(position.x, 1)


static func _replace_tile(row: String, index: int, tile: String) -> String:
	return row.substr(0, index) + tile + row.substr(index + 1)


static func _direction_code(direction: Vector2i) -> String:
	return MechanicCodecScript.direction_code(direction)


static func _shuffle_strings(values: Array[String], rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var temporary := values[index]
		values[index] = values[other]
		values[other] = temporary


static func _copy_level(level: Dictionary) -> Dictionary:
	var result := {"grid": _copy_grid(level.get("grid", []))}
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes", "goal_requires"]:
		if level.has(key):
			result[key] = (level[key] as Array).duplicate()
	if bool(level.get("whiteout", false)):
		result["whiteout"] = true
	return result


static func _rotate_level_clockwise(level: Dictionary) -> Dictionary:
	var grid: Array[String] = _copy_grid(level.get("grid", []))
	var old_height := grid.size()
	var result := {"grid": _rotate_clockwise(grid)}
	_transform_records(level, result, func(position: Vector2i) -> Vector2i: return Vector2i(old_height - 1 - position.y, position.x), func(direction: Vector2i) -> Vector2i: return Vector2i(-direction.y, direction.x))
	return result


static func _reflect_level_horizontally(level: Dictionary) -> Dictionary:
	var grid: Array[String] = _copy_grid(level.get("grid", []))
	var width := 0 if grid.is_empty() else grid[0].length()
	var result := {"grid": _reflect_horizontally(grid)}
	_transform_records(level, result, func(position: Vector2i) -> Vector2i: return Vector2i(width - 1 - position.x, position.y), func(direction: Vector2i) -> Vector2i: return Vector2i(-direction.x, direction.y))
	return result


static func _transform_records(level: Dictionary, result: Dictionary, position_transform: Callable, direction_transform: Callable) -> void:
	for key: String in ["ridges", "currents"]:
		var records: Array[String] = []
		for raw_record in level.get(key, []):
			var parsed := MechanicCodecScript.parse_directional(String(raw_record))
			if not bool(parsed.get("valid", false)):
				continue
			var position: Vector2i = position_transform.call(parsed["position"])
			var direction: Vector2i = direction_transform.call(parsed["direction"])
			records.append("%d,%d,%s" % [position.x, position.y, _direction_code(direction)])
		records.sort()
		if not records.is_empty():
			result[key] = records
	var block_records: Array[String] = []
	for raw_record in level.get("blocks", []):
		var parsed := MechanicCodecScript.parse_position(String(raw_record))
		if bool(parsed.get("valid", false)):
			var position: Vector2i = position_transform.call(parsed["position"])
			block_records.append("%d,%d" % [position.x, position.y])
	block_records.sort()
	if not block_records.is_empty():
		result["blocks"] = block_records
	for key: String in ["pressure_switches", "toggle_switches", "gates", "runes"]:
		var grouped_records: Array[String] = []
		for raw_record in level.get(key, []):
			var parsed := MechanicCodecScript.parse_grouped_position(String(raw_record))
			if not bool(parsed.get("valid", false)):
				continue
			var position: Vector2i = position_transform.call(parsed["position"])
			grouped_records.append("%s@%d,%d" % [parsed["group"], position.x, position.y])
		grouped_records.sort()
		if not grouped_records.is_empty():
			result[key] = grouped_records
	if level.has("goal_requires"):
		var required: Array = (level["goal_requires"] as Array).duplicate()
		required.sort()
		result["goal_requires"] = required
	if bool(level.get("whiteout", false)):
		result["whiteout"] = true


static func _serialize_level_shape(level: Dictionary) -> String:
	var lines := PackedStringArray(level.get("grid", []))
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes", "goal_requires"]:
		var records: Array = level.get(key, [])
		if not records.is_empty():
			var sorted := PackedStringArray(records)
			sorted.sort()
			lines.append("%s=%s" % [key, ";".join(sorted)])
	if bool(level.get("whiteout", false)):
		lines.append("whiteout=true")
	return "\n".join(lines)


static func _copy_grid(grid: Array) -> Array[String]:
	var result: Array[String] = []
	for row in grid:
		result.append(String(row))
	return result


static func _rotate_clockwise(grid: Array[String]) -> Array[String]:
	var result: Array[String] = []
	if grid.is_empty():
		return result
	var old_height := grid.size()
	var old_width := grid[0].length()
	for new_y in range(old_width):
		var row := ""
		for new_x in range(old_height):
			row += grid[old_height - 1 - new_x].substr(new_y, 1)
		result.append(row)
	return result


static func _reflect_horizontally(grid: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for source_row in grid:
		var row := ""
		for index in range(source_row.length() - 1, -1, -1):
			row += source_row.substr(index, 1)
		result.append(row)
	return result
