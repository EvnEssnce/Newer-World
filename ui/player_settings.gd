class_name PlayerSettings
extends RefCounted
## One machine's player settings (client only, never sent anywhere), kept in
## user://settings.cfg: the UI scale, whether the minimap turns with the
## camera, its shape (round or square), its zoom, the graphics preset, SDFGI (global
## illumination, High only), rebound keys, the volumes and the quests taken off the tracker.
## A setting the player never touched is null and falls back to the
## data default (data/settings.cfg; the minimap's to data/minimap.cfg rotate,
## square and radius; the graphics preset to data/graphics.cfg [quality] default,
## SDFGI to its [sdfgi] enabled; the volumes to data/audio.cfg [volume]).
## `current()` is the one copy everything reads; the settings panel (O,
## SettingsPanel) changes and saves it. Pure apart from load/save and
## `apply_ui_scale`, unit tested (tests/test_player_settings.gd).

const PATH := "user://settings.cfg"
## The Sound tab's sliders, as data/audio.cfg [volume] names them.
const VOLUMES: Array[String] = ["master", "music", "ambience", "effects", "menus"]

## Multiplier for every 2D element (Window.content_scale_factor), or null.
var ui_scale: Variant = null
## Whether the minimap turns with the camera, or null (data/minimap.cfg).
var minimap_rotate: Variant = null
## Whether the minimap is square (false: round), or null (data/minimap.cfg).
var minimap_square: Variant = null
## The minimap's radius in meters (its zoom: one of data/minimap.cfg
## zoom_steps), or null (data/minimap.cfg radius).
var minimap_radius: Variant = null
## Whether the area of your own attacks is drawn (AttackAreaVisual), or null
## (data/combat.cfg [attack_area] enabled).
var attack_areas: Variant = null
## The graphics quality preset ("low", "medium", "high": GraphicsQuality), or null.
var graphics_preset: Variant = null
## SDFGI on or off (GraphicsQuality: only where the preset allows it), or null.
var sdfgi: Variant = null
## Rebound keys only: action name (String) -> physical keycodes (ints). Every
## other action keeps InputActions.KEY_BINDINGS; InputActions.merged() drops
## what's unknown or reserved.
var key_overrides: Dictionary = {}
## Volumes the player moved: a VOLUMES name -> 0..1 (data/audio.cfg [volume]).
var volumes: Dictionary[String, float] = {}
## Silent while another window is in front, or null (data/audio.cfg).
var mute_unfocused: Variant = null
## Quests the player took off the quest tracker (QuestTracker; the quest log's
## Track box). Kept only while those quests are under way (QuestLogView.prune_untracked).
var untracked_quests := PackedStringArray()

static var _current: PlayerSettings


## The settings this machine uses (loaded from PATH the first time).
static func current() -> PlayerSettings:
	if _current == null:
		_current = load_from(PATH)
	return _current


## The UI scale to use: the player's, else `default`, snapped and clamped.
func ui_scale_or(default: float, lo: float, hi: float, step: float) -> float:
	return snap_scale(float(ui_scale) if ui_scale != null else default, lo, hi, step)


func minimap_rotate_or(default: bool) -> bool:
	return bool(minimap_rotate) if minimap_rotate != null else default


func attack_areas_or(default: bool) -> bool:
	return bool(attack_areas) if attack_areas != null else default


func minimap_square_or(default: bool) -> bool:
	return bool(minimap_square) if minimap_square != null else default


## The minimap's radius (meters) to use: the player's zoom step (snapped to
## the nearest of `steps`, MinimapMath.zoom_steps), else `default` as it is.
func minimap_radius_or(default: float, steps: Array[float]) -> float:
	return MinimapMath.minimap_radius(minimap_radius, default, steps)


## One zoom step in (closer) or out from the radius in use: sets
## minimap_radius (the caller saves). False if it was already the closest /
## farthest step (nothing changes then).
func step_minimap_zoom(zoom_in: bool, default: float, steps: Array[float]) -> bool:
	var now := minimap_radius_or(default, steps)
	var next := MinimapMath.step_minimap_radius(now, steps, zoom_in)
	if is_equal_approx(next, now):
		return false
	minimap_radius = next
	return true


## The minimap radius from data/minimap.cfg's radius and zoom_steps.
func tuned_minimap_radius() -> float:
	var default := float(Tuning.get_value("minimap", "minimap", "radius"))
	return minimap_radius_or(default, tuned_zoom_steps())


## data/minimap.cfg's zoom steps (MinimapMath.zoom_steps), closest first.
static func tuned_zoom_steps() -> Array[float]:
	return MinimapMath.zoom_steps(Tuning.get_value("minimap", "minimap", "zoom_steps"),
			float(Tuning.get_value("minimap", "minimap", "radius")))


## The graphics preset to use: the player's if it's a preset, else `default`.
func graphics_preset_or(default: String) -> String:
	return GraphicsQuality.valid_preset(graphics_preset, default)


func sdfgi_or(default: bool) -> bool:
	return bool(sdfgi) if sdfgi != null else default


## A volume (0..1): the player's, else `default`.
func volume_or(name: String, default: float) -> float:
	return clampf(volumes.get(name, default), 0.0, 1.0)


func tuned_volume(name: String) -> float:
	return volume_or(name, float(Tuning.get_value("audio", "volume", name)))


func tuned_mute_unfocused() -> bool:
	return bool(mute_unfocused if mute_unfocused != null
			else Tuning.get_value("audio", "volume", "mute_unfocused"))


