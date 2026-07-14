class_name IceBoardModel
extends RefCounted

## Pure, complete puzzle state and deterministic transition engine.
## Play, preview, solver search, undo, and offline generation all consume the
## same `transition_from()` result so mutable mechanics cannot drift apart.

const MechanicCodecScript := preload("res://scripts/mechanic_codec.gd")

const CARDINAL_DIRECTIONS: Array[Vector2i] = [
	Vector2i.RIGHT,
	Vector2i.LEFT,
	Vector2i.DOWN,
	Vector2i.UP,
]
const POWDER_TILE := "P"
const FRAGILE_TILE := "F"
const VALID_TILES := "#.OPSGF "
const MAX_ACTION_STEPS_FACTOR := 24

var grid: PackedStringArray = PackedStringArray()
var width := 0
var height := 0
var start_position := Vector2i.ZERO
var goal_position := Vector2i.ZERO
var player_position := Vector2i.ZERO
var move_count := 0
var complete := false
var failed := false
var failure_reason := ""
var validation_errors: PackedStringArray = PackedStringArray()

# Immutable mechanic specification parsed from the authored overlay records.
var ridges: Dictionary = {}
var currents: Dictionary = {}
var initial_block_positions: Array[Vector2i] = []
var fragile_tiles: Dictionary = {}
var pressure_switches: Dictionary = {}
var toggle_switches: Dictionary = {}
var gates: Dictionary = {}
var runes: Dictionary = {}
var goal_requires: PackedStringArray = PackedStringArray()
var whiteout_eligible := false

# Current attempt-local state mirrored for convenient rendering and UI access.
var block_positions: Array[Vector2i] = []
var cracked_tiles: Array[Vector2i] = []
var toggled_gate_groups: Array[String] = []
var collected_runes: Array[String] = []
var pressure_groups: Array[String] = []

var _history: Array[Dictionary] = []


func load_level(level: Dictionary) -> bool:
	_clear()
	var raw_grid: Variant = level.get("grid", [])
	if typeof(raw_grid) != TYPE_ARRAY and typeof(raw_grid) != TYPE_PACKED_STRING_ARRAY:
		validation_errors.append("Level grid must be an array of strings.")
		return false
	if raw_grid.size() < 3:
		validation_errors.append("Level grid must contain at least three rows.")
		return false

	var expected_width := -1
	var start_count := 0
	var goal_count := 0
	for y in range(raw_grid.size()):
		if typeof(raw_grid[y]) != TYPE_STRING:
			validation_errors.append("Every grid row must be a string.")
			continue
		var row := String(raw_grid[y])
		if expected_width == -1:
			expected_width = row.length()
		if row.length() != expected_width:
			validation_errors.append("All grid rows must have the same width.")
		grid.append(row)
		for x in range(row.length()):
			var tile := row.substr(x, 1)
			if not VALID_TILES.contains(tile):
				validation_errors.append("Unknown tile '%s' at (%d, %d)." % [tile, x, y])
			elif tile == "S":
				start_count += 1
				start_position = Vector2i(x, y)
			elif tile == "G":
				goal_count += 1
				goal_position = Vector2i(x, y)
			elif tile == FRAGILE_TILE:
				fragile_tiles[Vector2i(x, y)] = true

	if expected_width < 3:
		validation_errors.append("Level grid must contain at least three columns.")
	if start_count != 1:
		validation_errors.append("Level grid must contain exactly one start tile.")
	if goal_count != 1:
		validation_errors.append("Level grid must contain exactly one goal tile.")
	if not validation_errors.is_empty():
		grid.clear()
		return false

	width = expected_width
	height = grid.size()
	_parse_directional_records(level.get("ridges", []), "ridge", ridges)
	_parse_directional_records(level.get("currents", []), "current", currents, true)
	initial_block_positions = _parse_position_records(level.get("blocks", []), "block")
	_parse_grouped_records(level.get("pressure_switches", []), "pressure switch", pressure_switches)
	_parse_grouped_records(level.get("toggle_switches", []), "persistent switch", toggle_switches)
	_parse_grouped_records(level.get("gates", []), "gate", gates)
	_parse_grouped_records(level.get("runes", []), "rune", runes)
	goal_requires = PackedStringArray(level.get("goal_requires", []))
	whiteout_eligible = bool(level.get("whiteout", false))
	_validate_mechanic_spec()
	if not validation_errors.is_empty():
		grid.clear()
		return false

	_apply_state(initial_state())
	return true


