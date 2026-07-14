extends SceneTree

const LevelSourceScript := preload("res://scripts/ice_level_source.gd")
const LevelCompilerScript := preload("res://tools/compile_levels.gd")
const PreviewCompilerScript := preload("res://tools/compile_preview_packs.gd")
const LevelCatalogScript := preload("res://scripts/level_catalog.gd")

const TEST_ROOT := "user://__ice_level_source_tests"
const SOURCE_DIR := TEST_ROOT + "/sources"
const PACK_PATH := TEST_ROOT + "/test_pack.icepack"
const LEVEL_OUTPUT_DIR := TEST_ROOT + "/generated_levels"
const PACK_OUTPUT_PATH := TEST_ROOT + "/generated_packs/test_pack.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_cleanup()
	_test_level_parser()
	_test_level_parser_errors()
	_test_pack_parser()
	_test_current_campaign_parity()
	_test_powder_compilation()
	_test_advanced_compilation()
	_test_preview_curriculum()
	_test_compiler_failures_and_check_mode()
	_cleanup()

	if _failures > 0:
		printerr("FAILED: %d of %d level-source checks failed." % [_failures, _checks])
		quit(1)
		return
	print("PASS: %d level-source checks passed." % _checks)
	quit(0)


func _test_level_parser() -> void:
	var result := LevelSourceScript.parse_level_text(
		"schema: ice-level/1\n"
		+ "id: parser_glide\n"
		+ "name: Parser Glide\n"
		+ "hint: Use the wall: then turn.\n"
		+ "tags: tutorial, parser\n"
		+ "expect_moves: 1\n"
		+ "expect_optimal_routes: 1\n"
		+ "expect_max_traps: 0\n"
		+ "generator_seed: -42\n"
		+ "---\n"
		+ "#####\n"
		+ "#S.G#\n"
		+ "  #  \n",
		"parser.ice"
	)
	_check(bool(result["valid"]), "level parser accepts the compact source contract")
	var source: Dictionary = result["source"]
	_check(source["hint"] == "Use the wall: then turn.", "metadata splits only on its first colon")
	_check(source["tags"] == PackedStringArray(["tutorial", "parser"]), "tags are trimmed and ordered")
	_check(source["status"] == "draft", "omitted status defaults to draft")
	_check(source["generator_seed"] == -42, "signed generator provenance is preserved")
	_check(source["grid"][2] == "  #  ", "grid rows remain literal after the delimiter")


func _test_level_parser_errors() -> void:
	var bad_schema := LevelSourceScript.parse_level_text(
		"schema: ice-level/3\nid: bad\nname: Bad\nhint: Bad schema.\n---\n###\n#SG\n###\n",
		"bad_schema.ice"
	)
	_check(not bool(bad_schema["valid"]), "level parser rejects an unknown schema version")
	_check(_has_error(bad_schema["errors"], "ice-level/2"), "schema error is actionable")

	var v2_result := LevelSourceScript.parse_level_text(
		"schema: ice-level/2\nid: advanced\nname: Advanced\nhint: Follow the wind.\n"
		+ "currents: 3,1,D\nblocks: 2,2\nwhiteout: true\n---\n#####\n#S..#\n#...#\n#G..#\n#####\n",
		"advanced.ice"
	)
	_check(bool(v2_result["valid"]), "level parser accepts the advanced overlay schema")
	_check(
		v2_result["source"]["currents"] == PackedStringArray(["3,1,D"])
		and v2_result["source"]["blocks"] == PackedStringArray(["2,2"])
		and bool(v2_result["source"]["whiteout"]),
		"advanced overlay records and modifiers remain explicit"
	)
	var v1_overlay := LevelSourceScript.parse_level_text(
		"schema: ice-level/1\nid: old\nname: Old\nhint: Old.\ncurrents: 2,1,D\n---\n#####\n#S.G#\n#####\n",
		"old.ice"
	)
	_check(not bool(v1_overlay["valid"]), "advanced metadata cannot silently change ice-level/1 semantics")

	var malformed := LevelSourceScript.parse_level_text(
		"schema: ice-level/1\nid: malformed\nname: First\nname: Second\nhnit: typo\n",
		"malformed.ice"
	)
	_check(not bool(malformed["valid"]), "level parser rejects malformed metadata")
	_check(_has_error(malformed["errors"], "repeated"), "duplicate metadata is reported")
	_check(_has_error(malformed["errors"], "Unknown metadata key 'hnit'"), "unknown metadata catches typos")
	_check(_has_error(malformed["errors"], "Missing '---'"), "missing grid delimiter is reported")

	var invalid_values := LevelSourceScript.parse_level_text(
		"schema: ice-level/1\nid: values\nname: Values\nhint: Values.\n"
		+ "status: live\nexpect_moves: many\ntags: repeated, repeated\n---\n###\n#SG\n###\n",
		"invalid_values.ice"
	)
	_check(not bool(invalid_values["valid"]), "typed metadata and status values are validated")
	_check(_has_error(invalid_values["errors"], "must be an integer"), "invalid integer metadata is reported")
	_check(_has_error(invalid_values["errors"], "Status must be one of"), "invalid source status is reported")


