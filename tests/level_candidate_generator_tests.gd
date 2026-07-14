extends SceneTree

const CandidateGeneratorScript := preload("res://scripts/level_candidate_generator.gd")
const GeneratorToolScript := preload("res://tools/generate_levels.gd")

const DIRECTORY_TEST_PATH := "user://__ice_candidate_generator_directory_test"
const LevelSourceScript := preload("res://scripts/ice_level_source.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_deterministic_generation()
	_test_midrange_profile()
	_test_powder_deterministic_generation()
	_test_powder_hard_filters()
	_test_advanced_profiles()
	_test_hard_filters_and_attempt_limit()
	_test_minimum_crystal_capacity()
	_test_symmetry_fingerprint()
	_test_candidate_serialization()
	_test_cli_safety_contract()

	if _failures > 0:
		printerr("FAILED: %d of %d candidate-generator checks failed." % [_failures, _checks])
		quit(1)
		return
	print("PASS: %d candidate-generator checks passed." % _checks)
	quit(0)


func _test_deterministic_generation() -> void:
	var config := {
		"seed": 2407,
		"requested_count": 4,
		"attempts_multiplier": 30,
		"min_width": 5,
		"max_width": 7,
		"min_height": 5,
		"max_height": 7,
		"min_target_moves": 1,
		"max_target_moves": 12,
		"min_crystals": 1,
		"max_crystals": 7,
		"require_unique_optimal": false,
		"max_traps": -1,
	}
	var first := CandidateGeneratorScript.generate(config)
	var second := CandidateGeneratorScript.generate(config)
	_check(JSON.stringify(first, "", true) == JSON.stringify(second, "", true), "the same config and seed produce an identical structured result")
	_check(int(first["accepted_count"]) == 4 and bool(first["complete"]), "a broad profile fills its requested candidate count")
	_check(int(first["attempt_limit"]) == 120 and int(first["attempts"]) == 120, "generation evaluates the complete oversampling budget")
	_check(int(first["survivor_count"]) >= int(first["accepted_count"]), "the result distinguishes all survivors from the retained top set")
	_check(String(first["generator_version"]) == CandidateGeneratorScript.GENERATOR_VERSION, "the result identifies its generator version")
	_check(CandidateGeneratorScript.GENERATOR_VERSION == "2.0.0", "the advanced-mechanic generator records its version bump")
	_check(int(first["survivor_shortfall"]) == 0 and (first["warnings"] as Array).is_empty(), "a complete batch reports no survivor shortfall warnings")
	var report := GeneratorToolScript.report_for_disk(first)
	_check(String(report["generator_version"]) == CandidateGeneratorScript.GENERATOR_VERSION, "the disk report preserves the generator version")
	_check(int(report["survivor_shortfall"]) == 0 and (report["warnings"] as Array).is_empty(), "the disk report preserves shortfall and warning fields")

	var previous_score := 2147483647
	for candidate: Dictionary in first["candidates"]:
		var grid: Array = candidate["grid"]
		var width := String(grid[0]).length()
		_check(String(grid[0]) == "#".repeat(width) and String(grid[-1]) == "#".repeat(width), "generated boards have closed horizontal walls")
		for row in grid:
			_check(String(row).begins_with("#") and String(row).ends_with("#"), "generated boards have closed vertical walls")
		_check(String(candidate["id"]).ends_with("_%03d" % int(candidate["rank"])), "candidate ids use their zero-padded ranked index")
		_check(String(candidate["source_path"]).begins_with("content/candidates/"), "candidate source paths remain in the staging tree")
		_check(int(candidate["rank_score"]) <= previous_score, "accepted candidates are ranked deterministically")
		previous_score = int(candidate["rank_score"])


func _test_midrange_profile() -> void:
	var result := CandidateGeneratorScript.generate({
		"seed": 734,
		"requested_count": 3,
		"attempts_multiplier": 20,
		"min_width": 7,
		"max_width": 10,
		"min_height": 7,
		"max_height": 10,
		"min_target_moves": 5,
		"max_target_moves": 8,
		"min_crystals": 5,
		"max_crystals": 12,
		"require_unique_optimal": true,
		"max_traps": 4,
	})
	_check(bool(result["complete"]), "the default 20x oversampling budget can fill a representative midrange profile")
	var golden_attempts := [22, 36, 51]
	var golden_fingerprints := [
		"ad927e611ad6dec0a3156cd498a0767e6bc70e07f9a3fd50db1232dc4780bbf4",
		"34d4dd1d5824f019950852bf3db6c453df17d1dd480795250eacfb4172a53ee5",
		"ec23420b48f184585987a46e09a2001d3dc1ddc130100d091c917c6c517531d5",
	]
	var golden_scores := [72088, 71578, 61293]
	for index in range((result["candidates"] as Array).size()):
		var golden_candidate: Dictionary = result["candidates"][index]
		_check(
			int(golden_candidate["attempt"]) == golden_attempts[index],
			"the classic seed-734 profile preserves accepted attempt %d" % (index + 1)
		)
		_check(
			String(golden_candidate["fingerprint"]) == golden_fingerprints[index],
			"the classic seed-734 profile preserves fingerprint %d" % (index + 1)
		)
		_check(
			int(golden_candidate["rank_score"]) == golden_scores[index],
			"the classic seed-734 profile preserves rank score %d" % (index + 1)
		)
	for candidate: Dictionary in result["candidates"]:
		var metrics: Dictionary = candidate["metrics"]
		_check(int(metrics["shortest_moves"]) >= 5 and int(metrics["shortest_moves"]) <= 8, "retained candidates satisfy the requested move range")
		_check(int(metrics["shortest_solution_count"]) == 1, "retained midrange candidates have one optimal route")
		_check(int(metrics["trap_states"]) <= 4, "retained midrange candidates satisfy the trap cap")
		_check(String(candidate["features"]["mechanic"]) == "classic", "the default profile remains classic")
		_check(int(candidate["rank_components"]["powder_use"]) == 0, "classic ranking receives no Powder adjustment")


func _test_powder_deterministic_generation() -> void:
	var config := {
		"seed": 20260713,
		"requested_count": 3,
		"attempts_multiplier": 100,
		"min_width": 5,
		"max_width": 8,
		"min_height": 5,
		"max_height": 8,
		"min_target_moves": 1,
		"max_target_moves": 10,
		"min_crystals": 1,
		"max_crystals": 6,
		"mechanic": "powder",
		"min_powder_tiles": 1,
		"max_powder_tiles": 3,
		"min_solution_powder_stops": 1,
		"require_unique_optimal": false,
		"max_traps": -1,
	}
	var first := CandidateGeneratorScript.generate(config)
	var second := CandidateGeneratorScript.generate(config)
	_check(
		JSON.stringify(first, "", true) == JSON.stringify(second, "", true),
		"the same Powder config and seed produce an identical structured result"
	)
	_check(bool(first["complete"]), "a broad Powder profile fills its requested candidate count")
	_check(
		String(first["generator_version"]) == CandidateGeneratorScript.GENERATOR_VERSION,
		"Powder results record the bumped generator version"
	)
	for candidate: Dictionary in first["candidates"]:
		var features: Dictionary = candidate["features"]
		_check(String(features["mechanic"]) == "powder", "Powder candidates identify their mechanic")
		_check(
			int(features["powder_tile_count"]) >= 1 and int(features["powder_tile_count"]) <= 3,
			"Powder candidates respect their requested tile bounds"
		)
		_check(
			int(features["selected_solution_powder_stops"]) >= 1,
			"the selected shortest route uses Powder"
		)
		_check(
			int(candidate["rank_components"]["powder_use"]) > 0,
			"Powder use contributes a visible positive ranking component"
		)
		_check(
			_count_grid_tile(candidate["grid"], "P") == int(features["powder_tile_count"]),
			"reported Powder count matches the candidate grid"
		)

	var report := GeneratorToolScript.report_for_disk(first)
	var first_report_candidate: Dictionary = report["candidates"][0]
	_check(first_report_candidate.has("features"), "the disk report preserves mechanic features")
	_check(first_report_candidate.has("rank_components"), "the disk report preserves ranking components")
	var contact_sheet := GeneratorToolScript.contact_sheet_for_result(first)
	_check(contact_sheet.contains("Powder tiles"), "the contact sheet displays Powder tile counts")
	_check(contact_sheet.contains("Powder stops"), "the contact sheet displays selected-route Powder stops")


func _test_powder_hard_filters() -> void:
	var impossible_capacity := CandidateGeneratorScript.generate({
		"seed": 12,
		"requested_count": 2,
		"attempts_multiplier": 3,
		"min_width": 5,
		"max_width": 5,
		"min_height": 5,
		"max_height": 5,
		"min_crystals": 6,
		"max_crystals": 6,
		"mechanic": "powder",
		"min_powder_tiles": 2,
		"max_powder_tiles": 2,
		"min_solution_powder_stops": 1,
		"require_unique_optimal": false,
		"max_traps": -1,
	})
	_check(int(impossible_capacity["attempts"]) == 6, "Powder capacity failure consumes the full attempt budget")
	_check(
		int(impossible_capacity["rejections"]["powder_capacity"]) == 6,
		"Powder capacity failures have a dedicated rejection count"
	)

	var impossible_usage := CandidateGeneratorScript.generate({
		"seed": 47,
		"requested_count": 1,
		"attempts_multiplier": 100,
		"min_width": 6,
		"max_width": 8,
		"min_height": 6,
		"max_height": 8,
		"min_target_moves": 1,
		"max_target_moves": 15,
		"min_crystals": 1,
		"max_crystals": 6,
		"mechanic": "powder",
		"min_powder_tiles": 1,
		"max_powder_tiles": 1,
		"min_solution_powder_stops": 99,
		"require_unique_optimal": false,
		"max_traps": -1,
	})
	_check(not bool(impossible_usage["complete"]), "an impossible Powder-use filter reports a shortfall")
	_check(
		int(impossible_usage["rejections"]["powder_usage"]) > 0,
		"selected-route Powder-use failures have a dedicated rejection count"
	)


func _test_advanced_profiles() -> void:
	var profiles := [
		{"mechanic": "ridges", "seed": 26071301},
		{"mechanic": "currents", "seed": 26071302},
		{"mechanic": "blocks", "seed": 26071303, "max_mechanic_features": 2},
		{"mechanic": "fracture", "seed": 26071304},
		{"mechanic": "mechanisms", "seed": 26071305, "mechanism_mode": "pressure"},
	]
	for profile: Dictionary in profiles:
		var config := {
			"seed": int(profile["seed"]),
			"requested_count": 1,
			"attempts_multiplier": 100,
			"min_width": 5,
			"max_width": 8,
			"min_height": 5,
			"max_height": 8,
			"min_target_moves": 1,
			"max_target_moves": 12,
			"min_crystals": 1,
			"max_crystals": 6,
			"mechanic": String(profile["mechanic"]),
			"min_mechanic_features": 1,
			"max_mechanic_features": int(profile.get("max_mechanic_features", 3)),
			"min_solution_mechanic_events": 1,
			"mechanism_mode": String(profile.get("mechanism_mode", "pressure")),
			"require_unique_optimal": false,
			"max_traps": -1,
		}
		var result := CandidateGeneratorScript.generate(config)
		_check(bool(result["complete"]), "%s generation retains a solver-valid mechanic-bearing candidate" % profile["mechanic"])
		if not bool(result["complete"]):
			continue
		var candidate: Dictionary = result["candidates"][0]
		_check(
			int(candidate["features"]["selected_solution_mechanic_events"]) >= 1,
			"%s candidates use their mechanic on the selected route" % profile["mechanic"]
		)
		_check(
			int(candidate["rank_components"]["mechanic_use"]) > 0,
			"%s route use contributes an explicit ranking component" % profile["mechanic"]
		)
		var serialized := CandidateGeneratorScript.serialize_candidate(candidate, int(profile["seed"]))
		var parsed := LevelSourceScript.parse_level_text(serialized, "%s_candidate.ice" % profile["mechanic"])
		_check(bool(parsed["valid"]), "%s candidates round-trip through ice-level/2" % profile["mechanic"])

	var current_original := {
		"grid": ["#####", "#S..#", "#O..#", "#G..#", "#####"],
		"currents": ["3,1,D"],
	}
	var current_reflected := {
		"grid": ["#####", "#..S#", "#..O#", "#..G#", "#####"],
		"currents": ["1,1,D"],
	}
	_check(
		CandidateGeneratorScript.canonical_level_fingerprint(current_original)
		== CandidateGeneratorScript.canonical_level_fingerprint(current_reflected),
		"advanced symmetry fingerprints transform overlay position and direction"
	)


func _test_hard_filters_and_attempt_limit() -> void:
	var impossible := CandidateGeneratorScript.generate({
		"seed": 99,
		"requested_count": 2,
		"attempts_multiplier": 3,
		"min_target_moves": 99,
		"max_target_moves": 99,
		"require_unique_optimal": true,
		"max_traps": 0,
	})
	_check(int(impossible["attempts"]) == 6, "an exhausted batch stops at count times attempts multiplier")
	_check(int(impossible["accepted_count"]) == 0 and not bool(impossible["complete"]), "an exhausted batch reports partial completion explicitly")
	_check(int((impossible["rejections"] as Dictionary)["target_moves"]) > 0, "hard-filter rejections are counted by reason")
	_check(int(impossible["survivor_shortfall"]) == 2 and not (impossible["warnings"] as Array).is_empty(), "an incomplete batch reports its survivor shortfall and warning")

	var unique := CandidateGeneratorScript.generate({
		"seed": 17,
		"requested_count": 1,
		"attempts_multiplier": 100,
		"min_width": 5,
		"max_width": 6,
		"min_height": 5,
		"max_height": 6,
		"min_target_moves": 1,
		"max_target_moves": 10,
		"min_crystals": 1,
		"max_crystals": 5,
		"require_unique_optimal": true,
		"max_traps": 0,
	})
	_check(bool(unique["complete"]), "the unique-route profile can produce a solver-approved candidate")
	if bool(unique["complete"]):
		var metrics: Dictionary = (unique["candidates"] as Array)[0]["metrics"]
		_check(int(metrics["shortest_solution_count"]) == 1, "the unique optimal route filter is enforced")
		_check(int(metrics["trap_states"]) == 0, "the trap cap is enforced")


func _test_minimum_crystal_capacity() -> void:
	var result := CandidateGeneratorScript.generate({
		"seed": 31,
		"requested_count": 2,
		"attempts_multiplier": 3,
		"min_width": 5,
		"max_width": 5,
		"min_height": 5,
		"max_height": 5,
		"min_crystals": 8,
		"max_crystals": 8,
		"require_unique_optimal": false,
		"max_traps": -1,
	})
	_check(int(result["attempts"]) == 6, "an impossible minimum crystal count still consumes the full attempt budget")
	_check(int(result["survivor_count"]) == 0, "a board that cannot fit the minimum crystal count never survives")
	_check(int((result["rejections"] as Dictionary)["invalid"]) == 6, "capacity failures are reported as invalid attempts instead of lowering the requested minimum")


func _test_symmetry_fingerprint() -> void:
	var original := [
		"#####",
		"#SO.#",
		"#..G#",
		"#####",
	]
	var reflected := [
		"#####",
		"#.OS#",
		"#G..#",
		"#####",
	]
	var rotated := [
		"####",
		"#.S#",
		"#.O#",
		"#G.#",
		"####",
	]
	_check(CandidateGeneratorScript.canonical_fingerprint(original) == CandidateGeneratorScript.canonical_fingerprint(reflected), "reflections share a canonical fingerprint")
	_check(CandidateGeneratorScript.canonical_fingerprint(original) == CandidateGeneratorScript.canonical_fingerprint(rotated), "rotations share a canonical fingerprint")
	var powder_original := ["#####", "#SP.#", "#..G#", "#####"]
	var powder_reflected := ["#####", "#.PS#", "#G..#", "#####"]
	var powder_rotated := ["####", "#.S#", "#.P#", "#G.#", "####"]
	_check(
		CandidateGeneratorScript.canonical_fingerprint(powder_original)
		== CandidateGeneratorScript.canonical_fingerprint(powder_reflected),
		"Powder reflections share a canonical fingerprint"
	)
	_check(
		CandidateGeneratorScript.canonical_fingerprint(powder_original)
		== CandidateGeneratorScript.canonical_fingerprint(powder_rotated),
		"Powder rotations share a canonical fingerprint"
	)


func _test_candidate_serialization() -> void:
	var candidate := {
		"id": "batch_test_001",
		"name": "Candidate 001",
		"hint": "Generated candidate; requires human curation.",
		"metrics": {
			"shortest_moves": 3,
			"shortest_solution_count": 1,
			"trap_states": 0,
		},
		"grid": ["#####", "#S.O#", "#..G#", "#####"],
	}
	var serialized := CandidateGeneratorScript.serialize_candidate(candidate, 42)
	var expected_prefix := "\n".join(PackedStringArray([
		"schema: ice-level/1",
		"id: batch_test_001",
		"name: Candidate 001",
		"hint: Generated candidate; requires human curation.",
		"status: candidate",
		"tags: generated",
		"expect_moves: 3",
		"expect_optimal_routes: 1",
		"expect_max_traps: 0",
		"generator_seed: 42",
		"---",
	]))
	_check(serialized.begins_with(expected_prefix + "\n"), "candidate metadata uses the agreed keys and order")
	_check(serialized.ends_with("#####\n#S.O#\n#..G#\n#####\n"), "candidate serialization preserves the ASCII grid")
	var parsed := LevelSourceScript.parse_level_text(serialized, "generated_candidate.ice")
	_check(bool(parsed["valid"]), "generated candidates round-trip through the shared .ice parser")
	_check(parsed["source"]["status"] == "candidate", "generated candidates remain non-published after round-trip parsing")

	var powder_candidate := candidate.duplicate(true)
	powder_candidate["features"] = {"mechanic": "powder"}
	powder_candidate["grid"] = ["#####", "#SP.#", "#..G#", "#####"]
	var powder_serialized := CandidateGeneratorScript.serialize_candidate(powder_candidate, 43)
	_check(powder_serialized.contains("tags: generated, powder\n"), "Powder candidates receive an explicit authoring tag")
	var powder_parsed := LevelSourceScript.parse_level_text(powder_serialized, "generated_powder_candidate.ice")
	_check(bool(powder_parsed["valid"]), "Powder candidates round-trip through the shared .ice parser")
	_check(
		powder_parsed["source"]["tags"] == PackedStringArray(["generated", "powder"]),
		"Powder provenance survives source parsing"
	)


func _test_cli_safety_contract() -> void:
	var missing_seed := GeneratorToolScript.parse_options(PackedStringArray(["--count=1"]))
	_check(not (missing_seed["errors"] as PackedStringArray).is_empty(), "the CLI rejects generation without an explicit seed")
	var explicit_seed := GeneratorToolScript.parse_options(PackedStringArray(["--seed=1", "--count=1"]))
	_check((explicit_seed["errors"] as PackedStringArray).is_empty(), "the CLI accepts an explicit deterministic seed")
	_check(explicit_seed["config"]["mechanic"] == "classic", "the CLI defaults to the classic mechanic profile")
	var powder := GeneratorToolScript.parse_options(PackedStringArray([
		"--seed=1",
		"--mechanic=powder",
		"--min-powder-tiles=1",
		"--max-powder-tiles=3",
		"--min-solution-powder-stops=1",
	]))
	_check((powder["errors"] as PackedStringArray).is_empty(), "the CLI accepts explicit Powder bounds")
	var powder_defaults := GeneratorToolScript.parse_options(PackedStringArray(["--seed=1", "--mechanic=powder"]))
	_check((powder_defaults["errors"] as PackedStringArray).is_empty(), "the CLI accepts the documented Powder defaults")
	var normalized_powder_defaults := CandidateGeneratorScript.normalize_config(powder_defaults["config"])
	_check(
		int(normalized_powder_defaults["min_powder_tiles"]) == 1
		and int(normalized_powder_defaults["max_powder_tiles"]) == 3
		and int(normalized_powder_defaults["min_solution_powder_stops"]) == 1,
		"Powder defaults guarantee a mechanic-bearing selected route"
	)
	var unknown_mechanic := GeneratorToolScript.parse_options(PackedStringArray(["--seed=1", "--mechanic=mist"]))
	_check(not (unknown_mechanic["errors"] as PackedStringArray).is_empty(), "the CLI rejects an unknown mechanic profile")
	var classic_powder_bounds := GeneratorToolScript.parse_options(PackedStringArray(["--seed=1", "--min-powder-tiles=1"]))
	_check(not (classic_powder_bounds["errors"] as PackedStringArray).is_empty(), "the CLI rejects Powder bounds in classic mode")
	var inverted_powder_bounds := GeneratorToolScript.parse_options(PackedStringArray([
		"--seed=1",
		"--mechanic=powder",
		"--min-powder-tiles=3",
		"--max-powder-tiles=1",
	]))
	_check(not (inverted_powder_bounds["errors"] as PackedStringArray).is_empty(), "the CLI rejects inverted Powder bounds")
	var negative_powder_bound := GeneratorToolScript.parse_options(PackedStringArray([
		"--seed=1",
		"--mechanic=powder",
		"--min-powder-tiles=-1",
	]))
	_check(not (negative_powder_bound["errors"] as PackedStringArray).is_empty(), "the CLI rejects negative Powder bounds")
	var zero_powder_usage := GeneratorToolScript.parse_options(PackedStringArray([
		"--seed=1",
		"--mechanic=powder",
		"--min-solution-powder-stops=0",
	]))
	_check(not (zero_powder_usage["errors"] as PackedStringArray).is_empty(), "the CLI requires Powder use in the selected shortest route")

	_remove_directory_test_path()
	var absolute_path := ProjectSettings.globalize_path(DIRECTORY_TEST_PATH)
	_check(not GeneratorToolScript.directory_is_non_empty(absolute_path), "a missing batch directory is available")
	_check(DirAccess.make_dir_recursive_absolute(absolute_path) == OK, "the directory collision fixture can be created")
	_check(not GeneratorToolScript.directory_is_non_empty(absolute_path), "an existing empty batch directory remains available")
	var sentinel := FileAccess.open(DIRECTORY_TEST_PATH + "/sentinel.txt", FileAccess.WRITE)
	_check(sentinel != null, "the directory collision sentinel can be created")
	if sentinel != null:
		sentinel.store_string("occupied")
		sentinel = null
	_check(GeneratorToolScript.directory_is_non_empty(absolute_path), "an occupied batch directory is refused")
	_remove_directory_test_path()


func _remove_directory_test_path() -> void:
	var absolute_path := ProjectSettings.globalize_path(DIRECTORY_TEST_PATH)
	var sentinel_path := ProjectSettings.globalize_path(DIRECTORY_TEST_PATH + "/sentinel.txt")
	if FileAccess.file_exists(DIRECTORY_TEST_PATH + "/sentinel.txt"):
		DirAccess.remove_absolute(sentinel_path)
	if DirAccess.dir_exists_absolute(absolute_path):
		DirAccess.remove_absolute(absolute_path)


func _count_grid_tile(grid: Array, tile: String) -> int:
	var count := 0
	for raw_row in grid:
		var row := String(raw_row)
		for index in range(row.length()):
			if row.substr(index, 1) == tile:
				count += 1
	return count


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % description)
