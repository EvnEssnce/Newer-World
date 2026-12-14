class_name GatherNodeParams
extends RefCounted
## One kind of gathering node, from a [node_<kind>] section of data/gathering.cfg
## (every key explained there), in simulation units (ticks). Tests build their own.

const PREFIX := "node_"

static var _kinds: Dictionary[String, GatherNodeParams] = {}
static var _version := -1
static var _range_tolerance := 0.75

## The kind id (the section name without "node_"; a marker's metadata/kind).
var id := ""
var name := ""
## The material tier (1-3, design/progression.md): the look only
## (GatherNodeVisual's tier colours, the map icon's ring).
var tier := 1
## The level in `tradeskill` needed to gather it (1 = anyone).
var level := 1
## The prompt's verb ("Mine").
var action := "Gather"
## The resource item id (data/items.cfg, slot="resource").
var resource := ""
## The tradeskill a gather counts toward (mining, logging, harvesting).
var tradeskill := ""
var yield_min := 1
var yield_max := 1
## Gathers before it's depleted.
var charges := 1
var gather_ticks := 60
var respawn_ticks := 3600
## Meters (horizontal) from its center it can be gathered from.
var reach := 2.5
var visual := ""
## The clip the gatherer's body plays (a PlayerState.GATHER_ANIMS name: "chop",
## "mine", "pick"; "" = none).
var animation := ""
## Its collider (an upright hex prism, MapDecor.hex_prism): center-to-corner
## radius and height above the ground, m. Radius 0 = walk-through.
var collider_radius := 0.0
var collider_height := 0.0

## Meters a node's collider reaches below its marker (slopes).
const COLLIDER_BURY := 0.3
## Meters of reach a player needs outside the collider and its own body to
## gather comfortably (validate checks reach >= collider + body + this).
const STANDING_ROOM := 0.5


## Whether it blocks movement and projectiles (layer 1, like the decor).
func has_collider() -> bool:
	return collider_radius > 0.0 and collider_height > 0.0


## The collider for a node at `at` (its marker, on the ground): [shape,
## centre], COLLIDER_BURY below the ground to collider_height above it.
## Empty when it has none. Positions and sizes only (no rotation), so
## every machine builds the same.
func collider_at(at: Vector3) -> Array:
	if not has_collider():
		return []
	var tall := collider_height + COLLIDER_BURY
	return [MapDecor.hex_prism(collider_radius, tall), at + Vector3.UP * (tall / 2.0 - COLLIDER_BURY)]


## The gatherer's PlayerState.gather_anim (0 = none, also for an unknown name).
func gather_anim() -> int:
	return maxi(0, PlayerState.gather_anim_index(animation))


## Whether a gatherer at `skill_level` in its tradeskill may gather it.
func can_gather(skill_level: int) -> bool:
	return skill_level >= level


## Why a gatherer at `skill_level` can't gather it ("Needs Mining 40.", with
## the skill's shown name), or "" when they can.
func level_error(skill_level: int, skill_name: String) -> String:
	return "" if can_gather(skill_level) else "Needs %s %d." % [skill_name, level]


## Ticks one gather takes with a tradeskill time multiplier (at least 1).
func ticks_for(multiplier: float) -> int:
	return maxi(1, roundi(gather_ticks * maxf(0.0, multiplier)))


## Resources one gather gives: yield_min..yield_max plus a tradeskill bonus.
func roll_yield(rng: RandomNumberGenerator, bonus: int) -> int:
	return maxi(0, rng.randi_range(yield_min, maxi(yield_min, yield_max)) + bonus)


## Problems with this kind against the item definitions (and the tradeskills,
## when given: a gathering skill, a level within its cap); empty when fine.
func validate(db: ItemDatabase, skills: TradeskillDefs = null) -> PackedStringArray:
	var problems := PackedStringArray()
	var def: ItemDatabase.ItemDef = db.items.get(resource)
	if def == null:
		problems.append("node '%s' gives unknown item '%s'" % [id, resource])
	elif not def.is_resource():
		problems.append("node '%s' gives '%s', which isn't a resource" % [id, resource])
	if yield_min < 1 or yield_max < yield_min:
		problems.append("node '%s' needs 1 <= yield_min <= yield_max" % id)
	if charges < 1 or gather_ticks < 1 or reach <= 0.0:
		problems.append("node '%s' needs charges, gather_time and range above 0" % id)
	if collider_radius < 0.0 or collider_height < 0.0:
		problems.append("node '%s' needs collider_radius and collider_height >= 0" % id)
	elif has_collider() and collider_radius + Player.BODY_RADIUS + STANDING_ROOM > reach:
		problems.append("node '%s': range %.2f m leaves no room to stand outside its %.2f m collider"
				% [id, reach, collider_radius])
	if tradeskill.is_empty():
		problems.append("node '%s' has no tradeskill" % id)
	if tier < 1 or level < 1:
		problems.append("node '%s' needs tier and level of at least 1" % id)
	if skills != null:
		if not skills.is_gathering(tradeskill):
			problems.append("node '%s': '%s' isn't a gathering tradeskill" % [id, tradeskill])
		elif level > skills.level_cap:
			problems.append("node '%s' needs level %d, past the cap %d" % [id, level, skills.level_cap])
	if PlayerState.gather_anim_index(animation) < 0:
		problems.append("node '%s' has unknown animation '%s'" % [id, animation])
	return problems


## The kind, or null if data/gathering.cfg has no such section.
static func get_kind(kind: String) -> GatherNodeParams:
	_load()
	return _kinds.get(kind)


static func all_kinds() -> Array[GatherNodeParams]:
	_load()
	var kinds: Array[GatherNodeParams] = []
	kinds.assign(_kinds.values())
	return kinds


## [gather] range_tolerance (m).
static func range_tolerance() -> float:
	_load()
	return _range_tolerance


static func _load() -> void:
	if _version == Tuning.version:
		return
	_version = Tuning.version
	_kinds.clear()
	if not Tuning.has_file("gathering"):
		return
	var tps := float(Engine.physics_ticks_per_second)
	_range_tolerance = Tuning.get_value("gathering", "gather", "range_tolerance")
	for section in Tuning.get_sections("gathering"):
		if not section.begins_with(PREFIX):
			continue
		var p := GatherNodeParams.new()
		p.id = section.trim_prefix(PREFIX)
		p.name = Tuning.get_value("gathering", section, "name")
		p.tier = int(Tuning.get_optional("gathering", section, "tier", 1))
		p.level = int(Tuning.get_optional("gathering", section, "level", 1))
		p.action = Tuning.get_optional("gathering", section, "action", "Gather")
		p.resource = Tuning.get_value("gathering", section, "resource")
		p.tradeskill = Tuning.get_value("gathering", section, "tradeskill")
		p.yield_min = Tuning.get_value("gathering", section, "yield_min")
		p.yield_max = Tuning.get_value("gathering", section, "yield_max")
		p.charges = Tuning.get_value("gathering", section, "charges")
		p.gather_ticks = maxi(1, roundi(float(Tuning.get_value("gathering", section, "gather_time")) * tps))
		p.respawn_ticks = maxi(1, roundi(float(Tuning.get_value("gathering", section, "respawn_time")) * tps))
		p.reach = Tuning.get_value("gathering", section, "range")
		p.visual = Tuning.get_optional("gathering", section, "visual", p.id)
		p.animation = Tuning.get_optional("gathering", section, "animation", "")
		p.collider_radius = float(Tuning.get_optional("gathering", section, "collider_radius", 0.0))
		p.collider_height = float(Tuning.get_optional("gathering", section, "collider_height", 0.0))
		_kinds[p.id] = p
