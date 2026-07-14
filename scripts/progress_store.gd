class_name ProgressStore
extends RefCounted

## Versioned local progress keyed by stable level IDs.
##
## The index-based properties and methods at the bottom of the public API are
## retained for the original game screen. New progression UI should prefer the
## ID-based methods so inserting or reordering levels cannot corrupt progress.

const LevelCatalogScript := preload("res://scripts/level_catalog.gd")

const SAVE_PATH := "user://progress.json"
const SAVE_VERSION := 2
const TEMP_SUFFIX := ".tmp"
const BACKUP_SUFFIX := ".bak"
const LEGACY_V1_LEVEL_IDS := ["first_drift", "cold_corners", "crystal_circuit"]
const SWIPE_SENSITIVITIES := ["high", "standard", "low"]
const DEFAULT_SETTINGS := {
	"sound_enabled": true,
	"haptics_enabled": true,
	"reduced_motion": false,
	"control_pad_enabled": false,
	"whiteout_challenge": false,
	"swipe_sensitivity": "standard",
}

# Canonical v2 state.
var current_level_id := ""
var unlocked_level_ids: Array[String] = []
var completed_level_ids: Array[String] = []
var best_moves_by_id: Dictionary = {}
var clean_solve_level_ids: Array[String] = []
var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var save_path := SAVE_PATH

# Compatibility view for the original index-based screen and v1 callers.
var current_level := 0
var unlocked_count := 0
var best_moves: Dictionary = {}

var _level_ids: Array[String] = []
var _next_id_by_id: Dictionary = {}


## Loads progress for an ordered campaign. Supplying stable IDs is recommended;
## when omitted, IDs are read from LevelCatalog for backwards compatibility.
func load_progress(level_count: int, ordered_level_ids: Array = []) -> void:
	_configure_level_ids(level_count, ordered_level_ids)
	_reset_defaults()
	var loaded_version := _load_progress_file(save_path)
	if loaded_version == SAVE_VERSION:
		return
	if loaded_version == 1:
		# Persist the migration immediately so later level insertions are safe.
		save_progress()
		return

	# An interrupted write or malformed canonical file should not erase the last
	# known-good state. Load the backup, then rebuild the canonical file while
	# leaving the backup intact.
	var backup_version := _load_progress_file(save_path + BACKUP_SUFFIX)
	if backup_version < 0:
		return
	if FileAccess.file_exists(save_path):
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
		if remove_error != OK:
			return
	if backup_version == 1 or backup_version == SAVE_VERSION:
		save_progress()


## Records a completion using stable identity. `clean_solve` should be true only
## when the run used neither undo nor reset; once earned, it is retained.
func record_completion_by_id(level_id: String, moves: int, clean_solve := false) -> bool:
	var level_index := index_for_id(level_id)
	if level_index < 0 or moves <= 0:
		return false

	_append_unique(completed_level_ids, level_id)
	if not best_moves_by_id.has(level_id) or moves < int(best_moves_by_id[level_id]):
		best_moves_by_id[level_id] = moves
	if clean_solve:
		_append_unique(clean_solve_level_ids, level_id)

	var resume_index := index_for_id(current_level_id)
	var next_id := ""
	if not _next_id_by_id.is_empty():
		next_id = String(_next_id_by_id.get(level_id, ""))
	elif level_index + 1 < _level_ids.size():
		next_id = _level_ids[level_index + 1]
	if not next_id.is_empty():
		var next_index := index_for_id(next_id)
		_append_unique(unlocked_level_ids, next_id)
		if resume_index < 0 or next_index > resume_index:
			current_level_id = next_id
	elif resume_index < 0 or level_index >= resume_index:
		current_level_id = level_id

	_normalise_id_sets()
	_refresh_legacy_view()
	return save_progress()


func set_current_level_id(level_id: String) -> bool:
	if not is_unlocked_id(level_id):
		return false
	current_level_id = level_id
	_refresh_legacy_view()
	return save_progress()


func best_for_id(level_id: String) -> int:
	return int(best_moves_by_id.get(level_id, 0))


func is_unlocked_id(level_id: String) -> bool:
	return index_for_id(level_id) >= 0 and level_id in unlocked_level_ids


func is_completed_id(level_id: String) -> bool:
	return index_for_id(level_id) >= 0 and level_id in completed_level_ids


func has_clean_solve_id(level_id: String) -> bool:
	return index_for_id(level_id) >= 0 and level_id in clean_solve_level_ids


