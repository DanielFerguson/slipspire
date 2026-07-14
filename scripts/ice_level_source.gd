class_name IceLevelSource
extends RefCounted

## Parser for the compact, line-oriented level-authoring formats.
##
## Metadata is intentionally simple: `key: value` lines end at the first `---`
## delimiter. Everything after that delimiter is content, so wall rows beginning
## with `#` never need quoting or escaping.

const LEVEL_SCHEMA := "ice-level/1"
const ADVANCED_LEVEL_SCHEMA := "ice-level/2"
const PACK_SCHEMA := "ice-pack/1"
const PREVIEW_PACK_SCHEMA := "ice-pack/2"
const DEFAULT_STATUS := "draft"
const VALID_STATUSES := [&"draft", &"candidate", &"preview", &"published"]
const VALID_PACK_STATUSES := [&"preview", &"published"]

const LEVEL_KEYS := {
	"schema": true,
	"id": true,
	"name": true,
	"hint": true,
	"tags": true,
	"expect_moves": true,
	"expect_optimal_routes": true,
	"expect_max_traps": true,
	"status": true,
	"generator_seed": true,
	"ridges": true,
	"currents": true,
	"blocks": true,
	"pressure_switches": true,
	"toggle_switches": true,
	"gates": true,
	"runes": true,
	"goal_requires": true,
	"whiteout": true,
}
const PACK_KEYS := {
	"schema": true,
	"id": true,
	"name": true,
	"status": true,
}


static func parse_level_file(path: String) -> Dictionary:
	var read_result := _read_text_file(path)
	if not bool(read_result["valid"]):
		return _invalid_result(read_result["errors"])
	return parse_level_text(String(read_result["text"]), path)


static func parse_level_text(text: String, source_name := "<level>") -> Dictionary:
	var document := _parse_document(text, LEVEL_KEYS, source_name)
	var errors: PackedStringArray = document["errors"]
	var metadata: Dictionary = document["metadata"]
	var rows: PackedStringArray = document["body"]

	_require_metadata(metadata, ["schema", "id", "name", "hint"], source_name, errors)
	if metadata.has("schema") and String(metadata["schema"]) not in [LEVEL_SCHEMA, ADVANCED_LEVEL_SCHEMA]:
		errors.append(_error(source_name, "Schema must be '%s' or '%s'." % [LEVEL_SCHEMA, ADVANCED_LEVEL_SCHEMA]))
	if rows.is_empty():
		errors.append(_error(source_name, "Level grid is empty."))

	var source := {
		"schema": String(metadata.get("schema", "")),
		"id": String(metadata.get("id", "")),
		"name": String(metadata.get("name", "")),
		"hint": String(metadata.get("hint", "")),
		"tags": PackedStringArray(),
		"status": String(metadata.get("status", DEFAULT_STATUS)).to_lower(),
		"grid": rows,
		"ridges": PackedStringArray(),
		"currents": PackedStringArray(),
		"blocks": PackedStringArray(),
		"pressure_switches": PackedStringArray(),
		"toggle_switches": PackedStringArray(),
		"gates": PackedStringArray(),
		"runes": PackedStringArray(),
		"goal_requires": PackedStringArray(),
		"whiteout": false,
	}
	var advanced_keys := [
		"ridges", "currents", "blocks", "pressure_switches",
		"toggle_switches", "gates", "runes", "goal_requires", "whiteout",
	]
	for key: String in advanced_keys:
		if metadata.has(key) and String(metadata.get("schema", "")) != ADVANCED_LEVEL_SCHEMA:
			errors.append(_error(source_name, "Metadata '%s' requires schema '%s'." % [key, ADVANCED_LEVEL_SCHEMA]))
	for key: String in ["ridges", "currents", "blocks", "pressure_switches", "toggle_switches", "gates", "runes"]:
		if metadata.has(key):
			source[key] = _parse_record_list(String(metadata[key]), key, source_name, errors)
	if metadata.has("goal_requires"):
		source["goal_requires"] = _parse_identifier_list(String(metadata["goal_requires"]), "goal_requires", source_name, errors)
	if metadata.has("whiteout"):
		var parsed_whiteout: Variant = _parse_boolean(String(metadata["whiteout"]))
		if parsed_whiteout == null:
			errors.append(_error(source_name, "Metadata 'whiteout' must be true or false."))
		else:
			source["whiteout"] = parsed_whiteout

	if metadata.has("tags"):
		source["tags"] = _parse_tags(String(metadata["tags"]), source_name, errors)
	if metadata.has("expect_moves"):
		_parse_integer_field(metadata, source, "expect_moves", 1, source_name, errors)
	if metadata.has("expect_optimal_routes"):
		_parse_integer_field(metadata, source, "expect_optimal_routes", 1, source_name, errors)
	if metadata.has("expect_max_traps"):
		_parse_integer_field(metadata, source, "expect_max_traps", 0, source_name, errors)
	if metadata.has("generator_seed"):
		_parse_integer_field(metadata, source, "generator_seed", -9223372036854775807, source_name, errors)

	if not StringName(source["status"]) in VALID_STATUSES:
		errors.append(
			_error(
				source_name,
				"Status must be one of: draft, candidate, preview, published."
			)
		)

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"source": source,
	}


