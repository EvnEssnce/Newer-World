class_name GraphicsQuality
extends RefCounted
## The lighting look and quality preset (Low / Medium / High) a client draws
## with (data/graphics.cfg [look], [preset_<id>]; the player's choice in
## PlayerSettings.graphics_preset, the O panel). Drawing only: the server never
## calls `apply`. `resolve` (pure, unit tested: tests/test_graphics_quality.gd)
## turns the config into one dictionary of values for a renderer; `apply` puts
## them on the map's WorldEnvironment (tonemap, SSAO, glow, fog, sky colours),
## its sun (shadow distance, cascades), its Terrain (the ground's textures on
## or off, G1c), its grass (MapGrass: on or off and how dense, G1d), the
## models' textures and the trees' sway (ModelTextures, G1e), SDFGI
## (global illumination, G1g: only where the preset allows it (`sdfgi_allowed`,
## High) on Forward+; the [sdfgi] section, the player's O panel choice
## (PlayerSettings.sdfgi) or a run's `--sdfgi=on|off`) and the viewport (MSAA, screen-space AA,
## the shadow atlas). Nothing is cached: every apply reads Tuning, so the
## server's tuning arriving is just another apply.
##
## MapImage's orthographic picture uses its own camera Environment, so none of
## the post effects here reach it (only the sun's shadow settings do).

const PRESETS: Array[String] = ["low", "medium", "high"]
## The preset when data/graphics.cfg names none (G1b2, Evan 2026-12-15:
## Medium, safer on friends' unknown PCs; his own PC picks High in O).
const DEFAULT_PRESET := "medium"
const NAMES := {"low": "Low", "medium": "Medium", "high": "High"}
const RENDERER_FORWARD := "forward_plus"
const RENDERER_MOBILE := "mobile"
const RENDERER_COMPATIBILITY := "gl_compatibility"

const TONEMAPS := {
	"linear": Environment.TONE_MAPPER_LINEAR,
	"reinhard": Environment.TONE_MAPPER_REINHARDT,
	"filmic": Environment.TONE_MAPPER_FILMIC,
	"aces": Environment.TONE_MAPPER_ACES,
	"agx": Environment.TONE_MAPPER_AGX,
}
const SCREEN_AA := {
	"none": Viewport.SCREEN_SPACE_AA_DISABLED,
	"fxaa": Viewport.SCREEN_SPACE_AA_FXAA,
	"smaa": Viewport.SCREEN_SPACE_AA_SMAA,
}
const MSAA := {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}
## SDFGI's global settings (RenderingServer, not per Environment), by the
## numbers graphics.cfg [sdfgi] uses.
const SDFGI_RAY_COUNTS := {
	4: RenderingServer.ENV_SDFGI_RAY_COUNT_4, 8: RenderingServer.ENV_SDFGI_RAY_COUNT_8,
	16: RenderingServer.ENV_SDFGI_RAY_COUNT_16, 32: RenderingServer.ENV_SDFGI_RAY_COUNT_32,
	64: RenderingServer.ENV_SDFGI_RAY_COUNT_64, 96: RenderingServer.ENV_SDFGI_RAY_COUNT_96,
	128: RenderingServer.ENV_SDFGI_RAY_COUNT_128,
}
const SDFGI_CONVERGE := {
	5: RenderingServer.ENV_SDFGI_CONVERGE_IN_5_FRAMES, 10: RenderingServer.ENV_SDFGI_CONVERGE_IN_10_FRAMES,
	15: RenderingServer.ENV_SDFGI_CONVERGE_IN_15_FRAMES, 20: RenderingServer.ENV_SDFGI_CONVERGE_IN_20_FRAMES,
	25: RenderingServer.ENV_SDFGI_CONVERGE_IN_25_FRAMES, 30: RenderingServer.ENV_SDFGI_CONVERGE_IN_30_FRAMES,
}
const SDFGI_UPDATE_LIGHT := {
	1: RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_1_FRAME, 2: RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_2_FRAMES,
	4: RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_4_FRAMES, 8: RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES,
	16: RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES,
}
const SDFGI_Y_SCALES := {
	50: Environment.SDFGI_Y_SCALE_50_PERCENT, 75: Environment.SDFGI_Y_SCALE_75_PERCENT,
	100: Environment.SDFGI_Y_SCALE_100_PERCENT,
}
const SPLITS := {
	1: DirectionalLight3D.SHADOW_ORTHOGONAL,
	2: DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
	4: DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
}

