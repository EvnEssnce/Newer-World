extends TestCase
## GraphicsQuality.resolve / unsupported (the lighting look and quality
## presets) and PlayerSettings' graphics preset, with configs built by hand.

const PATH := "user://test_graphics_settings.cfg"
const FORWARD := GraphicsQuality.RENDERER_FORWARD
const COMPAT := GraphicsQuality.RENDERER_COMPATIBILITY
const MOBILE := GraphicsQuality.RENDERER_MOBILE


func _look() -> Dictionary:
	return {"tonemap": "agx", "exposure": 1.1, "fog_enabled": true, "fog_begin": 90.0,
			"fog_end": 420.0, "ssao_radius": 1.2, "glow_intensity": 0.6}


func _high() -> Dictionary:
	return {"ssao": true, "glow": true, "msaa": 2, "screen_aa": "smaa",
			"shadow_distance": 150.0, "shadow_splits": 4, "shadow_size": 4096, "shadow_softness": 3}


func test_look_then_preset_then_fallback() -> void:
	var v := GraphicsQuality.resolve(_look(), _high(), FORWARD)
	assert_eq(v["tonemap"], "agx", "from [look]")
	assert_almost(v["exposure"], 1.1, 0.0001)
	assert_true(v["ssao"], "from the preset")
	assert_eq(v["msaa"], 2)
	assert_eq(v["screen_aa"], "smaa")
	assert_eq(v["shadow_softness"], 3)
	assert_almost(v["glow_bloom"], 0.0, 0.0001, "missing everywhere: the neutral fallback")
	var override := _high()
	override["fog_end"] = 200.0
	assert_almost(GraphicsQuality.resolve(_look(), override, FORWARD)["fog_end"], 200.0, 0.0001,
			"a preset may override a [look] key")


func test_missing_keys_never_turn_effects_on() -> void:
	var v := GraphicsQuality.resolve({}, {}, FORWARD)
	assert_false(v["ssao"])
	assert_false(v["glow"])
	assert_false(v["fog_enabled"])
	assert_eq(v["msaa"], 0)
	assert_eq(v["screen_aa"], "none")
	assert_false(v["grass"])
	assert_eq(v.size(), GraphicsQuality.FALLBACK.size(), "every key present")


func test_grass_switch_and_density_per_preset() -> void:
	var low := GraphicsQuality.resolve({}, {"grass": false, "grass_density": 0.0}, FORWARD)
	assert_false(low["grass"])
	var medium := GraphicsQuality.resolve({}, {"grass": true, "grass_density": 0.6}, COMPAT)
	assert_true(medium["grass"])
	assert_almost(medium["grass_density"], 0.6, 0.0001)
	assert_almost(GraphicsQuality.resolve({}, {"grass_density": -2}, FORWARD)["grass_density"], 0.0, 0.0001)
	assert_almost(GraphicsQuality.resolve({}, {"grass_density": 99.0}, FORWARD)["grass_density"], 4.0, 0.0001)


func test_wrong_types_and_unknown_names_fall_back() -> void:
	var v := GraphicsQuality.resolve({"tonemap": "sepia", "exposure": "bright", "fog_color": 3},
			{"screen_aa": "taa", "ssao": "yes", "unknown_key": 1}, FORWARD)
	assert_eq(v["tonemap"], "filmic")
	assert_almost(v["exposure"], 1.0, 0.0001)
	assert_eq(v["fog_color"], GraphicsQuality.FALLBACK["fog_color"])
	assert_eq(v["screen_aa"], "none")
	assert_false(v["ssao"])
	assert_false(v.has("unknown_key"))


func test_clamping() -> void:
	var v := GraphicsQuality.resolve({"fog_begin": 300.0, "fog_end": 100.0, "fog_density": 3.0,
			"exposure": -1.0}, {"msaa": 3, "shadow_splits": 3, "shadow_size": 5000,
			"shadow_softness": 9, "ssao_quality": -2}, FORWARD)
	assert_almost(v["fog_end"], 301.0, 0.0001, "the end stays past the start")
	assert_almost(v["fog_density"], 1.0, 0.0001)
	assert_true(v["exposure"] > 0.0)
	assert_eq(v["msaa"], 2, "rounded down to 0/2/4/8")
	assert_eq(v["shadow_splits"], 2, "rounded down to 1/2/4")
	assert_eq(v["shadow_size"], 4096, "a power of two")
	assert_eq(v["shadow_softness"], 5)
	assert_eq(v["ssao_quality"], 0)
	assert_eq(GraphicsQuality.resolve({}, {"shadow_size": 100, "msaa": 16}, FORWARD)["shadow_size"], 1024)
	assert_eq(GraphicsQuality.resolve({}, {"shadow_size": 100000, "msaa": 16}, FORWARD)["msaa"], 8)
	assert_eq(GraphicsQuality.resolve({}, {"shadow_size": 100000}, FORWARD)["shadow_size"], 8192)


