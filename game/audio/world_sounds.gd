class_name WorldSounds
extends Node
## What the world sounds like to this client: every drawn player's swings,
## shots, steps, rolls and jumps, every drawn creature's voice, hits, zones, and
## fires, forges and water where they stand. It reads what is drawn (a player's
## predicted or interpolated PlayerState, Enemy.drawn_mode), so a sound comes when
## its picture does and nothing new is sent. Child of AudioDirector; AttackSounds
## works out when in an attack each sound falls.

const GROUND: Array[String] = ["grass", "dirt", "sand", "mud", "rock", "frost"]
const EMITTERS: Array[String] = ["fire", "forge", "stream", "lake"]
const CHEST := Vector3(0.0, 1.1, 0.0)
const FEET := Vector3(0.0, 0.1, 0.0)
## A move this far in one frame (m) is a teleport or a respawn, not a step.
const JUMP_AWAY := 4.0
## Fighting a player counts as combat this long after the last hit (ms).
const PVP_MS := 6000
## Meters from a forge within which work at a station rings on its anvil.
const FORGE_NEAR := 5.0


class PlayerWatch:
	extends RefCounted
	var serial := -1
	var events: Array[AttackSounds.Event] = []
	var position := Vector3.ZERO
	var walked := 0.0
	var on_floor := true
	var air := 0.0
	var air_jumps := 0
	var rolling := false
	var swapping := false
	var dead := false
	var rebirthing := false
	var gather := 0
	var gather_time := 0.0
	var gather_blows := 0


class EnemyWatch:
	extends RefCounted
	var mode := 0
	var dead := false
	var shielded := false


class ZoneWatch:
	extends RefCounted
	var kind := ""
	var visual: Node3D
	var first_pulse := 0.0


var director: AudioDirector

var _players: Dictionary[int, PlayerWatch] = {}
var _enemies: Dictionary[int, EnemyWatch] = {}
var _zones: Array[ZoneWatch] = []
var _world: World
var _region: RegionRules.Region
var _town := false
var _boss_near := false
var _fighting := false
var _last_pvp := -PVP_MS
var _search_in := 0.0
## Emitter kind -> where the nearest one stands (left out: none in reach).
var _nearest: Dictionary[String, Vector3] = {}
var _fires: PackedVector3Array = []
var _shield_status := -1
var _next_blow := 0.0


## Where the music is: "menu" (no World), "town" or a region's id ("other"
## outside every region).
func place() -> String:
	if _local() == null:
		return MusicRules.MENU
	if _town:
		return "town"
	return _region.id if _region else "other"


## The region whose wind is heard; "" on the start screens.
func region_id() -> String:
	if _local() == null:
		return ""
	return _region.id if _region else "other"


## Whether you are in a fight worth music: hurt or hurting within the last
## seconds, with something still fighting nearby.
func in_combat() -> bool:
	var local := _local()
	if local == null or local.state.dead or local.state.combat_ticks <= 0:
		return false
	return _fighting or Time.get_ticks_msec() - _last_pvp < PVP_MS


func near_boss() -> bool:
	var local := _local()
	return _boss_near and local != null and not local.state.dead


func quests() -> QuestSystem:
	return _world.get_node_or_null(^"Quests") as QuestSystem if is_instance_valid(_world) else null


func _local() -> Player:
	if not is_instance_valid(_world) or not _world.is_inside_tree():
		return null
	return _world.get_node_or_null("Players/%d" % multiplayer.get_unique_id()) as Player