static func parse_pack_file(path: String) -> Dictionary:
	var read_result := _read_text_file(path)
	if not bool(read_result["valid"]):
		return _invalid_result(read_result["errors"], true)
	return parse_pack_text(String(read_result["text"]), path)


static func parse_pack_text(text: String, source_name := "<pack>") -> Dictionary:
	var document := _parse_document(text, PACK_KEYS, source_name)
	var errors: PackedStringArray = document["errors"]
	var metadata: Dictionary = document["metadata"]
	var raw_ids: PackedStringArray = document["body"]

	_require_metadata(metadata, ["schema", "id", "name"], source_name, errors)
	var schema := String(metadata.get("schema", ""))
	if metadata.has("schema") and schema not in [PACK_SCHEMA, PREVIEW_PACK_SCHEMA]:
		errors.append(
			_error(
				source_name,
				"Schema must be '%s' or '%s'." % [PACK_SCHEMA, PREVIEW_PACK_SCHEMA]
			)
		)
	var status := "published"
	if schema == PREVIEW_PACK_SCHEMA:
		status = String(metadata.get("status", "preview")).to_lower()
		if StringName(status) not in VALID_PACK_STATUSES:
			errors.append(_error(source_name, "Pack status must be preview or published."))
	elif metadata.has("status"):
		errors.append(
			_error(source_name, "Metadata 'status' requires schema '%s'." % PREVIEW_PACK_SCHEMA)
		)

	var level_ids := PackedStringArray()
	var seen := {}
	for line_index in range(raw_ids.size()):
		var level_id := String(raw_ids[line_index]).strip_edges()
		if level_id.is_empty():
			continue
		if not level_id.is_valid_identifier() or level_id != level_id.to_lower():
			errors.append(
				_error(
					source_name,
					"Pack entry %d must be a lowercase snake_case level id." % (line_index + 1)
				)
			)
		if seen.has(level_id):
			errors.append(_error(source_name, "Pack repeats level id '%s'." % level_id))
		else:
			seen[level_id] = true
			level_ids.append(level_id)
	if level_ids.is_empty():
		errors.append(_error(source_name, "Pack contains no level ids."))

	return {
		"valid": errors.is_empty(),
		"errors": errors,
		"pack": {
			"schema": schema,
			"id": String(metadata.get("id", "")),
			"name": String(metadata.get("name", "")),
			"status": status,
			"level_ids": level_ids,
		},
	}


static func _parse_document(
	text: String,
	allowed_keys: Dictionary,
	source_name: String
) -> Dictionary:
	var normalized := text.replace("\r\n", "\n").replace("\r", "\n")
	if normalized.begins_with("\uFEFF"):
		normalized = normalized.trim_prefix("\uFEFF")
	var lines := normalized.split("\n", true)
	var metadata := {}
	var body := PackedStringArray()
	var errors := PackedStringArray()
	var delimiter_index := -1

	for line_index in range(lines.size()):
		var line := String(lines[line_index])
		if line.strip_edges() == "---":
			delimiter_index = line_index
			break
		if line.strip_edges().is_empty():
			continue
		var separator := line.find(":")
		if separator < 0:
			errors.append(
				_error(source_name, "Metadata line %d is missing ':'." % (line_index + 1))
			)
			continue
		var key := line.substr(0, separator).strip_edges()
		var value := line.substr(separator + 1).strip_edges()
		if key.is_empty():
			errors.append(_error(source_name, "Metadata line %d has an empty key." % (line_index + 1)))
			continue
		if not allowed_keys.has(key):
			errors.append(_error(source_name, "Unknown metadata key '%s'." % key))
			continue
		if metadata.has(key):
			errors.append(_error(source_name, "Metadata key '%s' is repeated." % key))
			continue
		metadata[key] = value

	if delimiter_index < 0:
		errors.append(_error(source_name, "Missing '---' content delimiter."))
	else:
		for line_index in range(delimiter_index + 1, lines.size()):
			body.append(String(lines[line_index]))
		# A conventional final newline terminates the final row; it is not an
		# additional empty row in either source format.
		if normalized.ends_with("\n") and not body.is_empty() and body[-1].is_empty():
			body.remove_at(body.size() - 1)

	return {
		"metadata": metadata,
		"body": body,
		"errors": errors,
	}