func test_renderer_limits() -> void:
	var asked := GraphicsQuality.resolve(_look(), _high(), FORWARD)
	assert_eq(GraphicsQuality.unsupported(asked, FORWARD).size(), 0, "Forward+ draws everything")
	assert_eq(Array(GraphicsQuality.unsupported(asked, COMPAT)), ["ssao", "smaa"])
	assert_eq(Array(GraphicsQuality.unsupported(asked, MOBILE)), ["ssao"])
	assert_eq(GraphicsQuality.unsupported(asked, "dummy").size(), 0, "headless: nothing drawn")
	var compat := GraphicsQuality.resolve(_look(), _high(), COMPAT)
	assert_false(compat["ssao"])
	assert_eq(compat["screen_aa"], "none", "no screen-space AA on Compatibility")
	assert_true(compat["glow"], "glow works on Compatibility")
	assert_eq(compat["msaa"], 2)
	var mobile := GraphicsQuality.resolve(_look(), _high(), MOBILE)
	assert_false(mobile["ssao"])
	assert_eq(mobile["screen_aa"], "smaa")
	var low := {"screen_aa": "fxaa"}
	assert_eq(Array(GraphicsQuality.unsupported(GraphicsQuality.resolve({}, low, FORWARD), COMPAT)), ["fxaa"])
	assert_eq(GraphicsQuality.resolve({}, {}, COMPAT)["screen_aa"], "none")


func test_valid_preset() -> void:
	assert_eq(GraphicsQuality.valid_preset("low", "high"), "low")
	assert_eq(GraphicsQuality.valid_preset(null, "high"), "high")
	assert_eq(GraphicsQuality.valid_preset("ultra", "high"), "high")
	assert_eq(GraphicsQuality.valid_preset(2, "nonsense"), "medium")


func test_default_preset_is_medium_and_a_saved_choice_wins() -> void:
	var s := PlayerSettings.new()
	assert_eq(GraphicsQuality.DEFAULT_PRESET, "medium", "G1b2: Medium when nothing is chosen")
	assert_eq(GraphicsQuality.preset_for(s, null), "medium", "no data default: Medium")
	assert_eq(GraphicsQuality.preset_for(s, "ultra"), "medium", "a wrong data default: Medium")
	assert_eq(GraphicsQuality.preset_for(s, "medium"), "medium")
	s.graphics_preset = "high"
	assert_eq(GraphicsQuality.preset_for(s, "medium"), "high", "a machine with a saved choice keeps it")
	s.graphics_preset = null
	assert_eq(GraphicsQuality.preset_for(s, "medium"), "medium", "Defaults (O) go back to the default")


func test_player_setting_defaults_saves_and_resets() -> void:
	var s := PlayerSettings.new()
	assert_eq(s.graphics_preset_or("high"), "high", "the data default")
	s.graphics_preset = "low"
	assert_eq(s.graphics_preset_or("high"), "low", "the player's choice wins")
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).graphics_preset, "low")
	s.graphics_preset = null
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).graphics_preset, null, "Defaults: not saved")
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", "ultra")
	cfg.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).graphics_preset, null, "an unknown preset is ignored")
	DirAccess.remove_absolute(PATH)


func _sdfgi() -> Dictionary:
	return {"enabled": true, "cascades": 6, "min_cell_size": 0.4, "y_scale": 50,
			"use_occlusion": true, "bounce_feedback": 0.8, "ray_count": 32,
			"frames_to_converge": 20, "frames_to_update_light": 8}


func test_sdfgi_only_on_a_preset_that_allows_it() -> void:
	var high := _high()
	high["sdfgi_allowed"] = true
	var v := GraphicsQuality.resolve(_look(), high, FORWARD, _sdfgi())
	assert_true(v["sdfgi"], "High allows it and [sdfgi] enabled")
	assert_eq(v["sdfgi_cascades"], 6, "[sdfgi] keys come in as sdfgi_<key>")
	assert_almost(v["sdfgi_min_cell_size"], 0.4, 0.0001)
	assert_eq(v["sdfgi_y_scale"], 50)
	assert_true(v["sdfgi_use_occlusion"])
	assert_eq(v["sdfgi_ray_count"], 32)
	assert_eq(v["sdfgi_frames_to_converge"], 20)
	assert_eq(v["sdfgi_frames_to_update_light"], 8)
	assert_false(GraphicsQuality.resolve(_look(), _high(), FORWARD, _sdfgi())["sdfgi"],
			"a preset without sdfgi_allowed (Low, Medium) never runs it")
	var sneaky := _sdfgi()
	sneaky["allowed"] = true
	assert_false(GraphicsQuality.resolve(_look(), _high(), FORWARD, sneaky)["sdfgi"],
			"only a preset can allow it")
	assert_false(GraphicsQuality.resolve({}, {}, FORWARD)["sdfgi"], "off with nothing said")
	var off := _sdfgi()
	off["enabled"] = false
	assert_false(GraphicsQuality.resolve(_look(), high, FORWARD, off)["sdfgi"], "the data default off")