func id_for_index(level_index: int) -> String:
	if level_index < 0 or level_index >= _level_ids.size():
		return ""
	return _level_ids[level_index]


func index_for_id(level_id: String) -> int:
	return _level_ids.find(level_id)


func get_level_ids() -> Array[String]:
	return _level_ids.duplicate()


func get_unlocked_level_ids() -> Array[String]:
	return unlocked_level_ids.duplicate()


func get_completed_level_ids() -> Array[String]:
	return completed_level_ids.duplicate()


## Defines independent unlock chains without changing the flat, globally unique
## ID persistence contract. The first course of every pack is made available;
## completion advances only inside the same pack.
func configure_pack_boundaries(pack_level_ids: Dictionary) -> bool:
	_next_id_by_id.clear()
	var changed := false
	for pack_id: Variant in pack_level_ids:
		var raw_ids: Variant = pack_level_ids[pack_id]
		if typeof(raw_ids) != TYPE_ARRAY and typeof(raw_ids) != TYPE_PACKED_STRING_ARRAY:
			continue
		var known_ids: Array[String] = []
		for raw_id: Variant in raw_ids:
			if typeof(raw_id) != TYPE_STRING:
				continue
			var level_id := String(raw_id)
			if index_for_id(level_id) >= 0 and level_id not in known_ids:
				known_ids.append(level_id)
		if known_ids.is_empty():
			continue
		if known_ids[0] not in unlocked_level_ids:
			unlocked_level_ids.append(known_ids[0])
			changed = true
		for index in range(known_ids.size() - 1):
			_next_id_by_id[known_ids[index]] = known_ids[index + 1]
	_normalise_id_sets()
	_refresh_legacy_view()
	return save_progress() if changed else true


func resume_id_for_pack(level_ids: Array) -> String:
	if current_level_id in level_ids and is_unlocked_id(current_level_id):
		return current_level_id
	var last_unlocked := ""
	for raw_id: Variant in level_ids:
		if typeof(raw_id) != TYPE_STRING:
			continue
		var level_id := String(raw_id)
		if not is_unlocked_id(level_id):
			continue
		last_unlocked = level_id
		if not is_completed_id(level_id):
			return level_id
	return last_unlocked


func completed_count_for_pack(level_ids: Array) -> int:
	var result := 0
	for raw_id: Variant in level_ids:
		if typeof(raw_id) == TYPE_STRING and is_completed_id(String(raw_id)):
			result += 1
	return result


func get_setting(setting_name: StringName, fallback: Variant = null) -> Variant:
	return settings.get(String(setting_name), fallback)


func set_setting(setting_name: StringName, value: Variant) -> bool:
	var key := String(setting_name)
	if not DEFAULT_SETTINGS.has(key):
		return false
	if typeof(value) != typeof(DEFAULT_SETTINGS[key]):
		return false
	if key == "swipe_sensitivity" and String(value) not in SWIPE_SENSITIVITIES:
		return false
	settings[key] = value
	return save_progress()


## Compatibility API -------------------------------------------------------

func record_completion(level_index: int, moves: int, level_count: int, clean_solve := false) -> void:
	_ensure_level_count(level_count)
	var level_id := id_for_index(level_index)
	if not level_id.is_empty():
		record_completion_by_id(level_id, moves, clean_solve)


func set_current_level(level_index: int) -> void:
	if _level_ids.is_empty():
		return
	var requested_index := clampi(level_index, 0, _level_ids.size() - 1)
	while requested_index > 0 and not is_unlocked(requested_index):
		requested_index -= 1
	set_current_level_id(_level_ids[requested_index])


func best_for(level_index: int) -> int:
	return best_for_id(id_for_index(level_index))


func is_unlocked(level_index: int) -> bool:
	return is_unlocked_id(id_for_index(level_index))


func is_completed(level_index: int) -> bool:
	return is_completed_id(id_for_index(level_index))


func has_clean_solve(level_index: int) -> bool:
	return has_clean_solve_id(id_for_index(level_index))


