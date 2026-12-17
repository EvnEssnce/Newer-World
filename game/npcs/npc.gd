class_name Npc
extends RefCounted
## One placed NPC (a Marker3D under World/Map/Npcs, metadata/npc = its
## data/npcs.cfg id). NPCs have no state: every machine builds the same list
## from the level, so the id is all the network sends. Also which NPC F means
## (`pick`). Pure logic, unit tested (tests/test_npcs.gd).

## Meters above the feet the crosshair test aims at (about the chest).
const AIM_HEIGHT := 1.2

## Its NpcDefs id (also its id on the network and for quests).
var id := ""
## Feet, on the ground.
var position := Vector3.ZERO
## Facing (radians; the body faces -Z turned by it, like a player's yaw).
var yaw := 0.0


func _init(npc_id: String = "", at: Vector3 = Vector3.ZERO, facing: float = 0.0) -> void:
	id = npc_id
	position = at
	yaw = facing


## Whether `from` (feet) is within `reach` m of it, horizontally.
func in_reach(from: Vector3, reach: float) -> bool:
	return Vector2(from.x - position.x, from.z - position.z).length() <= reach


## Which NPC F means: of the NPCs within `reach` of `feet` whose chest is
## within `max_angle` (radians) of the crosshair (`aim_direction` from
## `aim_origin`), the one nearest it. "" if none.
static func pick(npcs: Array[Npc], reach: float, max_angle: float, feet: Vector3,
		aim_origin: Vector3, aim_direction: Vector3) -> String:
	var best := ""
	var best_angle := INF
	for npc in npcs:
		if not npc.in_reach(feet, reach):
			continue
		var to := npc.position + Vector3.UP * AIM_HEIGHT - aim_origin
		var angle := aim_direction.angle_to(to) if to.length() > 0.001 else 0.0
		if angle <= max_angle and angle < best_angle:
			best_angle = angle
			best = npc.id
	return best


## The NPCs placed by `markers` ([marker name, npc id, position, yaw] each),
## and what's wrong with them: an id `defs` doesn't know or one placed twice
## is left out. Returns [Array[Npc], PackedStringArray].
static func from_entries(entries: Array, defs: NpcDefs) -> Array:
	var npcs: Array[Npc] = []
	var problems := PackedStringArray()
	var seen := {}
	for entry: Array in entries:
		var npc_id := str(entry[1])
		if not defs.has_npc(npc_id):
			problems.append("Npcs: marker %s has unknown npc '%s'" % [entry[0], npc_id])
			continue
		if seen.has(npc_id):
			problems.append("Npcs: marker %s places '%s' a second time" % [entry[0], npc_id])
			continue
		seen[npc_id] = true
		npcs.append(Npc.new(npc_id, entry[2], entry[3]))
	return [npcs, problems]