func _process(delta: float) -> void:
	var world := get_node_or_null(^"/root/Main/World") as World
	if world != _world:
		_enter(world)
	var local := _local()
	if local == null:
		return
	var defs := SoundDefs.current()
	var heard := defs.number("creatures_heard", "range", 70.0)
	var ear := local.drawn_position()
	for node in world.get_node(^"Players").get_children():
		var player := node as Player
		if player and not player.is_queued_for_deletion():
			_watch_player(player, delta, defs, ear, heard)
	_boss_near = false
	_fighting = false
	for node in world.enemy_nodes():
		var enemy := node as Enemy
		if enemy and not enemy.is_queued_for_deletion():
			_watch_enemy(enemy, defs, ear, heard)
	_forget_the_gone(world)
	_watch_zones(delta, defs)
	_search_in -= delta
	if _search_in <= 0.0:
		_search_in = defs.number("ambience", "search", 0.25)
		_look_around(ear, defs)
	for kind in _nearest:
		var line: Array = Tuning.get_value("audio", "ambience", kind)
		director.hold_loop("ambience " + kind, line[0], _nearest[kind], line[1], line[2])


## A new World (or none): forget everyone, find the fires.
func _enter(world: World) -> void:
	_world = world
	_players.clear()
	_enemies.clear()
	_zones.clear()
	_nearest.clear()
	_fires = PackedVector3Array()
	_region = null
	_town = false
	_boss_near = false
	_shield_status = StatusDefs.current().index_of("rime_shield")
	if world == null or world.map == null:
		return
	for node in world.map.find_children("*", "MapProp", true, false):
		if (node as MapProp).kind == "brazier":
			_fires.append((node as MapProp).global_position + Vector3.UP)


func _forget_the_gone(world: World) -> void:
	for id: int in _players.keys():
		if not world.has_node("Players/%d" % id):
			_players.erase(id)
	for id: int in _enemies.keys():
		if not world.has_node("Enemies/%d" % id):
			_enemies.erase(id)


# --- Players ---

func _watch_player(player: Player, delta: float, defs: SoundDefs, ear: Vector3,
		heard: float) -> void:
	var state := player.state if player.is_local else player.view_state
	var at := player.drawn_position()
	var watch: PlayerWatch = _players.get(player.peer_id)
	if watch == null or at.distance_to(ear) > heard:
		_players[player.peer_id] = _first_look(state, at)
		return
	var db := 0.0 if player.is_local else defs.number("mix", "others", -5.0)
	_watch_life(player, state, watch, at, db)
	_watch_attack(player, state, watch, defs, at, db)
	_watch_moves(state, watch, at, db)
	if player.is_local or at.distance_to(ear) <= defs.number("feet", "others_range", 22.0):
		_watch_feet(state, watch, delta, defs, at, db)
	_watch_gathering(player, state, watch, delta, defs, at, db)
	watch.position = at


## Someone just came into view: whatever they're in the middle of isn't new.
static func _first_look(state: PlayerState, at: Vector3) -> PlayerWatch:
	var watch := PlayerWatch.new()
	watch.serial = state.attack_serial
	watch.position = at
	watch.on_floor = state.on_floor
	watch.air_jumps = state.air_jumps_used
	watch.rolling = state.is_dodging()
	watch.swapping = state.is_swapping()
	watch.dead = state.dead
	watch.rebirthing = state.is_rebirthing()
	watch.gather = state.gather_anim
	return watch


func _watch_life(player: Player, state: PlayerState, watch: PlayerWatch, at: Vector3,
		db: float) -> void:
	var rebirthing := state.is_rebirthing()
	if rebirthing and not watch.rebirthing:
		director.play_at("rebirth_burn", at + CHEST, db)
	elif state.dead and not watch.dead:
		if player.is_local:
			director.play("defeat")
		else:
			director.play_at("hurt", at + CHEST, db)
	elif watch.dead and not state.dead:
		if watch.rebirthing:
			director.play_at("rebirth_rise", at + CHEST, db)
		elif player.is_local:
			director.play("respawn")
	watch.dead = state.dead
	watch.rebirthing = rebirthing