func initial_state() -> Dictionary:
	return {
		"player": start_position,
		"blocks": initial_block_positions.duplicate(),
		"cracked": [],
		"toggled_groups": [],
		"collected_runes": [],
		"pressure_groups": [],
	}


func current_state() -> Dictionary:
	return {
		"player": player_position,
		"blocks": block_positions.duplicate(),
		"cracked": cracked_tiles.duplicate(),
		"toggled_groups": toggled_gate_groups.duplicate(),
		"collected_runes": collected_runes.duplicate(),
		"pressure_groups": pressure_groups.duplicate(),
	}


func state_key(raw_state: Dictionary) -> String:
	var state := _normalise_state(raw_state)
	return "p=%s|b=%s|f=%s|t=%s|r=%s|q=%s" % [
		MechanicCodecScript.position_key(state["player"]),
		_position_list_key(state["blocks"]),
		_position_list_key(state["cracked"]),
		",".join(PackedStringArray(state["toggled_groups"])),
		",".join(PackedStringArray(state["collected_runes"])),
		",".join(PackedStringArray(state["pressure_groups"])),
	]


func reset() -> void:
	_apply_state(initial_state())
	move_count = 0
	complete = false
	failed = false
	failure_reason = ""
	_history.clear()


func can_undo() -> bool:
	return not _history.is_empty()


func preview_move(direction: Vector2i) -> Dictionary:
	return transition_from(current_state(), direction)


func try_move(direction: Vector2i) -> Dictionary:
	if complete or failed or not CARDINAL_DIRECTIONS.has(direction):
		return _empty_move_result(current_state())
	var before := current_state()
	var result := transition_from(before, direction)
	if not bool(result["moved"]):
		return result
	if not bool(result["failed"]):
		_history.append({
			"state": before,
			"move_count": move_count,
			"result": result.duplicate(true),
		})
	_apply_state(result["state_after"])
	move_count += 1
	complete = bool(result["won"])
	failed = bool(result["failed"])
	failure_reason = String(result["failure_reason"])
	return result


func undo_move() -> Dictionary:
	if _history.is_empty():
		return _empty_move_result(current_state())
	var state_before_undo := current_state()
	var entry: Dictionary = _history.pop_back()
	var original: Dictionary = entry["result"]
	var destination_state: Dictionary = entry["state"]
	_apply_state(destination_state)
	move_count = int(entry["move_count"])
	complete = false
	failed = false
	failure_reason = ""
	var reverse_path: Array[Vector2i] = _reverse_player_path(
		state_before_undo["player"],
		destination_state["player"],
		original.get("path", [])
	)
	return {
		"moved": true,
		"from": state_before_undo["player"],
		"to": destination_state["player"],
		"path": reverse_path,
		"path_segments": [reverse_path],
		"block_paths": _reverse_block_paths(original.get("block_paths", [])),
		"events": [{"type": "undo"}],
		"state_before": state_before_undo,
		"state_after": current_state(),
		"won": false,
		"failed": false,
		"failure_reason": "",
	}


