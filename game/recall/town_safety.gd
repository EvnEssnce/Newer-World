class_name TownSafety
extends RefCounted
## No PvP in towns (data/towns.cfg [pvp]): the safe area around each Towns
## marker (a horizontal radius: the marker's metadata/safe_radius, else
## [pvp] default_radius) and the rule that two players can't harm each other
## while either stands in one. World.town_blocks_pvp applies it on the server.
## Pure, unit tested (tests/test_town_safety.gd).


## A town's safe radius: its marker's override when >= 0, else the default.
static func radius_of(override: float, default_radius: float) -> float:
	return override if override >= 0.0 else default_radius


## The index of the first town whose safe area holds `pos` (horizontal
## distance <= its radius; a radius of 0 or less has no area), or -1.
## radii[i] is towns[i]'s radius (missing = none).
static func town_at(pos: Vector3, towns: PackedVector3Array, radii: PackedFloat32Array) -> int:
	for i in towns.size():
		var r := radii[i] if i < radii.size() else 0.0
		if r <= 0.0:
			continue
		if Vector2(towns[i].x - pos.x, towns[i].z - pos.z).length_squared() <= r * r:
			return i
	return -1


## Whether a player at `a` and one at `b` may not harm each other: PvP in
## towns is off (`pvp_in_towns` false) and either stands in a safe area. The
## caller decides they're two different players who aren't allies.
static func pvp_blocked(pvp_in_towns: bool, a: Vector3, b: Vector3,
		towns: PackedVector3Array, radii: PackedFloat32Array) -> bool:
	if pvp_in_towns:
		return false
	return town_at(a, towns, radii) >= 0 or town_at(b, towns, radii) >= 0
