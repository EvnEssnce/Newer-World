class_name QuestTargets
extends RefCounted
## Where the tracked quests send you, for the minimap and the full map: a
## place per unfinished objective of each quest's current step. Pure (the
## caller hands in the map's places), unit tested (tests/test_quest_targets.gd).
##
## Per objective kind: talk, deliver and the final hand-in = the NPC; interact
## = the object, or the source object that hands out its item while the bag
## holds none; defend = its event's spot; reach = the place with its radius;
## kill and quest_drop = the spots of the enemies that count; gather = the
## nearest node with something left (or, for skinning, the animals' spots);
## craft = the nearest station. An objective with a `place` (Ember, Rebirth:
## they name none themselves) = that. While no main story quest is under way,
## `next_main` = the NPC who gives the next one.
##
## Enemies that count in several spots: every spot in the same region as the
## one nearest you, so a "slay Husks" quest marks this region's Husks, not the
## whole world's.

## Meters round a group of enemy spawns that its circle adds.
const SPAWN_MARGIN := 8.0


## One marked place.
class Target:
	extends RefCounted
	var quest_id := ""
	## World x, z.
	var pos := Vector2.ZERO
	## Meters: how big the place is (0 = a spot).
	var radius := 0.0
	## Part of the main story (drawn bigger).
	var main := false


## What a map has to be sent to (MapSource fills it once), and what changes.
class Places:
	extends RefCounted
	## NPC id -> x, z.
	var npcs := {}
	## Quest interactable id -> x, z.
	var objects := {}
	## Source objects (interactables.cfg [source_<id>]): object id -> item id.
	var sources := {}
	## Enemy spawns: {pos, kind, camp, marker (node name)}.
	var spawns: Array[Dictionary] = []
	## Meters: spawns of one kind with no camp this near are one group.
	var merge := 30.0
	## Enemy kind -> the gathering skill its body gives (skinning).
	var skinnable := {}
	## Gather nodes: {pos, kind, skill, available}.
	var nodes: Array[Dictionary] = []
	## Crafting stations (x, z).
	var stations := PackedVector2Array()
	## Each station's kind (data/stations.cfg), by the same index.
	var station_kinds := PackedStringArray()
	## x, z -> the region there (any value that compares; null = none).
	var region_of := Callable()
	## Item id -> how many the bag holds.
	var held := Callable()


## The stations where craft objective target `recipe_id` is made (a target that
## names no recipe, any gear of a slot and tier: the Forge).
static func stations_for(places: Places, recipe_id: String) -> PackedVector2Array:
	var recipe := RecipeDefs.current().get_recipe(recipe_id)
	var kind := recipe.station if recipe else "forge"
	var out := PackedVector2Array()
	for i in places.stations.size():
		if i >= places.station_kinds.size() or places.station_kinds[i] == kind:
			out.append(places.stations[i])
	return out


## The places for quests `ids` (in that order) as seen from `from` (x, z).
## One quest never lists the same place twice.
static func find(rules: QuestRules, ids: PackedStringArray, places: Places,
		from: Vector2) -> Array[Target]:
	var out: Array[Target] = []
	for id in ids:
		var entry: QuestRules.Active = rules.active.get(id)
		var quest := rules.defs.get_quest(id)
		var step := quest.step(entry.step) if entry and quest else null
		if step == null:
			continue
		var seen := {}
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if i < entry.counts.size() and entry.counts[i] >= objective.count:
				continue
			for target in _of(objective, rules.defs, places, from):
				if seen.has(target.pos):
					continue
				seen[target.pos] = true
				target.quest_id = id
				target.main = quest.main
				out.append(target)
	return out


## The NPC who gives the next main story quest (QuestRules.next_main), or none.
static func next_main(rules: QuestRules, places: Places) -> Array[Target]:
	var id := rules.next_main()
	if id.is_empty():
		return []
	var out := _spot(places.npcs, rules.defs.get_quest(id).giver)
	for target in out:
		target.quest_id = id
		target.main = true
	return out