func save_progress() -> bool:
	var temporary_path := save_path + TEMP_SUFFIX
	var backup_path := save_path + BACKUP_SUFFIX
	var file := FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({
		"version": SAVE_VERSION,
		"current_level_id": current_level_id,
		"unlocked_level_ids": unlocked_level_ids,
		"completed_level_ids": completed_level_ids,
		"best_moves_by_id": best_moves_by_id,
		"clean_solve_level_ids": clean_solve_level_ids,
		"settings": settings,
	}, "\t"))
	file.flush()
	file.close()

	# Validate the staged JSON before touching either durable copy.
	var staged: Variant = _read_progress_payload(temporary_path)
	if typeof(staged) != TYPE_DICTIONARY or _numeric_int(staged.get("version"), -1) != SAVE_VERSION:
		_remove_file_if_present(temporary_path)
		return false

	var absolute_save := ProjectSettings.globalize_path(save_path)
	var absolute_temporary := ProjectSettings.globalize_path(temporary_path)
	var absolute_backup := ProjectSettings.globalize_path(backup_path)
	var had_canonical := FileAccess.file_exists(save_path)
	if had_canonical:
		if FileAccess.file_exists(backup_path):
			var remove_backup_error := DirAccess.remove_absolute(absolute_backup)
			if remove_backup_error != OK:
				_remove_file_if_present(temporary_path)
				return false
		var backup_error := DirAccess.rename_absolute(absolute_save, absolute_backup)
		if backup_error != OK:
			_remove_file_if_present(temporary_path)
			return false

	var replace_error := DirAccess.rename_absolute(absolute_temporary, absolute_save)
	if replace_error != OK:
		if had_canonical and FileAccess.file_exists(backup_path):
			DirAccess.rename_absolute(absolute_backup, absolute_save)
		_remove_file_if_present(temporary_path)
		return false
	return true


func _load_progress_file(path: String) -> int:
	var parsed: Variant = _read_progress_payload(path)
	if typeof(parsed) != TYPE_DICTIONARY:
		return -1
	var version := _numeric_int(parsed.get("version"), -1)
	if version == SAVE_VERSION:
		_load_v2(parsed)
		return version
	if version == 1:
		_load_v1(parsed)
		return version
	return -1


