extends TestCase
## PlayerSettings (per-machine UI scale, minimap turning and shape), built by hand.

const PATH := "user://test_player_settings.cfg"


func test_defaults_until_set() -> void:
	var s := PlayerSettings.new()
	assert_eq(s.ui_scale_or(1.0, 0.75, 1.5, 0.05), 1.0)
	assert_true(s.minimap_rotate_or(true), "the data value")
	assert_false(s.minimap_rotate_or(false))
	s.ui_scale = 1.25
	s.minimap_rotate = false
	assert_eq(s.ui_scale_or(1.0, 0.75, 1.5, 0.05), 1.25)
	assert_false(s.minimap_rotate_or(true), "the player's choice wins")


func test_minimap_square_defaults_to_the_data_until_set() -> void:
	var s := PlayerSettings.new()
	assert_false(s.minimap_square_or(false), "the data value: round")
	assert_true(s.minimap_square_or(true))
	s.minimap_square = true
	assert_true(s.minimap_square_or(false), "the player's choice wins")
	s.minimap_square = null
	assert_false(s.minimap_square_or(false), "Defaults: back to the data value")


func test_snap_and_clamp() -> void:
	assert_almost(PlayerSettings.snap_scale(2.0, 0.75, 1.5, 0.05), 1.5, 0.0001)
	assert_almost(PlayerSettings.snap_scale(0.1, 0.75, 1.5, 0.05), 0.75, 0.0001)
	assert_almost(PlayerSettings.snap_scale(1.12, 0.75, 1.5, 0.05), 1.1, 0.0001)
	assert_almost(PlayerSettings.snap_scale(1.13, 0.75, 1.5, 0.05), 1.15, 0.0001)
	assert_almost(PlayerSettings.snap_scale(1.13, 0.75, 1.5, 0.0), 1.13, 0.0001, "no step: only clamped")
	assert_almost(PlayerSettings.snap_scale(1.0, 1.2, 1.1, 0.05), 1.2, 0.0001, "max under min")
	var s := PlayerSettings.new()
	s.ui_scale = 3.0
	assert_eq(s.ui_scale_or(1.0, 0.75, 1.5, 0.05), 1.5, "a saved value past new limits")


func test_save_load() -> void:
	var s := PlayerSettings.new()
	s.save(PATH)
	var empty := PlayerSettings.load_from(PATH)
	assert_eq(empty.ui_scale, null, "untouched settings stay unset")
	assert_eq(empty.minimap_rotate, null)
	assert_eq(empty.minimap_square, null)
	s.ui_scale = 1.35
	s.minimap_rotate = false
	s.minimap_square = true
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.ui_scale, 1.35)
	assert_eq(back.minimap_rotate, false)
	assert_eq(back.minimap_square, true)
	var missing := PlayerSettings.load_from("user://no_such_settings.cfg")
	assert_eq(missing.ui_scale, null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_wrong_types_ignored() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "scale", "big")
	cfg.set_value("minimap", "rotate", 3)
	cfg.set_value("minimap", "square", "yes")
	cfg.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.ui_scale, null)
	assert_eq(back.minimap_rotate, null)
	assert_eq(back.minimap_square, null)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