## Structural fallbacks for a key the config leaves out: neutral or off, so a
## missing line never turns an effect on.
const FALLBACK := {
	"tonemap": "filmic", "exposure": 1.0, "agx_white": 16.29, "agx_contrast": 1.25,
	"saturation": 1.0,
	"sky_top_color": Color(0.385, 0.454, 0.55), "sky_horizon_color": Color(0.6463, 0.6558, 0.6708),
	"ground_bottom_color": Color(0.2, 0.169, 0.133), "ground_horizon_color": Color(0.6463, 0.6558, 0.6708),
	"sky_energy": 1.0, "sun_energy": 1.0, "sun_color": Color.WHITE,
	"fog_enabled": false, "fog_color": Color(0.62, 0.68, 0.76), "fog_density": 0.0,
	"fog_begin": 10.0, "fog_end": 100.0, "fog_sky_affect": 0.0,
	"ssao": false, "ssao_radius": 1.0, "ssao_intensity": 2.0, "ssao_quality": 1,
	"ssao_half_size": true,
	"glow": false, "glow_intensity": 0.3, "glow_threshold": 1.0, "glow_bloom": 0.0,
	"msaa": 0, "screen_aa": "none",
	"shadow_distance": 100.0, "shadow_splits": 4, "shadow_size": 4096, "shadow_softness": 2,
	"terrain_textures": false, "grass": false, "grass_density": 1.0,
	"sdfgi_allowed": false, "sdfgi": false, "sdfgi_cascades": 4, "sdfgi_min_cell_size": 0.2,
	"sdfgi_y_scale": 75, "sdfgi_use_occlusion": false, "sdfgi_bounce_feedback": 0.5,
	"sdfgi_energy": 1.0, "sdfgi_normal_bias": 1.1, "sdfgi_probe_bias": 1.1,
	"sdfgi_read_sky_light": true, "sdfgi_ray_count": 16, "sdfgi_frames_to_converge": 30,
	"sdfgi_frames_to_update_light": 4,
	"model_textures": false, "tree_sway": false,
}

## The renderer whose limits were last logged (one line per renderer).
static var _logged_renderer := ""
## This run's `--sdfgi=on|off` (true/false; null = none), read once; the O
## panel's checkbox clears it (the player's click wins from then on).
static var _run_sdfgi: Variant = null
static var _run_sdfgi_read := false


## `id` if it's a preset, else `fallback` if that is one, else "medium".
static func valid_preset(id: Variant, fallback: String) -> String:
	if id is String and PRESETS.has(id):
		return id
	return fallback if PRESETS.has(fallback) else DEFAULT_PRESET