func _watch_attack(player: Player, state: PlayerState, watch: PlayerWatch, defs: SoundDefs,
		at: Vector3, db: float) -> void:
	if state.attack_tick < 0 or state.dead:
		watch.events.clear()  # stopped short: the swing that never came isn't heard
		watch.serial = state.attack_serial
		return
	var attack := state.attack_params(player.params)
	if attack == null:
		return
	if watch.serial != state.attack_serial:
		watch.serial = state.attack_serial
		watch.events = AttackSounds.plan(state, player.params, defs)
	for event in AttackSounds.due(watch.events, state.attack_tick):
		director.play_at(event.sound, at + CHEST, db, 0.0, event.pitch)
	if attack.beam_color.a > 0.0 and state.attack_tick >= attack.windup_ticks \
			and state.attack_tick < attack.recovery_start_tick():
		director.hold_loop("beam %d" % player.peer_id, "ambience/beam_loop", at + CHEST, db)


func _watch_moves(state: PlayerState, watch: PlayerWatch, at: Vector3, db: float) -> void:
	var rolling := state.is_dodging()
	if rolling and not watch.rolling:
		director.play_at("roll" if state.on_floor else "wing_flap", at + CHEST, db)
	watch.rolling = rolling
	if state.air_jumps_used > watch.air_jumps:
		director.play_at("wing_flap", at + CHEST, db)
	watch.air_jumps = state.air_jumps_used
	var swapping := state.is_swapping()
	if swapping and not watch.swapping:
		director.play_at("swap", at + CHEST, db)
	watch.swapping = swapping


func _watch_feet(state: PlayerState, watch: PlayerWatch, delta: float, defs: SoundDefs,
		at: Vector3, db: float) -> void:
	var moved := at - watch.position
	if state.dead or moved.length() > JUMP_AWAY:
		watch.walked = 0.0
		watch.on_floor = state.on_floor
		watch.air = 0.0
		return
	if not state.on_floor:
		if watch.on_floor and moved.y > 0.01 and state.attack_tick < 0 and not state.is_dodging():
			director.play_at("jump", at + CHEST, db)
		watch.on_floor = false
		watch.air += delta
		watch.walked = 0.0
		return
	if not watch.on_floor:
		watch.on_floor = true
		if watch.air >= defs.number("feet", "land_after", 0.18):
			director.play_at("land", at + FEET, db)
			director.play_at(_ground_under(at, defs), at + FEET, db)
		watch.air = 0.0
		return
	if state.is_dodging() or delta <= 0.0:
		return
	var walked := Vector2(moved.x, moved.z).length()
	var speed := walked / delta
	if speed < defs.number("feet", "min_speed", 0.6):
		return
	watch.walked += walked
	var running := speed >= defs.number("feet", "run_from", 3.2)
	if watch.walked >= defs.number("feet", "run_step" if running else "walk_step", 1.5):
		watch.walked = 0.0
		director.play_at(_ground_under(at, defs), at + FEET, db + (0.0 if running else -4.0))


## The footstep for the ground at `at`: water deep enough to splash, else the
## terrain's strongest layer; "other" off the terrain.
func _ground_under(at: Vector3, defs: SoundDefs) -> String:
	var terrain: Array = WaterLevel.terrain_of(_world)
	var shape: TerrainShape = terrain[0]
	if shape == null:
		return defs.footstep("other")
	var ground := shape.surface_height(at.x, at.z)
	var feet := at.y - float(terrain[1])
	var water := shape.water_height_at(at.x, at.z)
	if not is_nan(water) and water - maxf(ground, feet) >= defs.number("feet", "splash_depth", 0.12):
		return defs.footstep("water")
	if feet - ground > 0.35:  # on a step, a crate, a wall
		return defs.footstep("other")
	var frost := _world.map.regions().frost_at(Vector2(at.x, at.z), shape.bounds())
	var weights := shape.ground_weights(Vector3(at.x, ground, at.z),
			shape.surface_normal(at.x, at.z), frost)
	return defs.footstep(strongest(weights))


