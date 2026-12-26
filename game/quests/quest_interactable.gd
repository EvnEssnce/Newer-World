class_name QuestInteractable
extends RefCounted
## One quest interactable (a Marker3D under World/Map/Interactables: a brazier
## to kneel at, a body to look over): its id (what quests' "interact"
## objectives name, and what the network sends), where it is, the prompt's
## verb and name, and its cast time. Every machine builds the same list from
## the level; nothing else is sent. Also the rules (data/interactables.cfg
## [rules], `Settings`), which one F means (`pick`, only among those the
## player's quests want), why a use can't start (`start_error`) and what stops
## one under way (`interruption`). Pure logic, unit tested
## (tests/test_interactables.gd). InteractSystem runs it.

## data/interactables.cfg sections [source_<object id>]: what a use hands out.
const SOURCE_PREFIX := "source_"
## [note_<object id>]: words to read once a use is done.
const NOTE_PREFIX := "note_"

## Meters above the marker the crosshair test aims at (about a brazier's bowl).
const AIM_HEIGHT := 0.8

const UNKNOWN := "There's nothing to use there."
const DEFEATED := "You can't do that while defeated."
const NOT_WANTED := "You have no reason to use that now."
const BUSY := "Finish what you're doing first."
const IN_COMBAT := "Not while in combat."
const INTERRUPTED := "Interrupted."
const HIT := "Interrupted: you were hit."
const COMBAT_STARTED := "Interrupted: you're in combat."
const MOVED := "Cancelled: you moved."


## data/interactables.cfg [rules]. Tests build one by hand.
class Settings:
	extends RefCounted
	## Meters (horizontal) a use can start from; the server adds range_tolerance.
	var range := 3.0
	var range_tolerance := 1.0
	## Radians from the crosshair an interactable may be for F.
	var aim_angle := deg_to_rad(45.0)
	## Seconds a use takes when the marker doesn't say.
	var cast_time := 3.0
	## The pose (a PlayerState.GATHER_ANIMS name; "" = none).
	var animation := "recall"
	var verb := "Use"
	var out_of_combat := false
	## Source objects ([source_<object id>] sections): object id -> the item a
	## use hands out (QuestRules.wanted_interactables: only while an open
	## objective names it and the bag holds none), and the feed line as it does.
	var sources: Dictionary = {}
	var source_texts: Dictionary = {}
	## [note_<object id>]: object id -> [title, PackedStringArray of lines].
	var notes: Dictionary = {}

	static func from_tuning() -> Settings:
		var s := Settings.new()
		if not Tuning.has_file("interactables"):
			return s
		s.range = float(Tuning.get_value("interactables", "rules", "range"))
		s.range_tolerance = float(Tuning.get_value("interactables", "rules", "range_tolerance"))
		s.aim_angle = deg_to_rad(float(Tuning.get_value("interactables", "rules", "aim_angle")))
		s.cast_time = float(Tuning.get_value("interactables", "rules", "cast_time"))
		s.animation = str(Tuning.get_value("interactables", "rules", "animation"))
		s.verb = str(Tuning.get_value("interactables", "rules", "verb"))
		s.out_of_combat = bool(Tuning.get_value("interactables", "rules", "out_of_combat"))
		for section in Tuning.get_sections("interactables"):
			if section.begins_with(SOURCE_PREFIX):
				var object_id := section.trim_prefix(SOURCE_PREFIX)
				s.sources[object_id] = str(Tuning.get_value("interactables", section, "item"))
				s.source_texts[object_id] = str(Tuning.get_optional("interactables", section, "text", ""))
			elif section.begins_with(NOTE_PREFIX):
				s.notes[section.trim_prefix(NOTE_PREFIX)] = [
						str(Tuning.get_value("interactables", section, "title")),
						PackedStringArray(Tuning.get_value("interactables", section, "lines"))]
		return s

	## What's wrong with these values ([] = fine).
	func validate() -> PackedStringArray:
		var problems := PackedStringArray()
		if range <= 0.0:
			problems.append("range must be > 0")
		if range_tolerance < 0.0:
			problems.append("range_tolerance must be >= 0")
		if aim_angle <= 0.0:
			problems.append("aim_angle must be > 0")
		if cast_time <= 0.0:
			problems.append("cast_time must be > 0")
		if PlayerState.gather_anim_index(animation) < 0:
			problems.append("animation '%s' isn't a gathering animation" % animation)
		if verb.strip_edges().is_empty():
			problems.append("verb is empty")
		for object_id: String in sources:
			if str(sources[object_id]).is_empty():
				problems.append("[%s%s] has no item" % [SOURCE_PREFIX, object_id])
		for object_id: String in notes:
			if notes[object_id][0].is_empty() or notes[object_id][1].is_empty():
				problems.append("[%s%s] needs a title and lines" % [NOTE_PREFIX, object_id])
		return problems


var id := ""
## The marker, on the ground.
var position := Vector3.ZERO
## The prompt's name ("Ashvale brazier") and verb ("" = the default).
var name := ""
var verb := ""
## Seconds; <= 0 = the default.
var cast_time := 0.0
## An enemy kind whose dead bodies count as this object too, wherever they lie
## (marker metadata/body_kind: "husk" for the fallen Husk); "" = only the marker.
var body_kind := ""


