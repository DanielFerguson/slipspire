extends Control

enum GameState { READY, SLIDING, WON }
enum AppScreen { HOME, LEVELS, SETTINGS, PLAYING }

const BoardModelScript := preload("res://scripts/board_model.gd")
const LevelCatalogScript := preload("res://scripts/level_catalog.gd")
const ProgressStoreScript := preload("res://scripts/progress_store.gd")
const MENU_PANEL_TEXTURE := preload("res://assets/art/ui/menu-panel-v1.png")
const BUTTON_NORMAL_TEXTURE := preload("res://assets/art/ui/button-normal-v1.png")
const BUTTON_HOVER_TEXTURE := preload("res://assets/art/ui/button-hover-v1.png")
const BUTTON_PRESSED_TEXTURE := preload("res://assets/art/ui/button-pressed-v1.png")
const BUTTON_DISABLED_TEXTURE := preload("res://assets/art/ui/button-disabled-v1.png")
const BUTTON_FOCUS_TEXTURE := preload("res://assets/art/ui/button-focus-v1.png")
const PROGRESS_TRACK_TEXTURE := preload("res://assets/art/ui/progress-track-v1.png")
const PROGRESS_FILL_TEXTURE := preload("res://assets/art/ui/progress-fill-v1.png")
const SENSITIVITY_VALUES := ["high", "standard", "low"]

@onready var board_view: IceBoardView = %BoardView
@onready var main_column: VBoxContainer = %MainColumn
@onready var swipe_input: SwipeInput = %SwipeInput
@onready var feedback: Node = %Feedback
@onready var level_label: Label = %LevelLabel
@onready var moves_label: Label = %MovesLabel
@onready var course_name_label: Label = %CourseNameLabel
@onready var gameplay_eyebrow: Label = %Title
@onready var hint_label: Label = %HintLabel
@onready var control_hint: Label = %ControlHint
@onready var undo_button: Button = %UndoButton
@onready var reset_button: Button = %ResetButton
@onready var hint_button: Button = %HintButton
@onready var menu_button: Button = %MenuButton
@onready var dpad_panel: Control = %DPadPanel
@onready var swipe_preview: Label = %SwipePreview

@onready var win_overlay: Control = %WinOverlay
@onready var win_panel: PanelContainer = %WinPanel
@onready var win_title: Label = %WinTitle
@onready var medal_label: Label = %MedalLabel
@onready var win_summary: Label = %WinSummary
@onready var best_label: Label = %BestLabel
@onready var replay_button: Button = %ReplayButton
@onready var win_levels_button: Button = %WinLevelsButton
@onready var next_button: Button = %NextButton

@onready var home_overlay: Control = %HomeOverlay
@onready var home_progress_label: Label = %HomeProgressLabel
@onready var home_progress_bar: ProgressBar = %HomeProgressBar
@onready var continue_button: Button = %ContinueButton
@onready var levels_button: Button = %LevelsButton
@onready var settings_button: Button = %SettingsButton

@onready var level_select_overlay: Control = %LevelSelectOverlay
@onready var level_grid: GridContainer = %LevelGrid
@onready var level_progress_label: Label = %LevelProgressLabel
@onready var levels_back_button: Button = %LevelsBackButton
@onready var course_browser_title: Label = %CourseBrowserTitle
@onready var course_browser_rule: Label = %CourseBrowserRule
@onready var foundation_banner: TextureRect = %FoundationBanner
@onready var course_legend: Label = %CourseLegend

@onready var settings_overlay: Control = %SettingsOverlay
@onready var sound_toggle: CheckButton = %SoundToggle
@onready var haptics_toggle: CheckButton = %HapticsToggle
@onready var reduced_motion_toggle: CheckButton = %ReducedMotionToggle
@onready var control_pad_toggle: CheckButton = %ControlPadToggle
@onready var whiteout_toggle: CheckButton = %WhiteoutToggle
@onready var sensitivity_option: OptionButton = %SensitivityOption
@onready var settings_back_button: Button = %SettingsBackButton

@onready var tutorial_coach: Control = %TutorialCoach
@onready var tutorial_arrow: Label = %TutorialArrow

var board: IceBoardModel = BoardModelScript.new()
var progress: ProgressStore = ProgressStoreScript.new()
var current_pack_id := LevelCatalogScript.DEFAULT_PACK_ID
var current_level_index := 0
var current_level: Dictionary = {}
var state := GameState.READY
var app_screen := AppScreen.HOME

var _attempt_used_undo := false
var _attempt_used_reset := false
var _blocked_attempts := 0
var _tutorial_tween: Tween
var _browsing_pack_id := ""


