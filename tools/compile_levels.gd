class_name IceLevelCompiler
extends SceneTree

## Deterministic compiler for compact `.ice` sources and `.icepack` manifests.
##
## Run from the project root with:
##   godot --headless --path . --script res://tools/compile_levels.gd
## Add `-- --check` to verify that committed generated resources are current.

const LevelSourceScript := preload("res://scripts/ice_level_source.gd")
const LevelValidatorScript := preload("res://scripts/level_validator.gd")
const PuzzleSolverScript := preload("res://scripts/puzzle_solver.gd")

const DEFAULT_SOURCE_DIR := "res://content/levels"
const DEFAULT_PACK_PATH := "res://content/packs/foundation.icepack"
const DEFAULT_LEVEL_OUTPUT_DIR := "res://resources/levels"
const DEFAULT_PACK_OUTPUT_PATH := "res://resources/packs/foundation.tres"


func _initialize() -> void:
	var arguments := _parse_arguments(OS.get_cmdline_user_args())
	if not bool(arguments["valid"]):
		_print_errors(arguments["errors"])
		quit(2)
		return

	var result := run_with_options(arguments["options"])
	if not bool(result["valid"]):
		_print_errors(result["errors"])
		quit(1)
		return

	if bool(result["check"]):
		print(
			"PASS: %d levels and pack '%s' match deterministic source output."
			% [int(result["level_count"]), String(result["pack_id"])]
		)
	else:
		print(
			"PASS: compiled %d levels and pack '%s' (%d written, %d unchanged)."
			% [
				int(result["level_count"]),
				String(result["pack_id"]),
				int(result["written"]),
				int(result["unchanged"]),
			]
		)
	quit(0)


static func run_with_options(options := {}) -> Dictionary:
	var plan := build_output_plan(options)
	if not bool(plan["valid"]):
		return plan

	var errors := PackedStringArray()
	var output_files: Dictionary = plan["output_files"]
	var output_paths: Array = output_files.keys()
	output_paths.sort()
	var check := bool(plan["options"]["check"])
	var written := 0
	var unchanged := 0

	for output_path: String in output_paths:
		var expected_text := String(output_files[output_path])
		var current_text := ""
		var exists := FileAccess.file_exists(output_path)
		if exists:
			current_text = FileAccess.get_file_as_string(output_path)
		if current_text == expected_text:
			unchanged += 1
			continue
		if check:
			errors.append(
				"%s is %s. Run the level compiler to refresh generated resources."
				% [output_path, "out of date" if exists else "missing"]
			)
			continue
		var write_error := _write_text_file(output_path, expected_text)
		if not write_error.is_empty():
			errors.append(write_error)
		else:
			written += 1
	if check:
		_check_for_extra_level_outputs(
			String(plan["options"]["level_output_dir"]),
			output_files,
			errors
		)

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"check": check,
		"written": written,
		"unchanged": unchanged,
		"level_count": int(plan["level_count"]),
		"pack_id": String(plan["pack_id"]),
		"output_files": output_files,
		"levels": plan["levels"],
	}


