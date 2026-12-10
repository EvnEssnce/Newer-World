class_name CombatTextLayout
extends RefCounted
## Where a new floating combat text label goes over one target so it doesn't
## overlap a label still showing there (HitFeedback). Every label rises at the
## same speed from where it was placed, so a live label stands at its placement
## offset plus age x rise speed. A new label takes the first of a small fixed set
## of slots (centre, then beside, then a row up) clear of every live label;
## when none is clear, the slot that overlaps least. Pure, unit tested.

## Candidate placements in label space (x along the screen, y up), as multiples
## of `spacing`, tried in this order.
const SLOTS: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(-1.0, 0.0), Vector2(1.0, 0.0),
	Vector2(0.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0),
	Vector2(0.0, 2.0),
]
## Slack so labels exactly one spacing apart count as clear.
const EPSILON := 0.001

## Meters between slots: x = a label's width to clear, y = its line height.
var spacing := Vector2(0.55, 0.24)
## Meters per second every label rises.
var rise_speed := 1.0


func _init(slot_spacing: Vector2 = Vector2(0.55, 0.24), rise_speed_m_s: float = 1.0) -> void:
	spacing = slot_spacing
	rise_speed = rise_speed_m_s


## The offset (meters, x along the screen, y up) for a new label, given the
## live ones: one Vector3 each, (offset x, offset y, seconds it has risen).
func place(live: Array[Vector3]) -> Vector2:
	var best := Vector2.ZERO
	var best_gap := -1.0
	for slot in SLOTS:
		var offset := slot * spacing
		var gap := clearance(offset, live)
		if gap >= 1.0 - EPSILON:
			return offset
		if gap > best_gap:
			best_gap = gap
			best = offset
	return best


## How clear a label placed at `offset` now is of the live ones: per live label,
## the larger of the horizontal and vertical gaps in spacings (1 or more = no
## overlap); the smallest of those. INF with no live labels.
func clearance(offset: Vector2, live: Array[Vector3]) -> float:
	var gap := INF
	for label in live:
		var at := Vector2(label.x, label.y + label.z * rise_speed)
		var d := (offset - at).abs()
		gap = minf(gap, maxf(d.x / spacing.x, d.y / spacing.y))
	return gap
