extends TestCase
## StatusMarker's pure rules: which status a mark ring shows (the first with a
## marker_color) and when a vanished mark ended early (a pop) rather than ran out.

const TPS := 60


func test_shows_the_first_status_with_a_marker() -> void:
	var defs := _defs()
	var statuses := StatusEffects.new()
	assert_eq(StatusMarker.marked_index(statuses, defs), -1, "nothing on it")
	statuses.apply(defs, 0)
	assert_eq(StatusMarker.marked_index(statuses, defs), -1, "a status without a marker")
	statuses.apply(defs, 1, 1, -1, 7)
	assert_eq(StatusMarker.marked_index(statuses, defs), 1, "the marked one")
	statuses.remove(1)
	assert_eq(StatusMarker.marked_index(statuses, defs), -1, "gone again")


func test_a_mark_gone_with_time_left_ended_early() -> void:
	assert_true(StatusMarker.ended_early(TPS * 3, TPS), "used up with 3 s left")
	assert_false(StatusMarker.ended_early(3, TPS), "a few ticks left: it ran out")
	assert_false(StatusMarker.ended_early(0, TPS))


func _defs() -> StatusDefs:
	var defs := StatusDefs.new()
	var bleed := StatusDef.new()
	bleed.id = "bleed"
	bleed.category = StatusDef.CATEGORY_DEBUFF
	bleed.duration_ticks = 300
	bleed.max_stacks = 3
	defs.add(bleed)
	var sapped := StatusDef.new()
	sapped.id = "sapped"
	sapped.category = StatusDef.CATEGORY_DEBUFF
	sapped.duration_ticks = 360
	sapped.max_stacks = 1
	sapped.marked_bonus = 0.4
	sapped.marker_color = Color(0.45, 1.0, 0.55, 1.0)
	defs.add(sapped)
	return defs