static func build_output_plan(options := {}) -> Dictionary:
	var config := _normalise_options(options)
	var errors := PackedStringArray()
	var sources := _load_sources(String(config["source_dir"]), errors)
	var pack_result := LevelSourceScript.parse_pack_file(String(config["pack_path"]))
	if not bool(pack_result["valid"]):
		errors.append_array(pack_result["errors"])

	var records_by_id := {}
	var records: Array[Dictionary] = []
	for source_record: Dictionary in sources:
		var source: Dictionary = source_record["source"]
		var level_id := String(source["id"])
		var source_path := String(source_record["source_path"])
		var basename := String(source_record["basename"])
		if records_by_id.has(level_id):
			errors.append(
				"%s repeats level id '%s' already declared by %s."
				% [source_path, level_id, String(records_by_id[level_id]["source_path"])]
			)
			continue
		if _id_from_basename(basename) != level_id:
			errors.append(
				"%s must use a basename ending in its stable id '%s'." % [source_path, level_id]
			)

		var compiled := _compile_source(source, source_path)
		if not bool(compiled["valid"]):
			errors.append_array(compiled["errors"])
			continue
		var record := {
			"source": source,
			"source_path": source_path,
			"basename": basename,
			"level": compiled["level"],
			"metrics": compiled["metrics"],
		}
		records_by_id[level_id] = record
		records.append(record)

	var pack: Dictionary = pack_result.get("pack", {})
	var ordered_records: Array[Dictionary] = []
	var packed_ids := {}
	if bool(pack_result["valid"]):
		var required_status := String(pack.get("status", "published"))
		for level_id: String in pack["level_ids"]:
			packed_ids[level_id] = true
			if not records_by_id.has(level_id):
				errors.append(
					"%s references unknown level id '%s'." % [String(config["pack_path"]), level_id]
				)
				continue
			var record: Dictionary = records_by_id[level_id]
			if String(record["source"]["status"]) != required_status:
				errors.append(
					"%s includes level '%s', but its status is '%s' rather than '%s'."
					% [
						String(config["pack_path"]),
						level_id,
						String(record["source"]["status"]),
						required_status,
					]
				)
			ordered_records.append(record)
		for record: Dictionary in records:
			var source: Dictionary = record["source"]
			var source_id := String(source["id"])
			if String(source["status"]) == required_status and not packed_ids.has(source_id):
				errors.append(
					"%s marks level '%s' as %s, but the pack does not list it."
					% [String(record["source_path"]), source_id, required_status]
				)

	if not ordered_records.is_empty():
		var ordered_levels: Array = []
		for record: Dictionary in ordered_records:
			ordered_levels.append(record["level"])
		for validation_error in LevelValidatorScript.validate_catalog(ordered_levels):
			errors.append("%s: %s" % [String(config["pack_path"]), validation_error])

	if not errors.is_empty():
		return {
			"valid": false,
			"errors": errors,
			"check": bool(config["check"]),
			"level_count": records.size(),
			"pack_id": String(pack.get("id", "")),
			"output_files": {},
			"levels": [],
		}

	var output_files := {}
	for record: Dictionary in records:
		var output_path := _join_path(
			String(config["level_output_dir"]),
			String(record["basename"]) + ".tres"
		)
		output_files[output_path] = _serialize_level(record["level"])
	output_files[String(config["pack_output_path"])] = _serialize_pack(
		pack,
		ordered_records,
		String(config["level_output_dir"])
	)

	var compiled_levels: Array[Dictionary] = []
	for record: Dictionary in records:
		compiled_levels.append((record["level"] as Dictionary).duplicate(true))
	return {
		"valid": true,
		"errors": PackedStringArray(),
		"options": config,
		"level_count": records.size(),
		"pack_id": String(pack["id"]),
		"output_files": output_files,
		"levels": compiled_levels,
	}


static func _load_sources(source_dir: String, errors: PackedStringArray) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	var absolute_dir := ProjectSettings.globalize_path(source_dir)
	if not DirAccess.dir_exists_absolute(absolute_dir):
		errors.append("%s: Source directory does not exist." % source_dir)
		return records
	var filenames := DirAccess.get_files_at(source_dir)
	filenames.sort()
	for filename in filenames:
		var source_filename := String(filename)
		if not source_filename.ends_with(".ice"):
			continue
		var source_path := _join_path(source_dir, source_filename)
		var parse_result := LevelSourceScript.parse_level_file(source_path)
		if not bool(parse_result["valid"]):
			errors.append_array(parse_result["errors"])
			continue
		records.append({
			"source": parse_result["source"],
			"source_path": source_path,
			"basename": source_filename.trim_suffix(".ice"),
		})
	if records.is_empty():
		errors.append("%s: Source directory contains no valid .ice files." % source_dir)
	return records


