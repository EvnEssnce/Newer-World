extends TestCase
## Floating combat text placement (CombatTextLayout): a new label over a target
## takes the first slot clear of the labels still showing there.

const SPACING := Vector2(0.5, 0.25)
const RISE := 1.0  # m/s


func _layout() -> CombatTextLayout:
	return CombatTextLayout.new(SPACING, RISE)


func _clear(layout: CombatTextLayout, at: Vector2, live: Array[Vector3]) -> bool:
	return layout.clearance(at, live) >= 1.0 - CombatTextLayout.EPSILON


func test_first_label_goes_in_the_centre() -> void:
	var none: Array[Vector3] = []
	assert_eq(_layout().place(none), Vector2.ZERO)


func test_a_label_that_has_risen_clear_leaves_the_centre_free() -> void:
	# Risen for 0.3 s at 1 m/s: 0.3 m up, more than a line (0.25).
	var live: Array[Vector3] = [Vector3(0.0, 0.0, 0.3)]
	assert_eq(_layout().place(live), Vector2.ZERO)


func test_an_overlapping_label_pushes_the_new_one_beside_it() -> void:
	var live: Array[Vector3] = [Vector3(0.0, 0.0, 0.05)]
	assert_eq(_layout().place(live), Vector2(-0.5, 0.0), "the left slot, one spacing over")


func test_fills_both_sides_then_a_row_up() -> void:
	var layout := _layout()
	var live: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(-0.5, 0.0, 0.0)]
	assert_eq(layout.place(live), Vector2(0.5, 0.0), "the right slot")
	live.append(Vector3(0.5, 0.0, 0.0))
	assert_eq(layout.place(live), Vector2(0.0, 0.25), "a row up")


func test_a_row_up_counts_the_rise_of_the_labels_below() -> void:
	# The bottom row has risen 0.1 m: one row up (0.25) is only 0.15 m above it,
	# so the next clear slot is two rows up.
	var live: Array[Vector3] = [Vector3(0.0, 0.0, 0.1), Vector3(-0.5, 0.0, 0.1),
			Vector3(0.5, 0.0, 0.1)]
	var layout := _layout()
	var at := layout.place(live)
	assert_eq(at, Vector2(0.0, 0.5))
	assert_true(_clear(layout, at, live))


func test_steady_hits_never_overlap() -> void:
	# A hit every 0.1 s (a multi-hit ability, a bleed): each new label is clear
	# of every label still showing.
	var layout := _layout()
	var live: Array[Vector3] = []
	for hit in 12:
		for i in live.size():
			live[i].z += 0.1
		var at := layout.place(live)
		assert_true(_clear(layout, at, live), "hit %d at %s overlaps %s" % [hit, at, live])
		live.append(Vector3(at.x, at.y, 0.0))


func test_all_slots_taken_picks_the_least_overlapped() -> void:
	var layout := _layout()
	var live: Array[Vector3] = []
	for slot in CombatTextLayout.SLOTS:
		var at := slot * SPACING
		# Every slot holds a fresh label, except the right one's has risen 0.2 m.
		live.append(Vector3(at.x, at.y, 0.2 if slot == Vector2(1.0, 0.0) else 0.0))
	assert_eq(layout.place(live), Vector2(0.5, 0.0), "the slot whose label moved furthest away")
