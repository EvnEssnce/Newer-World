extends TestCase
## PropMeshes: every prop kind's model against its collider box, seeding, and
## the brazier's fire.

const SIZES := {
	"brazier": Vector3(1.2, 1.0, 1.2),
	"standing_stone": Vector3(0.9, 3.2, 0.9),
	"ruin_wall": Vector3(6.0, 2.4, 0.8),
	"ruin_pillar": Vector3(1.0, 3.4, 1.0),
	"crate": Vector3(0.9, 0.8, 0.9),
	"barrel": Vector3(0.7, 1.0, 0.7),
	"fence": Vector3(5.0, 1.1, 0.16),
	"stall": Vector3(3.0, 2.6, 1.6),
	"sundial": Vector3(3.2, 15.0, 3.2),
	"block": Vector3(8.0, 5.0, 1.5),
	"ramp": Vector3(3.0, 4.0, 10.0),
	"plank_ramp": Vector3(3.0, 1.5, 5.0),
	"planks": Vector3(3.0, 1.8, 18.0),
	"pole": Vector3(0.3, 4.0, 0.3),
	"snag": Vector3(0.6, 6.0, 0.6),
	"head_gate": Vector3(0.8, 2.6, 7.0),
}


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _bounds(verts: PackedVector3Array) -> AABB:
	var box := AABB(verts[0], Vector3.ZERO)
	for p in verts:
		box = box.expand(p)
	return box


func test_every_kind_has_a_size_here() -> void:
	for kind in PropMeshes.KINDS:
		assert_true(SIZES.has(kind), kind)


func test_every_kind_stands_in_its_box() -> void:
	for kind: String in SIZES:
		var size: Vector3 = SIZES[kind]
		for seed_value in [1, 2, 77]:
			var mesh := PropMeshes.build(kind, size, seed_value)
			var verts := _vertices(mesh)
			assert_true(verts.size() >= 36 and verts.size() % 3 == 0, "%s: whole triangles" % kind)
			var box := _bounds(verts)
			var label := "%s (seed %d): %s" % [kind, seed_value, box]
			assert_true(box.position.y >= -PropMeshes.BURY - 0.001, label + " not deeper than BURY")
			assert_true(box.end.y <= size.y + 0.06, label + " not above the box")
			assert_true(box.end.y >= size.y - 0.45, label + " reaches near the top")
			for axis in [0, 2]:
				assert_true(box.position[axis] >= -size[axis] / 2.0 - PropMeshes.OUTSIDE, label + " inside OUTSIDE")
				assert_true(box.end[axis] <= size[axis] / 2.0 + PropMeshes.OUTSIDE, label + " inside OUTSIDE")


func test_stone_and_posts_reach_below_the_ground() -> void:
	for kind in ["brazier", "standing_stone", "ruin_wall", "ruin_pillar", "fence", "stall", "sundial", "head_gate"]:
		var box := _bounds(_vertices(PropMeshes.build(kind, SIZES[kind], 3)))
		assert_almost(box.position.y, -PropMeshes.BURY, 0.06, kind)


func test_crates_and_barrels_sit_on_the_ground() -> void:
	for kind in ["crate", "barrel"]:
		var box := _bounds(_vertices(PropMeshes.build(kind, SIZES[kind], 3)))
		assert_almost(box.position.y, 0.0, 0.001, kind)
		assert_almost(box.end.y, SIZES[kind].y, 0.001, kind)


func test_normals_are_unit_length() -> void:
	for kind: String in SIZES:
		var normals: PackedVector3Array = PropMeshes.build(kind, SIZES[kind], 5).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		for i in range(0, normals.size(), 7):
			assert_almost(normals[i].length(), 1.0, 0.001, kind)


func test_seeds_vary_the_model_and_repeat_it() -> void:
	for kind in ["standing_stone", "ruin_wall", "ruin_pillar"]:
		var a := _vertices(PropMeshes.build(kind, SIZES[kind], 10))
		assert_eq(a, _vertices(PropMeshes.build(kind, SIZES[kind], 10)), kind + " same seed")
		assert_true(a != _vertices(PropMeshes.build(kind, SIZES[kind], 11)), kind + " another seed")