func _ready() -> void:
	_apply_styles()
	var all_ids := Array(LevelCatalogScript.all_ids_across_packs())
	progress.load_progress(all_ids.size(), all_ids)
	progress.configure_pack_boundaries(LevelCatalogScript.ids_by_pack())
	_setup_settings_controls()
	_wire_signals()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_apply_settings()

	var foundation_ids := Array(LevelCatalogScript.all_ids(current_pack_id))
	var resume_id := progress.resume_id_for_pack(foundation_ids)
	var resume_index := LevelCatalogScript.index_of_id(resume_id, current_pack_id)
	_load_level(0 if resume_index < 0 else resume_index)
	_show_home(false)


func _wire_signals() -> void:
	swipe_input.swiped.connect(_on_swiped)
	swipe_input.swipe_preview_changed.connect(_on_swipe_preview_changed)
	swipe_input.swipe_preview_cleared.connect(_hide_swipe_preview)
	board_view.animation_finished.connect(_on_board_animation_finished)

	menu_button.pressed.connect(_show_home)
	undo_button.pressed.connect(_on_undo_pressed)
	reset_button.pressed.connect(_on_reset_pressed)
	hint_button.pressed.connect(_on_hint_pressed)
	%DPadLeft.pressed.connect(_on_direction_button.bind(Vector2i.LEFT))
	%DPadUp.pressed.connect(_on_direction_button.bind(Vector2i.UP))
	%DPadDown.pressed.connect(_on_direction_button.bind(Vector2i.DOWN))
	%DPadRight.pressed.connect(_on_direction_button.bind(Vector2i.RIGHT))

	replay_button.pressed.connect(_on_replay_pressed)
	win_levels_button.pressed.connect(_show_level_select)
	next_button.pressed.connect(_on_next_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	levels_button.pressed.connect(_show_level_select)
	settings_button.pressed.connect(_show_settings)
	levels_back_button.pressed.connect(_on_levels_back_pressed)
	settings_back_button.pressed.connect(_show_home)

	sound_toggle.toggled.connect(_on_sound_toggled)
	haptics_toggle.toggled.connect(_on_haptics_toggled)
	reduced_motion_toggle.toggled.connect(_on_reduced_motion_toggled)
	control_pad_toggle.toggled.connect(_on_control_pad_toggled)
	whiteout_toggle.toggled.connect(_on_whiteout_toggled)
	sensitivity_option.item_selected.connect(_on_sensitivity_selected)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()


func _handle_back_request() -> void:
	# Avoid interrupting a committed slide between its logical and visual state.
	if state == GameState.SLIDING:
		return
	if win_overlay.visible:
		_show_level_select()
		return
	match app_screen:
		AppScreen.LEVELS:
			_on_levels_back_pressed()
		AppScreen.SETTINGS, AppScreen.PLAYING:
			_show_home()
		AppScreen.HOME:
			get_tree().quit()


func _on_swiped(direction: Vector2i) -> void:
	if app_screen != AppScreen.PLAYING or state != GameState.READY:
		return

	_hide_swipe_preview()
	var result := board.try_move(direction)
	state = GameState.SLIDING
	_refresh_hud()
	if bool(result["moved"]):
		_hide_tutorial()
		hint_label.text = _initial_hint_text()
		feedback.slide((result["path"] as Array).size())
		board_view.animate_result(result)
	else:
		_blocked_attempts += 1
		feedback.blocked()
		if _blocked_attempts >= 3:
			hint_label.text = String(current_level["hint"])
		else:
			hint_label.text = "No room to slide that way. Try another angle."
		board_view.animate_bump(direction)


func _on_direction_button(direction: Vector2i) -> void:
	_on_swiped(direction)


func _on_board_animation_finished() -> void:
	if board.failed:
		var reason := board.failure_reason
		board.reset()
		state = GameState.READY
		board_view.set_board(board)
		hint_label.text = (
			"The cracked ice gave way. The course has restarted."
			if reason == "fragile_break"
			else "That current loops back on itself. The course has restarted."
		)
		feedback.blocked()
		_refresh_hud()
		return
	if board.complete:
		state = GameState.WON
		_show_completion()
	else:
		state = GameState.READY
	_refresh_hud()


func _on_undo_pressed() -> void:
	if state != GameState.READY or not board.can_undo():
		return
	var result := board.undo_move()
	_attempt_used_undo = true
	state = GameState.SLIDING
	hint_label.text = "Last move rewound."
	feedback.undo()
	_refresh_hud()
	board_view.animate_result(result)


func _on_reset_pressed() -> void:
	if state == GameState.SLIDING:
		return
	board.reset()
	_attempt_used_reset = true
	_blocked_attempts = 0
	state = GameState.READY
	win_overlay.hide()
	hint_label.text = _initial_hint_text()
	board_view.set_board(board)
	_show_tutorial_if_needed()
	_refresh_hud()


func _on_hint_pressed() -> void:
	hint_label.text = String(current_level["hint"])
	feedback.selection()


func _on_replay_pressed() -> void:
	feedback.selection()
	_load_level(current_level_index)
	_set_app_screen(AppScreen.PLAYING)
	_show_tutorial_if_needed()


func _on_next_pressed() -> void:
	feedback.selection()
	var next_index := current_level_index + 1
	if next_index >= LevelCatalogScript.count(current_pack_id):
		_show_level_select()
		return
	_load_level(next_index)
	_set_app_screen(AppScreen.PLAYING)
	_show_tutorial_if_needed()


func _on_continue_pressed() -> void:
	feedback.selection()
	current_pack_id = LevelCatalogScript.DEFAULT_PACK_ID
	var pack_ids := Array(LevelCatalogScript.all_ids(current_pack_id))
	var resume_id := progress.resume_id_for_pack(pack_ids)
	var resume_index := LevelCatalogScript.index_of_id(resume_id, current_pack_id)
	_load_level(0 if resume_index < 0 else resume_index)
	_set_app_screen(AppScreen.PLAYING)
	_show_tutorial_if_needed()


func _load_level(index: int) -> void:
	current_level_index = clampi(index, 0, LevelCatalogScript.count(current_pack_id) - 1)
	current_level = LevelCatalogScript.level_at(current_level_index, current_pack_id)
	if not board.load_level(current_level):
		push_error("Could not load level: %s" % "; ".join(board.validation_errors))
		return

	var pack_ids := Array(LevelCatalogScript.all_ids(current_pack_id))
	var resume_id := progress.resume_id_for_pack(pack_ids)
	var resume_index := LevelCatalogScript.index_of_id(resume_id, current_pack_id)
	if resume_index < 0 or current_level_index >= resume_index:
		progress.set_current_level_id(String(current_level["id"]))
	_attempt_used_undo = false
	_attempt_used_reset = false
	_blocked_attempts = 0
	state = GameState.READY
	win_overlay.hide()
	hint_label.text = _initial_hint_text()
	var whiteout_active := (
		bool(current_level.get("whiteout", false))
		and progress.is_completed_id(String(current_level["id"]))
		and bool(progress.get_setting("whiteout_challenge", false))
	)
	board_view.set_whiteout_enabled(whiteout_active)
	board_view.set_board(board)
	_refresh_hud()


func _refresh_hud() -> void:
	var pack_count := LevelCatalogScript.count(current_pack_id)
	var pack_name := LevelCatalogScript.pack_name(current_pack_id).to_upper()
	level_label.text = "%s  •  %d / %d" % [pack_name, current_level_index + 1, pack_count]
	gameplay_eyebrow.text = "%s  •  COURSE %d OF %d" % [pack_name, current_level_index + 1, pack_count]
	moves_label.text = "%d / %d\nMOVES" % [board.move_count, int(current_level.get("par_moves", 0))]
	course_name_label.text = String(current_level.get("name", ""))
	undo_button.disabled = state != GameState.READY or not board.can_undo()
	reset_button.disabled = state == GameState.SLIDING
	hint_button.disabled = state == GameState.SLIDING
	menu_button.disabled = state == GameState.SLIDING
	_sync_input()


func _show_completion() -> void:
	var level_id := String(current_level["id"])
	var previous_best := progress.best_for_id(level_id)
	var clean_solve := not _attempt_used_undo and not _attempt_used_reset
	progress.record_completion_by_id(level_id, board.move_count, clean_solve)
	var is_final_level := current_level_index == LevelCatalogScript.count(current_pack_id) - 1
	var par_moves := int(current_level["par_moves"])
	var best_moves := progress.best_for_id(level_id)
	var new_best := previous_best == 0 or board.move_count < previous_best

	win_title.text = "Spire Complete!" if is_final_level else "Course Cleared!"
	medal_label.text = _medal_text(current_level_index, current_pack_id)
	win_summary.text = "%s completed in %d move%s." % [
		String(current_level["name"]),
		board.move_count,
		"" if board.move_count == 1 else "s",
	]
	var clean_text := "Clean this run" if clean_solve else (
		"Clean medal earned" if progress.has_clean_solve_id(level_id) else "Clean medal available"
	)
	best_label.text = "%sBest: %d  •  Target: %d  •  %s" % [
		"New best!  •  " if new_best else "",
		best_moves,
		par_moves,
		clean_text,
	]
	next_button.text = "Chapter Map" if is_final_level else "Next Course"
	win_overlay.show()
	feedback.completed()
	next_button.grab_focus()
	_refresh_home_progress()


func _show_home(play_feedback := true) -> void:
	if play_feedback:
		feedback.selection()
	win_overlay.hide()
	_hide_tutorial()
	_refresh_home_progress()
	_set_app_screen(AppScreen.HOME)
	continue_button.grab_focus()


func _show_level_select() -> void:
	feedback.selection()
	win_overlay.hide()
	_hide_tutorial()
	_browsing_pack_id = ""
	_rebuild_level_grid()
	_set_app_screen(AppScreen.LEVELS)
	levels_back_button.grab_focus()


func _show_settings() -> void:
	feedback.selection()
	win_overlay.hide()
	_hide_tutorial()
	_sync_settings_controls()
	_set_app_screen(AppScreen.SETTINGS)
	settings_back_button.grab_focus()


func _set_app_screen(next_screen: AppScreen) -> void:
	app_screen = next_screen
	main_column.visible = app_screen == AppScreen.PLAYING
	home_overlay.visible = app_screen == AppScreen.HOME
	level_select_overlay.visible = app_screen == AppScreen.LEVELS
	settings_overlay.visible = app_screen == AppScreen.SETTINGS
	if app_screen != AppScreen.PLAYING:
		_hide_swipe_preview()
	_sync_input()


func _sync_input() -> void:
	swipe_input.gestures_enabled = app_screen == AppScreen.PLAYING and state == GameState.READY


func _refresh_home_progress() -> void:
	var foundation_ids := Array(LevelCatalogScript.all_ids(LevelCatalogScript.DEFAULT_PACK_ID))
	var cleared := progress.completed_count_for_pack(foundation_ids)
	var foundation_count := LevelCatalogScript.count(LevelCatalogScript.DEFAULT_PACK_ID)
	var summary := "%d / %d COURSES CLEARED" % [cleared, foundation_count]
	home_progress_label.text = summary
	home_progress_bar.max_value = foundation_count
	home_progress_bar.value = cleared
	var resume_id := progress.resume_id_for_pack(foundation_ids)
	var resume_index := LevelCatalogScript.index_of_id(resume_id, LevelCatalogScript.DEFAULT_PACK_ID)
	var resume_number := 1 if resume_index < 0 else resume_index + 1
	continue_button.text = "Start Sliding" if cleared == 0 else "Continue • Course %d" % resume_number


func _rebuild_level_grid() -> void:
	for child in level_grid.get_children():
		level_grid.remove_child(child)
		child.queue_free()

	var safe_area: MarginContainer = level_select_overlay.get_node("LevelSafeArea")
	var usable_width := get_viewport().get_visible_rect().size.x
	usable_width -= float(safe_area.get_theme_constant("margin_left"))
	usable_width -= float(safe_area.get_theme_constant("margin_right"))
	level_grid.columns = course_grid_columns_for_width(usable_width)
	if _browsing_pack_id.is_empty():
		_rebuild_chapter_grid()
	else:
		_rebuild_course_grid(_browsing_pack_id)


func _rebuild_chapter_grid() -> void:
	course_browser_title.text = "Chapters"
	course_browser_rule.text = "Foundation is the published campaign. Advanced chapters are optional developer previews."
	foundation_banner.show()
	course_legend.hide()
	var total := 0
	var cleared := 0
	for pack_id in LevelCatalogScript.all_pack_ids():
		var ids := Array(LevelCatalogScript.all_ids(pack_id))
		total += ids.size()
		cleared += progress.completed_count_for_pack(ids)
	level_progress_label.text = "%d / %d CLEARED" % [cleared, total]
	for pack_id in LevelCatalogScript.all_pack_ids():
		var ids := Array(LevelCatalogScript.all_ids(pack_id))
		var completed := progress.completed_count_for_pack(ids)
		var status := LevelCatalogScript.pack_status(pack_id)
		var button := Button.new()
		button.custom_minimum_size = Vector2(278, 170)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_to_group("swipe_exclusion")
		button.add_theme_font_size_override("font_size", 18)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.tooltip_text = LevelCatalogScript.pack_description(pack_id)
		button.text = "%s\n%s\n%d / %d CLEARED" % [
			LevelCatalogScript.pack_name(pack_id),
			"PUBLISHED" if status == "published" else "DEVELOPER PREVIEW",
			completed,
			ids.size(),
		]
		button.pressed.connect(_on_chapter_selected.bind(String(pack_id)))
		level_grid.add_child(button)
		if status == "published":
			_style_course_card(button, Color("143c48"), Color("35e3ad"), Color("effbff"))
		elif completed == ids.size():
			_style_course_card(button, Color("123c3c"), Color("35e3ad"), Color("effbff"))
		else:
			_style_course_card(button, Color("171f46"), Color("aaa8ff"), Color("effbff"))


func _rebuild_course_grid(pack_id: String) -> void:
	var ids := Array(LevelCatalogScript.all_ids(pack_id))
	var cleared := progress.completed_count_for_pack(ids)
	var status := LevelCatalogScript.pack_status(pack_id)
	course_browser_title.text = LevelCatalogScript.pack_name(pack_id)
	course_browser_rule.text = (
		"Clear courses to unlock the next route. Preview courses still require human playtesting."
		if status == "preview"
		else "Clear courses to unlock the next route. Replay for target and clean medals."
	)
	level_progress_label.text = "%d / %d CLEARED" % [cleared, ids.size()]
	foundation_banner.visible = pack_id == LevelCatalogScript.DEFAULT_PACK_ID
	course_legend.show()
	for index in range(LevelCatalogScript.count(pack_id)):
		var level := LevelCatalogScript.level_at(index, pack_id)
		var level_id := String(level["id"])
		var unlocked := progress.is_unlocked_id(level_id)
		var completed := progress.is_completed_id(level_id)
		var best := progress.best_for_id(level_id)
		var button := Button.new()
		button.custom_minimum_size = Vector2(280, 152)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_to_group("swipe_exclusion")
		button.add_theme_font_size_override("font_size", 18)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = not unlocked
		button.tooltip_text = String(level["name"])
		if not unlocked:
			button.text = "COURSE %02d\nLocked\nClear the previous route" % (index + 1)
		else:
			var score_text := "Target %d  •  Not cleared" % int(level["par_moves"])
			if completed:
				score_text = "Best %d  •  Target %d" % [best, int(level["par_moves"])]
			button.text = "COURSE %02d\n%s\n%s  %s" % [
				index + 1,
				String(level["name"]),
				score_text,
				_medal_text(index, pack_id),
			]
			button.pressed.connect(_on_level_selected.bind(index, pack_id))
		level_grid.add_child(button)
		if not unlocked:
			_style_course_card(button, Color("0b202b"), Color("244451"), Color(0.58, 0.69, 0.73, 0.66))
		elif level_id == progress.current_level_id:
			_style_course_card(button, Color("173b49"), Color("aaa8ff"), Color("effbff"))
		elif completed:
			_style_course_card(button, Color("123c3c"), Color("35e3ad"), Color("effbff"))
		else:
			_style_course_card(button, Color("102f3e"), Color("36718a"), Color("effbff"))


func _on_chapter_selected(pack_id: String) -> void:
	if not LevelCatalogScript.has_pack(pack_id):
		return
	feedback.selection()
	_browsing_pack_id = pack_id
	_rebuild_level_grid()
	levels_back_button.grab_focus()


func _on_levels_back_pressed() -> void:
	if not _browsing_pack_id.is_empty():
		feedback.selection()
		_browsing_pack_id = ""
		_rebuild_level_grid()
		levels_back_button.grab_focus()
		return
	_show_home()


static func course_grid_columns_for_width(usable_width: float) -> int:
	# Two 280-unit cards plus grid/panel gutters require 626 logical units.
	# Compact displays and horizontal safe-area insets fall back to one column.
	return 2 if usable_width >= 626.0 else 1


func _on_viewport_size_changed() -> void:
	if level_select_overlay.visible:
		_rebuild_level_grid()


func _on_level_selected(index: int, pack_id := "") -> void:
	var selected_pack_id := _browsing_pack_id if pack_id.is_empty() else pack_id
	if selected_pack_id.is_empty():
		selected_pack_id = LevelCatalogScript.DEFAULT_PACK_ID
	if not LevelCatalogScript.has_pack(selected_pack_id):
		return
	var level_id := LevelCatalogScript.id_at(index, selected_pack_id)
	if not progress.is_unlocked_id(level_id):
		return
	feedback.selection()
	current_pack_id = selected_pack_id
	_load_level(index)
	_set_app_screen(AppScreen.PLAYING)
	_show_tutorial_if_needed()


func _medal_text(index: int, pack_id := "") -> String:
	var selected_pack_id := current_pack_id if pack_id.is_empty() else pack_id
	var level_id := LevelCatalogScript.id_at(index, selected_pack_id)
	var clear_earned := progress.is_completed_id(level_id)
	var best := progress.best_for_id(level_id)
	var par_moves := int(LevelCatalogScript.level_at(index, selected_pack_id)["par_moves"])
	var target_earned := clear_earned and best > 0 and best <= par_moves
	var clean_earned := clear_earned and progress.has_clean_solve_id(level_id)
	return "%s  %s  %s" % [
		"★" if clear_earned else "☆",
		"★" if target_earned else "☆",
		"★" if clean_earned else "☆",
	]


func _initial_hint_text() -> String:
	if current_level_index <= 2:
		return String(current_level.get("hint", ""))
	return "Study the stopping points. Tap Hint if you need a nudge."


func _show_tutorial_if_needed() -> void:
	var first_id := LevelCatalogScript.id_at(0, LevelCatalogScript.DEFAULT_PACK_ID)
	if (
		app_screen != AppScreen.PLAYING
		or current_pack_id != LevelCatalogScript.DEFAULT_PACK_ID
		or String(current_level.get("id", "")) != first_id
		or progress.is_completed_id(first_id)
		or board.move_count > 0
	):
		_hide_tutorial()
		return

	tutorial_coach.show()
	if is_instance_valid(_tutorial_tween):
		_tutorial_tween.kill()
	tutorial_arrow.modulate.a = 1.0
	if board_view.reduced_motion:
		_tutorial_tween = null
		return
	_tutorial_tween = create_tween().set_loops()
	_tutorial_tween.tween_property(tutorial_arrow, "modulate:a", 0.3, 0.55)
	_tutorial_tween.tween_property(tutorial_arrow, "modulate:a", 1.0, 0.55)


func _hide_tutorial() -> void:
	tutorial_coach.hide()
	if is_instance_valid(_tutorial_tween):
		_tutorial_tween.kill()
	_tutorial_tween = null


func _on_swipe_preview_changed(direction: Vector2i, strength: float) -> void:
	if app_screen != AppScreen.PLAYING or state != GameState.READY:
		return
	board_view.preview_direction(direction, strength)
	# The board now previews the actual path and stopping point; the former
	# full-screen arrow remains hidden so it cannot obscure a compact course.
	swipe_preview.hide()


func _hide_swipe_preview() -> void:
	swipe_preview.hide()
	board_view.clear_preview()


func _setup_settings_controls() -> void:
	sensitivity_option.clear()
	sensitivity_option.add_item("High — shorter swipes")
	sensitivity_option.add_item("Standard")
	sensitivity_option.add_item("Low — deliberate swipes")
	_sync_settings_controls()


func _sync_settings_controls() -> void:
	sound_toggle.button_pressed = bool(progress.get_setting("sound_enabled", true))
	haptics_toggle.button_pressed = bool(progress.get_setting("haptics_enabled", true))
	reduced_motion_toggle.button_pressed = bool(progress.get_setting("reduced_motion", false))
	control_pad_toggle.button_pressed = bool(progress.get_setting("control_pad_enabled", false))
	whiteout_toggle.button_pressed = bool(progress.get_setting("whiteout_challenge", false))
	var sensitivity := String(progress.get_setting("swipe_sensitivity", "standard"))
	var option_index := SENSITIVITY_VALUES.find(sensitivity)
	sensitivity_option.select(1 if option_index < 0 else option_index)


func _apply_settings() -> void:
	feedback.sound_enabled = bool(progress.get_setting("sound_enabled", true))
	feedback.haptics_enabled = bool(progress.get_setting("haptics_enabled", true))
	board_view.reduced_motion = bool(progress.get_setting("reduced_motion", false))
	dpad_panel.visible = bool(progress.get_setting("control_pad_enabled", false))
	var sensitivity := String(progress.get_setting("swipe_sensitivity", "standard"))
	match sensitivity:
		"high":
			swipe_input.minimum_swipe_distance = 34.0
			swipe_input.viewport_swipe_fraction = 0.035
		"low":
			swipe_input.minimum_swipe_distance = 58.0
			swipe_input.viewport_swipe_fraction = 0.055
		_:
			swipe_input.minimum_swipe_distance = 44.0
			swipe_input.viewport_swipe_fraction = 0.045

	if dpad_panel.visible:
		control_hint.text = "SWIPE OR TAP A DIRECTION"
	elif OS.has_feature("mobile"):
		control_hint.text = "SWIPE TO SLIDE"
	else:
		control_hint.text = "SWIPE TO SLIDE  •  ARROWS / WASD"


func _on_sound_toggled(enabled: bool) -> void:
	progress.set_setting("sound_enabled", enabled)
	feedback.sound_enabled = enabled
	if enabled:
		feedback.selection()


func _on_haptics_toggled(enabled: bool) -> void:
	progress.set_setting("haptics_enabled", enabled)
	feedback.haptics_enabled = enabled


func _on_reduced_motion_toggled(enabled: bool) -> void:
	progress.set_setting("reduced_motion", enabled)
	board_view.reduced_motion = enabled
	if tutorial_coach.visible:
		_show_tutorial_if_needed()


func _on_control_pad_toggled(enabled: bool) -> void:
	progress.set_setting("control_pad_enabled", enabled)
	dpad_panel.visible = enabled
	_apply_settings()


func _on_whiteout_toggled(enabled: bool) -> void:
	progress.set_setting("whiteout_challenge", enabled)
	if enabled:
		feedback.selection()


func _on_sensitivity_selected(index: int) -> void:
	if index < 0 or index >= SENSITIVITY_VALUES.size():
		return
	progress.set_setting("swipe_sensitivity", SENSITIVITY_VALUES[index])
	_apply_settings()


func _apply_styles() -> void:
	%BoardFrame.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.11, 0.16, 0.82), Color("28566a"), 28, 1, true))
	%HintRow.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.10, 0.15, 0.92), Color("28566a"), 24, 1, true, 16.0, 14.0))
	%LevelPill.add_theme_stylebox_override("panel", _panel_style(Color("12384a"), Color("2c6881"), 16, 1))
	%MovesPill.add_theme_stylebox_override("panel", _panel_style(Color("102f3f"), Color("54b8d0"), 18, 2, true))
	win_panel.add_theme_stylebox_override("panel", _menu_panel_style(Color(0.85, 1.0, 0.94, 0.98)))
	%HomePanel.add_theme_stylebox_override("panel", _menu_panel_style(Color(0.88, 0.98, 1.0, 0.96), 52.0, 48.0))
	%LevelPanel.add_theme_stylebox_override("panel", _menu_panel_style(Color(0.80, 0.92, 1.0, 0.96), 32.0, 44.0))
	%SettingsPanel.add_theme_stylebox_override("panel", _menu_panel_style(Color(0.86, 0.98, 1.0, 0.98)))
	%TutorialPanel.add_theme_stylebox_override("panel", _menu_panel_style(Color(0.82, 1.0, 1.0, 0.98)))
	home_progress_bar.add_theme_stylebox_override("background", _progress_style(PROGRESS_TRACK_TEXTURE))
	home_progress_bar.add_theme_stylebox_override("fill", _progress_style(PROGRESS_FILL_TEXTURE))

	for button: Button in [undo_button, reset_button, replay_button, win_levels_button, levels_button, %DPadLeft, %DPadUp, %DPadDown, %DPadRight]:
		_style_button(button, Color("153847"), Color("1d4b5c"), Color("0d2935"))
	for button: Button in [menu_button, settings_button, levels_back_button, settings_back_button]:
		_style_button(button, Color(0.06, 0.18, 0.24, 0.72), Color(0.10, 0.28, 0.35, 0.92), Color(0.04, 0.13, 0.18, 0.92))
	_style_accent_button(hint_button)
	_style_button(continue_button, Color("35e3ad"), Color("55edbe"), Color("24b88d"), Color("052b28"))
	_style_button(next_button, Color("35e3ad"), Color("55edbe"), Color("24b88d"), Color("052b28"))
	for button: Button in [sound_toggle, haptics_toggle, reduced_motion_toggle, control_pad_toggle, whiteout_toggle, sensitivity_option]:
		_style_button(button, Color("102f3e"), Color("194657"), Color("0b2632"))