func transition_from(raw_state: Dictionary, direction: Vector2i) -> Dictionary:
	var before := _normalise_state(raw_state)
	if not CARDINAL_DIRECTIONS.has(direction) or is_blocked_in_state(before["player"], before):
		return _empty_move_result(before)

	var state := before.duplicate(true)
	var cursor: Vector2i = state["player"]
	var travel_direction := direction
	var path: Array[Vector2i] = []
	var path_segments: Array = [[]]
	var block_paths: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	var pending_fragile := {}
	var seen_action_states := {}
	var won := false
	var action_failed := false
	var action_failure_reason := ""
	var step_limit := maxi(64, width * height * MAX_ACTION_STEPS_FACTOR)

	for _step in range(step_limit):
		var action_key := "%s|d=%s|%s" % [
			state_key(state),
			MechanicCodecScript.direction_code(travel_direction),
			MechanicCodecScript.position_key(cursor),
		]
		if seen_action_states.has(action_key):
			action_failed = true
			action_failure_reason = "current_loop"
			events.append({"type": "current_loop", "position": cursor})
			break
		seen_action_states[action_key] = true

		if ridge_blocks(cursor, travel_direction):
			events.append({"type": "ridge_stop", "position": cursor, "direction": travel_direction})
			break
		var next := cursor + travel_direction
		var block_index := (state["blocks"] as Array).find(next)
		if block_index >= 0:
			var push := _push_block(state, block_index, travel_direction)
			if bool(push["moved"]):
				state = push["state_after"]
				cursor = next
				path.append(cursor)
				(path_segments[-1] as Array).append(cursor)
				block_paths.append(push["block_path"])
				events.append({"type": "block_push", "position": cursor, "direction": travel_direction})
			break
		if is_blocked_in_state(next, state):
			break

		cursor = next
		state["player"] = cursor
		path.append(cursor)
		(path_segments[-1] as Array).append(cursor)
		if gates.has(cursor):
			events.append({"type": "gate_cross", "position": cursor, "group": String(gates[cursor])})

		if tile_at(cursor) == FRAGILE_TILE:
			if (state["cracked"] as Array).has(cursor):
				action_failed = true
				action_failure_reason = "fragile_break"
				events.append({"type": "fragile_break", "position": cursor})
				break
			pending_fragile[cursor] = true
			events.append({"type": "fragile_cross", "position": cursor})

		if toggle_switches.has(cursor):
			var toggle_group := String(toggle_switches[cursor])
			_toggle_group(state["toggled_groups"], toggle_group)
			events.append({"type": "toggle", "position": cursor, "group": toggle_group})

		if runes.has(cursor):
			var rune_id := String(runes[cursor])
			_append_unique(state["collected_runes"], rune_id)
			events.append({"type": "rune_collect", "position": cursor, "group": rune_id})

		if cursor == goal_position:
			if goal_is_active(state):
				won = true
				events.append({"type": "goal", "position": cursor})
				break
			events.append({"type": "sealed_goal", "position": cursor})

		if tile_at(cursor) == POWDER_TILE:
			events.append({"type": "powder_stop", "position": cursor})
			break

		if currents.has(cursor):
			var next_direction: Vector2i = currents[cursor]
			events.append({"type": "current_turn", "position": cursor, "direction": next_direction})
			if next_direction != travel_direction:
				travel_direction = next_direction
				path_segments.append([])
	if path.is_empty():
		return _empty_move_result(before, events)
	state["player"] = cursor
	if not action_failed:
		for position: Vector2i in pending_fragile:
			_append_unique(state["cracked"], position)
			if not events.any(func(event: Dictionary) -> bool: return String(event.get("type", "")) == "fragile_crack" and event.get("position") == position):
				events.append({"type": "fragile_crack", "position": position})
		state["pressure_groups"] = []
		if pressure_switches.has(cursor):
			state["pressure_groups"] = [String(pressure_switches[cursor])]
			events.append({"type": "pressure_on", "position": cursor, "group": String(pressure_switches[cursor])})
	state = _normalise_state(state)
	return {
		"moved": true,
		"from": before["player"],
		"to": state["player"],
		"path": path,
		"path_segments": _non_empty_segments(path_segments),
		"block_paths": block_paths,
		"events": events,
		"state_before": before,
		"state_after": state,
		"won": won,
		"failed": action_failed,
		"failure_reason": action_failure_reason,
	}


func slide_path_from(origin: Vector2i, direction: Vector2i) -> Array[Vector2i]:
	var state := current_state()
	state["player"] = origin
	var path: Array[Vector2i] = []
	path.assign(transition_from(state, direction)["path"])
	return path


