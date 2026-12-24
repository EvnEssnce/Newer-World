class_name NpcDefs
extends RefCounted
## Every NPC's definition (data/npcs.cfg [npc_<id>]) and the talk rules
## ([talk], [look]). Also what a dialogue carries (`dialogue`) and the options'
## shape (`clean_options`, `find_option`): the server builds a dialogue from
## these, the client only draws it. Loaded once, again when Tuning.version
## moves. Pure apart from `from_tuning`, unit tested (tests/test_npcs.gd).

const PREFIX := "npc_"
## The quest marks an NPC can show (NpcSystem.mark_for): none, something to
## offer, something to turn in.
const MARK_NONE := ""
const MARK_OFFER := "offer"
const MARK_TURN_IN := "turn_in"
const MARKS: Array[String] = [MARK_NONE, MARK_OFFER, MARK_TURN_IN]
## An option's kind (what the panel draws it as): a quest to take, a quest to
## hand in, or anything else.
const KIND_OFFER := "offer"
const KIND_TURN_IN := "turn_in"
const KIND_TALK := "talk"
const KINDS: Array[String] = [KIND_OFFER, KIND_TURN_IN, KIND_TALK]
## Where a quest's conversation is (a dialogue's "stage"): its offer being told,
## a step under way, its thanks. "" = not about one quest (the greeting).
const STAGE_OFFER := "offer"
const STAGE_STEP := "step"
const STAGE_COMPLETE := "complete"
## Something read rather than said (NpcSystem.send_note).
const STAGE_NOTE := "note"
## Body colour when a definition has no tint (sRGB).
const DEFAULT_TINT := Color(0.62, 0.55, 0.48)


class NpcDef:
	var id := ""
	var name := ""
	var role := ""
	var lines := PackedStringArray()
	var tint := DEFAULT_TINT
	## Drawing only: the class and weapon it carries ("" = none) and which of
	## the class's bodies it has ("male"/"female"; a class without a finished
	## body stands as the tinted placeholder).
	var class_id := ""
	var weapon := ""
	var body := "male"
	## Quest id -> what it says instead once a character has completed that
	## quest; the last entry that applies wins.
	var lines_after: Dictionary[String, PackedStringArray] = {}

	## Its greetings for a character with these completed quests.
	func lines_for(completed: PackedStringArray) -> PackedStringArray:
		var said := lines
		for quest_id in lines_after:
			if completed.has(quest_id):
				said = lines_after[quest_id]
		return said


## Id -> NpcDef.
var npcs: Dictionary[String, NpcDef] = {}
## Meters (horizontal) you can talk from, the server's extra allowance, and
## the crosshair angle (radians) an NPC must be within for F.
var talk_range := 4.0
var range_tolerance := 1.0
var aim_angle := deg_to_rad(45.0)
## Meters from the camera past which NPCs aren't drawn (client).
var view_distance := 120.0

static var _current: NpcDefs
static var _current_version := -1


## The game's NPCs, loaded once (again when Tuning.version moves).
static func current() -> NpcDefs:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		_current = from_tuning()
	return _current


static func from_tuning() -> NpcDefs:
	var defs := NpcDefs.new()
	if not Tuning.has_file("npcs"):
		return defs
	defs.talk_range = float(Tuning.get_value("npcs", "talk", "range"))
	defs.range_tolerance = float(Tuning.get_value("npcs", "talk", "range_tolerance"))
	defs.aim_angle = deg_to_rad(float(Tuning.get_value("npcs", "talk", "aim_angle")))
	defs.view_distance = float(Tuning.get_optional("npcs", "look", "view_distance", 120.0))
	for section in Tuning.get_sections("npcs"):
		if not section.begins_with(PREFIX):
			continue
		var def := defs.add(section.trim_prefix(PREFIX), str(Tuning.get_value("npcs", section, "name")),
				str(Tuning.get_optional("npcs", section, "role", "")))
		var lines: Variant = Tuning.get_optional("npcs", section, "lines", [])
		if lines is Array or lines is PackedStringArray:
			for line: Variant in lines:
				def.lines.append(str(line))
		var tint: Variant = Tuning.get_optional("npcs", section, "tint", null)
		if tint is Color:
			def.tint = tint
		def.class_id = str(Tuning.get_optional("npcs", section, "class", ""))
		def.weapon = str(Tuning.get_optional("npcs", section, "weapon", ""))
		def.body = str(Tuning.get_optional("npcs", section, "body", "male"))
		var after: Variant = Tuning.get_optional("npcs", section, "lines_after", {})
		if after is Dictionary:
			for quest_id: Variant in after:
				if after[quest_id] is Array:
					def.lines_after[str(quest_id)] = PackedStringArray(after[quest_id])
	return defs