func _style_accent_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _button_texture_style(BUTTON_NORMAL_TEXTURE, Color(0.78, 1.0, 0.94, 1.0)))
	button.add_theme_stylebox_override("hover", _button_texture_style(BUTTON_HOVER_TEXTURE, Color(0.86, 1.0, 0.96, 1.0)))
	button.add_theme_stylebox_override("pressed", _button_texture_style(BUTTON_PRESSED_TEXTURE, Color(0.72, 0.96, 0.90, 1.0)))
	button.add_theme_stylebox_override("disabled", _button_texture_style(BUTTON_DISABLED_TEXTURE, Color(0.78, 0.88, 0.90, 0.82)))
	button.add_theme_stylebox_override("focus", _button_focus_style())
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, Color("dffbff"))
	button.add_theme_color_override("font_disabled_color", Color(0.74, 0.86, 0.90, 0.72))


func _style_course_card(button: Button, background: Color, border: Color, font_color: Color) -> void:
	var card_tint := _skin_tint(background.lerp(border, 0.28))
	button.add_theme_stylebox_override("normal", _button_texture_style(BUTTON_NORMAL_TEXTURE, card_tint, 28.0, 22.0))
	button.add_theme_stylebox_override("hover", _button_texture_style(BUTTON_HOVER_TEXTURE, card_tint.lightened(0.08), 28.0, 22.0))
	button.add_theme_stylebox_override("pressed", _button_texture_style(BUTTON_PRESSED_TEXTURE, card_tint.darkened(0.08), 28.0, 22.0))
	button.add_theme_stylebox_override("disabled", _button_texture_style(BUTTON_DISABLED_TEXTURE, card_tint, 28.0, 22.0))
	button.add_theme_stylebox_override("focus", _button_focus_style())
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, font_color)
	button.add_theme_color_override("font_disabled_color", font_color)


