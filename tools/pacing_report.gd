extends Node
## Pacing report: walks the quests in data/quests.cfg and prints the character
## and tradeskill levels a player has as each one is handed in, so level
## requirements can be checked against what the story really gives (the standing
## check in design/progression.md). Run with tools\pacing_report.ps1.
##
## Counted: a quest's XP and skill_xp, and only the kills, gathers and crafts its
## steps ask for (quest drops: count / chance kills; gathers and refines a craft
## step needs aren't added). Not counted: enemies fought on the way, extra
## gathering and Ember steps, so a real player is ahead of these numbers.
##
## Options (after "--"): --last=the_thaw (the main story's last quest: it and
## everything it requires is "story", the rest is "side"); --finds-before=last_signal
## (the quest by which the journal's Ashvale finds are made in the last two walks:
## its places and lore pages, and the first kill and gather of each kind there;
## first crafts aren't counted).

const FINDS := "(Ashvale's finds)"

class Totals:
	extends RefCounted
	var progression: Progression
	var skills: Tradeskills
	var xp := 0


var _quests: QuestDefs
var _defs: ProgressionDefs
var _skill_defs: TradeskillDefs
var _enemies: Dictionary[String, EnemyParams] = {}
## Every spawn on the map: [kind, camp, marker name, gear score].
var _spawns: Array[Array] = []


func _ready() -> void:
	_quests = QuestDefs.current()
	_defs = ProgressionDefs.current()
	_skill_defs = TradeskillDefs.current()
	_read_spawns()
	var last := LaunchArgs.get_value("last", "the_thaw")
	if _quests.get_quest(last) == null:
		printerr("No quest '%s'." % last)
		get_tree().quit(1)
		return
	var story: PackedStringArray = []
	_add_chain(last, story)
	print("Character level 15 takes %d XP, 20 %d, 30 %d. Tradeskill level 20 takes %d XP." % [
			_defs.character.xp_to_reach(15), _defs.character.xp_to_reach(20),
			_defs.character.xp_to_reach(30), _skill_xp_to_reach(20)])
	_walk("Main story only", story)
	_walk("Main story and every side quest open at the time", _with_sides(story))
	var before := LaunchArgs.get_value("finds-before", "last_signal")
	_walk("Main story and Ashvale's finds", story, before)
	_walk("Main story, side quests and Ashvale's finds", _with_sides(story), before)
	get_tree().quit()


## `quest_id` after everything it requires.
func _add_chain(quest_id: String, into: PackedStringArray) -> void:
	for needed in _quests.get_quest(quest_id).requires:
		_add_chain(needed, into)
	if not into.has(quest_id):
		into.append(quest_id)


## The story with each side quest put in before the first story quest that needs
## a higher level than it does (tradeskill requirements are ignored).
func _with_sides(story: PackedStringArray) -> PackedStringArray:
	var order: PackedStringArray = []
	var level := 1
	for id in story:
		var needs := _quests.get_quest(id).min_level
		if needs > level:
			_add_sides(needs - 1, story, order)
			level = needs
		order.append(id)
	_add_sides(1 << 30, story, order)
	return order


func _add_sides(max_level: int, story: PackedStringArray, order: PackedStringArray) -> void:
	for id: String in _quests.order:
		if not story.has(id) and not order.has(id) and _quests.get_quest(id).min_level <= max_level:
			order.append(id)


func _walk(title: String, ids: PackedStringArray, finds_before := "") -> void:
	print("\n%s\n%-24s %5s %7s %8s %6s   %s" % [title, "Quest", "needs", "reward", "actions",
			"level", "tradeskills over level 1"])
	var totals := Totals.new()
	totals.progression = Progression.new(_defs)
	totals.skills = Tradeskills.new(_skill_defs)
	for id in ids:
		if id == finds_before:
			_gain(_ashvale_finds(), totals)
			print("%-24s %5s %7d %8d %6d" % [FINDS, "", _ashvale_finds(), 0, totals.progression.level()])
		var quest := _quests.get_quest(id)
		var short := quest.min_level > totals.progression.level()
		var arrived := totals.progression.level()
		var before := totals.xp
		for step in quest.steps:
			for objective in step.objectives:
				_do(objective, totals)
		var actions := totals.xp - before
		_gain(quest.xp, totals)
		for skill in quest.skill_xp:
			_gain_skill(skill, quest.skill_xp[skill], totals)
		print("%-24s %5d %7d %8d %6d   %s%s" % [id, quest.min_level,
				totals.xp - before - actions, actions, totals.progression.level(),
				_skill_text(totals.skills),
				"   <- arrives at level %d, %d XP short" % [arrived,
				_defs.character.xp_to_reach(quest.min_level) - before] if short else ""])