func tile_at(position: Vector2i) -> String:
	if position.x < 0 or position.y < 0 or position.x >= width or position.y >= height:
		return " "
	return grid[position.y].substr(position.x, 1)


func is_blocked(position: Vector2i) -> bool:
	return is_blocked_in_state(position, current_state())


func is_blocked_in_state(position: Vector2i, state: Dictionary) -> bool:
	if tile_at(position) in ["#", "O", " "]:
		return true
	if (state.get("blocks", []) as Array).has(position):
		return true
	if gates.has(position) and not gate_is_open(String(gates[position]), state):
		return true
	return false


func ridge_blocks(position: Vector2i, direction: Vector2i) -> bool:
	return ridges.has(MechanicCodecScript.directional_key(position, direction))


func gate_is_open(group: String, state: Dictionary = {}) -> bool:
	var resolved := current_state() if state.is_empty() else state
	return group in resolved.get("toggled_groups", []) or group in resolved.get("pressure_groups", [])


func goal_is_active(state: Dictionary = {}) -> bool:
	var resolved := current_state() if state.is_empty() else state
	for required_rune in goal_requires:
		if String(required_rune) not in resolved.get("collected_runes", []):
			return false
	return true


func is_fragile_cracked(position: Vector2i, state: Dictionary = {}) -> bool:
	var resolved := current_state() if state.is_empty() else state
	return position in resolved.get("cracked", [])


func _push_block(state: Dictionary, block_index: int, direction: Vector2i) -> Dictionary:
	var next_state := state.duplicate(true)
	var blocks: Array = next_state["blocks"]
	var origin: Vector2i = blocks[block_index]
	var cursor := origin
	var path: Array[Vector2i] = []
	while true:
		if ridge_blocks(cursor, direction):
			break
		var next := cursor + direction
		if next == goal_position or tile_at(next) in ["#", "O", " "]:
			break
		if gates.has(next) and not gate_is_open(String(gates[next]), next_state):
			break
		if blocks.has(next):
			break
		cursor = next
		path.append(cursor)
	if path.is_empty():
		return {"moved": false, "state_after": state, "block_path": {}}
	blocks[block_index] = cursor
	next_state["blocks"] = blocks
	return {
		"moved": true,
		"state_after": next_state,
		"block_path": {"from": origin, "to": cursor, "path": path},
	}


func _parse_directional_records(raw_records: Variant, label: String, target: Dictionary, position_only := false) -> void:
	if typeof(raw_records) != TYPE_ARRAY and typeof(raw_records) != TYPE_PACKED_STRING_ARRAY:
		validation_errors.append("%s records must be an array of strings." % label.capitalize())
		return
	for raw_record in raw_records:
		if typeof(raw_record) != TYPE_STRING:
			validation_errors.append("Every %s record must be a string." % label)
			continue
		var parsed := MechanicCodecScript.parse_directional(String(raw_record))
		if not bool(parsed["valid"]):
			validation_errors.append("Invalid %s '%s': %s" % [label, raw_record, parsed["error"]])
			continue
		var position: Vector2i = parsed["position"]
		var key: Variant = position if position_only else MechanicCodecScript.directional_key(position, parsed["direction"])
		if target.has(key):
			validation_errors.append("Duplicate %s record '%s'." % [label, raw_record])
			continue
		target[key] = parsed["direction"] if position_only else true


func _parse_position_records(raw_records: Variant, label: String) -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	if typeof(raw_records) != TYPE_ARRAY and typeof(raw_records) != TYPE_PACKED_STRING_ARRAY:
		validation_errors.append("%s records must be an array of strings." % label.capitalize())
		return positions
	for raw_record in raw_records:
		if typeof(raw_record) != TYPE_STRING:
			validation_errors.append("Every %s record must be a string." % label)
			continue
		var parsed := MechanicCodecScript.parse_position(String(raw_record))
		if not bool(parsed["valid"]):
			validation_errors.append("Invalid %s '%s': %s" % [label, raw_record, parsed["error"]])
			continue
		var position: Vector2i = parsed["position"]
		if position in positions:
			validation_errors.append("Duplicate %s record '%s'." % [label, raw_record])
		else:
			positions.append(position)
	return positions