func _test_pack_parser() -> void:
	var result := LevelSourceScript.parse_pack_text(
		"schema: ice-pack/1\nid: test_pack\nname: Test Pack\n---\nalpha\nbeta\ngamma\n",
		"test.icepack"
	)
	_check(bool(result["valid"]), "pack parser accepts an ordered id manifest")
	_check(
		result["pack"]["level_ids"] == PackedStringArray(["alpha", "beta", "gamma"]),
		"pack parser preserves authoring order"
	)
	_check(result["pack"]["status"] == "published", "ice-pack/1 remains a published manifest")

	var preview := LevelSourceScript.parse_pack_text(
		"schema: ice-pack/2\nid: ridges\nname: Ridges\nstatus: preview\n---\nridge_one\n",
		"ridges.icepack"
	)
	_check(bool(preview["valid"]), "ice-pack/2 accepts a developer-preview manifest")
	_check(preview["pack"]["status"] == "preview", "preview pack status is explicit")

	var duplicate := LevelSourceScript.parse_pack_text(
		"schema: ice-pack/1\nid: test_pack\nname: Test Pack\n---\nalpha\nalpha\n",
		"duplicate.icepack"
	)
	_check(not bool(duplicate["valid"]), "pack parser rejects duplicate stable ids")


func _test_current_campaign_parity() -> void:
	var plan := LevelCompilerScript.build_output_plan()
	_check(bool(plan["valid"]), "all committed level sources solve and compile")
	if not bool(plan["valid"]):
		for error in plan["errors"]:
			printerr("  compiler: %s" % error)
		return
	_check(plan["level_count"] == 12, "foundation source set contains twelve levels")
	var levels: Array = plan["levels"]
	_check(levels[0]["par_moves"] == 1 and levels[0]["solution"] == "R", "compiler derives the opening route")
	_check(
		levels[-1]["par_moves"] == 15 and levels[-1]["solution"] == "LULDRDRDLDLDRUR",
		"compiler derives the capstone route"
	)
	var outputs: Dictionary = plan["output_files"]
	var matching := true
	for path in outputs:
		if String(path) == "res://resources/packs/foundation.tres":
			continue
		if not FileAccess.file_exists(path) or FileAccess.get_file_as_string(path) != outputs[path]:
			matching = false
			break
	_check(matching, "compiled source text is byte-identical to existing level resources")
	var check_result := LevelCompilerScript.run_with_options({"check": true})
	_check(bool(check_result["valid"]), "production check mode accepts current generated artifacts")


func _test_powder_compilation() -> void:
	_cleanup()
	_make_directory(SOURCE_DIR)
	_write(
		PACK_PATH,
		"schema: ice-pack/1\nid: powder_test\nname: Powder Test\n---\npowder_stop\n"
	)
	_write(
		SOURCE_DIR + "/01_powder_stop.ice",
		"schema: ice-level/1\n"
		+ "id: powder_stop\n"
		+ "name: Powder Stop\n"
		+ "hint: Powder stops a slide as soon as you enter it.\n"
		+ "expect_moves: 2\n"
		+ "expect_optimal_routes: 1\n"
		+ "expect_max_traps: 0\n"
		+ "status: published\n"
		+ "---\n"
		+ "#######\n"
		+ "#S.P.G#\n"
		+ "#######\n"
	)
	var result := LevelCompilerScript.run_with_options(_test_compiler_options())
	_check(bool(result["valid"]), "the shared compiler accepts a published powder course")
	if bool(result["valid"]):
		var generated = ResourceLoader.load(
			LEVEL_OUTPUT_DIR + "/01_powder_stop.tres",
			"",
			ResourceLoader.CACHE_MODE_IGNORE
		)
		_check(
			generated != null
			and generated.par_moves == 2
			and generated.solution == "RR",
			"the compiler derives the powder course target and solution"
		)
		_check(
			generated != null and generated.grid[1] == "#S.P.G#",
			"the generated typed resource preserves powder terrain"
		)
	_cleanup()


