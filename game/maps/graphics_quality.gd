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
## models' textures and the trees' sway (ModelTextures, G1e) and the viewport (MSAA, screen-space AA,
## the shadow atlas). Nothing is cached: every apply reads Tuning, so the
## server's tuning arriving is just another apply.
##
## MapImage's orthographic picture uses its own camera Environment, so none of
## the post effects here reach it (only the sun's shadow settings do).

const PRESETS: Array[String] = ["low", "medium", "high"]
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
	"model_textures": false, "tree_sway": false,
}

## The renderer whose limits were last logged (one line per renderer).
static var _logged_renderer := ""


## `id` if it's a preset, else `fallback` if that is one, else "medium".
static func valid_preset(id: Variant, fallback: String) -> String:
	if id is String and PRESETS.has(id):
		return id
	return fallback if PRESETS.has(fallback) else "medium"


## Every value to draw with: FALLBACK, then `look`, then `preset` (a preset may
## override a [look] key), each checked and clamped, then what `renderer`
## (RenderingServer.get_current_rendering_method()) lacks turned off or
## swapped (`unsupported` lists it).
static func resolve(look: Dictionary, preset: Dictionary, renderer: String) -> Dictionary:
	var v := FALLBACK.duplicate()
	for source: Dictionary in [look, preset]:
		for key: String in source:
			if v.has(key) and _same_kind(v[key], source[key]):
				v[key] = source[key]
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
		if renderer == RENDERER_COMPATIBILITY:
			v["screen_aa"] = "none"
	return v


## What `values` asks for that `renderer` can't draw ("ssao", "fxaa",
## "smaa"): SSAO is Forward+ only, and the Compatibility renderer has no
## screen-space AA at all (Godot 4.7 warns; MSAA still works there). An
## unknown renderer (the headless "dummy") lacks nothing: nothing is drawn.
static func unsupported(values: Dictionary, renderer: String) -> PackedStringArray:
	var out := PackedStringArray()
	if bool(values.get("ssao", false)) and renderer in [RENDERER_MOBILE, RENDERER_COMPATIBILITY]:
		out.append("ssao")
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
	var fallback := valid_preset(Tuning.get_optional("graphics", "quality", "default", "medium"), "medium")
	return PlayerSettings.current().graphics_preset_or(fallback)


## The values for the current preset on this machine's renderer.
static func current_values() -> Dictionary:
	var preset := current_preset()
	return resolve(section("look"), section("preset_" + preset), renderer())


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
	return resolve(section("look"), section("preset_" + current_preset()), RENDERER_FORWARD)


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


static func _apply_sun(sun: DirectionalLight3D, v: Dictionary) -> void:
	sun.light_energy = v["sun_energy"]
	sun.light_color = v["sun_color"]
	sun.shadow_enabled = v["shadow_distance"] > 0.0
	sun.directional_shadow_max_distance = maxf(v["shadow_distance"], 1.0)
	sun.directional_shadow_mode = SPLITS[v["shadow_splits"]]
