class_name FishingSystem
extends Node
## Fishing over the network. World adds one at World/Fishing on the server and
## on every client (RPCs are matched by node path). The rules are FishingRules'
## (data/fishing.cfg); nothing here is in snapshots.
##
## Client -> server, reliable, no arguments: _request_cast() (F facing water,
## last in F's order: LootSystem) and _request_pull() (F again while a line is
## out).
## Server: the line lands where FishingRules.cast_point says from the player's
## own position and aim; then the walk-only lock with the "fish" pose
## (PlayerState.start_gather, a server event, seen by everyone) and a bite at a
## random moment only the server knows (shorter with the fishing level, like a
## gather). A pull before the bite loses it, one within hook_window (+ grace)
## lands a fish picked by region and level (a stack in the bag, `caught`),
## later it's gone. Moving, being hurt, staggered or defeated ends the cast.
## Server -> owner: _receive_cast(), _receive_bite(), _receive_ended(result).
## SUMMARY fishing casts= caught= early= missed= interrupted= refused=.
##
## Client: the prompt ("[F] Fish", then "A bite! [F] Pull it in") and the look
## (FishingLines: every angler's line and float, worked out from the drawn pose).

## Server: `peer` landed `amount` of a fish (the kind is its item id): XP,
## quests and first-time bonuses, as GatheringSystem.gathered.
signal caught(peer: int, skill: String, kind: String, amount: int)

const SKILL := "fishing"
const ANIM := "fish"
const PROMPT_COLOR := Color(0.65, 0.85, 1.0)
const BITE_COLOR := Color(1.0, 0.85, 0.35)
## _receive_ended results.
enum Result {CAUGHT, LOST}


## Server: a line in the water.
class Cast:
	extends RefCounted
	var elapsed := 0
	var bite := 0
	var bitten := false
	var health := 0.0
	var region := ""


## World/Players, World/Loot, World/Tradeskills and World/Map. Set by World
## before adding this node.
var players: Node3D
var loot: LootSystem
var tradeskills: TradeskillSystem
var map: GameMap
## (peer, skill) -> time multiplier and bonus units, as GatheringSystem's.
var time_multiplier_hook := Callable()
var yield_bonus_hook := Callable()

var _is_client := false
var _shape: TerrainShape
var _offset := 0.0
var _regions: RegionRules
# Server
var _verbose := false
var _rng := RandomNumberGenerator.new()
var _casts: Dictionary[int, Cast] = {}
var _cast_count := 0
var _caught := 0
var _early := 0
var _missed := 0
var _interrupted := 0
var _refused := 0
# Client
## The local player's line: out, and something is on it.
var line_out := false
var biting := false
var _cast_msec := 0
var _pulled := false
var _casts_sent := 0
var _landed := 0


func _ready() -> void:
	if map and map.terrain:
		var shape := map.terrain.shape()
		if not (shape.waters.is_empty() and shape.streams.is_empty()):
			_shape = shape
			_offset = map.terrain.global_position.y
	_regions = map.regions() if map else RegionRules.new()
	if multiplayer.is_server():
		_rng.randomize()
		_verbose = LaunchArgs.has_flag("verbose")
		Net.player_left.connect(func(peer: int) -> void: _casts.erase(peer))
		var regions := PackedStringArray()
		for region in _regions.regions:
			regions.append(region.id)
		if _shape:
			for problem in FishingRules.current().validate(ItemDatabase.current(), TradeskillDefs.current(), regions):
				push_error("Fishing data: " + problem)
		return
	_is_client = true
	if _shape and DisplayServer.get_name() != "headless":
		var lines := FishingLines.new()
		lines.name = "Lines"
		lines.fishing = self
		add_child(lines)


## Where a player at `from` facing `yaw` would cast, or FishingRules.NOWHERE.
func cast_point(from: Vector3, yaw: float) -> Vector3:
	return FishingRules.current().cast_point(_shape, _offset, from, yaw)


func _region_at(point: Vector3) -> String:
	var region := _regions.region_at(point)
	return region.id if region else ""


# --- Server ---

@rpc("any_peer", "call_remote", "reliable")
func _request_cast() -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null:
		return
	var rules := FishingRules.current()
	var tps := float(Engine.physics_ticks_per_second)
	var point := cast_point(player.global_position, player.last_aim_yaw)
	var region := _region_at(point) if point != FishingRules.NOWHERE else ""
	var choices := rules.biting(region, tradeskills.level(peer, SKILL))
	var room := choices.any(func(f: FishingRules.Fish) -> bool: return loot.resource_room(peer, f.id) > 0)
	var error := FishingRules.start_error(player.state.dead,
			_casts.has(peer) or player.state.is_equipping(), point, not choices.is_empty(), room)
	if error.is_empty():
		var entry := Cast.new()
		var faster := float(time_multiplier_hook.call(peer, SKILL)) if time_multiplier_hook.is_valid() else 1.0
		entry.bite = rules.roll_bite_ticks(_rng, faster, tps)
		entry.health = player.health
		entry.region = region
		# The lock is as long for every cast, so its length gives nothing away.
		var ticks := roundi(rules.bite_max * tps) + rules.hook_ticks(tps) + 2
		if player.state.start_gather(ticks, PlayerState.gather_anim_index(ANIM), player.last_aim_yaw):
			_casts[peer] = entry
			_cast_count += 1
			_receive_cast.rpc_id(peer)
			return
		error = "Finish what you're doing first."
	_refused += 1
	loot.notify_action(peer, error)