func _do(objective: QuestDefs.Objective, totals: Totals) -> void:
	match objective.kind:
		QuestDefs.KILL:
			_gain(roundi(objective.count * _kill_xp(objective)), totals)
		QuestDefs.QUEST_DROP:
			# With a kill objective beside it, the same kills usually cover it.
			if objective.chance < 1.0:
				_gain(roundi(objective.count / objective.chance * _kill_xp(objective)), totals)
		QuestDefs.GATHER:
			_gather(objective, totals)
		QuestDefs.CRAFT:
			var recipe: RecipeDefs.Recipe = RecipeDefs.current().recipes.get(objective.target)
			if recipe == null:
				for id: String in RecipeDefs.current().recipes:
					var other: RecipeDefs.Recipe = RecipeDefs.current().recipes[id]
					if ItemDatabase.current().items[other.output].slot == objective.slot:
						recipe = other
						break
			if recipe:
				_gain_skill(recipe.tradeskill, recipe.xp * objective.count, totals)


func _gather(objective: QuestDefs.Objective, totals: Totals) -> void:
	if _skill_defs.has_skill(objective.target):
		# Skinning: one hide a body.
		for i in objective.count:
			_gain_skill(objective.target, _skill_defs.gather_xp(objective.target, "hart", 1), totals)
		return
	var node := GatherNodeParams.get_kind(objective.target)
	var left := objective.count
	while left > 0:
		var units := roundi((node.yield_min + node.yield_max) / 2.0)
		_gain_skill(node.tradeskill, _skill_defs.gather_xp(node.tradeskill, objective.target, units), totals)
		left -= units


## Average XP of the enemies on the map an objective accepts.
func _kill_xp(objective: QuestDefs.Objective) -> float:
	var sum := 0.0
	var count := 0
	for spawn in _spawns:
		if spawn[0] != objective.target or not objective.camp in ["", spawn[1]] \
				or not objective.marker in ["", spawn[2]]:
			continue
		if objective.camp.is_empty() and spawn[3] >= 200 and _has_low_spawn(objective.target):
			continue  # the nearest ones: Ashvale's
		sum += _params(spawn[0]).scaled_to(spawn[3]).kill_xp
		count += 1
	return sum / count if count > 0 else 0.0


## XP of everything in the journal that Ashvale (its tier 1 region) holds.
func _ashvale_finds() -> int:
	var defs := JournalDefs.current()
	var ashvale := RegionRules.for_map("ashvale").regions.filter(
			func(r: RegionRules.Region) -> bool: return r.tier == 1)[0] as RegionRules.Region
	var total := 0
	for entry: JournalDefs.Entry in defs.places + defs.pages:
		if entry.map == "ashvale" and ashvale.contains(entry.at):
			total += entry.xp
	for kind: String in defs.kill_xp:
		if _has_low_spawn(kind):
			total += defs.kill_xp[kind]
	for id: String in defs.gather_xp:
		var node := GatherNodeParams.get_kind(id)
		if node.tier == 1 if node else _has_low_spawn(id):
			total += defs.gather_xp[id]
	return total


func _has_low_spawn(kind: String) -> bool:
	return _spawns.any(func(s: Array) -> bool: return s[0] == kind and s[3] < 200)


func _params(kind: String) -> EnemyParams:
	if not _enemies.has(kind):
		_enemies[kind] = EnemyParams.for_kind(kind)
	return _enemies[kind]


func _gain(xp: int, totals: Totals) -> void:
	totals.xp += xp
	totals.progression.add_xp(xp)


func _gain_skill(skill: String, xp: int, totals: Totals) -> void:
	totals.skills.add_xp(skill, xp)
	_gain(_defs.xp_for_tradeskill(xp), totals)


func _skill_text(skills: Tradeskills) -> String:
	var parts: PackedStringArray = []
	for id in _skill_defs.order:
		if skills.level(id) > 1:
			parts.append("%s %d" % [_skill_defs.display_name(id), skills.level(id)])
	return ", ".join(parts)


func _skill_xp_to_reach(level: int) -> int:
	var total := 0
	for lv in range(1, level):
		total += _skill_defs.xp_to_next(lv)
	return total


## The map's enemy markers, straight from its scene file (nothing is built).
func _read_spawns() -> void:
	var map_id: String = Tuning.get_value("world", "map", "id")
	var state := (load("res://game/maps/%s.tscn" % map_id) as PackedScene).get_state()
	for i in state.get_node_count():
		if str(state.get_node_path(i, true)).get_file() != "EnemySpawns":
			continue
		var entry := ["", "", str(state.get_node_name(i)), -1]
		for p in state.get_node_property_count(i):
			match str(state.get_node_property_name(i, p)):
				"metadata/kind": entry[0] = state.get_node_property_value(i, p)
				"metadata/camp": entry[1] = state.get_node_property_value(i, p)
				"metadata/gear_score": entry[3] = state.get_node_property_value(i, p)
		if entry[0] == "":
			continue
		if entry[3] < 0:
			entry[3] = _params(entry[0]).gear_score
		_spawns.append(entry)