func _test_advanced_compilation() -> void:
	_cleanup()
	_make_directory(SOURCE_DIR)
	_write(
		PACK_PATH,
		"schema: ice-pack/2\nid: current_preview\nname: Current Preview\nstatus: preview\n---\ncurrent_bend\n"
	)
	_write(
		SOURCE_DIR + "/01_current_bend.ice",
		"schema: ice-level/2\n"
		+ "id: current_bend\n"
		+ "name: Current Bend\n"
		+ "hint: Let the current turn the slide.\n"
		+ "currents: 3,1,D\n"
		+ "whiteout: true\n"
		+ "expect_moves: 2\n"
		+ "expect_optimal_routes: 1\n"
		+ "expect_max_traps: 0\n"
		+ "status: preview\n"
		+ "---\n"
		+ "#####\n"
		+ "#S..#\n"
		+ "#O..#\n"
		+ "#G..#\n"
		+ "#####\n"
	)
	var preview_result := LevelCompilerScript.run_with_options(_test_compiler_options())
	_check(bool(preview_result["valid"]), "the compiler accepts a preview level in a preview pack")
	if bool(preview_result["valid"]):
		var generated_pack = ResourceLoader.load(
			PACK_OUTPUT_PATH,
			"",
			ResourceLoader.CACHE_MODE_IGNORE
		)
		_check(
			generated_pack != null and generated_pack.status == "preview",
			"generated pack resources preserve preview status"
		)
	_cleanup()
	_make_directory(SOURCE_DIR)
	_write(
		PACK_PATH,
		"schema: ice-pack/1\nid: current_test\nname: Current Test\n---\ncurrent_bend\n"
	)
	_write(
		SOURCE_DIR + "/01_current_bend.ice",
		"schema: ice-level/2\n"
		+ "id: current_bend\n"
		+ "name: Current Bend\n"
		+ "hint: Let the current turn the slide.\n"
		+ "currents: 3,1,D\n"
		+ "whiteout: true\n"
		+ "expect_moves: 2\n"
		+ "expect_optimal_routes: 1\n"
		+ "expect_max_traps: 0\n"
		+ "status: published\n"
		+ "---\n"
		+ "#####\n"
		+ "#S..#\n"
		+ "#O..#\n"
		+ "#G..#\n"
		+ "#####\n"
	)
	var result := LevelCompilerScript.run_with_options(_test_compiler_options())
	_check(bool(result["valid"]), "the shared compiler accepts an ice-level/2 current course")
	if bool(result["valid"]):
		var generated = ResourceLoader.load(
			LEVEL_OUTPUT_DIR + "/01_current_bend.tres",
			"",
			ResourceLoader.CACHE_MODE_IGNORE
		)
		_check(
			generated != null
			and generated.currents == PackedStringArray(["3,1,D"])
			and generated.whiteout
			and generated.solution == "RL",
			"compiled resources preserve advanced overlays and solver-derived routes"
		)
	_cleanup()


func _test_preview_curriculum() -> void:
	var result := PreviewCompilerScript.run_with_options({"check": true})
	_check(bool(result["valid"]), "all developer-preview packs match deterministic compiler output")
	_check(result["level_count"] == 33 and result["pack_count"] == 6, "the preview curriculum contains the requested 33 courses across six packs")
	var expected_counts := {
		"foundation": 12,
		"powder": 6,
		"ridges": 5,
		"currents": 5,
		"shifting": 5,
		"fracture": 5,
		"mechanisms": 7,
	}
	for pack_id: String in expected_counts:
		_check(LevelCatalogScript.count(pack_id) == expected_counts[pack_id], "%s exposes its expected course count" % pack_id)
		_check(
			LevelCatalogScript.pack_status(pack_id) == ("published" if pack_id == "foundation" else "preview"),
			"%s exposes the correct publication boundary" % pack_id
		)
	var all_ids := Array(LevelCatalogScript.all_ids_across_packs())
	var unique_ids := {}
	for level_id: String in all_ids:
		unique_ids[level_id] = true
	_check(all_ids.size() == 45 and unique_ids.size() == 45, "stable course IDs are globally unique across all seven packs")