func add(id: String, display_name: String, role: String = "") -> NpcDef:
	var def := NpcDef.new()
	def.id = id
	def.name = display_name
	def.role = role
	npcs[id] = def
	return def


func get_npc(id: String) -> NpcDef:
	return npcs.get(id)


## What's wrong with the definitions (empty = fine).
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if talk_range <= 0.0:
		problems.append("[talk] range must be over 0")
	if range_tolerance < 0.0:
		problems.append("[talk] range_tolerance can't be negative")
	if aim_angle <= 0.0 or aim_angle > PI:
		problems.append("[talk] aim_angle must be over 0 and at most 180 degrees")
	for def: NpcDef in npcs.values():
		if def.id.is_empty() or def.id.contains(" "):
			problems.append("npc '%s': ids are one word" % def.id)
		if def.name.strip_edges().is_empty():
			problems.append("npc_%s has no name" % def.id)
		if def.lines.is_empty():
			problems.append("npc_%s has no lines" % def.id)
		for line in def.lines:
			if line.strip_edges().is_empty():
				problems.append("npc_%s has an empty line" % def.id)
		for quest_id in def.lines_after:
			if def.lines_after[quest_id].is_empty() or def.lines_after[quest_id].has(""):
				problems.append("npc_%s lines_after %s has no or empty lines" % [def.id, quest_id])
		if not def.weapon.is_empty() and not NpcWeapons.has(def.weapon):
			problems.append("npc_%s: no weapon '%s'" % [def.id, def.weapon])
		if not def.body in ["male", "female"]:
			problems.append("npc_%s: body is male or female" % def.id)
	return problems


## Whether `id` names an NPC.
func has_npc(id: String) -> bool:
	return npcs.has(id)


## What the server sends a talker (_receive_dialogue): the NPC's id, name and
## role, the lines to show (`lines`, else its own) and the options
## (clean_options' shape; their replies stay on the server). `title` = the quest
## the conversation is about ("" = none).
static func dialogue(def: NpcDef, lines: PackedStringArray, options: Array,
		title: String = "") -> Dictionary:
	var shown: Array = []
	for option: Dictionary in options:
		shown.append(option_for_client(option))
	return {
		"npc": def.id,
		"name": def.name,
		"role": def.role,
		"title": title,
		"lines": lines if not lines.is_empty() else def.lines,
		"options": shown,
	}


## The options a hook returned, made safe to send and check: Dictionaries with
## a non-empty "id" and "text" only, the first of each id, "kind" one of KINDS
## (else "talk"), an optional "reply" (lines shown after choosing it) kept as
## a PackedStringArray. Nothing else is kept.
static func clean_options(raw: Variant) -> Array:
	var out: Array = []
	if not raw is Array:
		return out
	var seen := {}
	for entry: Variant in raw:
		if not entry is Dictionary:
			continue
		var id := str(entry.get("id", ""))
		var text := str(entry.get("text", ""))
		if id.is_empty() or text.is_empty() or seen.has(id):
			continue
		seen[id] = true
		var kind := str(entry.get("kind", KIND_TALK))
		var option := {"id": id, "text": text, "kind": kind if kind in KINDS else KIND_TALK}
		var reply: Variant = entry.get("reply", null)
		if reply is Array or reply is PackedStringArray:
			var lines := PackedStringArray()
			for line: Variant in reply:
				lines.append(str(line))
			option["reply"] = lines
		out.append(option)
	return out


## The option with id `option_id` among `options` (clean_options' shape), or
## an empty Dictionary: the server only accepts an option it offered.
static func find_option(options: Array, option_id: String) -> Dictionary:
	for option: Variant in options:
		if option is Dictionary and str(option.get("id", "")) == option_id:
			return option
	return {}


## What the client shows of an option (the reply lines stay on the server).
static func option_for_client(option: Dictionary) -> Dictionary:
	return {"id": option["id"], "text": option["text"], "kind": option["kind"]}