## `value` on the slider's grid (lo + n × step) and within [lo, hi].
static func snap_scale(value: float, lo: float, hi: float, step: float) -> float:
	if hi < lo:
		hi = lo
	var v := clampf(value, lo, hi)
	if step > 0.0:
		v = clampf(lo + roundf((v - lo) / step) * step, lo, hi)
	return snappedf(v, 0.0001)  # no 1.1500000001 from float steps


## The UI scale from data/settings.cfg's limits and default (the server's).
func tuned_ui_scale() -> float:
	return ui_scale_or(float(Tuning.get_value("settings", "ui_scale", "default")),
			float(Tuning.get_value("settings", "ui_scale", "min")),
			float(Tuning.get_value("settings", "ui_scale", "max")),
			float(Tuning.get_value("settings", "ui_scale", "step")))


## Scales every 2D element in `window` (its CanvasLayers, Controls, text) by
## `factor`; the 3D view keeps the window's full resolution. Controls anchored
## to the screen see a viewport `factor` times smaller, so panels sized to it
## (I, K) still fit.
## Off 100%, 2D vertices snap to whole screen pixels: Godot rasterizes glyphs at
## the scaled size (oversampling) but only rounds their positions at scale 1, so
## at 125%/150% every glyph landed between pixels and its texture was smeared
## over two (blurry text). Snapped, each texel maps onto one pixel again. At
## 100% it stays off, so nothing there changes.
static func apply_ui_scale(window: Window, factor: float) -> void:
	if not window:
		return
	if not is_equal_approx(window.content_scale_factor, factor):
		window.content_scale_factor = factor
	window.snap_2d_vertices_to_pixel = snaps_2d_vertices(factor)


## Whether the UI at `factor` snaps its 2D vertices to pixels (see apply_ui_scale).
static func snaps_2d_vertices(factor: float) -> bool:
	return not is_equal_approx(factor, 1.0)


func save(path := PATH) -> void:
	var cfg := ConfigFile.new()
	if ui_scale != null:
		cfg.set_value("ui", "scale", float(ui_scale))
	if minimap_rotate != null:
		cfg.set_value("minimap", "rotate", bool(minimap_rotate))
	if minimap_square != null:
		cfg.set_value("minimap", "square", bool(minimap_square))
	if minimap_radius != null:
		cfg.set_value("minimap", "radius", float(minimap_radius))
	if attack_areas != null:
		cfg.set_value("combat", "attack_areas", bool(attack_areas))
	if graphics_preset != null:
		cfg.set_value("graphics", "preset", String(graphics_preset))
	if sdfgi != null:
		cfg.set_value("graphics", "sdfgi", bool(sdfgi))
	for name in volumes:
		cfg.set_value("sound", name, volumes[name])
	if mute_unfocused != null:
		cfg.set_value("sound", "mute_unfocused", bool(mute_unfocused))
	for action: String in key_overrides:
		cfg.set_value("keys", action, Array(key_overrides[action]))
	if not untracked_quests.is_empty():
		cfg.set_value("quests", "untracked", Array(untracked_quests))
	cfg.save(path)


## A missing file or key leaves that setting null (the default); a value of
## the wrong type is ignored.
static func load_from(path := PATH) -> PlayerSettings:
	var settings := PlayerSettings.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return settings
	var scale: Variant = cfg.get_value("ui", "scale") if cfg.has_section_key("ui", "scale") else null
	if scale is float or scale is int:
		settings.ui_scale = float(scale)
	var rotate: Variant = cfg.get_value("minimap", "rotate") \
			if cfg.has_section_key("minimap", "rotate") else null
	if rotate is bool:
		settings.minimap_rotate = rotate
	var square: Variant = cfg.get_value("minimap", "square") \
			if cfg.has_section_key("minimap", "square") else null
	if square is bool:
		settings.minimap_square = square
	var radius: Variant = cfg.get_value("minimap", "radius") \
			if cfg.has_section_key("minimap", "radius") else null
	if (radius is float or radius is int) and float(radius) > 0.0:
		settings.minimap_radius = float(radius)
	var areas: Variant = cfg.get_value("combat", "attack_areas") \
			if cfg.has_section_key("combat", "attack_areas") else null
	if areas is bool:
		settings.attack_areas = areas
	var preset: Variant = cfg.get_value("graphics", "preset") \
			if cfg.has_section_key("graphics", "preset") else null
	if preset is String and GraphicsQuality.PRESETS.has(preset):
		settings.graphics_preset = preset
	var gi: Variant = cfg.get_value("graphics", "sdfgi") \
			if cfg.has_section_key("graphics", "sdfgi") else null
	if gi is bool:
		settings.sdfgi = gi
	for name in VOLUMES:
		var amount: Variant = cfg.get_value("sound", name) if cfg.has_section_key("sound", name) else null
		if amount is float or amount is int:
			settings.volumes[name] = clampf(float(amount), 0.0, 1.0)
	var mute: Variant = cfg.get_value("sound", "mute_unfocused") \
			if cfg.has_section_key("sound", "mute_unfocused") else null
	if mute is bool:
		settings.mute_unfocused = mute
	if cfg.has_section("keys"):
		for action in cfg.get_section_keys("keys"):
			var keys: Variant = cfg.get_value("keys", action)
			if keys is Array:
				var ints: Array = (keys as Array).filter(func(k: Variant) -> bool: return k is int)
				if not ints.is_empty():
					settings.key_overrides[action] = ints
	var untracked: Variant = cfg.get_value("quests", "untracked") \
			if cfg.has_section_key("quests", "untracked") else null
	if untracked is Array:
		for id: Variant in untracked:
			if id is String:
				settings.untracked_quests.append(id)
	return settings
