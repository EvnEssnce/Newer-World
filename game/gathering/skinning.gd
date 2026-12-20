class_name Skinning
extends RefCounted
## Skinnable bodies (the Emberhart): an enemy kind whose data/enemy_<kind>.cfg
## has a [skinning] section leaves a body that every player with kill credit
## (Enemy.damaged_by, loot's rule) may skin once with F while it lies there
## (until its respawn), for that section's item: a gather from a body, with
## gathering's lock, tradeskill time and bonus yield (GatheringSystem). Its
## tuning is read as GatherNodeParams (action "Skin", one charge), so the
## gather rules are the same. Pure apart from params_for (Tuning), unit tested
## (tests/test_skinning.gd).

const SECTION := "skinning"

## One body that can be skinned.
class Body:
	extends RefCounted
	## The dead enemy's id (negative) and kind.
	var enemy_id := 0
	var kind := ""
	## Where it lies (server: where it died; client: where it's drawn).
	var position := Vector3.ZERO
	## Peer ids who may still skin it (kill credit, not skinned yet) -> true.
	var allowed: Dictionary[int, bool] = {}

	func _init(id: int = 0, enemy_kind: String = "", at: Vector3 = Vector3.ZERO) -> void:
		enemy_id = id
		kind = enemy_kind
		position = at

	func can_skin(peer: int) -> bool:
		return allowed.has(peer)

	## `peer` skinned it: they can't again. False if they couldn't.
	func take(peer: int) -> bool:
		return allowed.erase(peer)

	## Horizontal distance check, like a node's.
	func in_reach(feet: Vector3, reach: float) -> bool:
		return Vector2(position.x - feet.x, position.z - feet.z).length() <= reach


static var _cache: Dictionary[String, GatherNodeParams] = {}
static var _version := -1


## An enemy kind's skinning as GatherNodeParams (id = the kind), or null when
## its file has no [skinning] (or no such kind). Loaded once per Tuning.version.
static func params_for(kind: String) -> GatherNodeParams:
	if _version != Tuning.version:
		_version = Tuning.version
		_cache.clear()
	if not _cache.has(kind):
		_cache[kind] = from_tuning(kind)
	return _cache[kind]


static func from_tuning(kind: String) -> GatherNodeParams:
	var file := "enemy_" + kind
	if not Tuning.has_file(file) or not Tuning.get_sections(file).has(SECTION):
		return null
	var p := GatherNodeParams.new()
	p.id = kind
	p.name = Tuning.get_optional(file, "stats", "name", kind.capitalize())
	p.action = "Skin"
	p.resource = Tuning.get_value(file, SECTION, "item")
	p.yield_min = int(Tuning.get_value(file, SECTION, "amount"))
	p.yield_max = p.yield_min
	p.charges = 1
	p.gather_ticks = maxi(1, roundi(float(Tuning.get_value(file, SECTION, "time"))
			* Engine.physics_ticks_per_second))
	p.reach = Tuning.get_value(file, SECTION, "reach")
	p.tradeskill = Tuning.get_value(file, SECTION, "skill")
	p.level = int(Tuning.get_optional(file, SECTION, "level", 1))
	p.animation = Tuning.get_optional(file, SECTION, "animation", "pick")
	p.visual = ""
	return p


## Every enemy kind whose file has a [skinning] section.
static func skinnable_kinds() -> PackedStringArray:
	var kinds := PackedStringArray()
	for file in Tuning.files_with_prefix("enemy_"):
		var kind := file.trim_prefix("enemy_")
		if params_for(kind) != null:
			kinds.append(kind)
	return kinds


## The body a kill of `kind` leaves for the players in `credited` (peer ids
## with kill credit; others are ignored), or null when the kind can't be
## skinned (`params` null) or nobody has credit.
static func body_for(enemy_id: int, kind: String, position: Vector3, credited: Array,
		params: GatherNodeParams) -> Body:
	if params == null:
		return null
	var body := Body.new(enemy_id, kind, position)
	for peer: Variant in credited:
		if peer is int and peer > 0:
			body.allowed[peer] = true
	return body if not body.allowed.is_empty() else null


## Why `peer` (standing at `feet`) can't start skinning `body` now, or "" if
## they can. `busy`: already gathering, crafting or changing gear; `room`: how
## many of the item fit in the bag; `skill_level`/`skill_name`: their level in
## params.tradeskill and its shown name.
static func start_error(body: Body, params: GatherNodeParams, peer: int, feet: Vector3,
		tolerance: float, defeated: bool, busy: bool, skill_level: int, skill_name: String,
		room: int) -> String:
	if body == null or params == null:
		return "There's nothing to skin there."
	if defeated:
		return "You can't skin while defeated."
	if busy:
		return "Finish what you're doing first."
	if not body.can_skin(peer):
		return "You can only skin a %s you helped bring down, once." % params.name
	if not body.in_reach(feet, params.reach + tolerance):
		return "Too far from the %s." % params.name
	var level_error := params.level_error(skill_level, skill_name)
	if not level_error.is_empty():
		return level_error
	if room <= 0:
		return "Your inventory is full."
	return ""


## "" while a skinning can go on, else why it stopped (`body` null = the body
## is gone: it respawned). `hurt`: health dropped since the last check;
## `acting`: still in the lock and free to act (not staggered or moved).
static func interruption(body: Body, params: GatherNodeParams, feet: Vector3, tolerance: float,
		defeated: bool, acting: bool, hurt: bool) -> String:
	var what: String = params.name if params else "body"
	if defeated or not acting:
		return "Skinning interrupted."
	if hurt:
		return "Skinning interrupted: you were hit."
	if body == null:
		return "The %s is gone." % what
	if not body.in_reach(feet, params.reach + tolerance):
		return "You moved away from the %s." % what
	return ""


## Which body F means: of `bodies` within their kind's reach of `feet`
## (`reach_of`: kind -> m), the one nearest the crosshair (smallest angle
## between `aim_direction` from `aim_origin` and the body, ~0.4 m up). Its
## enemy id, or 0 if none.
static func pick(bodies: Array[Body], reach_of: Dictionary, feet: Vector3, aim_origin: Vector3,
		aim_direction: Vector3) -> int:
	var best := 0
	var best_angle := INF
	for body in bodies:
		if not body.in_reach(feet, float(reach_of.get(body.kind, 0.0))):
			continue
		var to := body.position + Vector3.UP * 0.4 - aim_origin
		var angle := aim_direction.angle_to(to) if to.length() > 0.001 else 0.0
		if angle < best_angle:
			best_angle = angle
			best = body.enemy_id
	return best