func _init(object_id: String = "", at: Vector3 = Vector3.ZERO, object_name: String = "",
		object_verb: String = "", seconds: float = 0.0) -> void:
	id = object_id
	position = at
	name = object_name
	verb = object_verb
	cast_time = seconds


## Whether `from` (feet) is within `reach` m of it, horizontally.
func in_reach(from: Vector3, reach: float) -> bool:
	return Vector2(from.x - position.x, from.z - position.z).length() <= reach


## The same object lying at `at` (one of its bodies).
func moved_to(at: Vector3) -> QuestInteractable:
	var copy := QuestInteractable.new(id, at, name, verb, cast_time)
	copy.body_kind = body_kind
	return copy


## The place of this object nearest `feet`: its marker, or one of `bodies`
## (where the dead of its body_kind lie).
func nearest_place(feet: Vector3, bodies: PackedVector3Array) -> QuestInteractable:
	var best := position
	for at in bodies:
		if Vector2(at.x - feet.x, at.z - feet.z).length_squared() \
				< Vector2(best.x - feet.x, best.z - feet.z).length_squared():
			best = at
	return self if best == position else moved_to(best)


## Its cast time in physics ticks (at least 1), its own or `settings`'.
func cast_ticks(settings: Settings, ticks_per_second: int) -> int:
	var seconds := cast_time if cast_time > 0.0 else settings.cast_time
	return maxi(1, roundi(seconds * ticks_per_second))


## "[F] Kneel at Ashvale brazier" (`key` = the bound key's label).
func prompt(key: String, settings: Settings) -> String:
	return "[%s] %s %s" % [key, verb if not verb.is_empty() else settings.verb, name]


## The owner's busy bar while it runs: "<verb> <name>".
func busy_text(settings: Settings) -> String:
	return "%s %s" % [verb if not verb.is_empty() else settings.verb, name]


## Which interactable F means: of those whose id is in `wanted` (the player's
## quests' open interact targets), within `reach` of `feet` and within
## `max_angle` (radians) of the crosshair (`aim_direction` from `aim_origin`),
## the one nearest it. "" if none.
static func pick(objects: Array[QuestInteractable], wanted: PackedStringArray, reach: float,
		max_angle: float, feet: Vector3, aim_origin: Vector3, aim_direction: Vector3) -> String:
	var best := ""
	var best_angle := INF
	for object in objects:
		if not wanted.has(object.id) or not object.in_reach(feet, reach):
			continue
		var to := object.position + Vector3.UP * AIM_HEIGHT - aim_origin
		var angle := aim_direction.angle_to(to) if to.length() > 0.001 else 0.0
		if angle <= max_angle and angle < best_angle:
			best_angle = angle
			best = object.id
	return best


## Why a player in `state` at `feet` can't start using `object` (null =
## unknown) now, or "": known, alive, within range + tolerance, wanted by one
## of its quests, not busy (another use under way, or a lock running), and
## out of combat when the settings say so. PlayerState.start_gather's own
## rules come after.
static func start_error(object: QuestInteractable, state: PlayerState, feet: Vector3,
		wanted: bool, busy: bool, settings: Settings) -> String:
	if object == null:
		return UNKNOWN
	if state.dead:
		return DEFEATED
	if not object.in_reach(feet, settings.range + settings.range_tolerance):
		return "Too far from %s." % object.name
	if not wanted:
		return NOT_WANTED
	if busy or state.is_equipping():
		return BUSY
	if settings.out_of_combat and state.combat_ticks > 0:
		return IN_COMBAT
	return ""


## Why a use under way stops now, or "" (checked every tick, and once more
## as the lock runs out with `lock_running` false): defeated, the lock gone
## or the player unable to act (stagger, stun, forced move), hurt since it
## started (health below `health_at_start`), in combat (`needs_out_of_combat`)
## or moving, jumping or dodging (CraftProgress.is_moving).
static func interruption(state: PlayerState, health: float, health_at_start: float,
		move: Vector2, buttons: int, needs_out_of_combat: bool, lock_running := true) -> String:
	if state.dead or (lock_running and not state.is_equipping()) or not state.can_act():
		return INTERRUPTED
	if health < health_at_start:
		return HIT
	if needs_out_of_combat and state.combat_ticks > 0:
		return COMBAT_STARTED
	if CraftProgress.is_moving(move, buttons):
		return MOVED
	return ""


## The interactables placed by `entries` ([marker name, id, position, name,
## verb, cast_time, optional body_kind] each), and what's wrong with them: one with no id or an id
## placed twice is left out; a missing name falls back to the marker's.
## Returns [Array[QuestInteractable], PackedStringArray].
static func from_entries(entries: Array) -> Array:
	var objects: Array[QuestInteractable] = []
	var problems := PackedStringArray()
	var seen := {}
	for entry: Array in entries:
		var object_id := str(entry[1]).strip_edges()
		if object_id.is_empty():
			problems.append("Interactables: marker %s has no metadata/id" % entry[0])
			continue
		if seen.has(object_id):
			problems.append("Interactables: marker %s places '%s' a second time" % [entry[0], object_id])
			continue
		seen[object_id] = true
		var shown := str(entry[3]).strip_edges()
		objects.append(QuestInteractable.new(object_id, entry[2],
				shown if not shown.is_empty() else str(entry[0]), str(entry[4]).strip_edges(),
				float(entry[5])))
		if entry.size() > 6:
			objects[-1].body_kind = str(entry[6])
	return [objects, problems]
