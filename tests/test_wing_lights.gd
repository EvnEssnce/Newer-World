extends TestCase
## Wing lights (WingLights): braziers and mirrors a Wing ability lights. Fixed
## rules, not the data file.

var rules: WingLights


func before_each() -> void:
	rules = WingLights.new()
	rules.reach = 6.0
	rules.height = 4.0
	rules.burn_ticks = 10
	rules.add("a", "First", "spire", Vector3(0, 6, 0))
	rules.add("b", "Second", "spire", Vector3(20, 6, 0))
	rules.add("c", "Other", "ford", Vector3(40, 0, 0))


func test_adding_checks_ids_and_camps() -> void:
	assert_false(rules.add("a", "Again", "spire", Vector3.ZERO).is_empty(), "an id once")
	assert_false(rules.add("", "Nameless", "spire", Vector3.ZERO).is_empty())
	assert_false(rules.add("d", "Lonely", "", Vector3.ZERO).is_empty(), "a set to belong to")
	assert_eq(rules.lights.size(), 3)


func test_a_wing_ability_lights_what_is_beside_it() -> void:
	assert_eq(rules.use(Vector3(7, 6, 0), 0), PackedInt32Array(), "too far")
	assert_eq(rules.use(Vector3(0, 0, 0), 0), PackedInt32Array(), "too far below")
	assert_eq(rules.use(Vector3(3, 6, 4), 0), PackedInt32Array([0]))
	assert_eq(rules.to_bytes(), PackedByteArray([1, 0, 0]))
	assert_eq(rules.lit_count("spire"), Vector2i(1, 2))
	assert_eq(rules.use(Vector3(3, 6, 4), 0), PackedInt32Array(), "burning already")


func test_the_wing_level() -> void:
	rules.wing_level = 3
	assert_eq(rules.use(Vector3(0, 6, 0), 2), PackedInt32Array())
	assert_eq(rules.use(Vector3(0, 6, 0), 3), PackedInt32Array([0]))


func test_lights_go_out_unless_held() -> void:
	rules.use(Vector3(0, 6, 0), 0)
	for i in 5:
		assert_false(rules.step())
	rules.use(Vector3(0, 6, 0), 0)  # fed: starts over
	for i in 9:
		assert_false(rules.step())
	assert_true(rules.step(), "out after its time")
	assert_false(rules.step())
	rules.use(Vector3(0, 6, 0), 0)
	rules.held["spire"] = true
	for i in 50:
		assert_false(rules.step(), "held")
	assert_true(rules.put_out("spire"))
	assert_false(rules.put_out("spire"), "nothing burning")
	assert_false(rules.held.has("spire"))


func test_a_set_is_lit_when_all_its_lights_are() -> void:
	rules.use(Vector3(0, 6, 0), 0)
	assert_false(rules.all_lit("spire"))
	rules.use(Vector3(20, 6, 0), 0)
	assert_true(rules.all_lit("spire"), "the other camp's doesn't matter")
	assert_false(rules.all_lit("nowhere"), "no lights, never lit")


func test_real_rules_keep_a_sets_lights_apart() -> void:
	var reach: float = Tuning.get_value("wing_lights", "rules", "reach")
	for id in ["ashvale", "wing_trial"]:
		var map := GameMap.instantiate_map(id)
		var seen := WingLights.new()
		for marker in map.markers("WingLights"):
			assert_eq(seen.add(str(marker.get_meta("id", "")), marker.name, str(marker.get_meta("camp", "")),
					marker.position), "")
			assert_true(str(marker.get_meta("look", "")) in ["brazier", "mirror"], marker.name)
		for a in seen.lights:
			for b in seen.lights:
				if a != b and a.camp == b.camp:
					var apart := Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length()
					assert_true(apart > reach * 2.0, "%s and %s: %.1f m" % [a.id, b.id, apart])
		map.free()
