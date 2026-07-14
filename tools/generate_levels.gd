extends SceneTree

## Deterministic offline level-candidate factory.
##
## Example:
##   godot --headless --path . --script res://tools/generate_levels.gd -- \
##     --seed=42 --count=12 --min-moves=3 --max-moves=8

const CandidateGeneratorScript := preload("res://scripts/level_candidate_generator.gd")
const OUTPUT_ROOT := "res://content/candidates"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var parsed := parse_options(OS.get_cmdline_user_args())
	if bool(parsed["help"]):
		print(_usage())
		quit(0)
		return
	if not (parsed["errors"] as PackedStringArray).is_empty():
		for error in parsed["errors"]:
			printerr("ERROR: %s" % error)
		printerr(_usage())
		quit(1)
		return

	var config := CandidateGeneratorScript.normalize_config(parsed["config"])
	var output_directory := "%s/%s" % [OUTPUT_ROOT, String(config["batch_id"])]
	var absolute_directory := ProjectSettings.globalize_path(output_directory)
	if directory_is_non_empty(absolute_directory):
		printerr("ERROR: Batch directory already exists and is not empty: %s" % output_directory)
		quit(1)
		return

	var result := CandidateGeneratorScript.generate(config)
	var make_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if make_error != OK:
		printerr("ERROR: Could not create %s (error %d)." % [output_directory, make_error])
		quit(1)
		return

	for candidate: Dictionary in result["candidates"]:
		var candidate_path := "res://%s" % String(candidate["source_path"])
		if not _write_text(
			candidate_path,
			CandidateGeneratorScript.serialize_candidate(candidate, int(result["seed"]))
		):
			quit(1)
			return

	var report := report_for_disk(result)
	if not _write_text(
		"%s/report.json" % output_directory,
		JSON.stringify(report, "  ", true) + "\n"
	):
		quit(1)
		return
	if not _write_text(
		"%s/contact-sheet.html" % output_directory,
		contact_sheet_for_result(result)
	):
		quit(1)
		return

	print(
		"Generated %d/%d candidates in %d attempts: %s"
		% [
			int(result["accepted_count"]),
			int(result["requested_count"]),
			int(result["attempts"]),
			output_directory,
		]
	)
	quit(0 if bool(result["complete"]) else 2)


static func parse_options(arguments: PackedStringArray) -> Dictionary:
	var config := {}
	var errors := PackedStringArray()
	var help := false
	var integer_options := {
		"seed": "seed",
		"count": "requested_count",
		"attempts-multiplier": "attempts_multiplier",
		"min-width": "min_width",
		"max-width": "max_width",
		"min-height": "min_height",
		"max-height": "max_height",
		"min-moves": "min_target_moves",
		"max-moves": "max_target_moves",
		"min-crystals": "min_crystals",
		"max-crystals": "max_crystals",
		"min-powder-tiles": "min_powder_tiles",
		"max-powder-tiles": "max_powder_tiles",
		"min-solution-powder-stops": "min_solution_powder_stops",
		"min-mechanic-features": "min_mechanic_features",
		"max-mechanic-features": "max_mechanic_features",
		"min-solution-mechanic-events": "min_solution_mechanic_events",
		"max-traps": "max_traps",
	}
	for argument in arguments:
		if argument in ["--help", "-h"]:
			help = true
			continue
		if not argument.begins_with("--") or "=" not in argument:
			errors.append("Unknown argument '%s'. Options must use --name=value." % argument)
			continue
		var parts := argument.trim_prefix("--").split("=", true, 1)
		var key := String(parts[0])
		var value := String(parts[1])
		if integer_options.has(key):
			if not value.is_valid_int():
				errors.append("--%s must be an integer." % key)
			else:
				config[String(integer_options[key])] = int(value)
		elif key == "unique-optimal":
			var parsed_boolean: Variant = _parse_boolean(value)
			if parsed_boolean == null:
				errors.append("--unique-optimal must be true or false.")
			else:
				config["require_unique_optimal"] = parsed_boolean
		elif key == "batch-id":
			config["batch_id"] = value
		elif key == "mechanic":
			config["mechanic"] = value.strip_edges().to_lower()
		elif key == "mechanism-mode":
			config["mechanism_mode"] = value.strip_edges().to_lower()
		elif key == "whiteout":
			var parsed_whiteout: Variant = _parse_boolean(value)
			if parsed_whiteout == null:
				errors.append("--whiteout must be true or false.")
			else:
				config["whiteout"] = parsed_whiteout
		else:
			errors.append("Unknown option '--%s'." % key)
	if not help and not config.has("seed"):
		errors.append("--seed is required so every generated batch is reproducible.")
	_validate_mechanic_options(config, errors)
	return {"config": config, "errors": errors, "help": help}