static func _compile_source(source: Dictionary, source_path: String) -> Dictionary:
	var errors := PackedStringArray()
	var solver_input := _runtime_level_from_source(source)
	var metrics := PuzzleSolverScript.analyze(solver_input)
	if not bool(metrics["valid"]):
		for solver_error in metrics["errors"]:
			errors.append("%s: %s" % [source_path, String(solver_error)])
		return {"valid": false, "errors": errors, "level": {}, "metrics": metrics}
	if not bool(metrics["solvable"]):
		errors.append("%s: Board is not solvable." % source_path)
		return {"valid": false, "errors": errors, "level": {}, "metrics": metrics}

	var level := {
		"id": String(source["id"]),
		"name": String(source["name"]),
		"hint": String(source["hint"]),
		"par_moves": int(metrics["shortest_moves"]),
		"solution": String(metrics["shortest_solution"]),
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

	_check_expectation(source, metrics, "expect_moves", "shortest_moves", source_path, errors)
	_check_expectation(
		source,
		metrics,
		"expect_optimal_routes",
		"shortest_solution_count",
		source_path,
		errors
	)
	if source.has("expect_max_traps") and int(metrics["trap_states"]) > int(source["expect_max_traps"]):
		errors.append(
			"%s: Expected at most %d trap states, but the solver found %d."
			% [source_path, int(source["expect_max_traps"]), int(metrics["trap_states"])]
		)

	for validation_error in LevelValidatorScript.validate_level(level):
		errors.append("%s: %s" % [source_path, String(validation_error)])
	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"level": level,
		"metrics": metrics,
	}


static func _check_expectation(
	source: Dictionary,
	metrics: Dictionary,
	source_key: String,
	metric_key: String,
	source_path: String,
	errors: PackedStringArray
) -> void:
	if not source.has(source_key):
		return
	var expected := int(source[source_key])
	var actual := int(metrics[metric_key])
	if expected != actual:
		errors.append(
			"%s: Expected %s to be %d, but the solver found %d."
			% [source_path, source_key.trim_prefix("expect_"), expected, actual]
		)


static func _serialize_level(level: Dictionary) -> String:
	var rows := PackedStringArray()
	for row in level["grid"]:
		rows.append(_quote(String(row)))
	var output := (
		"[gd_resource type=\"Resource\" script_class=\"IceLevelData\" load_steps=2 format=3]\n\n"
		+ "[ext_resource type=\"Script\" path=\"res://scripts/level_data.gd\" id=\"1_level\"]\n\n"
		+ "[resource]\n"
		+ "script = ExtResource(\"1_level\")\n"
		+ "id = &%s\n" % _quote(String(level["id"]))
		+ "display_name = %s\n" % _quote(String(level["name"]))
		+ "hint = %s\n" % _quote(String(level["hint"]))
		+ "par_moves = %d\n" % int(level["par_moves"])
		+ "solution = %s\n" % _quote(String(level["solution"]))
		+ "grid = PackedStringArray(%s)\n" % ", ".join(rows)
	)
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes", "goal_requires"]:
		var records := PackedStringArray()
		for record in level.get(key, []):
			records.append(_quote(String(record)))
		if not records.is_empty():
			output += "%s = PackedStringArray(%s)\n" % [key, ", ".join(records)]
	if bool(level.get("whiteout", false)):
		output += "whiteout = true\n"
	return output