func test_sdfgi_player_choice_wins_over_the_data() -> void:
	var high := _high()
	high["sdfgi_allowed"] = true
	var off := _sdfgi()
	off["enabled"] = false
	assert_true(GraphicsQuality.resolve(_look(), high, FORWARD, off, true)["sdfgi"], "switched on")
	assert_false(GraphicsQuality.resolve(_look(), high, FORWARD, _sdfgi(), false)["sdfgi"], "switched off")
	assert_true(GraphicsQuality.resolve(_look(), high, FORWARD, _sdfgi(), null)["sdfgi"], "null = data")
	assert_false(GraphicsQuality.resolve(_look(), _high(), FORWARD, off, true)["sdfgi"],
			"the player can't turn it on where the preset doesn't allow it")


func test_sdfgi_dropped_off_forward_plus() -> void:
	var high := _high()
	high["sdfgi_allowed"] = true
	var asked := GraphicsQuality.resolve(_look(), high, FORWARD, _sdfgi())
	assert_eq(GraphicsQuality.unsupported(asked, FORWARD).size(), 0)
	assert_eq(Array(GraphicsQuality.unsupported(asked, COMPAT)), ["ssao", "sdfgi", "smaa"])
	assert_eq(Array(GraphicsQuality.unsupported(asked, MOBILE)), ["ssao", "sdfgi"])
	assert_false(GraphicsQuality.resolve(_look(), high, COMPAT, _sdfgi())["sdfgi"])
	assert_false(GraphicsQuality.resolve(_look(), high, MOBILE, _sdfgi())["sdfgi"])
	var no_ssao := high.duplicate()
	no_ssao["ssao"] = false
	no_ssao["screen_aa"] = "none"
	assert_false(GraphicsQuality.resolve(_look(), no_ssao, MOBILE, _sdfgi())["sdfgi"],
			"dropped even when it's the only thing missing")


func test_sdfgi_clamping() -> void:
	var high := {"sdfgi_allowed": true}
	var v := GraphicsQuality.resolve({}, high, FORWARD, {"enabled": true, "cascades": 20,
			"min_cell_size": 0.0, "y_scale": 80, "bounce_feedback": 5.0, "energy": -1.0,
			"ray_count": 100, "frames_to_converge": 3, "frames_to_update_light": 3})
	assert_eq(v["sdfgi_cascades"], 8)
	assert_almost(v["sdfgi_min_cell_size"], 0.01, 0.0001)
	assert_eq(v["sdfgi_y_scale"], 75, "rounded down to 50/75/100")
	assert_almost(v["sdfgi_bounce_feedback"], 1.99, 0.0001)
	assert_almost(v["sdfgi_energy"], 0.0, 0.0001)
	assert_eq(v["sdfgi_ray_count"], 96)
	assert_eq(v["sdfgi_frames_to_converge"], 5, "the smallest when below it")
	assert_eq(v["sdfgi_frames_to_update_light"], 2)
	for key in ["sdfgi_ray_count", "sdfgi_frames_to_converge", "sdfgi_frames_to_update_light", "sdfgi_y_scale"]:
		var table: Dictionary = {"sdfgi_ray_count": GraphicsQuality.SDFGI_RAY_COUNTS,
				"sdfgi_frames_to_converge": GraphicsQuality.SDFGI_CONVERGE,
				"sdfgi_frames_to_update_light": GraphicsQuality.SDFGI_UPDATE_LIGHT,
				"sdfgi_y_scale": GraphicsQuality.SDFGI_Y_SCALES}[key]
		assert_true(table.has(v[key]), key + " has an engine value")
		assert_true(table.has(GraphicsQuality.FALLBACK[key]), key + "'s fallback has one")


func test_parse_switch() -> void:
	assert_eq(GraphicsQuality.parse_switch("on"), true)
	assert_eq(GraphicsQuality.parse_switch(" OFF "), false)
	assert_eq(GraphicsQuality.parse_switch("1"), true)
	assert_eq(GraphicsQuality.parse_switch("false"), false)
	assert_eq(GraphicsQuality.parse_switch(""), null)
	assert_eq(GraphicsQuality.parse_switch("maybe"), null)


func test_player_sdfgi_setting_saves_and_resets() -> void:
	var s := PlayerSettings.new()
	assert_eq(s.sdfgi, null)
	assert_false(s.sdfgi_or(false), "the data default")
	s.sdfgi = true
	assert_true(s.sdfgi_or(false))
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).sdfgi, true)
	s.sdfgi = false
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).sdfgi, false)
	s.sdfgi = null
	s.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).sdfgi, null, "Defaults: not saved")
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "sdfgi", "on")
	cfg.save(PATH)
	assert_eq(PlayerSettings.load_from(PATH).sdfgi, null, "a non-bool is ignored")
	DirAccess.remove_absolute(PATH)
