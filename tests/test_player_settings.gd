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
	assert_eq(empty.attack_areas, null)
	assert_true(empty.attack_areas_or(true), "the data default")
	s.attack_areas = false
	s.ui_scale = 1.35
	s.minimap_rotate = false
	s.minimap_square = true
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.ui_scale, 1.35)
	assert_eq(back.minimap_rotate, false)
	assert_eq(back.minimap_square, true)
	assert_false(back.attack_areas_or(true), "the player's choice wins")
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


func test_minimap_radius_defaults_to_the_data_until_set() -> void:
	var steps: Array[float] = [40.0, 70.0, 110.0, 160.0]
	var s := PlayerSettings.new()
	assert_eq(s.minimap_radius_or(70.0, steps), 70.0, "the data radius")
	assert_eq(s.minimap_radius_or(65.0, steps), 65.0, "a data radius off the steps stays as it is")
	s.minimap_radius = 110.0
	assert_eq(s.minimap_radius_or(70.0, steps), 110.0, "the player's choice wins")
	s.minimap_radius = 100.0
	assert_eq(s.minimap_radius_or(70.0, steps), 110.0, "snapped to the nearest step")
	s.minimap_radius = null
	assert_eq(s.minimap_radius_or(70.0, steps), 70.0, "Defaults: back to the data value")


func test_minimap_zoom_steps() -> void:
	var steps: Array[float] = [40.0, 70.0, 110.0, 160.0]
	var s := PlayerSettings.new()
	assert_true(s.step_minimap_zoom(true, 70.0, steps))
	assert_eq(s.minimap_radius, 40.0, "in: closer")
	assert_false(s.step_minimap_zoom(true, 70.0, steps), "already the closest")
	assert_eq(s.minimap_radius, 40.0)
	s.minimap_radius = null
	assert_true(s.step_minimap_zoom(false, 70.0, steps))
	assert_eq(s.minimap_radius, 110.0, "out: farther")
	s.step_minimap_zoom(false, 70.0, steps)
	assert_false(s.step_minimap_zoom(false, 70.0, steps), "already the farthest")
	assert_eq(s.minimap_radius, 160.0)


func test_minimap_radius_save_load() -> void:
	var s := PlayerSettings.new()
	s.minimap_radius = 110.0
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).minimap_radius, 110.0)
	s.minimap_radius = null
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).minimap_radius, null, "unset stays unset")
	var cfg := ConfigFile.new()
	cfg.set_value("minimap", "radius", "far")
	cfg.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).minimap_radius, null, "a wrong type is ignored")
	cfg.set_value("minimap", "radius", -5.0)
	cfg.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).minimap_radius, null, "not positive: ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_ui_off_100_percent_snaps_2d_vertices() -> void:
	assert_false(PlayerSettings.snaps_2d_vertices(1.0), "100%: drawn as before")
	for f: float in [0.75, 1.25, 1.5]:
		assert_true(PlayerSettings.snaps_2d_vertices(f), "glyphs land on whole pixels at %s" % f)


func test_untracked_quests_round_trip() -> void:
	var s := PlayerSettings.new()
	s.untracked_quests = PackedStringArray(["husk_cull", "ore_for_the_forge"])
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.untracked_quests, PackedStringArray(["husk_cull", "ore_for_the_forge"]))
	var cfg := ConfigFile.new()
	cfg.set_value("quests", "untracked", ["husk_cull", 4])
	cfg.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).untracked_quests, PackedStringArray(["husk_cull"]),
			"non-strings ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_volumes_round_trip() -> void:
	var s := PlayerSettings.new()
	assert_almost(s.volume_or("music", 0.6), 0.6)
	s.volumes["music"] = 0.25
	s.mute_unfocused = true
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_almost(back.volume_or("music", 0.6), 0.25)
	assert_almost(back.volume_or("menus", 0.7), 0.7, 0.0001, "never moved: the default")
	assert_eq(back.mute_unfocused, true)
	var cfg := ConfigFile.new()
	cfg.set_value("sound", "music", 7)
	cfg.set_value("sound", "menus", "loud")
	cfg.save(PATH)
	back = PlayerSettings.load_from(PATH)
	assert_almost(back.volume_or("music", 0.6), 1.0)
	assert_almost(back.volume_or("menus", 0.7), 0.7, 0.0001, "a wrong type is ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
