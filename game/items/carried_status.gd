class_name CarriedStatus
## A status a carried item keeps on whoever holds it (items.cfg `carry_status`:
## the Frozen Heartcore's Heavy Cold, a slow; design/quests.md 2.5). The
## server checks every loot.cfg [carried] check_interval s (World.
## _step_carried_statuses) and applies, refreshes or removes the status; each
## is a server event (PlayerState.apply_status / remove_status), so the
## client's prediction takes it without a correction. Pure, unit tested
## (tests/test_carried_status.gd).

## Nothing to do.
const NONE := 0
## Apply it, or refresh its time to full.
const APPLY := 1
## Take it off (the item left the bag).
const REMOVE := 2


## Every status id some item carries (item id -> status id), each once.
static func carried_status_ids(carry: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for item_id: String in carry:
		var status := str(carry[item_id])
		if not status.is_empty() and not result.has(status):
			result.append(status)
	return result


## The status ids the bag's items (`item_ids`, one per bag slot) carry.
static func wanted(item_ids: PackedStringArray, carry: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for item_id in item_ids:
		var status := str(carry.get(item_id, ""))
		if not status.is_empty() and not result.has(status):
			result.append(status)
	return result


## What to do with one carried status: `wanted` = the bag holds an item
## carrying it, `has` / `ticks_left` = the player's status now,
## `duration_ticks` = its full time. While wanted it is applied when missing
## and refreshed once less than half its time is left (so a refresh, a server
## event, comes every half duration, not every check); unwanted it comes off.
## Nothing while dead (statuses were cleared; it comes back after the revive).
static func action(wanted: bool, has: bool, ticks_left: int, duration_ticks: int, dead: bool) -> int:
	if dead:
		return NONE
	if wanted:
		return APPLY if not has or ticks_left * 2 < duration_ticks else NONE
	return REMOVE if has else NONE