static func _validate_mechanic_options(config: Dictionary, errors: PackedStringArray) -> void:
	var mechanic := String(config.get("mechanic", CandidateGeneratorScript.MECHANIC_CLASSIC))
	if mechanic not in CandidateGeneratorScript.MECHANICS:
		errors.append("--mechanic must be one of: %s." % ", ".join(PackedStringArray(CandidateGeneratorScript.MECHANICS)))
		return
	config["mechanic"] = mechanic

	var powder_keys := [
		"min_powder_tiles",
		"max_powder_tiles",
		"min_solution_powder_stops",
	]
	var has_explicit_powder_option := false
	for key: String in powder_keys:
		if config.has(key):
			has_explicit_powder_option = true
			if int(config[key]) < 0:
				errors.append("--%s must be zero or greater." % key.replace("_", "-"))
	if mechanic != CandidateGeneratorScript.MECHANIC_POWDER:
		if has_explicit_powder_option:
			errors.append("Powder bounds require --mechanic=powder.")
	else:
		var resolved_min_powder := int(
			config.get(
				"min_powder_tiles",
				CandidateGeneratorScript.DEFAULT_MIN_POWDER_TILES
			)
		)
		var resolved_max_powder := int(
			config.get(
				"max_powder_tiles",
				CandidateGeneratorScript.DEFAULT_MAX_POWDER_TILES
			)
		)
		if resolved_min_powder > resolved_max_powder:
			errors.append("--min-powder-tiles must not exceed --max-powder-tiles.")
		var resolved_min_stops := int(
			config.get(
				"min_solution_powder_stops",
				CandidateGeneratorScript.DEFAULT_MIN_SOLUTION_POWDER_STOPS
			)
		)
		if resolved_min_powder < 1 or resolved_max_powder < 1:
			errors.append("Powder generation requires at least one Powder tile.")
		if resolved_min_stops < 1:
			errors.append("--min-solution-powder-stops must be at least one in Powder mode.")

	var advanced_keys := ["min_mechanic_features", "max_mechanic_features", "min_solution_mechanic_events"]
	var has_advanced_option := false
	for key: String in advanced_keys:
		if config.has(key):
			has_advanced_option = true
			if int(config[key]) < 1:
				errors.append("--%s must be at least one." % key.replace("_", "-"))
	if mechanic in [CandidateGeneratorScript.MECHANIC_CLASSIC, CandidateGeneratorScript.MECHANIC_POWDER] and has_advanced_option:
		errors.append("Advanced mechanic bounds require ridges, currents, blocks, fracture, or mechanisms mode.")
	if config.has("mechanism_mode"):
		if mechanic != CandidateGeneratorScript.MECHANIC_MECHANISMS:
			errors.append("--mechanism-mode requires --mechanic=mechanisms.")
		elif String(config["mechanism_mode"]) not in CandidateGeneratorScript.MECHANISM_MODES:
			errors.append("--mechanism-mode must be pressure, toggle, seal, or combined.")


static func _parse_boolean(value: String) -> Variant:
	match value.to_lower():
		"true", "1", "yes":
			return true
		"false", "0", "no":
			return false
		_:
			return null