func _read_progress_payload(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var contents := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(contents) != OK:
		return null
	return json.data


func _remove_file_if_present(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _load_v2(parsed: Dictionary) -> void:
	_load_known_id_list(parsed.get("unlocked_level_ids", []), unlocked_level_ids)
	_load_known_id_list(parsed.get("completed_level_ids", []), completed_level_ids)

	var saved_best: Variant = parsed.get("best_moves_by_id", {})
	if typeof(saved_best) == TYPE_DICTIONARY:
		for key: Variant in saved_best:
			if typeof(key) != TYPE_STRING or index_for_id(String(key)) < 0:
				continue
			var moves := _numeric_int(saved_best[key], 0)
			if moves <= 0:
				continue
			best_moves_by_id[String(key)] = moves
			_append_unique(completed_level_ids, String(key))

	_load_known_id_list(parsed.get("clean_solve_level_ids", []), clean_solve_level_ids)
	for level_id in clean_solve_level_ids.duplicate():
		if level_id not in completed_level_ids:
			clean_solve_level_ids.erase(level_id)

	var saved_settings: Variant = parsed.get("settings", {})
	if typeof(saved_settings) == TYPE_DICTIONARY:
		for key: String in DEFAULT_SETTINGS:
			var value: Variant = saved_settings.get(key)
			if typeof(value) != typeof(DEFAULT_SETTINGS[key]):
				continue
			if key == "swipe_sensitivity" and String(value) not in SWIPE_SENSITIVITIES:
				continue
			settings[key] = value

	_normalise_id_sets()
	var saved_current: Variant = parsed.get("current_level_id", "")
	if typeof(saved_current) == TYPE_STRING and is_unlocked_id(String(saved_current)):
		current_level_id = String(saved_current)
	elif not unlocked_level_ids.is_empty():
		current_level_id = unlocked_level_ids[0]
	_refresh_legacy_view()


func _load_v1(parsed: Dictionary) -> void:
	if _level_ids.is_empty():
		return
	# v1 shipped with three fixed numeric positions. Once new tutorials are
	# inserted, those numbers must still map to the original identities. Custom
	# campaigns that do not contain the shipped IDs retain positional migration.
	var legacy_order: Array[String] = []
	var contains_complete_shipped_campaign := true
	for legacy_id in LEGACY_V1_LEVEL_IDS:
		if legacy_id not in _level_ids:
			contains_complete_shipped_campaign = false
			break
	if contains_complete_shipped_campaign:
		legacy_order.assign(LEGACY_V1_LEVEL_IDS)
	else:
		legacy_order = _level_ids.duplicate()

	var legacy_unlocked := clampi(
		_numeric_int(parsed.get("unlocked_count"), 1),
		1,
		legacy_order.size()
	)
	unlocked_level_ids.clear()
	for level_index in range(legacy_unlocked):
		unlocked_level_ids.append(legacy_order[level_index])
	# The expanded campaign inserts teaching courses between the original three.
	# Unlock the full prefix through the furthest legacy course so migration never
	# produces cleared islands behind newly locked gaps.
	var furthest_unlocked_index := -1
	for level_id in unlocked_level_ids:
		furthest_unlocked_index = maxi(furthest_unlocked_index, index_for_id(level_id))
	for level_index in range(furthest_unlocked_index + 1):
		_append_unique(unlocked_level_ids, _level_ids[level_index])

	var legacy_current := clampi(
		_numeric_int(parsed.get("current_level"), 0),
		0,
		legacy_unlocked - 1
	)
	current_level_id = legacy_order[legacy_current]

	var saved_best: Variant = parsed.get("best_moves", {})
	if typeof(saved_best) == TYPE_DICTIONARY:
		for key: Variant in saved_best:
			if typeof(key) != TYPE_STRING or not String(key).is_valid_int():
				continue
			var level_index := String(key).to_int()
			if level_index < 0 or level_index >= legacy_order.size():
				continue
			var moves := _numeric_int(saved_best[key], 0)
			if moves <= 0:
				continue
			var level_id := legacy_order[level_index]
			best_moves_by_id[level_id] = moves
			_append_unique(completed_level_ids, level_id)

	_normalise_id_sets()
	_refresh_legacy_view()


func _configure_level_ids(level_count: int, supplied_ids: Array) -> void:
	_level_ids.clear()
	for level_index in range(maxi(0, level_count)):
		var candidate := ""
		if level_index < supplied_ids.size() and typeof(supplied_ids[level_index]) == TYPE_STRING:
			candidate = String(supplied_ids[level_index]).strip_edges()
		if candidate.is_empty() and level_index < LevelCatalogScript.count():
			candidate = String(LevelCatalogScript.level_at(level_index).get("id", "")).strip_edges()
		if candidate.is_empty() or candidate in _level_ids:
			candidate = "level_%d" % level_index
			while candidate in _level_ids:
				candidate += "_"
		_level_ids.append(candidate)


func _ensure_level_count(level_count: int) -> void:
	if _level_ids.size() == level_count:
		return
	var previous_ids := _level_ids.duplicate()
	_configure_level_ids(level_count, previous_ids)
	_normalise_id_sets()
	if current_level_id not in _level_ids:
		current_level_id = _level_ids[0] if not _level_ids.is_empty() else ""
	_refresh_legacy_view()


func _reset_defaults() -> void:
	current_level_id = _level_ids[0] if not _level_ids.is_empty() else ""
	unlocked_level_ids.clear()
	if not current_level_id.is_empty():
		unlocked_level_ids.append(current_level_id)
	completed_level_ids.clear()
	best_moves_by_id.clear()
	clean_solve_level_ids.clear()
	settings = DEFAULT_SETTINGS.duplicate(true)
	_refresh_legacy_view()


func _load_known_id_list(value: Variant, destination: Array[String]) -> void:
	if typeof(value) != TYPE_ARRAY:
		return
	for item: Variant in value:
		if typeof(item) != TYPE_STRING:
			continue
		var level_id := String(item)
		if index_for_id(level_id) >= 0:
			_append_unique(destination, level_id)


func _normalise_id_sets() -> void:
	# The first campaign level is always available, including after a new
	# tutorial is inserted ahead of an existing save.
	if not _level_ids.is_empty():
		_append_unique(unlocked_level_ids, _level_ids[0])
	unlocked_level_ids = _ordered_known_subset(unlocked_level_ids)
	completed_level_ids = _ordered_known_subset(completed_level_ids)
	clean_solve_level_ids = _ordered_known_subset(clean_solve_level_ids)

	for level_id: String in best_moves_by_id.keys():
		if level_id not in _level_ids:
			best_moves_by_id.erase(level_id)


func _ordered_known_subset(source: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for level_id in _level_ids:
		if level_id in source:
			result.append(level_id)
	return result


func _refresh_legacy_view() -> void:
	current_level = maxi(0, index_for_id(current_level_id))
	unlocked_count = unlocked_level_ids.size()
	best_moves.clear()
	for level_index in range(_level_ids.size()):
		var level_id := _level_ids[level_index]
		if best_moves_by_id.has(level_id):
			best_moves[str(level_index)] = int(best_moves_by_id[level_id])


func _append_unique(destination: Array[String], value: String) -> void:
	if value not in destination:
		destination.append(value)


func _numeric_int(value: Variant, fallback: int) -> int:
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		return int(value)
	return fallback