@rpc("any_peer", "call_remote", "reliable")
func _request_pull() -> void:
	if _is_client:
		return
	var peer := multiplayer.get_remote_sender_id()
	var player := players.get_node_or_null(str(peer)) as Player
	if player == null or not _casts.has(peer):
		return
	var entry := _casts[peer]
	match FishingRules.current().pull(entry.elapsed, entry.bite, float(Engine.physics_ticks_per_second)):
		FishingRules.Pull.EARLY:
			_early += 1
			_end(player, "Too soon: nothing had bitten yet.")
		FishingRules.Pull.CAUGHT:
			_land(player, entry)
		_:
			_missed += 1
			_end(player, "It got away.")


## Server: a fish on the line in time.
func _land(player: Player, entry: Cast) -> void:
	var peer := player.peer_id
	var kind := FishingRules.current().pick_fish(entry.region, tradeskills.level(peer, SKILL), _rng)
	var bonus := int(yield_bonus_hook.call(peer, SKILL)) if yield_bonus_hook.is_valid() else 0
	_end(player, "", Result.CAUGHT)
	var added := loot.give_resources(peer, kind, 1 + bonus)
	if added <= 0:
		return  # no room for this one (give_resources said so)
	_caught += added
	if _verbose:
		print("[server] fishing: %d landed %d %s" % [peer, added, kind])
	caught.emit(peer, SKILL, kind, added)


## Server: the line comes in; `reason` goes to the owner's feed.
func _end(player: Player, reason: String, result := Result.LOST) -> void:
	_casts.erase(player.peer_id)
	player.state.cancel_equip()
	_receive_ended.rpc_id(player.peer_id, result)
	if not reason.is_empty():
		loot.notify_action(player.peer_id, reason)


func _physics_process(_delta: float) -> void:
	if _is_client:
		return
	var rules := FishingRules.current()
	var tps := float(Engine.physics_ticks_per_second)
	for peer: int in _casts.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null:
			_casts.erase(peer)
			continue
		var entry := _casts[peer]
		entry.elapsed += 1
		var reason := FishingRules.interruption(player.state.dead,
				player.state.is_equipping() and player.state.can_act(), player.health < entry.health,
				CraftProgress.is_moving(player.last_move, player.last_buttons))
		if not reason.is_empty():
			_interrupted += 1
			_end(player, reason)
			continue
		entry.health = player.health
		if not entry.bitten and entry.elapsed >= entry.bite:
			entry.bitten = true
			_receive_bite.rpc_id(peer)
		elif rules.pull(entry.elapsed, entry.bite, tps) == FishingRules.Pull.LATE:
			_missed += 1
			_end(player, "It got away.")


func print_summary() -> void:
	print("SUMMARY fishing casts=%d caught=%d early=%d missed=%d interrupted=%d refused=%d" % [
			_cast_count, _caught, _early, _missed, _interrupted, _refused])


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_cast() -> void:
	line_out = true
	biting = false
	_pulled = false
	_cast_msec = Time.get_ticks_msec()


@rpc("authority", "call_remote", "reliable")
func _receive_bite() -> void:
	biting = line_out


@rpc("authority", "call_remote", "reliable")
func _receive_ended(result: int) -> void:
	line_out = false
	biting = false
	if result == Result.CAUGHT:
		_landed += 1


## Client: F would cast from here: water ahead with something in it for our level.
func can_cast(local: Player) -> bool:
	if _shape == null or local == null or local.state.dead or line_out:
		return false
	var point := cast_point(local.drawn_position(), local.last_aim_yaw)
	if point == FishingRules.NOWHERE:
		return false
	var level := tradeskills.local.level(SKILL) if tradeskills.local else Tradeskills.START_LEVEL
	return not FishingRules.current().biting(_region_at(point), level).is_empty()


func request_cast() -> void:
	_casts_sent += 1
	_request_cast.rpc_id(1)


## Client: F while our line is out.
func request_pull() -> void:
	if _pulled or Time.get_ticks_msec() - _cast_msec < FishingRules.current().recast_guard * 1000.0:
		return
	_pulled = true
	_request_pull.rpc_id(1)


## Client: the prompt while F would fish or a line is out, or "".
func prompt_text(local: Player) -> String:
	var key := InputActions.key_label(&"pickup")
	if line_out:
		return "A bite!  [%s] Pull it in" % key if biting else "Waiting for a bite..."
	return "[%s] Fish" % key if can_cast(local) else ""


func print_client_summary() -> void:
	print("SUMMARY client=%d fishing casts_sent=%d landed=%d" % [multiplayer.get_unique_id(), _casts_sent, _landed])
