extends SceneTree

const MainScene := preload("res://scenes/main.tscn")
const TEST_PROGRESS_PATH := "user://__slipspire_main_flow_test.json"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_progress()
	var main := MainScene.instantiate()
	main.progress.save_path = TEST_PROGRESS_PATH
	root.add_child(main)
	await process_frame
	# UI-flow checks run faster and deterministically without queuing real audio
	# playbacks in the headless mixer.
	main._on_sound_toggled(false)
	main._on_haptics_toggled(false)

	_check(main.get_node("%HomeOverlay").visible, "a fresh launch opens the home screen")
	_check(not main.get_node("%LevelSelectOverlay").visible, "the campaign map starts hidden")
	_check(not main.get_node("%MainColumn").visible, "full-screen destinations hide the gameplay chrome")
	_check(main.get_node("SafeArea").get_theme_constant("margin_top") >= 34, "comfortable safe-area padding is applied")
	var home_atmosphere: TextureRect = main.get_node("%HomeAtmosphere")
	var home_mascot: TextureRect = main.get_node("%HomeMascot")
	var gameplay_atmosphere: TextureRect = main.get_node("%GameplayAtmosphere")
	var win_mascot: TextureRect = main.get_node("%WinMascot")
	var board_well: TextureRect = main.get_node("%BoardWell")
	var tutorial_mascot: TextureRect = main.get_node("%TutorialMascot")
	var settings_mascot: TextureRect = main.get_node("%SettingsMascot")
	var foundation_banner: TextureRect = main.get_node("%FoundationBanner")
	var menu_button: Button = main.get_node("%MenuButton")
	var undo_button: Button = main.get_node("%UndoButton")
	var hint_button: Button = main.get_node("%HintButton")
	var reset_button: Button = main.get_node("%ResetButton")
	var levels_back_button: Button = main.get_node("%LevelsBackButton")
	_check(home_atmosphere.texture != null and home_mascot.texture != null, "generated Home art loads from project assets")
	_check(
		gameplay_atmosphere.texture != null and win_mascot.texture != null,
		"generated gameplay and completion art loads from project assets"
	)
	_check(
		home_atmosphere.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and home_mascot.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"decorative Home art never intercepts input"
	)
	_check(
		gameplay_atmosphere.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and win_mascot.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"decorative gameplay and completion art never intercepts input"
	)
	_check(gameplay_atmosphere.modulate.a <= 0.70, "gameplay atmosphere stays subordinate to live UI")
	_check(board_well.texture != null, "the generated board-well art loads from project assets")
	_check(board_well.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the generated board well never intercepts input")
	_check(
		tutorial_mascot.texture != null
		and settings_mascot.texture != null
		and foundation_banner.texture != null,
		"generated destination and coaching art loads from project assets"
	)
	_check(
		tutorial_mascot.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and settings_mascot.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and foundation_banner.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"generated destination and coaching art never intercepts input"
	)
	_check(
		String(ProjectSettings.get_setting("application/boot_splash/image")) == "res://assets/art/launch/launch-screen-v1.png",
		"the generated portrait launch artwork is configured as the boot splash"
	)
	_check(
		menu_button.icon != null
		and undo_button.icon != null
		and hint_button.icon != null
		and reset_button.icon != null
		and levels_back_button.icon != null,
		"primary controls load the scalable project icon family"
	)
	var production_icons: Array[Texture2D] = [
		menu_button.icon,
		undo_button.icon,
		hint_button.icon,
		reset_button.icon,
		(main.get_node("%DPadLeft") as Button).icon,
		(main.get_node("%DPadUp") as Button).icon,
		(main.get_node("%DPadDown") as Button).icon,
		(main.get_node("%DPadRight") as Button).icon,
		levels_back_button.icon,
	]
	var production_icons_valid := true
	for icon: Texture2D in production_icons:
		if not icon.resource_path.begins_with("res://assets/art/icons/") or not icon.resource_path.ends_with(".png"):
			production_icons_valid = false
	_check(production_icons_valid, "every live control uses the generated raster icon family")
	_check(
		undo_button.expand_icon
		and hint_button.expand_icon
		and reset_button.expand_icon
		and levels_back_button.expand_icon,
		"generated action icons respect their phone-scale width caps"
	)
	_check(
		(main.get_node("%DPadLeft") as Button).icon != null
		and (main.get_node("%DPadUp") as Button).icon != null
		and (main.get_node("%DPadDown") as Button).icon != null
		and (main.get_node("%DPadRight") as Button).icon != null,
		"direction controls load matching scalable arrow icons"
	)
	_check(home_atmosphere.is_visible_in_tree() and home_mascot.is_visible_in_tree(), "generated Home art is visible on Home")
	_check(not win_mascot.is_visible_in_tree(), "completion mascot stays hidden before a course is cleared")
	_check(
		(main.get_node("%HomeSafeArea") as Control).get_global_rect().encloses((main.get_node("%HomePanel") as Control).get_global_rect()),
		"the illustrated Home panel remains inside its safe area"
	)
	var home_progress: ProgressBar = main.get_node("%HomeProgressBar")
	_check(home_progress.max_value == 12.0 and home_progress.value == 0.0, "the Home progress bar starts at the campaign baseline")
	var home_panel_skin := (main.get_node("%HomePanel") as PanelContainer).get_theme_stylebox("panel") as StyleBoxTexture
	_check(
		home_panel_skin != null
		and home_panel_skin.texture.resource_path == "res://assets/art/ui/menu-panel-v1.png",
		"the Home menu uses the generated nine-slice panel skin"
	)
	_check(
		home_panel_skin.get_content_margin(SIDE_LEFT) >= 48.0
		and home_panel_skin.get_content_margin(SIDE_RIGHT) >= 48.0
		and home_panel_skin.get_content_margin(SIDE_TOP) >= 44.0
		and home_panel_skin.get_content_margin(SIDE_BOTTOM) >= 44.0,
		"the Home menu content stays inside the substantial generated frame"
	)
	var home_panel_rect := (main.get_node("%HomePanel") as Control).get_global_rect()
	var continue_rect := (main.get_node("%ContinueButton") as Control).get_global_rect()
	_check(
		continue_rect.position.x - home_panel_rect.position.x >= 48.0
		and home_panel_rect.end.x - continue_rect.end.x >= 48.0,
		"Home actions retain balanced padding from both panel edges"
	)
	var progress_track := home_progress.get_theme_stylebox("background") as StyleBoxTexture
	var progress_fill := home_progress.get_theme_stylebox("fill") as StyleBoxTexture
	_check(
		progress_track != null
		and progress_fill != null
		and progress_track.texture.resource_path == "res://assets/art/ui/progress-track-v1.png"
		and progress_fill.texture.resource_path == "res://assets/art/ui/progress-fill-v1.png",
		"the campaign progress indicator uses generated track and fill skins"
	)
	var continue_button: Button = main.get_node("%ContinueButton")
	var normal_skin := continue_button.get_theme_stylebox("normal") as StyleBoxTexture
	var hover_skin := continue_button.get_theme_stylebox("hover") as StyleBoxTexture
	var pressed_skin := continue_button.get_theme_stylebox("pressed") as StyleBoxTexture
	var disabled_skin := continue_button.get_theme_stylebox("disabled") as StyleBoxTexture
	var focus_skin := continue_button.get_theme_stylebox("focus") as StyleBoxTexture
	_check(
		normal_skin != null
		and hover_skin != null
		and pressed_skin != null
		and disabled_skin != null
		and focus_skin != null
		and normal_skin.texture.resource_path == "res://assets/art/ui/button-normal-v1.png"
		and hover_skin.texture.resource_path == "res://assets/art/ui/button-hover-v1.png"
		and pressed_skin.texture.resource_path == "res://assets/art/ui/button-pressed-v1.png"
		and disabled_skin.texture.resource_path == "res://assets/art/ui/button-disabled-v1.png"
		and focus_skin.texture.resource_path == "res://assets/art/ui/button-focus-v1.png",
		"buttons expose generated normal, hover, pressed, disabled, and focus states"
	)
	_check(
		bool(ProjectSettings.get_setting("application/config/use_custom_user_dir"))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name")) == "Godot/app_userdata/Ice Gym Game",
		"the rebrand retains the prototype user-data directory for v1 migration"
	)
	var app_icon_path := String(ProjectSettings.get_setting("application/config/icon"))
	_check(app_icon_path == "res://icon.svg", "the current generated mascot icon SVG is configured")
	_check(load(app_icon_path) != null, "the configured mascot app icon loads as a project resource")

	main._show_level_select()
	await process_frame
	_check(not home_atmosphere.is_visible_in_tree() and not home_mascot.is_visible_in_tree(), "Home art stays out of the campaign map")
	_check(foundation_banner.is_visible_in_tree(), "the Foundation banner is visible on the campaign map")
	var grid: GridContainer = main.get_node("%LevelGrid")
	_check(grid.get_child_count() == 7, "the chapter map renders Foundation and six developer previews")
	_check(
		(grid.get_child(0) as Button).get_theme_stylebox("normal") is StyleBoxTexture,
		"generated nine-slice skins also cover dynamic chapter and course cards"
	)
	var level_panel_skin := (main.get_node("%LevelPanel") as PanelContainer).get_theme_stylebox("panel") as StyleBoxTexture
	_check(
		level_panel_skin.get_content_margin(SIDE_LEFT) >= 30.0
		and level_panel_skin.get_content_margin(SIDE_RIGHT) >= 30.0
		and level_panel_skin.get_content_margin(SIDE_TOP) >= 40.0
		and level_panel_skin.get_content_margin(SIDE_BOTTOM) >= 40.0,
		"chapter content clears the generated destination frame"
	)
	_check(
		levels_back_button.custom_minimum_size.x >= 140.0
		and levels_back_button.expand_icon,
		"the Chapters Back control reserves comfortable space for its icon and label"
	)
	var first_chapter_skin := (grid.get_child(0) as Button).get_theme_stylebox("normal") as StyleBoxTexture
	_check(
		first_chapter_skin.get_content_margin(SIDE_LEFT) >= 26.0
		and first_chapter_skin.get_content_margin(SIDE_TOP) >= 20.0,
		"chapter-card copy stays inside the generated card bevel"
	)
	_check((grid.get_child(0) as Button).text.contains("PUBLISHED"), "Foundation is visibly distinguished from preview work")
	_check((grid.get_child(1) as Button).text.contains("DEVELOPER PREVIEW"), "advanced chapters are clearly labelled as developer previews")
	_check(main.course_grid_columns_for_width(664.0) == 2, "the standard portrait width uses two course columns")
	_check(main.course_grid_columns_for_width(600.0) == 1, "compact safe-area width falls back to one course column")
	main._on_chapter_selected("powder")
	await process_frame
	grid = main.get_node("%LevelGrid")
	_check(grid.get_child_count() == 6, "the Powder developer preview exposes its six-course learning arc")
	_check(not (grid.get_child(0) as Button).disabled and (grid.get_child(1) as Button).disabled, "preview packs begin with an independent first-course unlock")
	main._on_levels_back_pressed()
	main._on_chapter_selected("foundation")
	await process_frame
	grid = main.get_node("%LevelGrid")
	_check(grid.get_child_count() == 12, "the Foundation chapter renders all twelve courses")
	_check(not (grid.get_child(0) as Button).disabled, "the first course is unlocked")
	_check((grid.get_child(1) as Button).disabled, "later courses begin locked")
	_check((grid.get_child(0) as Button).text.contains("Target 1"), "course cards expose useful target metadata")

	main._on_level_selected(0)
	await process_frame
	_check(not home_atmosphere.is_visible_in_tree() and not home_mascot.is_visible_in_tree(), "Home art stays out of gameplay")
	_check(gameplay_atmosphere.is_visible_in_tree(), "generated atmosphere remains visible behind gameplay")
	_check(main.get_node("%MainColumn").visible, "entering a course restores the gameplay chrome")
	var board_frame: Control = main.get_node("%BoardFrame")
	_check(absf(board_frame.size.x - board_frame.size.y) <= 1.0 and board_frame.size.x >= 600.0, "the responsive board frame is large and square")
	var gameplay_footer: PanelContainer = main.get_node("%HintRow")
	var action_bar: HBoxContainer = main.get_node("%ActionBar")
	var gameplay_control_hint: Label = main.get_node("%ControlHint")
	_check(
		gameplay_footer.get_global_rect().encloses(action_bar.get_global_rect())
		and gameplay_footer.get_global_rect().encloses(gameplay_control_hint.get_global_rect()),
		"the gameplay hint, actions, and control caption share one contained footer tray"
	)
	_check(
		absf(undo_button.size.x - hint_button.size.x) <= 1.0
		and absf(hint_button.size.x - reset_button.size.x) <= 1.0
		and undo_button.custom_minimum_size.y == 70.0,
		"gameplay actions use equal compact targets"
	)
	_check(
		undo_button.focus_neighbor_right == NodePath("../HintButton")
		and hint_button.focus_neighbor_left == NodePath("../UndoButton")
		and hint_button.focus_neighbor_right == NodePath("../ResetButton")
		and reset_button.focus_neighbor_left == NodePath("../HintButton"),
		"keyboard focus traverses gameplay actions in visible order"
	)
	_check(
		gameplay_control_hint.text == "SWIPE TO SLIDE  •  ARROWS / WASD",
		"the desktop control caption stays concise"
	)
	main._on_reduced_motion_toggled(true)
	_check(main.get_node("%TutorialCoach").visible, "the first course shows swipe coaching")
	_check(tutorial_mascot.is_visible_in_tree(), "swipe coaching includes the generated tutorial mascot")
	_check(
		(main.get_node("%TutorialSafeArea") as Control).get_global_rect().encloses((main.get_node("%TutorialPanel") as Control).get_global_rect()),
		"swipe coaching remains inside its safe area"
	)
	main._on_swiped(Vector2i.RIGHT)
	await process_frame
	_check(main.get_node("%WinOverlay").visible, "reaching the first goal opens completion")
	_check(win_mascot.is_visible_in_tree(), "completion reveals the generated victory mascot")
	_check((main.get_node("%MedalLabel") as Label).text == "★  ★  ★", "a target clean solve earns three medals")
	_check(home_progress.value == 1.0, "course completion updates the Home progress bar")
	_check(
		(main.get_node("%WinSafeArea") as Control).get_global_rect().encloses((main.get_node("%WinPanel") as Control).get_global_rect()),
		"completion content remains inside its safe area"
	)

	main._show_level_select()
	await process_frame
	main._on_chapter_selected("foundation")
	await process_frame
	grid = main.get_node("%LevelGrid")
	_check(not (grid.get_child(1) as Button).disabled, "completion unlocks the next stable-ID course")
	main._on_level_selected(0)
	main._on_swiped(Vector2i.RIGHT)
	await process_frame
	_check(main.progress.current_level_id == "goal_glide", "replaying a cleared course does not move Continue backward")
	main.progress.record_completion_by_id("goal_glide", 3, true)
	_check(main._medal_text(1) == "★  ☆  ★", "clear, target, and clean medals remain independent categories")
	main.progress.record_completion_by_id("first_drift", 3, true)
	main.progress.record_completion_by_id("brake_line", 4, true)
	_check(main.progress.current_level_id == "cold_corners", "test setup advances Continue to course five")
	main._on_level_selected(0)
	main._on_swiped(Vector2i.RIGHT)
	await process_frame
	_check(main.progress.current_level_id == "cold_corners", "a course-one replay cannot regress a later Continue target")

	main._on_control_pad_toggled(true)
	_check(
		main.get_node("%DPadPanel").visible
		and gameplay_footer.get_global_rect().encloses((main.get_node("%DPadPanel") as Control).get_global_rect())
		and gameplay_control_hint.text == "SWIPE OR TAP A DIRECTION",
		"directional controls can be enabled inside the same footer tray"
	)
	main._on_sensitivity_selected(0)
	_check(is_equal_approx((main.get_node("SwipeInput") as SwipeInput).minimum_swipe_distance, 34.0), "high swipe sensitivity applies immediately")

	_check(main.get_node("%WinOverlay").visible, "replay completion remains visible before Back handling")
	main._handle_back_request()
	_check(main.get_node("%LevelSelectOverlay").visible, "system Back returns completion to the campaign map")
	main._show_settings()
	_check(settings_mascot.is_visible_in_tree(), "Settings includes the generated calm mascot")
	main._handle_back_request()
	_check(main.get_node("%HomeOverlay").visible, "system Back returns Settings to Home")
	main._show_level_select()
	main._handle_back_request()
	_check(main.get_node("%HomeOverlay").visible, "system Back returns the chapter map to Home")
	main._on_level_selected(0)
	main._handle_back_request()
	_check(main.get_node("%HomeOverlay").visible, "system Back returns gameplay to Home")

	for preview_id in [
		"powder_soft_landing",
		"powder_twin_footprints",
		"powder_brake_or_drift",
		"powder_return_track",
		"powder_snowfield",
	]:
		main.progress.record_completion_by_id(preview_id, 8, true)
	main.progress.set_setting("whiteout_challenge", true)
	main._on_level_selected(5, "powder")
	_check(main.current_pack_id == "powder", "selecting a preview course enters its own chapter context")
	_check(not main.get_node("%BoardView").whiteout_enabled, "an eligible exam remains fully visible before its first clear")
	main.progress.record_completion_by_id("powder_deep_powder", 8, true)
	main._load_level(5)
	_check(main.get_node("%BoardView").whiteout_enabled, "Whiteout activates only when an eligible preview exam has already been cleared")
	_check((main.get_node("%WhiteoutToggle") as CheckButton).text.contains("Whiteout"), "Settings explains the optional post-clear Whiteout challenge")

	main.queue_free()
	await process_frame
	_remove_progress()

	if _failures > 0:
		printerr("FAILED: %d of %d main-flow checks failed." % [_failures, _checks])
		quit(1)
		return
	print("PASS: %d main-flow checks passed." % _checks)
	quit(0)


func _remove_progress() -> void:
	for path in [TEST_PROGRESS_PATH, TEST_PROGRESS_PATH + ".bak", TEST_PROGRESS_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: %s" % description)
