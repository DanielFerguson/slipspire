extends SceneTree

const ProgressStoreScript := preload("res://scripts/progress_store.gd")

const TEST_PATH := "user://__ice_gym_progress_v2_test.json"
const ORIGINAL_IDS := ["first_drift", "cold_corners", "crystal_circuit"]
const EXPANDED_IDS := ["new_tutorial", "first_drift", "cold_corners", "crystal_circuit"]
const FOUNDATION_PREFIX_IDS := [
	"first_glide",
	"goal_glide",
	"first_drift",
	"brake_line",
	"cold_corners",
	"crosswind",
	"northbound",
	"crystal_circuit",
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_test_save()
	_test_id_progress_survives_insertion()
	_test_v1_migration()
	_test_v1_migration_after_campaign_insertion()
	_test_v1_migration_unlocks_contiguous_foundation_prefix()
	_test_v2_validation_and_unlocking()
	_test_replay_does_not_regress_continue_target()
	_test_swipe_sensitivity_setting()
	_test_pack_boundaries_and_whiteout_setting()
	_test_interrupted_write_recovers_from_backup()
	_remove_test_save()

	if _failures > 0:
		printerr("FAILED: %d of %d progress v2 checks failed." % [_failures, _checks])
		quit(1)
		return
	print("PASS: %d progress v2 checks passed." % _checks)
	quit(0)


func _test_id_progress_survives_insertion() -> void:
	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	store.record_completion_by_id("first_drift", 3, true)
	store.set_setting("sound_enabled", false)

	var expanded: ProgressStore = ProgressStoreScript.new()
	expanded.save_path = TEST_PATH
	expanded.load_progress(EXPANDED_IDS.size(), EXPANDED_IDS)
	_check(expanded.current_level_id == "cold_corners", "current level follows its ID after an insertion")
	_check(expanded.best_for_id("first_drift") == 3, "best score follows its ID after an insertion")
	_check(expanded.is_completed_id("first_drift"), "completion follows its ID after an insertion")
	_check(expanded.has_clean_solve_id("first_drift"), "clean solve follows its ID after an insertion")
	_check(expanded.is_unlocked_id("new_tutorial"), "a newly inserted first tutorial is unlocked")
	_check(not bool(expanded.get_setting("sound_enabled")), "settings survive a level insertion")


func _test_v1_migration() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1,
		"current_level": 1,
		"unlocked_count": 2,
		"best_moves": {"0": 4, "1": 7},
	}))
	file.close()

	var migrated: ProgressStore = ProgressStoreScript.new()
	migrated.save_path = TEST_PATH
	migrated.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	_check(migrated.current_level_id == "cold_corners", "v1 current index migrates to an ID")
	_check(migrated.best_for_id("first_drift") == 4, "v1 best score migrates to an ID")
	_check(migrated.is_completed_id("cold_corners"), "v1 scored level migrates to completed IDs")

	var migrated_file := FileAccess.open(TEST_PATH, FileAccess.READ)
	var payload: Variant = JSON.parse_string(migrated_file.get_as_text())
	_check(typeof(payload) == TYPE_DICTIONARY and int(payload.get("version", 0)) == 2, "v1 is immediately rewritten as v2")
	_check(payload.has("best_moves_by_id") and not payload.has("best_moves"), "migrated file persists only ID-keyed scores")


func _test_v1_migration_after_campaign_insertion() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1,
		"current_level": 1,
		"unlocked_count": 2,
		"best_moves": {"0": 3, "1": 5},
	}))
	file.close()

	var migrated: ProgressStore = ProgressStoreScript.new()
	migrated.save_path = TEST_PATH
	migrated.load_progress(EXPANDED_IDS.size(), EXPANDED_IDS)
	_check(migrated.current_level_id == "cold_corners", "expanded campaigns preserve the original v1 current level identity")
	_check(migrated.best_for_id("first_drift") == 3, "expanded campaigns preserve original v1 score identities")
	_check(migrated.is_unlocked_id("new_tutorial"), "a newly inserted first tutorial is also unlocked during migration")


func _test_v1_migration_unlocks_contiguous_foundation_prefix() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 1,
		"current_level": 1,
		"unlocked_count": 2,
		"best_moves": {"0": 3},
	}))
	file.close()

	var migrated: ProgressStore = ProgressStoreScript.new()
	migrated.save_path = TEST_PATH
	migrated.load_progress(FOUNDATION_PREFIX_IDS.size(), FOUNDATION_PREFIX_IDS)
	for level_id in FOUNDATION_PREFIX_IDS.slice(0, 5):
		_check(migrated.is_unlocked_id(level_id), "migration unlocks inserted prefix course %s" % level_id)
	_check(not migrated.is_unlocked_id("crosswind"), "migration stops after the furthest unlocked legacy course")


