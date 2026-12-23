class_name SoundDefs
extends RefCounted
## data/audio.cfg as the sound system uses it: which sound each weapon,
## ability, shot, zone and creature makes, and how each sound plays (loudness,
## reach, how often). Rebuilt when Tuning reloads (the server's file wins, like
## all tuning). Pure lookups apart from finding files, unit tested
## (tests/test_audio.gd); validate() checks every name against assets/audio/.

const ROOT := "res://assets/audio/"
## Numbered versions of one sound looked for: <id>_1.ogg to <id>_8.ogg.
const MAX_VERSIONS := 8
const BUSES: Array[String] = ["Music", "Ambience", "Effects", "Menus"]


class Def:
	extends RefCounted
	var id := ""
	var db := 0.0
	var reach := 45.0
	var gap := 0.05
	var pitch := 0.05
	var voices := 4
	var priority := 1
	var bus := "Effects"
	var files := PackedStringArray()


static var _current: SoundDefs
static var _version := -1

var _defs: Dictionary[String, Def] = {}


static func current() -> SoundDefs:
	if _current == null or _version != Tuning.version:
		_current = SoundDefs.new()
		_version = Tuning.version
	return _current


## How `id` plays; an id without a [sounds] line gets the defaults.
func get_def(id: String) -> Def:
	if not _defs.has(id):
		_defs[id] = make_def(id, _dict("sounds", id), float(_value("mix", "range", 45.0)))
		_defs[id].files = find_files(id)
	return _defs[id]


static func make_def(id: String, line: Dictionary, default_reach: float) -> Def:
	var def := Def.new()
	def.id = id
	def.db = float(line.get("db", def.db))
	def.reach = float(line.get("range", default_reach))
	def.gap = float(line.get("gap", def.gap))
	def.pitch = float(line.get("pitch", def.pitch))
	def.voices = int(line.get("voices", def.voices))
	def.priority = int(line.get("priority", def.priority))
	def.bus = str(line.get("bus", def.bus))
	return def


## The files of a sound: "stings/level_up" is that file, "hit_blade" is
## sfx/hit_blade.ogg or its numbered versions.
static func find_files(id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if id.is_empty():
		return out
	var base := ROOT + (id if id.contains("/") else "sfx/" + id)
	if ResourceLoader.exists(base + ".ogg"):
		out.append(base + ".ogg")
	for i in range(1, MAX_VERSIONS + 1):
		var path := "%s_%d.ogg" % [base, i]
		if not ResourceLoader.exists(path):
			break
		out.append(path)
	return out


## A weapon's sound: `what` is "light", "heavy" or "hit" ("" = none).
func weapon(weapon_id: String, what: String) -> String:
	return str(_dict("weapons", weapon_id).get(what, ""))


## An ability's sound: `when` is "start" or "strike".
func ability(ability_id: String, when: String) -> String:
	return str(_dict("abilities", ability_id).get(when, ""))


func projectile(kind: String) -> String:
	return longest_match(kind, _section("projectiles"))


## The value of the longest key that `name` is, or begins with up to a "_".
static func longest_match(name: String, table: Dictionary) -> String:
	var key := name
	while not key.is_empty():
		if table.has(key):
			return str(table[key])
		var cut := key.rfind("_")
		key = key.substr(0, cut) if cut > 0 else ""
	return ""


func zone(kind: String, what: String) -> String:
	return str(_dict("zones", kind).get(what, ""))


## A creature's sound: "call", "attack", "hurt", "death" or "hit".
func enemy(kind: String, what: String) -> String:
	return str(_enemy(kind).get(what, ""))


func enemy_pitch(kind: String) -> float:
	return float(_enemy(kind).get("pitch", 1.0))


func is_boss(kind: String) -> bool:
	return bool(_enemy(kind).get("boss", false))


func _enemy(kind: String) -> Dictionary:
	return _dict("enemies", kind if Tuning.has_value("audio", "enemies", kind) else "default")


## A character's motif: their own file, one they borrow ([npcs]), else the default.
func npc_motif(npc_id: String) -> String:
	for id: String in [npc_id, str(_value("npcs", npc_id, ""))]:
		if not id.is_empty() and ResourceLoader.exists("%snpc/%s.ogg" % [ROOT, id]):
			return "npc/" + id
	return "npc/default"


## The [music] piece or [ambience] loop of a place, else "other"'s.
func place(section: String, id: String) -> String:
	var found := str(_value(section, id, ""))
	return found if not found.is_empty() else str(_value(section, "other", ""))


## A sound's name on a ground layer ([feet]).
func footstep(ground: String) -> String:
	return str(_value("feet", ground, _value("feet", "other", "")))


func number(section: String, key: String, default: float) -> float:
	return float(_value(section, key, default))


func _value(section: String, key: String, default: Variant) -> Variant:
	return Tuning.get_optional("audio", section, key, default)


func _dict(section: String, key: String) -> Dictionary:
	var value: Variant = _value(section, key, {})
	return value if value is Dictionary else {}


func _section(section: String) -> Dictionary:
	var out := {}
	for key in Tuning.get_keys("audio", section):
		out[key] = Tuning.get_value("audio", section, key)
	return out


## Every sound id data/audio.cfg names: section.key -> id.
func named_sounds() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for key in Tuning.get_keys("audio", "sounds"):
		out["sounds." + key] = key
	for section: String in ["weapons", "abilities", "zones", "enemies"]:
		for key in Tuning.get_keys("audio", section):
			var line := _dict(section, key)
			for what: String in line:
				if line[what] is String and not str(line[what]).is_empty():
					out["%s.%s.%s" % [section, key, what]] = line[what]
	for key in Tuning.get_keys("audio", "projectiles"):
		if not str(_value("projectiles", key, "")).is_empty():
			out["projectiles." + key] = str(_value("projectiles", key, ""))
	for ground: String in WorldSounds.GROUND + ["water", "other"]:
		out["feet." + ground] = footstep(ground)
	for key: String in ["menu", "town", "ashvale", "coldmarch", "sunfall_vale", "other", "battle", "boss"]:
		out["music." + key] = "music/" + str(_value("music", key, "?"))
	for key: String in ["ashvale", "coldmarch", "sunfall_vale", "other"]:
		out["ambience." + key] = str(_value("ambience", key, "?"))
	for key: String in WorldSounds.EMITTERS:
		out["ambience." + key] = str((_value("ambience", key, ["?"]) as Array)[0])
	return out


## Problems in data/audio.cfg, one line each.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var named := named_sounds()
	for where in named:
		if find_files(named[where]).is_empty():
			problems.append("%s: no file for \"%s\"" % [where, named[where]])
	for key in Tuning.get_keys("audio", "sounds"):
		var line := _dict("sounds", key)
		for name: String in line:
			if name not in ["db", "range", "gap", "pitch", "voices", "priority", "bus"]:
				problems.append("sounds.%s: unknown key %s" % [key, name])
		if get_def(key).bus not in BUSES:
			problems.append("sounds.%s: unknown bus %s" % [key, get_def(key).bus])
		if get_def(key).voices < 1 or get_def(key).reach <= 0.0:
			problems.append("sounds.%s: voices and range must be above 0" % key)
	return problems