## Every value to draw with: FALLBACK, then `look`, then `sdfgi` (the [sdfgi]
## section: `enabled` → "sdfgi", every other key → "sdfgi_<key>"), then
## `preset` (a preset may override a [look] key), each checked and clamped;
## `sdfgi_choice` (true/false, null = the data's) overrides `enabled`, and
## SDFGI stays off unless the preset has `sdfgi_allowed`; then what `renderer`
## (RenderingServer.get_current_rendering_method()) lacks turned off or
## swapped (`unsupported` lists it).
static func resolve(look: Dictionary, preset: Dictionary, renderer: String,
		sdfgi: Dictionary = {}, sdfgi_choice: Variant = null) -> Dictionary:
	var v := FALLBACK.duplicate()
	var gi := {}
	for key: String in sdfgi:
		gi["sdfgi" if key == "enabled" else "sdfgi_" + key] = sdfgi[key]
	gi.erase("sdfgi_allowed")  # only a preset allows it
	for source: Dictionary in [look, gi, preset]:
		for key: String in source:
			if v.has(key) and _same_kind(v[key], source[key]):
				v[key] = source[key]
	if sdfgi_choice is bool:
		v["sdfgi"] = sdfgi_choice
	v["sdfgi"] = bool(v["sdfgi"]) and bool(v["sdfgi_allowed"])
	v["sdfgi_cascades"] = clampi(int(v["sdfgi_cascades"]), 1, 8)
	v["sdfgi_min_cell_size"] = clampf(float(v["sdfgi_min_cell_size"]), 0.01, 64.0)
	v["sdfgi_y_scale"] = _at_most(int(v["sdfgi_y_scale"]), [50, 75, 100])
	v["sdfgi_bounce_feedback"] = clampf(float(v["sdfgi_bounce_feedback"]), 0.0, 1.99)
	v["sdfgi_energy"] = clampf(float(v["sdfgi_energy"]), 0.0, 8.0)
	v["sdfgi_normal_bias"] = clampf(float(v["sdfgi_normal_bias"]), 0.0, 8.0)
	v["sdfgi_probe_bias"] = clampf(float(v["sdfgi_probe_bias"]), 0.0, 8.0)
	v["sdfgi_ray_count"] = _at_most(int(v["sdfgi_ray_count"]), [4, 8, 16, 32, 64, 96, 128])
	v["sdfgi_frames_to_converge"] = _at_most(int(v["sdfgi_frames_to_converge"]), [5, 10, 15, 20, 25, 30])
	v["sdfgi_frames_to_update_light"] = _at_most(int(v["sdfgi_frames_to_update_light"]), [1, 2, 4, 8, 16])
	if not TONEMAPS.has(v["tonemap"]):
		v["tonemap"] = FALLBACK["tonemap"]
	if not SCREEN_AA.has(v["screen_aa"]):
		v["screen_aa"] = "none"
	v["exposure"] = maxf(float(v["exposure"]), 0.01)
	v["agx_white"] = maxf(float(v["agx_white"]), 1.0)
	v["agx_contrast"] = maxf(float(v["agx_contrast"]), 0.0)
	v["saturation"] = maxf(float(v["saturation"]), 0.0)
	v["sky_energy"] = maxf(float(v["sky_energy"]), 0.0)
	v["sun_energy"] = maxf(float(v["sun_energy"]), 0.0)
	v["fog_density"] = clampf(float(v["fog_density"]), 0.0, 1.0)
	v["fog_sky_affect"] = clampf(float(v["fog_sky_affect"]), 0.0, 1.0)
	v["fog_begin"] = maxf(float(v["fog_begin"]), 0.0)
	v["fog_end"] = maxf(float(v["fog_end"]), float(v["fog_begin"]) + 1.0)
	v["ssao_radius"] = clampf(float(v["ssao_radius"]), 0.01, 16.0)
	v["ssao_intensity"] = clampf(float(v["ssao_intensity"]), 0.0, 16.0)
	v["ssao_quality"] = clampi(int(v["ssao_quality"]), 0, 4)
	v["glow_intensity"] = clampf(float(v["glow_intensity"]), 0.0, 8.0)
	v["glow_threshold"] = clampf(float(v["glow_threshold"]), 0.0, 4.0)
	v["glow_bloom"] = clampf(float(v["glow_bloom"]), 0.0, 1.0)
	v["msaa"] = _at_most(int(v["msaa"]), [0, 2, 4, 8])
	v["shadow_distance"] = clampf(float(v["shadow_distance"]), 0.0, 8192.0)
	v["shadow_splits"] = _at_most(int(v["shadow_splits"]), [1, 2, 4])
	v["shadow_size"] = _power_of_two(int(v["shadow_size"]), 1024, 8192)
	v["shadow_softness"] = clampi(int(v["shadow_softness"]), 0, 5)
	v["grass_density"] = clampf(float(v["grass_density"]), 0.0, 4.0)
	if not unsupported(v, renderer).is_empty():
		if renderer != RENDERER_FORWARD:
			v["ssao"] = false
			v["sdfgi"] = false
		if renderer == RENDERER_COMPATIBILITY:
			v["screen_aa"] = "none"
	return v


## What `values` asks for that `renderer` can't draw ("ssao", "sdfgi", "fxaa",
## "smaa"): SSAO and SDFGI are Forward+ only, and the Compatibility renderer has no
## screen-space AA at all (Godot 4.7 warns; MSAA still works there). An
## unknown renderer (the headless "dummy") lacks nothing: nothing is drawn.
static func unsupported(values: Dictionary, renderer: String) -> PackedStringArray:
	var out := PackedStringArray()
	if bool(values.get("ssao", false)) and renderer in [RENDERER_MOBILE, RENDERER_COMPATIBILITY]:
		out.append("ssao")
	if bool(values.get("sdfgi", false)) and renderer in [RENDERER_MOBILE, RENDERER_COMPATIBILITY]:
		out.append("sdfgi")
	if values.get("screen_aa", "none") != "none" and renderer == RENDERER_COMPATIBILITY:
		out.append(values["screen_aa"])
	return out


## The largest of `allowed` (ascending) that is <= `value` (the smallest if none).
static func _at_most(value: int, allowed: Array) -> int:
	var out: int = allowed[0]
	for a: int in allowed:
		if a <= value:
			out = a
	return out


## `value` rounded down to a power of two within [lo, hi].
static func _power_of_two(value: int, lo: int, hi: int) -> int:
	var out := lo
	while out * 2 <= mini(value, hi):
		out *= 2
	return out