func test_fences_have_a_post_about_every_two_metres() -> void:
	# Each post's pointed top is the highest point around it: count the tips.
	for length: float in [2.0, 5.0, 9.0]:
		var verts := _vertices(PropMeshes.build("fence", Vector3(length, 1.1, 0.16), 4))
		var tips := {}
		for p in verts:
			if p.y > 1.1 - 0.12 - 0.08 + 0.1:
				tips[snappedf(p.x, 0.01)] = true
		assert_eq(tips.size(), maxi(2, int(ceil(length / 1.8)) + 1), "%.0f m" % length)


func test_the_brazier_fire_rises_from_the_bowl() -> void:
	var box := _bounds(_vertices(PropMeshes.brazier_fire(SIZES["brazier"], 2)))
	assert_true(box.position.y >= -0.15 and box.position.y < 0.0, "coals sit in the bowl: %s" % box)
	assert_true(box.end.y > 0.5 and box.end.y < 1.0, "flames above it: %s" % box)
	assert_true(box.size.x <= SIZES["brazier"].x, "inside the rim")


# --- Ruin wall colliders -------------------------------------------------------

const RUIN_SIZES: Array[Vector3] = [Vector3(6.0, 2.4, 0.8), Vector3(5.0, 1.6, 0.8),
	Vector3(3.3, 0.4, 0.7), Vector3(9.1, 3.1, 1.0)]
const RUIN_SEEDS := [1, 2, 77, -1293, 1599, 3, 40000]


func _whole_q(value: float) -> bool:
	return is_equal_approx(value * PropMeshes.Q, round(value * PropMeshes.Q))


## The model's highest point over x (blocks and moss; the ground footing
## and fallen blocks lie lower), sampled just inside [x0, x1].
func _drawn_top(verts: PackedVector3Array, x0: float, x1: float) -> float:
	var top := 0.0
	for i in range(0, verts.size(), 3):
		var lo := minf(verts[i].x, minf(verts[i + 1].x, verts[i + 2].x))
		var hi := maxf(verts[i].x, maxf(verts[i + 1].x, verts[i + 2].x))
		if hi > x0 + 0.02 and lo < x1 - 0.02:
			top = maxf(top, maxf(verts[i].y, maxf(verts[i + 1].y, verts[i + 2].y)))
	return top


func test_ruin_wall_colliders_stay_in_the_footprint_on_whole_steps() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var label := "%s seed %d" % [size, seed_value]
			var boxes := PropMeshes.ruin_wall_blocks(size, seed_value)
			assert_true(boxes.size() >= 1, label)
			for box in boxes:
				assert_true(box.position.x >= -size.x / 2.0 and box.end.x <= size.x / 2.0, label + " x")
				assert_true(box.position.z >= -size.z / 2.0 and box.end.z <= size.z / 2.0, label + " z")
				assert_eq(box.position.y, 0.0, label + " from the ground")
				assert_true(box.size.x > 0.0 and box.size.y > 0.0 and box.size.z > 0.0, label + " not empty")
				assert_true(box.end.y <= size.y, label + " not above the box")
				for value in [box.position.x, box.position.z, box.size.x, box.size.y, box.size.z]:
					assert_true(_whole_q(value), "%s: %f in whole 1/Q m" % [label, value])


func test_ruin_wall_colliders_cover_the_whole_length_at_the_base() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var boxes := PropMeshes.ruin_wall_blocks(size, seed_value)
			var x := boxes[0].position.x
			assert_true(x <= -size.x / 2.0 + 1.0 / PropMeshes.Q, "starts at the left end")
			for box in boxes:
				assert_eq(box.position.x, x, "%s seed %d: no gap at %f" % [size, seed_value, x])
				x = box.end.x
			assert_true(x >= size.x / 2.0 - 1.0 / PropMeshes.Q, "reaches the right end")


func test_ruin_wall_colliders_never_rise_above_the_drawn_top() -> void:
	for size in RUIN_SIZES:
		for seed_value in RUIN_SEEDS:
			var verts := _vertices(PropMeshes.build("ruin_wall", size, seed_value))
			for box in PropMeshes.ruin_wall_blocks(size, seed_value):
				var drawn := _drawn_top(verts, box.position.x, box.end.x)
				var label := "%s seed %d at %.2f..%.2f" % [size, seed_value, box.position.x, box.end.x]
				assert_true(box.end.y <= drawn + 0.001, label + ": %.3f over %.3f" % [box.end.y, drawn])
				# And no lower than the stone everywhere under it (a course less a joint).
				assert_true(box.end.y >= drawn - 0.08, label + ": %.3f well under %.3f" % [box.end.y, drawn])


