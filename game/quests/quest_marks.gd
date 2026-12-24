class_name QuestMarks
extends Node3D
## World/Interact/Marks (client only, drawing only): a gold QuestMark in the
## world over every object the local quests want used now (the great brazier)
## and every standing target an open objective's `place` names (the training
## dummy); and the body lying at an object that is one (the fallen Husk:
## QuestInteractable.body_kind), there while it's wanted.

## Seconds between looks at what the quests want.
const REFRESH := 0.25
## Meters above the ground: over an object, over a body on the ground, and over
## a standing target (above its name and damage readout).
const OBJECT_HEIGHT := 2.2
const BODY_HEIGHT := 1.6
const TARGET_HEIGHT := 3.4
## Bigger than an NPC's mark: these have no "!" or "?" over them.
const SCALE := 1.8

## Set by InteractSystem before adding this node.
var interact: InteractSystem

var _timer := 0.0
## Key (an object's id, a spawn marker's name) -> the node holding its mark.
var _shown: Dictionary[String, Node3D] = {}
## Bodies lying at an object, posed every frame.
var _bodies: Dictionary[String, Enemy] = {}


func _process(delta: float) -> void:
	for body: Enemy in _bodies.values():
		body.show_as_body()
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH
	var wanted: Dictionary[String, Vector3] = {}
	for id in interact.quest_wanted_ids():
		var object := interact.get_object(id)
		if object:
			wanted[id] = object.position
	var objects := wanted.size()
	for marker in _standing_targets():
		wanted[String(marker.name)] = marker.global_position
	for key: String in _shown.keys():
		if not wanted.has(key):
			_shown[key].queue_free()
			_shown.erase(key)
			_bodies.erase(key)
	for i in wanted.size():
		var key: String = wanted.keys()[i]
		if not _shown.has(key):
			_add(key, wanted[key], interact.get_object(key) if i < objects else null)


## The spawn markers of the enemies that never move and an open objective's
## place names.
func _standing_targets() -> Array[Marker3D]:
	var out: Array[Marker3D] = []
	var rules := interact.quests.local if interact.quests else null
	if rules == null or interact.spawns == null:
		return out
	for objective in rules.open_objectives():
		var kind := str(objective.place.get("enemy", ""))
		if kind.is_empty() or not EnemyParams.for_kind(kind).stationary:
			continue
		for marker in interact.spawns.get_children():
			if marker is Marker3D and str(marker.get_meta("kind", "")) == kind:
				out.append(marker)
	return out


## `object`: null for a standing target.
func _add(key: String, at: Vector3, object: QuestInteractable) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = at
	var mark := QuestMark.new()
	mark.height = OBJECT_HEIGHT if object else TARGET_HEIGHT
	mark.scale = Vector3.ONE * SCALE
	holder.add_child(mark)
	_shown[key] = holder
	if object == null or object.body_kind.is_empty():
		return
	mark.height = BODY_HEIGHT
	var body: Enemy = load("res://game/enemy/enemy.tscn").instantiate()
	body.kind = object.body_kind
	body.collision_layer = 0
	body.collision_mask = 0
	holder.add_child(body)
	_bodies[key] = body