func _test_compiler_failures_and_check_mode() -> void:
	_make_directory(SOURCE_DIR)
	_write(PACK_PATH, _test_pack_text())
	_write(SOURCE_DIR + "/01_test_glide.ice", _test_level_text("draft", 1))
	var options := _test_compiler_options()

	var draft_plan := LevelCompilerScript.build_output_plan(options)
	_check(not bool(draft_plan["valid"]), "a pack cannot publish a draft source")
	_check(_has_error(draft_plan["errors"], "rather than 'published'"), "draft pack membership names the status error")

	_write(SOURCE_DIR + "/01_test_glide.ice", _test_level_text("published", 2))
	var expectation_plan := LevelCompilerScript.build_output_plan(options)
	_check(not bool(expectation_plan["valid"]), "compiler rejects solver expectation drift")
	_check(_has_error(expectation_plan["errors"], "Expected moves to be 2"), "expectation drift reports expected and actual values")

	_write(SOURCE_DIR + "/01_test_glide.ice", _test_level_text("published", 1))
	var compile_result := LevelCompilerScript.run_with_options(options)
	_check(bool(compile_result["valid"]), "compiler writes deterministic resources to configurable paths")
	if not bool(compile_result["valid"]):
		for error in compile_result.get("errors", []):
			printerr("  compiler fixture: %s" % error)
		return
	_check(compile_result["written"] == 2, "one level and one typed pack are generated")
	var generated_level = ResourceLoader.load(
		LEVEL_OUTPUT_DIR + "/01_test_glide.tres",
		"",
		ResourceLoader.CACHE_MODE_IGNORE
	)
	var generated_pack = ResourceLoader.load(PACK_OUTPUT_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
	_check(
		generated_level != null and String(generated_level.id) == "test_glide",
		"generated level artifact loads as typed Godot data"
	)
	_check(
		generated_pack != null
		and String(generated_pack.id) == "test_pack"
		and generated_pack.levels.size() == 1,
		"generated ordered pack artifact loads with its level reference"
	)

	var check_options := options.duplicate()
	check_options["check"] = true
	var current_check := LevelCompilerScript.run_with_options(check_options)
	_check(bool(current_check["valid"]), "check mode accepts deterministic generated output")

	_write(LEVEL_OUTPUT_DIR + "/99_extra.tres", "stale\n")
	var extra_check := LevelCompilerScript.run_with_options(check_options)
	_check(not bool(extra_check["valid"]), "check mode rejects extra generated level resources")
	_check(_has_error(extra_check["errors"], "extra generated level resource"), "extra output is reported without deletion")
	_check(FileAccess.file_exists(LEVEL_OUTPUT_DIR + "/99_extra.tres"), "check mode never deletes an extra resource")

	_remove_file(LEVEL_OUTPUT_DIR + "/99_extra.tres")
	_write(LEVEL_OUTPUT_DIR + "/01_test_glide.tres", "stale\n")
	var stale_check := LevelCompilerScript.run_with_options(check_options)
	_check(not bool(stale_check["valid"]), "check mode rejects stale generated content")
	_check(_has_error(stale_check["errors"], "out of date"), "stale output is identified precisely")

	_write(
		SOURCE_DIR + "/02_unlisted.ice",
		_test_level_text("published", 1).replace("id: test_glide", "id: unlisted")
	)
	var unlisted_plan := LevelCompilerScript.build_output_plan(options)
	_check(not bool(unlisted_plan["valid"]), "published sources must belong to the shipping pack")
	_check(_has_error(unlisted_plan["errors"], "published, but the pack does not list it"), "unlisted published source is reported")


func _test_level_text(status: String, expected_moves: int) -> String:
	return (
		"schema: ice-level/1\n"
		+ "id: test_glide\n"
		+ "name: Test Glide\n"
		+ "hint: Reach the goal.\n"
		+ "expect_moves: %d\n" % expected_moves
		+ "expect_optimal_routes: 1\n"
		+ "expect_max_traps: 0\n"
		+ "status: %s\n" % status
		+ "---\n"
		+ "#####\n"
		+ "#S.G#\n"
		+ "#####\n"
	)


func _test_pack_text() -> String:
	return "schema: ice-pack/1\nid: test_pack\nname: Test Pack\n---\ntest_glide\n"


func _test_compiler_options() -> Dictionary:
	return {
		"source_dir": SOURCE_DIR,
		"pack_path": PACK_PATH,
		"level_output_dir": LEVEL_OUTPUT_DIR,
		"pack_output_path": PACK_OUTPUT_PATH,
	}


func _has_error(errors: PackedStringArray, fragment: String) -> bool:
	for error in errors:
		if String(error).contains(fragment):
			return true
	return false


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % label)


func _write(path: String, text: String) -> void:
	_make_directory(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("FAIL: could not write test fixture %s" % path)
		_failures += 1
		return
	file.store_string(text)


func _make_directory(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _cleanup() -> void:
	for path in [
		LEVEL_OUTPUT_DIR + "/01_test_glide.tres",
		LEVEL_OUTPUT_DIR + "/01_powder_stop.tres",
		LEVEL_OUTPUT_DIR + "/01_current_bend.tres",
		LEVEL_OUTPUT_DIR + "/02_unlisted.tres",
		LEVEL_OUTPUT_DIR + "/99_extra.tres",
		PACK_OUTPUT_PATH,
		SOURCE_DIR + "/01_test_glide.ice",
		SOURCE_DIR + "/01_powder_stop.ice",
		SOURCE_DIR + "/01_current_bend.ice",
		SOURCE_DIR + "/02_unlisted.ice",
		PACK_PATH,
	]:
		_remove_file(path)
	for path in [
		PACK_OUTPUT_PATH.get_base_dir(),
		LEVEL_OUTPUT_DIR,
		SOURCE_DIR,
		TEST_ROOT,
	]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