static func strongest(weights: PackedFloat32Array) -> String:
	var best := 0
	for i in mini(weights.size(), GROUND.size()):
		if weights[i] > weights[best]:
			best = i
	return GROUND[best]


## Blows of the axe and pick in time with the clip, which fits its swings into
## the gather's length; the recall's hum; the anvil while you make something.
func _watch_gathering(player: Player, state: PlayerState, watch: PlayerWatch, delta: float,
		defs: SoundDefs, at: Vector3, db: float) -> void:
	if state.gather_anim != watch.gather:
		watch.gather = state.gather_anim
		watch.gather_time = 0.0
		watch.gather_blows = 0
	if watch.gather == 0:
		if player.is_local:
			_watch_anvil(state, delta, defs)
		return
	var clip := str(PlayerState.GATHER_ANIMS[watch.gather])
	if clip == "recall":
		director.hold_loop("recall %d" % player.peer_id, "ambience/recall_loop", at + CHEST, db)
		return
	watch.gather_time += delta
	var line: Dictionary = Tuning.get_optional("audio", "gathering", clip, {})
	var length := state.gather_ticks / float(Engine.physics_ticks_per_second)
	var blows := blows_by(watch.gather_time, length, int(line.get("swings", 1)),
			float(line.get("at", 0.5)))
	if blows > watch.gather_blows:
		watch.gather_blows = blows
		var sound := str(line.get("sound", ""))
		director.play_at("skin" if clip == "pick" and _body_near(at) else sound, at + FEET, db)


## How many blows have landed `time` s into a gather of `length` s with
## `swings` even swings, each landing at `at` (0..1) of its swing.
static func blows_by(time: float, length: float, swings: int, at: float) -> int:
	if length <= 0.0 or swings <= 0:
		return 0
	return clampi(floori(time / (length / swings) + 1.0 - at), 0, swings)


func _body_near(at: Vector3) -> bool:
	for node in _world.enemy_nodes():
		var enemy := node as Enemy
		if enemy and enemy.dead and enemy.kind == "hart" \
				and enemy.global_position.distance_to(at) < 4.0:
			return true
	return false


func _watch_anvil(state: PlayerState, delta: float, defs: SoundDefs) -> void:
	var crafting := _world.get_node_or_null(^"Crafting") as CraftingSystem
	if state.equip_left <= 0 or crafting == null or not crafting.is_crafting():
		_next_blow = 0.25
		return
	_next_blow -= delta
	if _next_blow <= 0.0:
		_next_blow = defs.number("gathering", "anvil_every", 0.85)
		var here := _local().drawn_position()
		var station := _nearest_station("forge", here)
		# Cooking at a campfire has no anvil.
		if station.is_finite() and station.distance_to(here) <= FORGE_NEAR:
			director.play_at("anvil", station + CHEST)


# --- Creatures ---

func _watch_enemy(enemy: Enemy, defs: SoundDefs, ear: Vector3, heard: float) -> void:
	var at := enemy.global_position
	var boss := defs.is_boss(enemy.kind)
	var distance := at.distance_to(ear)
	if distance > heard and not boss:
		_enemies.erase(enemy.enemy_id)
		return
	var shielded := _shield_status >= 0 and enemy.drawn_statuses.has(_shield_status)
	var watch: EnemyWatch = _enemies.get(enemy.enemy_id)
	var fighting := not enemy.dead and is_fighting(enemy.drawn_mode)
	if boss and fighting and distance <= defs.number("music", "boss_range", 55.0):
		_boss_near = true
	if fighting and enemy.drawn_mode != EnemyBrain.Mode.FLEE:
		_fighting = true
	if watch == null:
		watch = EnemyWatch.new()
		_enemies[enemy.enemy_id] = watch
	elif enemy.dead and not watch.dead:
		_voice(enemy, "death", defs)
		if boss and distance <= defs.number("music", "boss_range", 55.0):
			Sfx.sting("boss_down")
	elif not enemy.dead:
		if fighting and not is_fighting(watch.mode):
			_voice(enemy, "call", defs)
		if enemy.drawn_mode == EnemyBrain.Mode.ATTACK and watch.mode != EnemyBrain.Mode.ATTACK:
			_voice(enemy, "attack", defs)
		if watch.shielded and not shielded and fighting:
			director.play_at("boss_shield_break", at + CHEST)
	watch.mode = enemy.drawn_mode
	watch.dead = enemy.dead
	watch.shielded = shielded


