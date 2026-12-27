extends Node
## Balance report: what every weapon and class does in a fight, worked out from
## the numbers in data/ (tools/balance_sim.gd says what is counted). For each
## weapon it tries every set of abilities with light or heavy attacks between
## them, with the points of a full tree, and prints the best. Run with
## tools\balance_report.ps1. A comparison of the numbers, not of the feel: a
## weapon that is hard to land hits with needs more than its share here.
##
## Options (after "--"): --only=longbow (one weapon, with what its damage is made
## of), --class=ranger, --seconds=60, --no-classes.

const Sim := preload("res://tools/balance_sim.gd")
## Health of the target in the single-target fights, and of each in the pack.
const BOSS_HEALTH := 6000.0
const PACK_HEALTH := 1500.0
## Mastery effects the simulation counts as damage, beside "damage" itself.
const DAMAGE_EFFECTS: Array[String] = ["execute_damage", "ramp_on_hit", "status_cap",
		"knife_flurry", "heavy_shockwave", "heavy_pierce", "crit_staggered", "zone_grow", "crit_combo"]


class Best:
	extends RefCounted
	var dps := 0.0
	var hps := 0.0
	var fill := 0
	var slots := PackedStringArray()
	var nodes := PackedStringArray()
	var sources: Dictionary[String, float] = {}


var _seconds := 60.0
var _loadouts: Dictionary[String, Sim.Loadout] = {}


func _ready() -> void:
	_seconds = LaunchArgs.get_value("seconds", "60").to_float()
	var only := LaunchArgs.get_value("only", "")
	print("Damage per second at the best rotation (light or heavy between abilities).")
	print("boss: one target, never staggered. behind: the same with every hit a backstab. pack: three together, all their damage. far: from %d m." % int(Sim.RANGED_DISTANCE))
	print("guard: Husk swings a full stamina bar blocks before the guard breaks, without and with the tree's guard points.")
	print("%-18s %6s %6s %6s %6s %6s  %6s %6s  %5s  %5s  %s" % ["weapon", "light", "heavy", "boss",
			"behind", "pack", "far", "farpk", "heal", "guard", "best on the boss"])
	var only_class := LaunchArgs.get_value("class", "")
	for class_id in ClassDef.all_ids():
		if not only_class.is_empty() and class_id != only_class:
			continue
		var def := ClassDef.for_id(class_id)
		print("-- %s (%d health)" % [def.display_name, roundi(def.base_health)])
		var best_of: Dictionary[String, Best] = {}
		for weapon_id in def.weapons:
			if only.is_empty() or only == weapon_id:
				best_of[weapon_id] = _weapon_row(weapon_id, def.ember_gain, not only.is_empty())
		if only.is_empty() and not LaunchArgs.has_flag("no-classes"):
			_class_rows(def, best_of)
	get_tree().quit()


func _weapon_row(weapon_id: String, ember_gain: float, details: bool) -> Best:
	var w := PlayerParams.current().weapon(weapon_id)
	var ranged := not w.light_attack.projectile.is_empty()
	var light := _run([_loadout(w, PackedStringArray())], 0, false, Sim.MELEE_DISTANCE, ember_gain)
	var heavy := _run([_loadout(w, PackedStringArray())], 1, false, Sim.MELEE_DISTANCE, ember_gain)
	var boss := _best(w, false, Sim.MELEE_DISTANCE, ember_gain)
	var pack := _best(w, true, Sim.MELEE_DISTANCE, ember_gain)
	var far := _best(w, false, Sim.RANGED_DISTANCE, ember_gain) if ranged else Best.new()
	var far_pack := _best(w, true, Sim.RANGED_DISTANCE, ember_gain) if ranged else Best.new()
	var from_behind := _run([_loadout(w, boss.slots)], boss.fill, false, Sim.MELEE_DISTANCE,
			ember_gain, true)
	print("%-18s %6d %6d %6d %6d %6d  %6s %6s  %5d  %5s  %s + %s" % [weapon_id, light.dps, heavy.dps,
			boss.dps, from_behind.dps, pack.dps, str(roundi(far.dps)) if ranged else "-",
			str(roundi(far_pack.dps)) if ranged else "-", boss.hps, _guard(w), "heavy" if boss.fill else "light",
			", ".join(boss.slots)])
	if details:
		for row: Array in [["boss", boss], ["pack", pack], ["far", far], ["far pack", far_pack]]:
			var b: Best = row[1]
			print("  %s: %s + %s" % [row[0], "heavy" if b.fill else "light", ", ".join(b.slots)])
			for source in b.sources:
				print("    %-22s %5d%%" % [source, roundi(100.0 * b.sources[source])])
			print("    nodes: %s" % ", ".join(b.nodes))
		_ability_rows(w, ember_gain)
	return boss


## How many Husk swings a full stamina bar blocks: "without-with" every guard
## node of the weapon's tree.
func _guard(w: WeaponParams) -> String:
	var params := PlayerParams.current()
	var cost := EnemyParams.for_kind("husk").attack.block_stamina_damage * w.block_stamina_multiplier
	var tree := MasteryTree.for_weapon(w.id)
	return "%d-%d" % [floori(params.max_stamina / cost),
			floori(params.max_stamina / (cost * tree.block_stamina_multiplier(tree.node_order)))]