static func report_for_disk(result: Dictionary) -> Dictionary:
	var candidates: Array[Dictionary] = []
	for source: Dictionary in result["candidates"]:
		candidates.append({
			"rank": int(source["rank"]),
			"id": String(source["id"]),
			"source_path": String(source["source_path"]),
			"attempt": int(source["attempt"]),
			"fingerprint": String(source["fingerprint"]),
			"rank_score": int(source["rank_score"]),
			"rank_components": (source["rank_components"] as Dictionary).duplicate(true),
			"metrics": (source["metrics"] as Dictionary).duplicate(true),
			"features": (source["features"] as Dictionary).duplicate(true),
			"mechanics": (source.get("mechanics", {}) as Dictionary).duplicate(true),
			"grid": (source["grid"] as Array).duplicate(),
		})
	return {
		"schema_version": int(result["schema_version"]),
		"generator_version": String(result["generator_version"]),
		"batch_id": String(result["batch_id"]),
		"seed": int(result["seed"]),
		"config": (result["config"] as Dictionary).duplicate(true),
		"requested_count": int(result["requested_count"]),
		"survivor_count": int(result["survivor_count"]),
		"survivor_shortfall": int(result["survivor_shortfall"]),
		"accepted_count": int(result["accepted_count"]),
		"attempt_limit": int(result["attempt_limit"]),
		"attempts": int(result["attempts"]),
		"complete": bool(result["complete"]),
		"rejections": (result["rejections"] as Dictionary).duplicate(true),
		"warnings": (result["warnings"] as Array).duplicate(),
		"candidates": candidates,
	}


static func contact_sheet_for_result(result: Dictionary) -> String:
	var mechanic := String((result["config"] as Dictionary).get("mechanic", "classic"))
	var lines := PackedStringArray([
		"<!doctype html>",
		"<html lang=\"en\"><head><meta charset=\"utf-8\">",
		"<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">",
		"<title>%s candidate contact sheet</title>" % _html(String(result["batch_id"])),
		"<style>body{font:15px system-ui,sans-serif;margin:2rem;background:#071822;color:#e7f8ff}main{max-width:1100px;margin:auto}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:1rem}article{background:#102e3e;border:1px solid #4b8297;border-radius:12px;padding:1rem}pre{font:700 18px/1.05 ui-monospace,monospace;background:#071822;padding:1rem;overflow:auto}dl{display:grid;grid-template-columns:1fr auto;gap:.3rem .8rem}dt,dd{margin:0}small{color:#aedbe8}</style>",
		"</head><body><main>",
		"<h1>%s</h1>" % _html(String(result["batch_id"])),
		"<p>Seed %d · %s · %d survivors · top %d/%d retained · %d attempts</p>" % [int(result["seed"]), _html(mechanic.capitalize()), int(result["survivor_count"]), int(result["accepted_count"]), int(result["requested_count"]), int(result["attempts"])],
		"<div class=\"grid\">",
	])
	for candidate: Dictionary in result["candidates"]:
		var metrics: Dictionary = candidate["metrics"]
		var features: Dictionary = candidate["features"]
		var rank_components: Dictionary = candidate["rank_components"]
		lines.append("<article>")
		lines.append("<h2>%03d · %s</h2>" % [int(candidate["rank"]), _html(String(candidate["id"]))])
		lines.append("<pre>%s</pre>" % _html("\n".join(PackedStringArray(candidate["grid"]))))
		lines.append("<dl>")
		lines.append("<dt>Moves</dt><dd>%d</dd>" % int(metrics["shortest_moves"]))
		lines.append("<dt>Optimal routes</dt><dd>%d</dd>" % int(metrics["shortest_solution_count"]))
		lines.append("<dt>Reachable states</dt><dd>%d</dd>" % int(metrics["reachable_states"]))
		lines.append("<dt>Branching</dt><dd>%.2f</dd>" % float(metrics["average_branching"]))
		lines.append("<dt>Traps</dt><dd>%d</dd>" % int(metrics["trap_states"]))
		if String(features["mechanic"]) == CandidateGeneratorScript.MECHANIC_POWDER:
			lines.append("<dt>Powder tiles</dt><dd>%d</dd>" % int(features["powder_tile_count"]))
			lines.append("<dt>Powder stops</dt><dd>%d</dd>" % int(features["selected_solution_powder_stops"]))
			lines.append("<dt>Powder tiles used</dt><dd>%d</dd>" % int(features["selected_solution_unique_powder_tiles"]))
			lines.append("<dt>Unused Powder</dt><dd>%d</dd>" % int(features["unused_powder_tiles"]))
			lines.append("<dt>Powder rank</dt><dd>%+d</dd>" % (int(rank_components["powder_use"]) + int(rank_components["unused_powder_penalty"])))
		elif String(features["mechanic"]) != CandidateGeneratorScript.MECHANIC_CLASSIC:
			lines.append("<dt>Mechanic features</dt><dd>%d</dd>" % int(features["mechanic_feature_count"]))
			lines.append("<dt>Route events</dt><dd>%d</dd>" % int(features["selected_solution_mechanic_events"]))
			lines.append("<dt>Used positions</dt><dd>%d</dd>" % int(features["selected_solution_unique_mechanic_positions"]))
			lines.append("<dt>Mechanic rank</dt><dd>%+d</dd>" % (int(rank_components["mechanic_use"]) + int(rank_components["unused_mechanic_penalty"])))
		lines.append("<dt>Route</dt><dd>%s</dd>" % _html(String(metrics["shortest_solution"])))
		lines.append("</dl><small>Attempt %d · score %d<br>%s</small></article>" % [int(candidate["attempt"]), int(candidate["rank_score"]), _html(String(candidate["fingerprint"]))])
	lines.append("</div></main></body></html>")
	return "\n".join(lines) + "\n"