func _parse_grouped_records(raw_records: Variant, label: String, target: Dictionary) -> void:
	if typeof(raw_records) != TYPE_ARRAY and typeof(raw_records) != TYPE_PACKED_STRING_ARRAY:
		validation_errors.append("%s records must be an array of strings." % label.capitalize())
		return
	for raw_record in raw_records:
		if typeof(raw_record) != TYPE_STRING:
			validation_errors.append("Every %s record must be a string." % label)
			continue
		var parsed := MechanicCodecScript.parse_grouped_position(String(raw_record))
		if not bool(parsed["valid"]):
			validation_errors.append("Invalid %s '%s': %s" % [label, raw_record, parsed["error"]])
			continue
		var position: Vector2i = parsed["position"]
		if target.has(position):
			validation_errors.append("Two %s records occupy %s." % [label, position])
		else:
			target[position] = String(parsed["group"])


func _validate_mechanic_spec() -> void:
	var occupied := {}
	for position: Vector2i in initial_block_positions:
		_validate_overlay_position(position, "block", occupied, true)
	for position: Vector2i in currents:
		_validate_overlay_position(position, "current", occupied, true)
	for position: Vector2i in pressure_switches:
		_validate_overlay_position(position, "pressure switch", occupied, true)
	for position: Vector2i in toggle_switches:
		_validate_overlay_position(position, "persistent switch", occupied, true)
	for position: Vector2i in gates:
		_validate_overlay_position(position, "gate", occupied, true)
	for position: Vector2i in runes:
		_validate_overlay_position(position, "rune", occupied, true)
	for ridge_key: String in ridges:
		var parsed := MechanicCodecScript.parse_directional(ridge_key)
		if not bool(parsed["valid"]):
			continue
		var origin: Vector2i = parsed["position"]
		var destination := origin + Vector2i(parsed["direction"])
		if tile_at(origin) in ["#", "O", " "] or tile_at(destination) in ["#", "O", " "]:
			validation_errors.append("Ridge '%s' must separate two traversable board cells." % ridge_key)
	var gate_groups := {}
	for position: Vector2i in gates:
		gate_groups[String(gates[position])] = true
	for collection: Dictionary in [pressure_switches, toggle_switches]:
		for position: Vector2i in collection:
			var group := String(collection[position])
			if not gate_groups.has(group):
				validation_errors.append("Switch group '%s' has no matching gate." % group)
	var rune_ids := {}
	for position: Vector2i in runes:
		rune_ids[String(runes[position])] = true
	for required_rune in goal_requires:
		if not rune_ids.has(String(required_rune)):
			validation_errors.append("Goal requires unknown rune '%s'." % required_rune)


func _validate_overlay_position(position: Vector2i, label: String, occupied: Dictionary, ice_only: bool) -> void:
	if position.x < 0 or position.y < 0 or position.x >= width or position.y >= height:
		validation_errors.append("%s at %s lies outside the board." % [label.capitalize(), position])
		return
	if ice_only and tile_at(position) != ".":
		validation_errors.append("%s at %s must use an underlying '.' ice tile." % [label.capitalize(), position])
	if occupied.has(position):
		validation_errors.append("%s at %s overlaps %s." % [label.capitalize(), position, occupied[position]])
	else:
		occupied[position] = label


func _normalise_state(raw_state: Dictionary) -> Dictionary:
	var state := {
		"player": raw_state.get("player", start_position),
		"blocks": _vector_array(raw_state.get("blocks", initial_block_positions)),
		"cracked": _vector_array(raw_state.get("cracked", [])),
		"toggled_groups": _string_array(raw_state.get("toggled_groups", [])),
		"collected_runes": _string_array(raw_state.get("collected_runes", [])),
		"pressure_groups": _string_array(raw_state.get("pressure_groups", [])),
	}
	(state["blocks"] as Array).sort_custom(_position_precedes)
	(state["cracked"] as Array).sort_custom(_position_precedes)
	(state["toggled_groups"] as Array).sort()
	(state["collected_runes"] as Array).sort()
	(state["pressure_groups"] as Array).sort()
	return state