func _style_button(
	button: Button,
	normal_color: Color,
	hover_color: Color,
	pressed_color: Color,
	font_color: Color = Color("edfaff")
) -> void:
	button.add_theme_stylebox_override("normal", _button_texture_style(BUTTON_NORMAL_TEXTURE, _skin_tint(normal_color)))
	button.add_theme_stylebox_override("hover", _button_texture_style(BUTTON_HOVER_TEXTURE, _skin_tint(hover_color)))
	button.add_theme_stylebox_override("pressed", _button_texture_style(BUTTON_PRESSED_TEXTURE, _skin_tint(pressed_color)))
	button.add_theme_stylebox_override("disabled", _button_texture_style(BUTTON_DISABLED_TEXTURE, Color(0.80, 0.87, 0.90, 0.82)))
	button.add_theme_stylebox_override("focus", _button_focus_style())
	var readable_font_color := font_color if font_color.get_luminance() >= 0.45 else Color("edfaff")
	button.add_theme_color_override("font_color", readable_font_color)
	button.add_theme_color_override("font_hover_color", readable_font_color)
	button.add_theme_color_override("font_pressed_color", readable_font_color)
	button.add_theme_color_override("font_focus_color", readable_font_color)
	button.add_theme_color_override("font_disabled_color", Color(0.74, 0.86, 0.90, 0.72))