## What each ability adds on its own to plain attacks (the better of light and
## heavy): boss and pack.
func _ability_rows(w: WeaponParams, ember_gain: float) -> void:
	for ability in w.abilities:
		if ability.internal:
			continue
		var text := "  %-20s" % ability.id
		for pack: bool in [false, true]:
			var with := 0.0
			var without := 0.0
			for fill in 2:
				without = maxf(without, _run([_loadout(w, PackedStringArray())], fill, pack,
						Sim.MELEE_DISTANCE, ember_gain).dps)
				with = maxf(with, _run([_loadout(w, PackedStringArray([ability.id]))], fill, pack,
						Sim.MELEE_DISTANCE, ember_gain).dps)
			text += "  %s %+d" % ["pack" if pack else "boss", roundi(with - without)]
		print(text)


func _best(w: WeaponParams, pack: bool, distance: float, ember_gain: float) -> Best:
	var best := Best.new()
	for slots in _slot_sets(w):
		for fill in 2:
			var tried := _run([_loadout(w, slots)], fill, pack, distance, ember_gain)
			if tried.dps > best.dps:
				best = tried
	return best


## A class with each pair of its weapons, swapping whenever the other one's
## abilities are worth it.
func _class_rows(def: ClassDef, best_of: Dictionary[String, Best]) -> void:
	var ids := best_of.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var best := Best.new()
			for first in [i, j]:
				var other: int = j if first == i else i
				var pair: Array[Sim.Loadout] = []
				for k: int in [first, other]:
					pair.append(_loadout(PlayerParams.current().weapon(ids[k]), best_of[ids[k]].slots))
				for fill in 2:
					var tried := _run(pair, fill, false, Sim.MELEE_DISTANCE, def.ember_gain)
					if tried.dps > best.dps:
						best = tried
			print("   %s + %s, swapping: boss %d, own healing %d a second" % [ids[i], ids[j],
					best.dps, best.hps])


func _run(pair: Array, fill: int, pack: bool, distance: float, ember_gain: float,
		behind := false) -> Best:
	var sim := Sim.new()
	for l: Sim.Loadout in pair:
		sim.loadouts.append(l)
	sim.fill = fill
	sim.staggers = pack  # a boss's swings can't be interrupted
	sim.ember_gain = ember_gain
	sim.behind = behind
	sim.zones_scale = not LaunchArgs.has_flag("zones-fixed")
	var done := sim.run(_seconds, PACK_HEALTH if pack else BOSS_HEALTH, pack, distance)
	var b := Best.new()
	b.dps = done.x
	b.hps = done.y
	b.fill = fill
	b.slots = sim.loadouts[0].slots
	b.nodes = sim.loadouts[0].nodes
	for source in sim.by_source:
		b.sources[source] = sim.by_source[source] / maxf(1.0, done.x * done.z)
	return b


## Every set of up to three of the weapon's abilities.
func _slot_sets(w: WeaponParams) -> Array[PackedStringArray]:
	var ids: Array[String] = []
	for ability in w.abilities:
		if not ability.internal:
			ids.append(ability.id)
	var sets: Array[PackedStringArray] = []
	for bits in 1 << ids.size():
		var set_ := PackedStringArray()
		for i in ids.size():
			if bits & (1 << i):
				set_.append(ids[i])
		if set_.size() <= PlayerState.ABILITY_SLOTS:
			sets.append(set_)
	return sets


## The weapon with those abilities and a full tree's points: the whole tree less
## what helps this fight least, until it fits.
func _loadout(w: WeaponParams, slots: PackedStringArray) -> Sim.Loadout:
	var key := "%s %s" % [w.id, " ".join(slots)]
	if key not in _loadouts:
		_loadouts[key] = _make_loadout(w, slots)
	return _loadouts[key]


func _make_loadout(w: WeaponParams, slots: PackedStringArray) -> Sim.Loadout:
	var l := Sim.Loadout.new()
	l.weapon = w
	l.tree = MasteryTree.for_weapon(w.id)
	l.slots = slots
	l.nodes = l.tree.node_order.duplicate()
	# remove() cuts an allocation to the tree's points: here a copy without a limit.
	var whole := MasteryTree.from_tuning(w.id)
	whole.points = whole.spent(l.nodes)
	var order := Array(l.tree.node_order)
	order.sort_custom(func(a: String, b: String) -> bool:
		return _use_of(l, a) < _use_of(l, b))
	# The first pass takes only nodes nothing else needs; the next ones whatever
	# is left worth least, with what hangs on it.
	for lost: int in [1, 1, 2, 3, 99]:
		for id: String in order:
			if l.tree.spent(l.nodes) <= l.tree.budget():
				break
			var without := whole.remove(l.nodes, id)
			if id in l.nodes and without.size() >= l.nodes.size() - lost:
				l.nodes = without
	var problem := l.tree.validate(l.nodes)
	if not problem.is_empty():
		push_error("%s: %s" % [w.id, problem])
	return l


## How much a node is worth to this loadout, only to put them in order.
func _use_of(l: Sim.Loadout, id: String) -> float:
	var n := l.tree.get_node(id)
	var slotted := n.ability in l.slots or n.applies_to in l.slots
	if n.kind == MasteryTree.KIND_ACTIVE:
		return 10.0 if slotted else 0.0
	match n.effect:
		"block_stamina", "none":
			return 0.01
		"damage":
			if n.applies_to in ["light", "heavy"]:
				return n.amount
			if n.applies_to in ["all", "abilities"]:
				return 1.0 + n.amount
			return n.amount * 10.0 if slotted else 0.02
	return 5.0 if n.effect in DAMAGE_EFFECTS else 0.01