static func _of(o: QuestDefs.Objective, defs: QuestDefs, places: Places, from: Vector2) -> Array[Target]:
	if o.place.has("enemy"):
		return _spawns(places, from, func(spawn: Dictionary) -> bool:
			return spawn["kind"] == o.place["enemy"])
	if o.place.has("npc"):
		return _spot(places.npcs, o.place["npc"])
	if o.place.has("x"):
		return [_target(Vector2(o.place["x"], o.place["z"]), float(o.place.get("radius", 0.0)))]
	match o.kind:
		QuestDefs.TALK, QuestDefs.DELIVER:
			return _spot(places.npcs, o.target)
		QuestDefs.INTERACT:
			if not o.item.is_empty() and places.held.is_valid() and int(places.held.call(o.item)) < 1:
				for object_id: String in places.sources:
					if places.sources[object_id] == o.item:
						return _spot(places.objects, object_id)
			return _spot(places.objects, o.target)
		QuestDefs.DEFEND:
			var event: DefendEvent.Def = defs.defends.get(o.target)
			return _spot(places.objects, event.at) if event else [] as Array[Target]
		QuestDefs.REACH:
			return [_target(Vector2(o.x, o.z), o.radius)]
		QuestDefs.KILL, QuestDefs.QUEST_DROP:
			return _spawns(places, from, func(spawn: Dictionary) -> bool:
				return QuestRules.enemy_matches(o, spawn["kind"], spawn["camp"], spawn["marker"]))
		QuestDefs.GATHER:
			var animals := _spawns(places, from, func(spawn: Dictionary) -> bool:
				return places.skinnable.has(spawn["kind"]) \
						and o.target in [spawn["kind"], places.skinnable[spawn["kind"]]])
			return animals if not animals.is_empty() else _nearest_node(places, o.target, from)
		QuestDefs.CRAFT:
			return _nearest(stations_for(places, o.target), from)
	return []


static func _target(pos: Vector2, radius: float) -> Target:
	var target := Target.new()
	target.pos = pos
	target.radius = radius
	return target


## The place `id` names in `where`, or none on a map without it.
static func _spot(where: Dictionary, id: String) -> Array[Target]:
	if not where.has(id):
		return []
	return [_target(where[id], 0.0)]


static func _nearest(points: PackedVector2Array, from: Vector2) -> Array[Target]:
	var best := -1
	for i in points.size():
		if best < 0 or points[i].distance_squared_to(from) < points[best].distance_squared_to(from):
			best = i
	if best < 0:
		return []
	return [_target(points[best], 0.0)]


## The nearest node `wanted` (a node kind or its skill) names, one with
## something left if there is one.
static func _nearest_node(places: Places, wanted: String, from: Vector2) -> Array[Target]:
	var full := PackedVector2Array()
	var any := PackedVector2Array()
	for node in places.nodes:
		if wanted in [node["kind"], node["skill"]]:
			any.append(node["pos"])
			if node["available"]:
				full.append(node["pos"])
	return _nearest(any if full.is_empty() else full, from)


## The groups (MinimapMath.group_spawns) of the spawns `counts` accepts, in
## the region of the nearest one.
static func _spawns(places: Places, from: Vector2, counts: Callable) -> Array[Target]:
	var groups := MinimapMath.group_spawns(places.spawns.filter(counts), places.merge)
	if groups.is_empty():
		return []
	var nearest := groups[0]
	for group in groups:
		if from.distance_squared_to(group["pos"]) < from.distance_squared_to(nearest["pos"]):
			nearest = group
	var out: Array[Target] = []
	for group in groups:
		if not places.region_of.is_valid() \
				or places.region_of.call(group["pos"]) == places.region_of.call(nearest["pos"]):
			out.append(_target(group["pos"], float(group["reach"]) + SPAWN_MARGIN))
	return out


## True if no other target of target `i`'s quest is nearer `from` (x, z).
static func is_nearest(targets: Array[Target], i: int, from: Vector2) -> bool:
	for j in targets.size():
		if j != i and targets[j].quest_id == targets[i].quest_id \
				and targets[j].pos.distance_squared_to(from) < targets[i].pos.distance_squared_to(from):
			return false
	return true