static func is_fighting(mode: int) -> bool:
	return mode in [EnemyBrain.Mode.CHASE, EnemyBrain.Mode.ATTACK, EnemyBrain.Mode.STAGGERED,
			EnemyBrain.Mode.FLEE]


func _voice(enemy: Enemy, what: String, defs: SoundDefs) -> void:
	director.play_at(defs.enemy(enemy.kind, what), enemy.global_position + CHEST, 0.0, 0.0,
			defs.enemy_pitch(enemy.kind))


# --- Hits and zones (through Sfx, as World and ZoneSystem draw them) ---

## A hit as it's drawn; `result` is one of World.HIT_*.
func hit(attacker_id: int, target: Node3D, result: int) -> void:
	if not is_instance_valid(_world):
		return
	var defs := SoundDefs.current()
	var me := multiplayer.get_unique_id()
	var enemy := target as Enemy
	var player := target as Player
	var on_me := player != null and player.is_local
	var mine := attacker_id == me or on_me
	if attacker_id > 0 and player and attacker_id != player.peer_id and mine \
			and result != World.HIT_HEALED:
		_last_pvp = Time.get_ticks_msec()
	var at := target.global_position + CHEST
	var db := 0.0 if mine else defs.number("mix", "others", -5.0)
	var outcome := outcome_sound(result, mine)
	if not outcome.is_empty():
		director.play_at(outcome, at, db)
	if result not in [World.HIT_DAMAGED, World.HIT_DEFEATED, World.HIT_CRITICAL,
			World.HIT_UNSHAKEN]:
		return
	director.play_at(_blow_sound(attacker_id, defs), at, db)
	if on_me and result != World.HIT_DEFEATED:
		director.play("hurt")
	elif enemy and result != World.HIT_DEFEATED \
			and randf() < defs.number("enemy_voices", "hurt_chance", 0.65):
		_voice(enemy, "hurt", defs)


## The sound a result has of its own, over or in place of the blow's.
static func outcome_sound(result: int, mine: bool) -> String:
	match result:
		World.HIT_CRITICAL:
			return "crit" if mine else ""
		World.HIT_EVADED:
			return "evade" if mine else ""
		World.HIT_BLOCKED:
			return "block"
		World.HIT_GUARD_BROKEN:
			return "guard_break"
		World.HIT_PARRIED:
			return "parry"
		World.HIT_HEALED:
			return "heal"
		World.HIT_ABSORBED:
			return "absorb"
		World.HIT_SHIELDED:
			return "shielded"
	return ""


func _blow_sound(attacker_id: int, defs: SoundDefs) -> String:
	if attacker_id < 0:
		var enemy := _world.get_node_or_null("Enemies/%d" % attacker_id) as Enemy
		return defs.enemy(enemy.kind if enemy else "default", "hit")
	var player := _world.get_node_or_null("Players/%d" % attacker_id) as Player
	if player == null:
		return "hit_blunt"
	var state := player.state if player.is_local else player.view_state
	return defs.weapon("wings" if state.is_using_wing() else state.weapon_id(), "hit")


