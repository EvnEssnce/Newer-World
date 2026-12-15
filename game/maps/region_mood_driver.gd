class_name RegionMoodDriver
extends Node
## Client only (World adds it under World/Map as "RegionMood"; the server
## never does): every `[mood] interval` s, the region mood at the camera
## (RegionMood.target over GraphicsQuality's values), eased over `[mood] ease`
## s, put on the map's WorldEnvironment (sky colours and energy, fog colour,
## density, begin/end, sky affect) and sun (colour, energy), and only when it
## moved past `[mood] epsilon`. Nothing else: the quality preset (SSAO, AA,
## shadows, glow, tonemap) stays GraphicsQuality's. GraphicsQuality.apply runs
## its values through `over` first, so a preset change or the server's tuning
## keeps the mood on, and the mood never wipes the preset.
## MapImage's picture shares the sun: it calls `suspend` around its one render
## so the picture is lit as without moods.

const NODE_NAME := "RegionMood"

var _map: Node
## The mood keys of GraphicsQuality's values (what a region without a mood
## shows), from the last GraphicsQuality.apply.
var _base := {}
## The eased mood now ({} = not started).
var _current := {}
## What is on the environment and sun now ({} = the base, as
## GraphicsQuality.apply left it).
var _shown := {}
var _wait := 0.0
var _suspended := false


## Adds a driver under `map` (a client's World/Map) and takes `values`
## (GraphicsQuality's, already applied) as the base.
static func attach(map: Node, values: Dictionary) -> RegionMoodDriver:
	var driver := RegionMoodDriver.new()
	driver.name = NODE_NAME
	driver._map = map
	driver._base = RegionMood.base_of(values)
	map.add_child(driver)
	return driver


## `values` (GraphicsQuality's, about to be applied to `map`) with the mood
## now shown on top, and that driver's base set to them. Unchanged when `map`
## has no driver (the server, or before World adds it).
static func over(map: Node, values: Dictionary) -> Dictionary:
	var driver := map.get_node_or_null(NODE_NAME) as RegionMoodDriver if map else null
	if driver == null:
		return values
	driver._base = RegionMood.base_of(values)
	if driver._suspended or driver._shown.is_empty():
		return values
	var out := values.duplicate()
	out.merge(driver._shown, true)
	return out


## While `on`, the map shows its base values (MapImage's render frame); off
## again, the next update puts the mood back.
static func suspend(map: Node, on: bool) -> void:
	var driver := map.get_node_or_null(NODE_NAME) as RegionMoodDriver if map else null
	if driver == null:
		return
	driver._suspended = on
	if on and not driver._shown.is_empty():
		driver._put(driver._base)
		driver._shown = {}
	driver._wait = 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _suspended:
		return
	var step := -_wait + _interval()
	_wait = _interval()
	var camera := get_viewport().get_camera_3d()
	if camera == null or _base.is_empty():
		return
	var rules := RegionRules.current()
	var p := camera.global_position
	var goal := RegionMood.target(_base, rules.regions, Vector2(p.x, p.z), _bounds(),
			rules.mood_blend)
	_current = RegionMood.ease_toward(_current, goal, step,
			float(Tuning.get_optional("regions", "mood", "ease", 2.0)))
	var against := _base if _shown.is_empty() else _shown
	if RegionMood.differs(_current, against, float(Tuning.get_optional("regions", "mood", "epsilon", 0.002))):
		_put(_current)
		_shown = _current.duplicate()


func _interval() -> float:
	return maxf(float(Tuning.get_optional("regions", "mood", "interval", 0.1)), 0.0)


func _bounds() -> Rect2:
	var terrain := (_map as GameMap).terrain if _map is GameMap else null
	if terrain:
		return terrain.shape().bounds()
	return Rect2(-1e6, -1e6, 2e6, 2e6)


## Puts mood values `v` (every RegionMood key) on the map's environment and sun.
func _put(v: Dictionary) -> void:
	for child in _map.get_children():
		if child is WorldEnvironment and (child as WorldEnvironment).environment:
			var env := (child as WorldEnvironment).environment
			env.fog_light_color = v["fog_color"]
			env.fog_density = v["fog_density"]
			env.fog_depth_begin = v["fog_begin"]
			env.fog_depth_end = v["fog_end"]
			env.fog_sky_affect = v["fog_sky_affect"]
			env.background_energy_multiplier = v["sky_energy"]
			if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
				var sky := env.sky.sky_material as ProceduralSkyMaterial
				sky.sky_top_color = v["sky_top_color"]
				sky.sky_horizon_color = v["sky_horizon_color"]
				sky.ground_bottom_color = v["ground_bottom_color"]
				sky.ground_horizon_color = v["ground_horizon_color"]
		elif child is DirectionalLight3D:
			(child as DirectionalLight3D).light_energy = v["sun_energy"]
			(child as DirectionalLight3D).light_color = v["sun_color"]