func test_ruin_wall_colliders_step_down_at_the_break() -> void:
	# The bite takes the top courses somewhere: some piece is lower than the wall.
	var stepped := 0
	for seed_value in RUIN_SEEDS:
		var lowest := 99.0
		for box in PropMeshes.ruin_wall_blocks(Vector3(6.0, 2.4, 0.8), seed_value):
			lowest = minf(lowest, box.end.y)
		if lowest < 2.4 - 0.4:
			stepped += 1
	assert_eq(stepped, RUIN_SEEDS.size())


func test_ruin_wall_colliders_repeat_for_a_seed() -> void:
	var size := Vector3(6.0, 2.4, 0.8)
	assert_eq(PropMeshes.ruin_wall_blocks(size, 9), PropMeshes.ruin_wall_blocks(size, 9))
	assert_true(PropMeshes.ruin_wall_blocks(size, 9) != PropMeshes.ruin_wall_blocks(size, 10), "seeds differ")


func test_other_props_collide_as_their_whole_box() -> void:
	var boxes := MapProp.colliders("crate", Vector3(0.9, 0.8, 0.7), 4)
	assert_eq(boxes.size(), 1)
	assert_eq(boxes[0], AABB(Vector3(-0.45, 0.0, -0.35), Vector3(0.9, 0.8, 0.7)))
	assert_eq(MapProp.colliders("ruin_wall", Vector3(6, 2.4, 0.8), 4), PropMeshes.ruin_wall_blocks(Vector3(6, 2.4, 0.8), 4))


## Planks collide as their deck only, along either axis: the water under them
## stays open.
func test_planks_collide_as_their_deck() -> void:
	for size: Vector3 in [Vector3(3.0, 1.8, 18.0), Vector3(18.0, 1.8, 3.0)]:
		var boxes := MapProp.colliders("planks", size, 4)
		assert_eq(boxes.size(), 1)
		assert_eq(boxes[0].size, Vector3(size.x, PropMeshes.DECK, size.z))
		assert_almost(boxes[0].end.y, size.y, 0.0001, "its top is the box's top")
		var drawn := _bounds(_vertices(PropMeshes.build("planks", size, 4)))
		assert_almost(drawn.size.x, size.x, 0.01)
		assert_almost(drawn.size.z, size.z, 0.01)


## A ramp collides as the wedge it's drawn as: level with its base at +Z, at
## its box's top at -Z, on whole 1/64 m.
func test_ramps_collide_as_their_wedge() -> void:
	for kind in ["ramp", "plank_ramp"]:
		var size: Vector3 = SIZES[kind]
		assert_true(MapProp.colliders(kind, size, 4).is_empty(), "no box")
		var hulls := MapProp.hulls(kind, size, 4)
		assert_eq(hulls.size(), 1)
		assert_eq(hulls[0].size(), 6)
		for p in hulls[0]:
			assert_true(_whole_q(p.x) and _whole_q(p.y) and _whole_q(p.z), str(p))
			assert_true(p.y == 0.0 or p.z == -size.z / 2.0, "the top edge is at the front")
		assert_eq(_bounds(hulls[0]), _bounds(_vertices(PropMeshes.build(kind, size, 4))), "the drawn wedge")