## A config value of the kind the fallback has (numbers mix: 2 for 2.0).
static func _same_kind(fallback: Variant, value: Variant) -> bool:
	if (fallback is float or fallback is int) and (value is float or value is int):
		return true
	return typeof(fallback) == typeof(value)


## A data/graphics.cfg section as a dictionary (Tuning: the server's on a client).
static func section(name: String) -> Dictionary:
	var out := {}
	for key in Tuning.get_keys("graphics", name):
		out[key] = Tuning.get_value("graphics", name, key)
	return out


## The preset this machine uses: the player's choice, else the data default.
static func current_preset() -> String:
	return preset_for(PlayerSettings.current(), Tuning.get_optional("graphics", "quality", "default", null))


## The preset for these settings: the player's choice, else `data_default`
## (data/graphics.cfg [quality] default), else DEFAULT_PRESET. Pure.
static func preset_for(settings: PlayerSettings, data_default: Variant) -> String:
	return settings.graphics_preset_or(valid_preset(data_default, DEFAULT_PRESET))


## The values for the current preset on this machine's renderer.
static func current_values() -> Dictionary:
	return _resolve_current(renderer())


static func _resolve_current(for_renderer: String) -> Dictionary:
	return resolve(section("look"), section("preset_" + current_preset()), for_renderer,
			section("sdfgi"), sdfgi_choice())


## The SDFGI choice on this machine: this run's `--sdfgi=on|off`, else the
## player's (PlayerSettings.sdfgi), else null (graphics.cfg [sdfgi] enabled).
static func sdfgi_choice() -> Variant:
	if not _run_sdfgi_read:
		_run_sdfgi_read = true
		_run_sdfgi = parse_switch(LaunchArgs.get_value("sdfgi"))
	if _run_sdfgi is bool:
		return _run_sdfgi
	return PlayerSettings.current().sdfgi


## Forgets this run's `--sdfgi` (the O panel's checkbox was clicked).
static func clear_run_sdfgi() -> void:
	_run_sdfgi_read = true
	_run_sdfgi = null


## "on"/"true"/"1" → true, "off"/"false"/"0" → false, anything else null.
static func parse_switch(text: String) -> Variant:
	match text.strip_edges().to_lower():
		"on", "true", "1", "yes":
			return true
		"off", "false", "0", "no":
			return false
	return null


## The O panel's SDFGI checkbox: whether the current preset allows it, and
## whether it's wanted (before the renderer's limits).
static func sdfgi_allowed() -> bool:
	return bool(_requested()["sdfgi_allowed"])


static func sdfgi_wanted() -> bool:
	var choice: Variant = sdfgi_choice()
	if choice is bool:
		return choice
	return bool(Tuning.get_optional("graphics", "sdfgi", "enabled", false))


static func renderer() -> String:
	return RenderingServer.get_current_rendering_method()


