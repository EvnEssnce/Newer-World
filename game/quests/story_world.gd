class_name StoryWorld
extends Node
## World/StoryWorld, on clients only: how the world looks to this player as
## their quests change it (drawing only: nothing is sent, nothing collides
## differently, and two players side by side can each see their own).
##
## A stream (Terrain/Streams/<name>) or a head gate (a MapProp) with
## metadata/after_quest = a quest id and metadata/after_step = N runs, or stands
## open, once the local player has done that quest's step N or completed it;
## until then the stream's bed is dry and the gate shut. A change seen happening
## takes RISE seconds; one already true on joining is simply so.

## Seconds the water takes to come up and the gate to lift.
const RISE := 7.0
## Seconds after the World appears before a bed runs dry: the map's picture
## (MapImage) is taken first, with the river on it.
const SETTLE := 1.0

var quests: QuestSystem
var map: GameMap

class Change:
	var quest_id := ""
	var step := 0
	## The stream's index, or -1; the gate, or null.
	var stream := -1
	var gate: MapProp
	var amount := -1.0

var _changes: Array[Change] = []
var _water: MapWater
var _shape: TerrainShape
var _age := 0.0


func _ready() -> void:
	_water = map.get_node_or_null("Water") as MapWater
	var terrain := map.get_node_or_null("Terrain") as Terrain
	if terrain == null:
		return
	_shape = terrain.shape()
	var streams := terrain.stream_nodes()
	for i in streams.size():
		if streams[i].has_meta("after_quest"):
			_add(streams[i]).stream = i
	var props := map.get_node_or_null("Props")
	for prop: Node in props.get_children() if props else []:
		if prop is MapProp and prop.has_meta("after_quest"):
			_add(prop).gate = prop


func _add(node: Node) -> Change:
	var change := Change.new()
	change.quest_id = str(node.get_meta("after_quest"))
	change.step = int(node.get_meta("after_step", 1))
	_changes.append(change)
	return change


## Whether `rules`' character has done step `step` (1 = the first) of quest
## `quest_id`, or all of it. Pure.
static func has_done(rules: QuestRules, quest_id: String, step: int) -> bool:
	if rules == null:
		return false
	return rules.is_completed(quest_id) \
			or (rules.is_active(quest_id) and rules.active[quest_id].step >= step)


func _process(delta: float) -> void:
	_age += delta
	if _age < SETTLE or quests == null or quests.local == null:
		return
	for change in _changes:
		var target := 1.0 if has_done(quests.local, change.quest_id, change.step) else 0.0
		var next := target if change.amount < 0.0 else move_toward(change.amount, target, delta / RISE)
		if next != change.amount:
			change.amount = next
			_draw(change)


func _draw(change: Change) -> void:
	if change.gate:
		change.gate.set_open(change.amount)
		return
	# Ripples, splashes and things afloat follow the surface being there.
	_shape.set_stream_dry(change.stream, change.amount < 0.5)
	if _water:
		_water.set_stream_flow(change.stream, change.amount, float(_shape.streams[change.stream][2]))