static func _runtime_level_from_source(source: Dictionary) -> Dictionary:
	return {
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


static func _serialize_pack(
	pack: Dictionary,
	ordered_records: Array[Dictionary],
	level_output_dir: String
) -> String:
	var lines := PackedStringArray([
		"[gd_resource type=\"Resource\" script_class=\"IceLevelPackData\" load_steps=%d format=3]"
		% (ordered_records.size() + 2),
		"",
		"[ext_resource type=\"Script\" path=\"res://scripts/level_pack_data.gd\" id=\"1_pack\"]",
	])
	var resource_ids := PackedStringArray()
	for index in range(ordered_records.size()):
		var record: Dictionary = ordered_records[index]
		var resource_id := "%d_%s" % [index + 2, String(record["source"]["id"])]
		resource_ids.append(resource_id)
		lines.append(
			"[ext_resource type=\"Resource\" path=%s id=%s]"
			% [
				_quote(_join_path(level_output_dir, String(record["basename"]) + ".tres")),
				_quote(resource_id),
			]
		)
	lines.append("")
	lines.append("[resource]")
	lines.append("script = ExtResource(\"1_pack\")")
	lines.append("id = &%s" % _quote(String(pack["id"])))
	lines.append("display_name = %s" % _quote(String(pack["name"])))
	if String(pack.get("status", "published")) != "published":
		lines.append("status = %s" % _quote(String(pack["status"])))
	var references := PackedStringArray()
	for resource_id in resource_ids:
		references.append("ExtResource(%s)" % _quote(String(resource_id)))
	lines.append("levels = Array[Resource]([%s])" % ", ".join(references))
	return "\n".join(lines) + "\n"


static func _normalise_options(options: Dictionary) -> Dictionary:
	return {
		"check": bool(options.get("check", false)),
		"source_dir": String(options.get("source_dir", DEFAULT_SOURCE_DIR)).trim_suffix("/"),
		"pack_path": String(options.get("pack_path", DEFAULT_PACK_PATH)),
		"level_output_dir": String(
			options.get("level_output_dir", DEFAULT_LEVEL_OUTPUT_DIR)
		).trim_suffix("/"),
		"pack_output_path": String(options.get("pack_output_path", DEFAULT_PACK_OUTPUT_PATH)),
	}


static func _parse_arguments(arguments: PackedStringArray) -> Dictionary:
	var options := {}
	var errors := PackedStringArray()
	for argument in arguments:
		var value := String(argument)
		if value == "--check":
			options["check"] = true
		elif value.begins_with("--source-dir="):
			options["source_dir"] = value.trim_prefix("--source-dir=")
		elif value.begins_with("--pack="):
			options["pack_path"] = value.trim_prefix("--pack=")
		elif value.begins_with("--level-output-dir="):
			options["level_output_dir"] = value.trim_prefix("--level-output-dir=")
		elif value.begins_with("--pack-output="):
			options["pack_output_path"] = value.trim_prefix("--pack-output=")
		else:
			errors.append("Unknown compiler argument '%s'." % value)
	for key in ["source_dir", "pack_path", "level_output_dir", "pack_output_path"]:
		if options.has(key) and String(options[key]).is_empty():
			errors.append("Compiler argument '%s' must not be empty." % key)
	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"options": options,
	}


static func _write_text_file(path: String, text: String) -> String:
	var absolute_directory := ProjectSettings.globalize_path(path.get_base_dir())
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return "%s: Could not create output directory (error %d)." % [path, directory_error]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "%s: Could not open generated resource for writing." % path
	file.store_string(text)
	return ""


static func _check_for_extra_level_outputs(
	level_output_dir: String,
	expected_outputs: Dictionary,
	errors: PackedStringArray
) -> void:
	var absolute_dir := ProjectSettings.globalize_path(level_output_dir)
	if not DirAccess.dir_exists_absolute(absolute_dir):
		return
	var filenames := DirAccess.get_files_at(level_output_dir)
	filenames.sort()
	for filename in filenames:
		var output_filename := String(filename)
		if not output_filename.ends_with(".tres"):
			continue
		var output_path := _join_path(level_output_dir, output_filename)
		if not expected_outputs.has(output_path):
			errors.append(
				"%s is an extra generated level resource. Check mode never deletes extra files."
				% output_path
			)


static func _id_from_basename(basename: String) -> String:
	var separator := basename.find("_")
	if separator > 0 and basename.substr(0, separator).is_valid_int():
		return basename.substr(separator + 1)
	return basename


static func _join_path(directory: String, filename: String) -> String:
	return directory.trim_suffix("/") + "/" + filename


static func _quote(value: String) -> String:
	return JSON.stringify(value)


static func _print_errors(errors: PackedStringArray) -> void:
	for error in errors:
		printerr("ERROR: %s" % error)