func _test_v2_validation_and_unlocking() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"version": 2,
		"current_level_id": "removed_level",
		"unlocked_level_ids": ["first_drift", "removed_level", 42],
		"completed_level_ids": ["removed_level"],
		"best_moves_by_id": {"first_drift": 5, "removed_level": 1},
		"clean_solve_level_ids": ["removed_level"],
		"settings": {"sound_enabled": "yes", "haptics_enabled": false},
	}))
	file.close()

	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	_check(store.current_level_id == "first_drift", "unknown current ID falls back safely")
	_check(store.best_for_id("removed_level") == 0, "removed level scores are ignored")
	_check(bool(store.get_setting("sound_enabled")), "invalid setting types use defaults")
	_check(not bool(store.get_setting("haptics_enabled")), "valid setting values load")

	store.record_completion_by_id("first_drift", 5)
	_check(store.is_unlocked_id("cold_corners"), "completion unlocks the next ordered ID")
	_check(store.current_level_id == "cold_corners", "completion advances current ID")
	store.record_completion_by_id("first_drift", 8)
	_check(store.best_for_id("first_drift") == 5, "slower replay does not replace an ID score")


func _test_swipe_sensitivity_setting() -> void:
	_remove_test_save()
	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	_check(store.set_setting("swipe_sensitivity", "high"), "valid swipe sensitivity saves")
	_check(String(store.get_setting("swipe_sensitivity")) == "high", "swipe sensitivity is available immediately")
	_check(not store.set_setting("swipe_sensitivity", "extreme"), "unknown swipe sensitivity is rejected")
	_check(not store.set_setting("sound_enabled", "yes"), "setting values must match their declared type")


func _test_pack_boundaries_and_whiteout_setting() -> void:
	_remove_test_save()
	var ids := ["a_one", "a_two", "b_one", "b_two"]
	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ids.size(), ids)
	_check(
		store.configure_pack_boundaries({"a": ["a_one", "a_two"], "b": ["b_one", "b_two"]}),
		"pack boundaries are persisted"
	)
	_check(store.is_unlocked_id("a_one") and store.is_unlocked_id("b_one"), "every pack opens at its first course")
	_check(not store.is_unlocked_id("a_two") and not store.is_unlocked_id("b_two"), "later pack courses remain locked")
	store.record_completion_by_id("a_one", 3)
	_check(store.is_unlocked_id("a_two") and not store.is_unlocked_id("b_two"), "completion advances only inside its pack")
	store.set_current_level_id("b_one")
	store.record_completion_by_id("b_one", 4)
	_check(store.is_unlocked_id("b_two"), "a second pack maintains an independent unlock chain")
	_check(store.resume_id_for_pack(["a_one", "a_two"]) == "a_two", "pack resume finds the next unfinished unlocked course")
	_check(store.completed_count_for_pack(["a_one", "a_two"]) == 1, "pack completion counts ignore other chapters")
	_check(store.set_setting("whiteout_challenge", true), "the optional Whiteout challenge setting persists")


func _test_replay_does_not_regress_continue_target() -> void:
	_remove_test_save()
	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	store.record_completion_by_id("first_drift", 3)
	store.record_completion_by_id("cold_corners", 5)
	_check(store.current_level_id == "crystal_circuit", "forward completions advance the continue target")
	store.record_completion_by_id("first_drift", 3, true)
	_check(store.current_level_id == "crystal_circuit", "replaying an earlier course does not regress the continue target")


func _test_interrupted_write_recovers_from_backup() -> void:
	_remove_test_save()
	var store: ProgressStore = ProgressStoreScript.new()
	store.save_path = TEST_PATH
	store.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	store.record_completion_by_id("first_drift", 3, true)
	store.set_setting("sound_enabled", false)
	_check(FileAccess.file_exists(TEST_PATH + ".bak"), "a successful replacement retains the previous save as a backup")
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "a successful save leaves no staging file")

	var corrupt := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	corrupt.store_string("{ interrupted")
	corrupt.close()

	var recovered: ProgressStore = ProgressStoreScript.new()
	recovered.save_path = TEST_PATH
	recovered.load_progress(ORIGINAL_IDS.size(), ORIGINAL_IDS)
	_check(recovered.best_for_id("first_drift") == 3, "a malformed canonical save recovers the last known-good score")
	_check(recovered.has_clean_solve_id("first_drift"), "backup recovery retains earned medals")
	var repaired := FileAccess.open(TEST_PATH, FileAccess.READ)
	var repaired_payload: Variant = JSON.parse_string(repaired.get_as_text())
	repaired.close()
	_check(typeof(repaired_payload) == TYPE_DICTIONARY and int(repaired_payload.get("version", 0)) == 2, "backup recovery repairs the canonical version 2 save")
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "backup recovery leaves no staging file")


func _remove_test_save() -> void:
	for path in [TEST_PATH, TEST_PATH + ".bak", TEST_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % description)