## The sundial collides as its plinth (the whole footprint) and its shaft,
## in whole 1/64 m, the shaft inside the drawn stone up to its top.
func test_sundial_colliders_fit_the_drawn_gnomon() -> void:
	for size: Vector3 in [Vector3(3.2, 15.0, 3.2), Vector3(2.4, 10.0, 2.6)]:
		var boxes := MapProp.colliders("sundial", size, 5)
		assert_eq(boxes.size(), 1 + PropMeshes.SUNDIAL_BANDS.size(), "plinth and shaft")
		for box in boxes:
			for v in [box.position.x, box.position.y, box.position.z, box.end.x, box.end.y, box.end.z]:
				assert_eq(v * PropMeshes.Q, roundf(v * PropMeshes.Q), "%s: whole 1/64 m" % box)
			assert_true(box.position.x >= -size.x / 2.0 - 0.001 and box.end.x <= size.x / 2.0 + 0.001, "%s in the footprint" % box)
			assert_true(box.end.y <= size.y, "%s under the top" % box)
		assert_almost(boxes[0].position.y, 0.0, 0.0001, "the plinth on the ground")
		for k in range(1, boxes.size()):
			assert_almost(boxes[k].position.y, boxes[k - 1].end.y, 0.0001, "each stretch on the one below")
		assert_true(boxes[boxes.size() - 1].end.y > size.y * 0.7, "the shaft reaches high")
		# Every corner of the shaft's boxes is inside the drawn stone: a ray out
		# from the axis at that height meets the model past it.
		var verts := _vertices(PropMeshes.build("sundial", size, 5))
		for k in range(1, boxes.size()):
			var shaft := boxes[k]
			for y in [shaft.position.y + 0.05, (shaft.position.y + shaft.end.y) / 2.0, shaft.end.y - 0.05]:
				for corner in [Vector3(shaft.end.x, 0, shaft.end.z), Vector3(shaft.position.x, 0, shaft.end.z)]:
					var drawn := _first_hit(verts, Vector3(0, y, 0), corner.normalized())
					assert_true(corner.length() <= drawn + 0.01, "%s at %.1f m: box corner %.2f, stone %.2f" % [size, y, corner.length(), drawn])


# --- Ruin pillar colliders -----------------------------------------------------

const PILLAR_SIZES: Array[Vector3] = [Vector3(1.0, 3.4, 1.0), Vector3(1.0, 2.2, 1.0),
	Vector3(1.4, 4.5, 1.2), Vector3(0.7, 1.6, 0.8)]