func _apply_state(raw_state: Dictionary) -> void:
	var state := _normalise_state(raw_state)
	player_position = state["player"]
	block_positions.assign(state["blocks"])
	cracked_tiles.assign(state["cracked"])
	toggled_gate_groups.assign(state["toggled_groups"])
	collected_runes.assign(state["collected_runes"])
	pressure_groups.assign(state["pressure_groups"])


func _empty_move_result(state: Dictionary, events: Array[Dictionary] = []) -> Dictionary:
	var resolved := _normalise_state(state)
	return {
		"moved": false,
		"from": resolved["player"],
		"to": resolved["player"],
		"path": [],
		"path_segments": [],
		"block_paths": [],
		"events": events,
		"state_before": resolved,
		"state_after": resolved.duplicate(true),
		"won": complete,
		"failed": false,
		"failure_reason": "",
	}


func _clear() -> void:
	grid.clear()
	width = 0
	height = 0
	start_position = Vector2i.ZERO
	goal_position = Vector2i.ZERO
	player_position = Vector2i.ZERO
	move_count = 0
	complete = false
	failed = false
	failure_reason = ""
	validation_errors.clear()
	ridges.clear()
	currents.clear()
	initial_block_positions.clear()
	fragile_tiles.clear()
	pressure_switches.clear()
	toggle_switches.clear()
	gates.clear()
	runes.clear()
	goal_requires.clear()
	whiteout_eligible = false
	block_positions.clear()
	cracked_tiles.clear()
	toggled_gate_groups.clear()
	collected_runes.clear()
	pressure_groups.clear()
	_history.clear()


static func _append_unique(values: Array, value: Variant) -> void:
	if value not in values:
		values.append(value)


static func _toggle_group(values: Array, group: String) -> void:
	if group in values:
		values.erase(group)
	else:
		values.append(group)


static func _vector_array(raw: Variant) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if raw is Array:
		for value in raw:
			if value is Vector2i and value not in result:
				result.append(value)
	return result


static func _string_array(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if raw is Array or raw is PackedStringArray:
		for value in raw:
			var text := String(value)
			if not text.is_empty() and text not in result:
				result.append(text)
	return result


static func _position_precedes(left: Vector2i, right: Vector2i) -> bool:
	return left.y < right.y or (left.y == right.y and left.x < right.x)


static func _position_list_key(values: Array) -> String:
	var keys := PackedStringArray()
	for position: Vector2i in values:
		keys.append(MechanicCodecScript.position_key(position))
	return ";".join(keys)


static func _non_empty_segments(raw_segments: Array) -> Array:
	var result: Array = []
	for segment in raw_segments:
		if segment is Array and not (segment as Array).is_empty():
			result.append((segment as Array).duplicate())
	return result


static func _reverse_player_path(origin: Vector2i, destination: Vector2i, original_path: Array) -> Array[Vector2i]:
	var reversed: Array[Vector2i] = []
	for index in range(original_path.size() - 2, -1, -1):
		reversed.append(original_path[index])
	if reversed.is_empty() or reversed.back() != destination:
		reversed.append(destination)
	return reversed


static func _reverse_block_paths(raw_paths: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_path in raw_paths:
		if raw_path is not Dictionary:
			continue
		var source: Dictionary = raw_path
		var path: Array[Vector2i] = []
		var original_path: Array = source.get("path", [])
		for index in range(original_path.size() - 2, -1, -1):
			path.append(original_path[index])
		path.append(source.get("from", Vector2i.ZERO))
		result.append({
			"from": source.get("to", Vector2i.ZERO),
			"to": source.get("from", Vector2i.ZERO),
			"path": path,
		})
	return result