## Applies the current preset to World/Map under `tree` (/root/Main/World), if
## there is one (none yet: nothing). Only clients call it (Main's tuning
## handler, the settings panel); a server never does.
static func apply_in(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	var map := tree.root.get_node_or_null("Main/World/Map")
	if map:
		apply(map, tree.root)


## Puts `values` (default: the current preset's) on `map`'s WorldEnvironment
## and DirectionalLight3D children and on `viewport`. Client only.
static func apply(map: Node, viewport: Viewport, values: Dictionary = {}) -> void:
	if values.is_empty():
		values = current_values()
	# The region mood (RegionMoodDriver, sun/sky/fog colours) stays on top.
	values = RegionMoodDriver.over(map, values)
	var lacking := unsupported(_requested(), renderer())
	if not lacking.is_empty() and _logged_renderer != renderer():
		_logged_renderer = renderer()
		print("[client] graphics: the %s renderer has no %s (turned off)"
				% [renderer(), ", ".join(lacking)])
	for child in map.get_children():
		if child is WorldEnvironment and (child as WorldEnvironment).environment:
			_apply_environment((child as WorldEnvironment).environment, values)
		elif child is DirectionalLight3D:
			_apply_sun(child as DirectionalLight3D, values)
		elif child is Terrain:
			(child as Terrain).set_textures_enabled(values["terrain_textures"])
		elif child is MapGrass:
			(child as MapGrass).set_quality(values["grass"], values["grass_density"])
	ModelTextures.set_quality(values["model_textures"], values["tree_sway"])
	viewport.msaa_3d = MSAA[values["msaa"]]
	viewport.screen_space_aa = SCREEN_AA[values["screen_aa"]]
	RenderingServer.directional_shadow_atlas_set_size(values["shadow_size"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(values["shadow_softness"])


## A line for the settings panel: what this renderer leaves out of the
## current preset, or "" if nothing.
static func renderer_note() -> String:
	var lacking := unsupported(_requested(), renderer())
	if lacking.is_empty():
		return ""
	return "This renderer (%s) has no %s: turned off." % [renderer(), ", ".join(lacking).to_upper()]


## The current preset's values before the renderer's limits (for the log and
## the settings panel's note).
static func _requested() -> Dictionary:
	return _resolve_current(RENDERER_FORWARD)


static func _apply_environment(env: Environment, v: Dictionary) -> void:
	env.tonemap_mode = TONEMAPS[v["tonemap"]]
	env.tonemap_exposure = v["exposure"]
	env.tonemap_agx_white = v["agx_white"]
	env.tonemap_agx_contrast = v["agx_contrast"]
	env.adjustment_enabled = not is_equal_approx(v["saturation"], 1.0)
	env.adjustment_saturation = v["saturation"]
	env.fog_enabled = v["fog_enabled"]
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = v["fog_color"]
	env.fog_density = v["fog_density"]
	env.fog_depth_begin = v["fog_begin"]
	env.fog_depth_end = v["fog_end"]
	env.fog_sky_affect = v["fog_sky_affect"]
	env.ssao_enabled = v["ssao"]
	env.ssao_radius = v["ssao_radius"]
	env.ssao_intensity = v["ssao_intensity"]
	# Quality and half size are global (RenderingServer), not per Environment.
	RenderingServer.environment_set_ssao_quality(v["ssao_quality"], v["ssao_half_size"], 0.5, 2, 50.0, 300.0)
	_apply_sdfgi(env, v)
	env.glow_enabled = v["glow"]
	env.glow_intensity = v["glow_intensity"]
	env.glow_hdr_threshold = v["glow_threshold"]
	env.glow_bloom = v["glow_bloom"]
	env.background_energy_multiplier = v["sky_energy"]
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		var sky := env.sky.sky_material as ProceduralSkyMaterial
		sky.sky_top_color = v["sky_top_color"]
		sky.sky_horizon_color = v["sky_horizon_color"]
		sky.ground_bottom_color = v["ground_bottom_color"]
		sky.ground_horizon_color = v["ground_horizon_color"]


## SDFGI on the map's Environment (off unless resolve left it on: High, Forward+).
## It reads the sky (`read_sky_light`) and the sun, which RegionMoodDriver
## eases: the probes take the change in over a few frames, nothing to undo.
static func _apply_sdfgi(env: Environment, v: Dictionary) -> void:
	if not v["sdfgi"]:
		if env.sdfgi_enabled:
			env.sdfgi_enabled = false
		return
	env.sdfgi_cascades = v["sdfgi_cascades"]
	env.sdfgi_min_cell_size = v["sdfgi_min_cell_size"]
	env.sdfgi_y_scale = SDFGI_Y_SCALES[v["sdfgi_y_scale"]]
	env.sdfgi_use_occlusion = v["sdfgi_use_occlusion"]
	env.sdfgi_bounce_feedback = v["sdfgi_bounce_feedback"]
	env.sdfgi_energy = v["sdfgi_energy"]
	env.sdfgi_normal_bias = v["sdfgi_normal_bias"]
	env.sdfgi_probe_bias = v["sdfgi_probe_bias"]
	env.sdfgi_read_sky_light = v["sdfgi_read_sky_light"]
	RenderingServer.environment_set_sdfgi_ray_count(SDFGI_RAY_COUNTS[v["sdfgi_ray_count"]])
	RenderingServer.environment_set_sdfgi_frames_to_converge(SDFGI_CONVERGE[v["sdfgi_frames_to_converge"]])
	RenderingServer.environment_set_sdfgi_frames_to_update_light(SDFGI_UPDATE_LIGHT[v["sdfgi_frames_to_update_light"]])
	env.sdfgi_enabled = true


static func _apply_sun(sun: DirectionalLight3D, v: Dictionary) -> void:
	sun.light_energy = v["sun_energy"]
	sun.light_color = v["sun_color"]
	sun.shadow_enabled = v["shadow_distance"] > 0.0
	sun.directional_shadow_max_distance = maxf(v["shadow_distance"], 1.0)
	sun.directional_shadow_mode = SPLITS[v["shadow_splits"]]
