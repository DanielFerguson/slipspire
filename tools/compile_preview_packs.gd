class_name IcePreviewPackCompiler
extends SceneTree

## Compiles every developer-preview chapter as an isolated closed unit.
##
## Foundation is read during preflight so stable IDs are globally unique, but
## it is never written by this tool. Shipping compilation remains the existing
## `tools/compile_levels.gd` command.

const CompilerScript := preload("res://tools/compile_levels.gd")

const FOUNDATION_OPTIONS := {
	"source_dir": "res://content/levels",
	"pack_path": "res://content/packs/foundation.icepack",
	"level_output_dir": "res://resources/levels",
	"pack_output_path": "res://resources/packs/foundation.tres",
}
const PREVIEW_SPECS := [
	{
		"id": "powder",
		"expected_count": 6,
		"source_dir": "res://content/levels/powder",
		"pack_path": "res://content/packs/powder.icepack",
		"level_output_dir": "res://resources/levels/powder",
		"pack_output_path": "res://resources/packs/powder.tres",
	},
	{
		"id": "ridges",
		"expected_count": 5,
		"source_dir": "res://content/levels/ridges",
		"pack_path": "res://content/packs/ridges.icepack",
		"level_output_dir": "res://resources/levels/ridges",
		"pack_output_path": "res://resources/packs/ridges.tres",
	},
	{
		"id": "currents",
		"expected_count": 5,
		"source_dir": "res://content/levels/currents",
		"pack_path": "res://content/packs/currents.icepack",
		"level_output_dir": "res://resources/levels/currents",
		"pack_output_path": "res://resources/packs/currents.tres",
	},
	{
		"id": "shifting",
		"expected_count": 5,
		"source_dir": "res://content/levels/shifting",
		"pack_path": "res://content/packs/shifting.icepack",
		"level_output_dir": "res://resources/levels/shifting",
		"pack_output_path": "res://resources/packs/shifting.tres",
	},
	{
		"id": "fracture",
		"expected_count": 5,
		"source_dir": "res://content/levels/fracture",
		"pack_path": "res://content/packs/fracture.icepack",
		"level_output_dir": "res://resources/levels/fracture",
		"pack_output_path": "res://resources/packs/fracture.tres",
	},
	{
		"id": "mechanisms",
		"expected_count": 7,
		"source_dir": "res://content/levels/mechanisms",
		"pack_path": "res://content/packs/mechanisms.icepack",
		"level_output_dir": "res://resources/levels/mechanisms",
		"pack_output_path": "res://resources/packs/mechanisms.tres",
	},
]


func _initialize() -> void:
	var check := "--check" in OS.get_cmdline_user_args()
	var unknown := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument != "--check":
			unknown.append(String(argument))
	if not unknown.is_empty():
		for argument in unknown:
			printerr("ERROR: Unknown preview compiler argument '%s'." % argument)
		quit(2)
		return

	var result := run_with_options({"check": check})
	if not bool(result["valid"]):
		for error in result["errors"]:
			printerr("ERROR: %s" % error)
		quit(1)
		return
	print(
		"PASS: %d developer-preview courses across %d packs %s."
		% [
			int(result["level_count"]),
			int(result["pack_count"]),
			"match deterministic output" if check else "compiled",
		]
	)
	quit(0)


static func run_with_options(options := {}) -> Dictionary:
	var check := bool(options.get("check", false))
	var errors := PackedStringArray()
	var plans: Array[Dictionary] = []
	var foundation_plan := CompilerScript.build_output_plan(FOUNDATION_OPTIONS)
	if not bool(foundation_plan["valid"]):
		for error in foundation_plan["errors"]:
			errors.append("Foundation preflight: %s" % error)
	else:
		plans.append({"id": "foundation", "plan": foundation_plan})

	for raw_spec in PREVIEW_SPECS:
		var spec: Dictionary = raw_spec
		var plan := CompilerScript.build_output_plan(spec)
		if not bool(plan["valid"]):
			for error in plan["errors"]:
				errors.append("%s: %s" % [String(spec["id"]), error])
			continue
		if String(plan["pack_id"]) != String(spec["id"]):
			errors.append(
				"%s: Manifest id is '%s'; expected '%s'."
				% [String(spec["pack_path"]), String(plan["pack_id"]), String(spec["id"])]
			)
		if int(plan["level_count"]) != int(spec["expected_count"]):
			errors.append(
				"%s: Expected %d preview courses, found %d."
				% [String(spec["id"]), int(spec["expected_count"]), int(plan["level_count"])]
			)
		plans.append({"id": String(spec["id"]), "plan": plan, "spec": spec})

	_validate_global_ids(plans, errors)
	if not errors.is_empty():
		return _invalid(errors, check)

	var written := 0
	var unchanged := 0
	var level_count := 0
	for entry: Dictionary in plans:
		if String(entry["id"]) == "foundation":
			continue
		var compile_options: Dictionary = (entry["spec"] as Dictionary).duplicate(true)
		compile_options["check"] = check
		var result := CompilerScript.run_with_options(compile_options)
		if not bool(result["valid"]):
			for error in result["errors"]:
				errors.append("%s: %s" % [String(entry["id"]), error])
			continue
		written += int(result["written"])
		unchanged += int(result["unchanged"])
		level_count += int(result["level_count"])
	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"check": check,
		"pack_count": PREVIEW_SPECS.size(),
		"level_count": level_count,
		"written": written,
		"unchanged": unchanged,
	}


static func _validate_global_ids(plans: Array[Dictionary], errors: PackedStringArray) -> void:
	var owners := {}
	for entry: Dictionary in plans:
		var pack_id := String(entry["id"])
		var plan: Dictionary = entry["plan"]
		for level: Dictionary in plan.get("levels", []):
			var level_id := String(level["id"])
			if owners.has(level_id):
				errors.append(
					"Level id '%s' is shared by packs '%s' and '%s'. IDs must be globally unique."
					% [level_id, String(owners[level_id]), pack_id]
				)
			else:
				owners[level_id] = pack_id


static func _invalid(errors: PackedStringArray, check: bool) -> Dictionary:
	return {
		"valid": false,
		"errors": errors,
		"check": check,
		"pack_count": PREVIEW_SPECS.size(),
		"level_count": 0,
		"written": 0,
		"unchanged": 0,
	}
