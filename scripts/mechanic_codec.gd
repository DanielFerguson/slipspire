class_name IceMechanicCodec
extends RefCounted

## Canonical text records shared by `.ice` sources and generated resources.
## Keeping mechanic overlays out of the grid preserves readable ASCII boards
## while allowing edge-based and linked features to remain explicit.

const DIRECTION_CODES := {
	"R": Vector2i.RIGHT,
	"L": Vector2i.LEFT,
	"D": Vector2i.DOWN,
	"U": Vector2i.UP,
}


static func split_records(value: String) -> PackedStringArray:
	var records := PackedStringArray()
	if value.strip_edges().is_empty():
		return records
	for raw_record in value.split(";", true):
		var record := String(raw_record).strip_edges()
		if not record.is_empty():
			records.append(record)
	return records


static func parse_position(record: String) -> Dictionary:
	var parts := record.split(",", true)
	if parts.size() != 2:
		return _invalid("Expected x,y.")
	if not String(parts[0]).strip_edges().is_valid_int() or not String(parts[1]).strip_edges().is_valid_int():
		return _invalid("Coordinates must be integers.")
	return {
		"valid": true,
		"position": Vector2i(
			String(parts[0]).strip_edges().to_int(),
			String(parts[1]).strip_edges().to_int()
		),
	}


static func parse_directional(record: String) -> Dictionary:
	var parts := record.split(",", true)
	if parts.size() != 3:
		return _invalid("Expected x,y,direction.")
	var position_result := parse_position("%s,%s" % [parts[0], parts[1]])
	if not bool(position_result["valid"]):
		return position_result
	var code := String(parts[2]).strip_edges().to_upper()
	if not DIRECTION_CODES.has(code):
		return _invalid("Direction must be R, L, D, or U.")
	return {
		"valid": true,
		"position": position_result["position"],
		"direction": DIRECTION_CODES[code],
		"code": code,
	}


static func parse_grouped_position(record: String) -> Dictionary:
	var separator := record.find("@")
	if separator <= 0:
		return _invalid("Expected group@x,y.")
	var group := record.substr(0, separator).strip_edges().to_lower()
	if not valid_group(group):
		return _invalid("Group must be a lowercase snake_case identifier.")
	var position_result := parse_position(record.substr(separator + 1).strip_edges())
	if not bool(position_result["valid"]):
		return position_result
	return {
		"valid": true,
		"group": group,
		"position": position_result["position"],
	}


static func parse_groups(value: String) -> PackedStringArray:
	var groups := PackedStringArray()
	var seen := {}
	for raw_group in value.split(",", true):
		var group := String(raw_group).strip_edges().to_lower()
		if group.is_empty() or seen.has(group):
			continue
		seen[group] = true
		groups.append(group)
	groups.sort()
	return groups


static func valid_group(group: String) -> bool:
	return not group.is_empty() and group.is_valid_identifier() and group == group.to_lower()


static func position_key(position: Vector2i) -> String:
	return "%d,%d" % [position.x, position.y]


static func directional_key(position: Vector2i, direction: Vector2i) -> String:
	return "%s,%s" % [position_key(position), direction_code(direction)]


static func direction_code(direction: Vector2i) -> String:
	for code: String in DIRECTION_CODES:
		if DIRECTION_CODES[code] == direction:
			return code
	return ""


static func _invalid(message: String) -> Dictionary:
	return {"valid": false, "error": message}