func _menu_panel_style(
	modulate: Color,
	content_horizontal := 24.0,
	content_vertical := 18.0
) -> StyleBoxTexture:
	return _texture_style(
		MENU_PANEL_TEXTURE,
		68.0,
		68.0,
		content_horizontal,
		content_vertical,
		modulate
	)


func _button_texture_style(
	texture: Texture2D,
	modulate := Color.WHITE,
	content_horizontal := 18.0,
	content_vertical := 12.0
) -> StyleBoxTexture:
	return _texture_style(texture, 26.0, 26.0, content_horizontal, content_vertical, modulate)


func _button_focus_style() -> StyleBoxTexture:
	return _texture_style(BUTTON_FOCUS_TEXTURE, 26.0, 26.0, 0.0, 0.0)


func _progress_style(texture: Texture2D) -> StyleBoxTexture:
	return _texture_style(texture, 24.0, 10.0, 0.0, 0.0)


func _texture_style(
	texture: Texture2D,
	horizontal_slice: float,
	vertical_slice: float,
	content_horizontal: float,
	content_vertical: float,
	modulate := Color.WHITE
) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.set_texture_margin(SIDE_LEFT, horizontal_slice)
	style.set_texture_margin(SIDE_RIGHT, horizontal_slice)
	style.set_texture_margin(SIDE_TOP, vertical_slice)
	style.set_texture_margin(SIDE_BOTTOM, vertical_slice)
	style.content_margin_left = content_horizontal
	style.content_margin_right = content_horizontal
	style.content_margin_top = content_vertical
	style.content_margin_bottom = content_vertical
	style.modulate_color = modulate
	return style


func _skin_tint(source: Color) -> Color:
	var peak := maxf(source.r, maxf(source.g, source.b))
	if peak <= 0.001:
		return Color.WHITE
	return Color(
		0.78 + 0.22 * source.r / peak,
		0.78 + 0.22 * source.g / peak,
		0.78 + 0.22 * source.b / peak,
		clampf(source.a + 0.12, 0.72, 1.0)
	)


func _panel_style(
	color: Color,
	border: Color,
	radius: int,
	border_width: int,
	shadow := false,
	content_horizontal := 18.0,
	content_vertical := 12.0
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = content_horizontal
	style.content_margin_right = content_horizontal
	style.content_margin_top = content_vertical
	style.content_margin_bottom = content_vertical
	if shadow:
		style.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
		style.shadow_size = 14
		style.shadow_offset = Vector2(0.0, 7.0)
	style.anti_aliasing = true
	return style
