extends TestCase
## Crafting stations are solid (CraftingStation.hulls: their kind's boxes turned
## with the marker, every corner on a 1/4096 m grid), F still reaches them from
## every side (farthest_touch against the range, RecipeDefs.validate), a bot
## stands beside them (stand_spots), and the Forge panel has one width for every
## tab (CraftingPanel.panel_width). Boxes built by hand, like the Forge's.

const RADIUS := 0.4
## About the Forge's: the hearth, the bellows, the anvil and trough, the rack.
var boxes: Array[AABB] = [AABB(Vector3(-1.4, -0.3, -0.62), Vector3(1.7, 4.3, 1.24)), AABB(Vector3(-1.75, -0.3, -0.2), Vector3(0.35, 1.2, 0.5)),
		AABB(Vector3(0.55, -0.3, -0.65), Vector3(0.95, 1.3, 1.25)), AABB(Vector3(0.36, -0.3, -0.88), Vector3(1.18, 1.75, 0.12))]


func _on_grid(value: float) -> bool:
	return is_equal_approx(value / CraftingStation.GRID, roundf(value / CraftingStation.GRID))


## A yaw basis as the scene files write it: rounded to 6 digits, so not quite unit length.
func _scene_basis(c: float, s: float) -> Basis:
	return Basis(Vector3(c, 0.0, -s), Vector3.UP, Vector3(s, 0.0, c))


func test_facing_comes_from_the_basis_without_trig() -> void:
	var facing := CraftingStation.facing_of(_scene_basis(-0.743, 0.669))
	assert_almost(facing.length(), 1.0, 0.000001, "unit length")
	assert_almost(facing.x, -0.743 / sqrt(0.743 * 0.743 + 0.669 * 0.669), 0.000001)
	assert_almost(facing.y, -0.669 / sqrt(0.743 * 0.743 + 0.669 * 0.669), 0.000001)
	assert_eq(CraftingStation.facing_of(Basis.IDENTITY), Vector2(1.0, 0.0))


func test_hulls_are_the_boxes_turned_with_the_marker_on_the_grid() -> void:
	var at := Vector3(9.3, 2.123456, 95.7)
	var basis := _scene_basis(-0.743294, 0.668965)
	var station := CraftingStation.new(0, "forge", at, CraftingStation.facing_of(basis))
	var hulls := station.hulls(boxes)
	assert_eq(hulls.size(), boxes.size())
	var origin := station.origin()
	assert_true(_on_grid(origin.x) and _on_grid(origin.y) and _on_grid(origin.z), "origin on the grid")
	assert_true(origin.distance_to(at) < CraftingStation.GRID, "origin at the marker")
	for i in hulls.size():
		var points := hulls[i]
		assert_eq(points.size(), 8, "4 corners, bottom and top")
		for p in points:
			assert_true(_on_grid(p.x) and _on_grid(p.y) and _on_grid(p.z), "corner %s on the grid" % p)
		# The first corner is the box's lowest x/z corner, turned as the marker turns it.
		var local := Vector3(boxes[i].position.x, 0.0, boxes[i].position.z)
		var expected := basis.orthonormalized() * local
		assert_true(Vector2(points[0].x, points[0].z).distance_to(Vector2(expected.x, expected.z)) < 0.001,
				"corner %s turned like the model (%s)" % [points[0], expected])
		assert_almost(points[0].y, boxes[i].position.y, CraftingStation.GRID)
		assert_almost(points[1].y, boxes[i].end.y, CraftingStation.GRID)


func test_hulls_dont_depend_on_the_last_bits() -> void:
	# A marker a hair off (another machine's float maths) builds the same shapes.
	var basis := _scene_basis(0.743, 0.669)
	var a := CraftingStation.new(0, "forge", Vector3(228.0, 1.25, -303.0), CraftingStation.facing_of(basis))
	var b := CraftingStation.new(0, "forge", Vector3(228.0 + 1e-9, 1.25, -303.0 - 1e-9),
			CraftingStation.facing_of(Basis(basis.x * (1.0 + 1e-12), Vector3.UP, basis.z)))
	assert_eq(a.origin(), b.origin())
	assert_eq(a.hulls(boxes), b.hulls(boxes))