static func _require_metadata(
	metadata: Dictionary,
	keys: Array,
	source_name: String,
	errors: PackedStringArray
) -> void:
	for key: String in keys:
		if not metadata.has(key) or String(metadata[key]).is_empty():
			errors.append(_error(source_name, "Missing required metadata '%s'." % key))


static func _parse_tags(value: String, source_name: String, errors: PackedStringArray) -> PackedStringArray:
	var tags := PackedStringArray()
	var seen := {}
	if value.is_empty():
		return tags
	for raw_tag in value.split(",", true):
		var tag := String(raw_tag).strip_edges()
		if tag.is_empty():
			errors.append(_error(source_name, "Tags must not contain empty entries."))
			continue
		if seen.has(tag):
			errors.append(_error(source_name, "Tag '%s' is repeated." % tag))
			continue
		seen[tag] = true
		tags.append(tag)
	return tags


static func _parse_integer_field(
	metadata: Dictionary,
	target: Dictionary,
	key: String,
	minimum: int,
	source_name: String,
	errors: PackedStringArray
) -> void:
	var raw_value := String(metadata[key])
	if not raw_value.is_valid_int():
		errors.append(_error(source_name, "Metadata '%s' must be an integer." % key))
		return
	var value := raw_value.to_int()
	if value < minimum:
		errors.append(_error(source_name, "Metadata '%s' must be at least %d." % [key, minimum]))
		return
	target[key] = value


static func _parse_record_list(
	value: String,
	key: String,
	source_name: String,
	errors: PackedStringArray
) -> PackedStringArray:
	var records := PackedStringArray()
	var seen := {}
	for raw_record in value.split(";", true):
		var record := String(raw_record).strip_edges()
		if record.is_empty():
			errors.append(_error(source_name, "Metadata '%s' contains an empty record." % key))
			continue
		if seen.has(record):
			errors.append(_error(source_name, "Metadata '%s' repeats record '%s'." % [key, record]))
			continue
		seen[record] = true
		records.append(record)
	return records


static func _parse_identifier_list(
	value: String,
	key: String,
	source_name: String,
	errors: PackedStringArray
) -> PackedStringArray:
	var identifiers := PackedStringArray()
	var seen := {}
	for raw_identifier in value.split(",", true):
		var identifier := String(raw_identifier).strip_edges().to_lower()
		if identifier.is_empty() or not identifier.is_valid_identifier() or identifier != identifier.to_lower():
			errors.append(_error(source_name, "Metadata '%s' entries must be lowercase snake_case identifiers." % key))
			continue
		if seen.has(identifier):
			errors.append(_error(source_name, "Metadata '%s' repeats identifier '%s'." % [key, identifier]))
			continue
		seen[identifier] = true
		identifiers.append(identifier)
	return identifiers


static func _parse_boolean(value: String) -> Variant:
	match value.strip_edges().to_lower():
		"true", "1", "yes":
			return true
		"false", "0", "no":
			return false
		_:
			return null


static func _read_text_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {
			"valid": false,
			"errors": PackedStringArray([_error(path, "File does not exist.")]),
			"text": "",
		}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {
			"valid": false,
			"errors": PackedStringArray([_error(path, "File could not be opened for reading.")]),
			"text": "",
		}
	return {
		"valid": true,
		"errors": PackedStringArray(),
		"text": file.get_as_text(),
	}


static func _invalid_result(errors: PackedStringArray, pack := false) -> Dictionary:
	return {
		"valid": false,
		"errors": errors,
		("pack" if pack else "source"): {},
	}


static func _error(source_name: String, message: String) -> String:
	return "%s: %s" % [source_name, message]