## The nearest triangle of `verts` a ray from `from` along `dir` hits, or INF.
func _first_hit(verts: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var nearest := INF
	for i in range(0, verts.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, verts[i], verts[i + 1], verts[i + 2])
		if hit != null:
			nearest = minf(nearest, ((hit as Vector3) - from).length())
	return nearest


## Each point of `hull` (nudged `inset` m toward the axis line through
## `a` and `b`, off the shape's own end faces) lies no farther from that axis
## than the first stone the model draws in its direction.
func _assert_inside_model(verts: PackedVector3Array, hull: PackedVector3Array, a: Vector3, b: Vector3,
		label: String) -> void:
	var axis := (b - a).normalized()
	var length := (b - a).length()
	for p in hull:
		var t := clampf((p - a).dot(axis), 0.01, length - 0.01)
		var on_axis := a + axis * t
		var out := p - a - axis * (p - a).dot(axis)
		var drawn := _first_hit(verts, on_axis, out.normalized())
		assert_true(out.length() <= drawn + 0.5 / PropMeshes.Q,
				"%s: %s is %.3f out, stone at %.3f" % [label, p, out.length(), drawn])


func test_ruin_pillar_colliders_are_on_whole_steps_and_repeat() -> void:
	for size in PILLAR_SIZES:
		for seed_value in RUIN_SEEDS:
			var label := "%s seed %d" % [size, seed_value]
			var plinth := PropMeshes.ruin_pillar_plinth(size, seed_value)
			for value in [plinth.position.x, plinth.position.z, plinth.size.x, plinth.size.y, plinth.size.z]:
				assert_true(_whole_q(value), "%s plinth: %f" % [label, value])
			for hull in PropMeshes.ruin_pillar_hulls(size, seed_value):
				assert_eq(hull.size(), 12, label)
				for p in hull:
					for axis in 3:
						assert_true(_whole_q(p[axis]), "%s: %s in whole 1/Q m" % [label, p])
			assert_eq(PropMeshes.ruin_pillar_hulls(size, seed_value), PropMeshes.ruin_pillar_hulls(size, seed_value))


func test_ruin_pillar_plinth_collider_fits_the_drawn_plinth() -> void:
	for size in PILLAR_SIZES:
		var plinth := PropMeshes.ruin_pillar_plinth(size, 4)
		assert_eq(plinth.position.y, 0.0)
		assert_true(plinth.position.x >= -size.x / 2.0 and plinth.end.x <= size.x / 2.0, "x")
		assert_true(plinth.position.z >= -size.z / 2.0 and plinth.end.z <= size.z / 2.0, "z")
		assert_true(plinth.size.x >= size.x - 2.0 / PropMeshes.Q, "nearly the whole width")
		assert_almost(plinth.end.y, float(PropMeshes.PILLAR_PLINTH) / PropMeshes.Q, 0.0001)
		# The drawn plinth's top is that high.
		var top := 0.0
		for p in _vertices(PropMeshes.build("ruin_pillar", size, 4)):
			if absf(p.x) > size.x / 2.0 - 0.01 and absf(p.z) <= size.z / 2.0 + 0.001:
				top = maxf(top, p.y)
		assert_almost(top, plinth.end.y, 0.0001, "drawn plinth top")


func test_ruin_pillar_column_stays_inside_the_drawn_stone() -> void:
	for size in PILLAR_SIZES:
		for seed_value in RUIN_SEEDS:
			var verts := _vertices(PropMeshes.build("ruin_pillar", size, seed_value))
			var hulls := PropMeshes.ruin_pillar_hulls(size, seed_value)
			for k in 2:
				var hull := hulls[k]
				var a := Vector3(0, hull[0].y, 0)
				var b := Vector3(0, hull[6].y, 0)
				_assert_inside_model(verts, hull, a, b, "%s seed %d hex %d" % [size, seed_value, k])


func test_ruin_pillar_column_fits_the_drums_closely() -> void:
	# About a quarter of the radius at most (a hex in an octagon) outside the column collider anywhere.
	for size in PILLAR_SIZES:
		var hull := PropMeshes.ruin_pillar_hulls(size, 3)[1]
		var apothem := Vector2(hull[0].x, hull[0].z).length() * 0.866
		var r := float(PropMeshes.ruin_pillar_layout(size, 3).radius) / PropMeshes.Q
		assert_true(r - apothem <= 0.27 * r, "%s: %.3f inside %.3f" % [size, apothem, r])
		# And up into the broken drum, under its lowest point.
		assert_true(hull[6].y >= size.y - 0.5, "%s: column top %.3f" % [size, hull[6].y])


func test_ruin_pillar_column_stops_under_the_break() -> void:
	for size in PILLAR_SIZES:
		for seed_value in RUIN_SEEDS:
			var top := PropMeshes.ruin_pillar_hulls(size, seed_value)[1][6].y
			var lowest_break := INF
			for p in _vertices(PropMeshes.build("ruin_pillar", size, seed_value)):
				if p.y > size.y - 0.48 and Vector2(p.x, p.z).length() < 0.5:
					lowest_break = minf(lowest_break, p.y)
			assert_true(top <= lowest_break, "%s seed %d: %.3f under %.3f" % [size, seed_value, top, lowest_break])


func test_odd_seeds_have_a_fallen_drum_collider_inside_the_drawn_one() -> void:
	for size in PILLAR_SIZES:
		for seed_value in RUIN_SEEDS:
			var hulls := PropMeshes.ruin_pillar_hulls(size, seed_value)
			var label := "%s seed %d" % [size, seed_value]
			assert_eq(hulls.size(), 3 if seed_value % 2 != 0 else 2, label)
			if hulls.size() < 3:
				continue
			var hull := hulls[2]
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			for i in 6:
				a += hull[i] / 6.0
				b += hull[i + 6] / 6.0
			assert_true(a.y > 0.0 and absf(a.y - b.y) < 0.001, label + ": lying level")
			var lowest := INF
			for p in hull:
				lowest = minf(lowest, p.y)
			assert_true(lowest >= 0.0 and lowest < 0.1, label + ": on the ground (%.3f)" % lowest)
			var verts := _vertices(PropMeshes.build("ruin_pillar", size, seed_value))
			_assert_inside_model(verts, hull, a, b, label + " fallen drum")


func test_fallen_drums_lie_in_several_directions() -> void:
	var directions := {}
	for seed_value in range(1, 80, 2):
		directions[PropMeshes.ruin_pillar_layout(Vector3(1, 3.4, 1), seed_value).fallen] = true
	assert_true(directions.size() >= 6, "%d directions" % directions.size())


func test_ruin_pillars_collide_as_plinth_and_hulls() -> void:
	var size := Vector3(1, 3.4, 1)
	assert_eq(MapProp.colliders("ruin_pillar", size, 5), [PropMeshes.ruin_pillar_plinth(size, 5)])
	assert_eq(MapProp.hulls("ruin_pillar", size, 5), PropMeshes.ruin_pillar_hulls(size, 5))
	assert_eq(MapProp.hulls("crate", Vector3.ONE, 5).size(), 0)
