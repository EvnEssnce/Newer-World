class_name Meals
extends RefCounted
## Cooked food: a resource with `eat_status` in data/items.cfg. Eating one (the
## bag's Eat button, LootSystem._request_eat, server) uses it up and puts its
## status (data/status_effects.cfg, meal=true) on you, in place of any other
## meal's: one meal at a time. Pure, unit tested (tests/test_cooking.gd).


## Why `item` can't be eaten now, or "". `combat_ticks`: PlayerState.combat_ticks.
static func eat_error(item: ItemDatabase.ItemDef, dead: bool, busy: bool, combat_ticks: int) -> String:
	if item == null or item.eat_status.is_empty():
		return "You can't eat that."
	if dead:
		return "You can't eat while defeated."
	if combat_ticks > 0:
		return "You can't eat in combat."
	if busy:
		return "Finish what you're doing first."
	return ""


## Server: puts the meal's status on `state`, taking off any other meal's.
## False if it couldn't be applied.
static func eat(item: ItemDatabase.ItemDef, state: PlayerState, params: PlayerParams) -> bool:
	var index := params.statuses.index_of(item.eat_status)
	if index < 0 or state.dead:
		return false
	for other in params.statuses.defs.size():
		var def := params.statuses.get_def(other)
		if other != index and def.meal and state.statuses.has(other):
			state.remove_status(other)
	return state.apply_status(params, index)


## What a meal's status does, in words: "+5% damage, for 15 min".
static func effect_text(def: StatusDef, tps: float) -> String:
	if def == null:
		return ""
	var parts := PackedStringArray()
	if def.damage_dealt != 0.0:
		parts.append("%+d%% damage" % roundi(def.damage_dealt * 100.0))
	if def.damage_taken != 0.0:
		parts.append("%+d%% damage taken" % roundi(def.damage_taken * 100.0))
	if def.health_regen != 0.0:
		parts.append("%+d%% health regeneration out of combat" % roundi(def.health_regen * 100.0))
	return "%s, for %s" % [", ".join(parts), time_text(def.duration_ticks / tps)]


## An item's effect in words ("" for one that isn't a meal).
static func item_text(item: ItemDatabase.ItemDef) -> String:
	if item == null or item.eat_status.is_empty():
		return ""
	var defs := StatusDefs.current()
	return effect_text(defs.get_def(defs.index_of(item.eat_status)), float(Engine.physics_ticks_per_second))


## A status's time: "4.2s" under a minute, else whole minutes, rounded up.
static func time_text(seconds: float) -> String:
	return "%.1fs" % seconds if seconds < 60.0 else "%d min" % ceili(seconds / 60.0)