static func _html(value: String) -> String:
	return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")


func _write_text(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		printerr("ERROR: Could not write %s (error %d)." % [path, FileAccess.get_open_error()])
		return false
	file.store_string(contents)
	return true


static func directory_is_non_empty(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		return false
	var directory := DirAccess.open(path)
	if directory == null:
		# An unreadable existing directory is not safe to reuse.
		return true
	directory.include_hidden = true
	directory.include_navigational = false
	directory.list_dir_begin()
	var first_entry := directory.get_next()
	directory.list_dir_end()
	return not first_entry.is_empty()


func _usage() -> String:
	return """Usage: godot --headless --path . --script res://tools/generate_levels.gd -- [options]

Options use --name=value:
  --seed=N                   Required deterministic generator seed
  --count=10                 Number of accepted candidates requested
  --attempts-multiplier=20   Raw layouts evaluated per requested candidate
  --min-width=5              Minimum board width (clamped to 5..10)
  --max-width=10             Maximum board width (clamped to 5..10)
  --min-height=5             Minimum board height (clamped to 5..10)
  --max-height=10            Maximum board height (clamped to 5..10)
  --min-moves=1              Minimum solver-optimal move count
  --max-moves=15             Maximum solver-optimal move count
  --min-crystals=1           Minimum interior crystal count
  --max-crystals=12          Maximum interior crystal count
  --mechanic=classic         classic, powder, ridges, currents, blocks, fracture, or mechanisms
  --min-powder-tiles=1       Minimum P tiles in a Powder candidate
  --max-powder-tiles=3       Maximum P tiles in a Powder candidate
  --min-solution-powder-stops=1
                              Minimum P stops in the selected shortest route
  --min-mechanic-features=1  Minimum authored features for an advanced profile
  --max-mechanic-features=3  Maximum authored features for an advanced profile
  --min-solution-mechanic-events=1
                              Minimum selected-route events for an advanced profile
  --mechanism-mode=pressure  pressure, toggle, seal, or combined
  --whiteout=false           Mark retained candidates as Whiteout eligible
  --unique-optimal=true      Require exactly one optimal route
  --max-traps=0              Maximum trap states; -1 disables this filter
  --batch-id=name            Optional stable batch id (sanitized)

Outputs are written only beneath content/candidates/<batch-id>/.
"""
