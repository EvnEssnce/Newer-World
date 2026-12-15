extends TestCase
## TownSafety: no PvP in towns. A town's safe radius (marker override, else
## the default), which town's area holds a point, and the rule that two
## players can't harm each other while either stands in one.

const TOWNS := [Vector3(0, 0, 105), Vector3(-45, 0, -285)]


func _towns() -> PackedVector3Array:
	return PackedVector3Array(TOWNS)


func _radii() -> PackedFloat32Array:
	return PackedFloat32Array([40.0, 30.0])


func test_radius_override_wins_over_the_default() -> void:
	assert_eq(TownSafety.radius_of(-1.0, 40.0), 40.0, "no override: the default")
	assert_eq(TownSafety.radius_of(30.0, 40.0), 30.0)
	assert_eq(TownSafety.radius_of(0.0, 40.0), 0.0, "0 = no safe area")


func test_town_at_by_horizontal_distance() -> void:
	assert_eq(TownSafety.town_at(Vector3(0, 0, 105), _towns(), _radii()), 0, "the centre")
	assert_eq(TownSafety.town_at(Vector3(39, 0, 105), _towns(), _radii()), 0)
	assert_eq(TownSafety.town_at(Vector3(40, 0, 105), _towns(), _radii()), 0, "the edge is in")
	assert_eq(TownSafety.town_at(Vector3(41, 0, 105), _towns(), _radii()), -1)
	assert_eq(TownSafety.town_at(Vector3(10, 300, 110), _towns(), _radii()), 0, "height doesn't count")
	assert_eq(TownSafety.town_at(Vector3(-45, 0, -256), _towns(), _radii()), 1, "its own radius")
	assert_eq(TownSafety.town_at(Vector3(-45, 0, -250), _towns(), _radii()), -1, "35 m is past 30")


func test_no_radius_no_area() -> void:
	var radii := PackedFloat32Array([0.0, 30.0])
	assert_eq(TownSafety.town_at(Vector3(0, 0, 105), _towns(), radii), -1, "radius 0")
	assert_eq(TownSafety.town_at(Vector3(-45, 0, -285), _towns(), PackedFloat32Array([40.0])), -1,
			"a town with no radius given has none")
	assert_eq(TownSafety.town_at(Vector3.ZERO, PackedVector3Array(), PackedFloat32Array()), -1)


func test_pvp_blocked_when_either_stands_in_a_town() -> void:
	var inside := Vector3(5, 0, 100)
	var outside := Vector3(0, 0, 0)
	var also_outside := Vector3(3, 0, 2)
	assert_true(TownSafety.pvp_blocked(false, inside, outside, _towns(), _radii()), "target in town")
	assert_true(TownSafety.pvp_blocked(false, outside, inside, _towns(), _radii()), "attacker in town")
	assert_true(TownSafety.pvp_blocked(false, inside, inside, _towns(), _radii()), "both")
	assert_false(TownSafety.pvp_blocked(false, outside, also_outside, _towns(), _radii()), "neither")


func test_pvp_in_towns_turns_the_rule_off() -> void:
	assert_false(TownSafety.pvp_blocked(true, Vector3(5, 0, 100), Vector3(0, 0, 104), _towns(), _radii()))


func test_across_the_edge() -> void:
	# A player just outside striking one just inside: refused either way round.
	var just_in := Vector3(0, 0, 105 - 39.5)
	var just_out := Vector3(0, 0, 105 - 41.0)
	assert_true(TownSafety.pvp_blocked(false, just_out, just_in, _towns(), _radii()))
	assert_true(TownSafety.pvp_blocked(false, just_in, just_out, _towns(), _radii()))
	assert_false(TownSafety.pvp_blocked(false, just_out, just_out + Vector3(0, 0, -2), _towns(), _radii()))