func zone(params: ZoneParams, visual: Node3D, age: int) -> void:
	var defs := SoundDefs.current()
	var tps := float(Engine.physics_ticks_per_second)
	if age < tps * 0.5:
		director.play_at(defs.zone(params.id, "start"), visual.global_position + CHEST)
	var watch := ZoneWatch.new()
	watch.kind = params.id
	watch.visual = visual
	watch.first_pulse = (params.first_pulse_ticks - age) / tps
	if watch.first_pulse >= 0.0 or not defs.zone(params.id, "loop").is_empty():
		_zones.append(watch)


func _watch_zones(delta: float, defs: SoundDefs) -> void:
	for i in range(_zones.size() - 1, -1, -1):
		var watch := _zones[i]
		if not is_instance_valid(watch.visual) or watch.visual.is_queued_for_deletion():
			_zones.remove_at(i)
			continue
		var at := watch.visual.global_position + CHEST
		if watch.first_pulse >= 0.0:
			watch.first_pulse -= delta
			if watch.first_pulse < 0.0:
				director.play_at(defs.zone(watch.kind, "hit"), at)
		director.hold_loop("zone %d" % watch.visual.get_instance_id(),
				defs.zone(watch.kind, "loop"), at)


# --- Places ---

## Which region and town this is, and the nearest fire, forge and water.
func _look_around(ear: Vector3, defs: SoundDefs) -> void:
	var map := _world.map
	if map == null:
		return
	_region = map.regions().region_with_margin(ear, _region, 6.0)
	var recall := _world.get_node_or_null(^"Recall") as RecallSystem
	_town = recall != null and recall.safe_town_at(ear) >= 0
	_nearest.clear()
	var campfire := _nearest_station("campfire", ear)
	_consider("fire", nearest_of(_fires + PackedVector3Array([campfire]) if campfire.is_finite() else _fires, ear),
			ear, defs)
	_consider("forge", _nearest_station("forge", ear), ear, defs)
	var terrain: Array = WaterLevel.terrain_of(_world)
	var shape: TerrainShape = terrain[0]
	if shape == null:
		return
	var lake := Vector3.INF
	for i in shape.waters.size():
		var center: Vector2 = shape.waters[i][0]
		var out := Vector2(ear.x, ear.z) - center
		var shore := center + out.limit_length(float(shape.waters[i][1]) * 0.85)
		var spot := Vector3(shore.x, shape.water_surface(i) + float(terrain[1]), shore.y)
		if spot.distance_to(ear) < lake.distance_to(ear) or not lake.is_finite():
			lake = spot
	_consider("lake", lake, ear, defs)
	var stream := Vector3.INF
	for i in shape.streams.size():
		if shape.is_stream_dry(i):  # the Sunfall River before its head gate opens
			continue
		var near := shape.stream_nearest(i, ear.x, ear.z)
		if near.x < 60.0:
			var on_it := shape.stream_point(i, near.y)
			var spot := Vector3(on_it.x, shape.stream_surface(i, on_it.x, on_it.y)
					+ float(terrain[1]), on_it.y)
			if spot.distance_to(ear) < stream.distance_to(ear) or not stream.is_finite():
				stream = spot
	_consider("stream", stream, ear, defs)


func _consider(kind: String, at: Vector3, ear: Vector3, _defs: SoundDefs) -> void:
	var line: Array = Tuning.get_value("audio", "ambience", kind)
	if at.is_finite() and at.distance_to(ear) <= float(line[2]):
		_nearest[kind] = at


static func nearest_of(spots: PackedVector3Array, to: Vector3) -> Vector3:
	var best := Vector3.INF
	for spot in spots:
		if not best.is_finite() or spot.distance_squared_to(to) < best.distance_squared_to(to):
			best = spot
	return best


## The nearest station of `kind` (data/stations.cfg), or INF.
func _nearest_station(kind: String, to: Vector3) -> Vector3:
	var crafting := _world.get_node_or_null(^"Crafting") as CraftingSystem
	var spots := PackedVector3Array()
	if crafting:
		for station in crafting.stations:
			if station.kind == kind:
				spots.append(station.position)
	return nearest_of(spots, to)