func test_a_player_against_any_side_can_use_it() -> void:
	var touch := CraftingStation.farthest_touch(boxes, RADIUS)
	assert_almost(touch, Vector2(-1.75, 0.3).length() + RADIUS, 0.001, "the bellows' far corner")
	assert_true(touch <= 3.0, "within the Forge's range")
	# A player touching every side (its middle) and every corner of every box.
	for box in boxes:
		var lo := Vector2(box.position.x, box.position.z)
		var hi := Vector2(box.end.x, box.end.z)
		var mid := (lo + hi) / 2.0
		var spots: Array[Vector2] = [Vector2(lo.x - RADIUS, mid.y), Vector2(hi.x + RADIUS, mid.y),
				Vector2(mid.x, lo.y - RADIUS), Vector2(mid.x, hi.y + RADIUS)]
		for corner: Vector2 in [lo, hi, Vector2(lo.x, hi.y), Vector2(hi.x, lo.y)]:
			spots.append(corner + (corner - mid).sign() * RADIUS / sqrt(2.0))
		for spot in spots:
			assert_true(spot.length() <= touch + 0.001, "%s within %.2f" % [spot, touch])
	assert_eq(CraftingStation.farthest_touch([] as Array[AABB], RADIUS), 0.0, "no colliders")


func test_validate_refuses_colliders_past_the_range() -> void:
	var defs := RecipeDefs.new()
	var station := defs.add_station("forge", "Forge")
	station.reach = 3.0
	station.colliders = boxes
	var db := ItemDatabase.new()
	var skills := TradeskillDefs.new()
	assert_eq(defs.validate(db, skills), PackedStringArray())
	station.reach = 2.0
	assert_eq(defs.validate(db, skills).size(), 1, "a player against it is out of range")
	station.reach = 3.0
	station.colliders = [AABB(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.0, 1.0))] as Array[AABB]
	assert_eq(defs.validate(db, skills).size(), 1, "a flat box")


func test_a_bot_stands_beside_it_on_its_side() -> void:
	var spots := CraftingStation.stand_spots(boxes, RADIUS)
	assert_eq(spots.size(), 4)
	var area := CraftingStation.footprint(boxes)
	assert_true(area.is_equal_approx(Rect2(-1.75, -0.88, 3.29, 1.5)), "footprint %s" % area)
	for spot in spots:
		assert_false(area.grow(RADIUS).has_point(spot), "%s clear of the collider" % spot)
		assert_true(spot.length() + 0.35 <= 3.0 * 0.95, "%s (and around it) within range" % spot)
	# Turned with the marker: a station facing +X (its front, +Z, toward world -X).
	var station := CraftingStation.new(0, "forge", Vector3(10.0, 0.0, 20.0), Vector2(0.0, 1.0))
	var front := station.stand_spot(boxes, RADIUS, Vector3(0.0, 0.0, 20.0))
	assert_true(front.x < 10.0 - 0.62 - RADIUS, "from world -X it stands at the front: %s" % front)
	var back := station.stand_spot(boxes, RADIUS, Vector3(30.0, 0.0, 20.0))
	assert_true(back.x > 10.0 + 0.88 + RADIUS, "from world +X behind it: %s" % back)
	assert_eq(CraftingStation.stand_spots([] as Array[AABB], RADIUS), [Vector2.ZERO] as Array[Vector2])


func test_the_maps_forges_turn_about_y_only() -> void:
	# hulls derives the front from +X: right only for a marker turned about y.
	for path in ["res://game/maps/ashvale.tscn", "res://game/maps/test_map.tscn"]:
		var map := (load(path) as PackedScene).instantiate()
		var stations := map.get_node("Stations")
		assert_true(stations.get_child_count() > 0, path)
		for marker: Node3D in stations.get_children():
			var basis := marker.transform.basis
			var facing := CraftingStation.facing_of(basis)
			var front := Vector3(-facing.y, 0.0, facing.x)
			assert_true(front.distance_to(basis.z.normalized()) < 0.001, "%s %s: front is +Z" % [path, marker.name])
			assert_true(basis.y.is_equal_approx(Vector3.UP), "%s %s upright" % [path, marker.name])
		map.free()


func test_the_forge_panel_has_one_width_that_fits() -> void:
	var gap := ForgeResources.WIDTH + CraftingPanel.PAIR_GAP
	assert_eq(CraftingPanel.panel_width(1920.0), CraftingPanel.MAX_PANEL_WIDTH, "1080p: the widest")
	# 1280x720 at UI scale 1.5 is 853 px of UI.
	var small := 1280.0 / 1.5
	var width := CraftingPanel.panel_width(small)
	assert_true(width + gap <= small - 2.0 * CraftingPanel.SCREEN_MARGIN, "fits beside the materials at 720p x 1.5")
	assert_true(width >= CraftingPanel.MIN_PANEL_WIDTH)
	assert_eq(width, floorf(width), "whole pixels")
	assert_true(CraftingPanel.panel_width(1280.0) <= CraftingPanel.MAX_PANEL_WIDTH)
	assert_eq(CraftingPanel.panel_width(300.0), CraftingPanel.MIN_PANEL_WIDTH, "never narrower")
