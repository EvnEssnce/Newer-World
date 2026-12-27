class_name LootSystem
extends Node
## Loot drops, pickup, inventories and equipped gear over the network. World adds one at
## World/Loot on the server and on every client (RPCs are matched by node path).
## Not part of the predicted sim: nothing here touches PlayerState or the inputs.
##
## Server: owns every player's Inventory and the GroundLoot. When an enemy dies,
## each player who damaged it (Enemy.damaged_by) gets their own roll of its loot
## table (personal loot), dropped where it died; only that player is told about
## it. F sends a pickup request with nothing in it: the server picks up the
## sender's own drops within pickup_range of its own position for them, nearest
## first, until the inventory is full. Drops expire after `lifetime`.
## Equipping: the client asks to equip a bag item into an equip slot (or take
## one off); the server checks it (Equipment.check), starts the equip time
## (PlayerState.start_equip, a server event, so walking only) and applies the
## change on the step it ends (Player.equip_finished): a weapon item also sets
## that loadout slot's weapon type (BuildService.apply_weapons). The totals go
## to Player.gear / bonus_max_health, which World's combat numbers read.
## A joining character's saved bag and gear come in through add_player;
## save_changed tells World/Saves whenever either changes.
## Gathering (World/Gathering) puts resource stacks in the bag through
## give_resources; crafting (World/Crafting) changes it through bag_of /
## bag_changed. F is one interact key: it picks up loot in reach, else talks
## to the NPC NpcSystem.target_npc names, else gathers
## the node GatheringSystem.target_node names, else opens the crafting panel of
## the station CraftingSystem.target_station names (GatherNode.interact_choice).
## Client: draws its own drops (LootDropVisual), shows the pickup prompt, a feed
## of what it picked up and the equip bar (LootHud), and the inventory on I
## (InventoryPanel). A --bot picks up whatever of its own lands within reach and
## puts on armor and Wing Enhancements that beat what it wears.

## Bot: milliseconds between pickup requests while one of its drops is in reach.
const BOT_PICKUP_INTERVAL_MS := 500
## Bot: asks only within this fraction of pickup_range, so a drop right at the
## edge (where its position and the server's can disagree) isn't asked for.
const BOT_PICKUP_REACH := 0.8

## Client: seconds between two looks at what F would use here (it goes through
## every node, station and shore: too much for every frame).
const PROMPT_INTERVAL := 0.06

## Bot: equips only in these parts of its 8 s cycle (World.bot_phase): the
## first second of its fight turn (it's often still walking up; a Juggernaut's
## long recoveries can fill a shorter window), and as the circling starts, so
## the 1 s equip time is over before its swap retry (7.2 s), dodges and 7.6 s
## respec.
const BOT_EQUIP_PHASES: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(6.0, 6.2)]
## ...but its first piece goes on as soon as it can, up to this part of the
## cycle: a run with one late kill had no window left after it.
const BOT_FIRST_EQUIP_BY := 6.2
## Bot: walks to its first drop that lands out of reach, for at most this long
## (ms) in all, so a pickup never hangs on where a Husk happened to die.
const BOT_FETCH_MS := 8000
## The "[F] Mine ..." prompt's color.
const GATHER_PROMPT_COLOR := Color(0.85, 0.95, 0.75)

## Server: `peer`'s bag or gear changed (World/Saves marks it for saving).
signal save_changed(peer: int)

## World/Players. Set by World before adding this node.
var players: Node3D
## World/Builds (weapon items change the loadout). Set by World.
var builds: BuildService
## World/Gathering: F gathers a node when no loot is in reach. Set by World.
var gathering: GatheringSystem
## World/Crafting: F opens a station's panel when no loot or node is in reach. Set by World.
var crafting: CraftingSystem
## World/Npcs (client: F talks to an NPC after loot, before nodes). Set by World.
var npcs: NpcSystem
## World/Interact (client: F uses a quest interactable after an NPC, before
## nodes). Set by World.
var interact: InteractSystem
## World/Fishing (client: F casts a line when nothing else is there to do, and
## pulls it in). Set by World.
var fishing: FishingSystem
## Set by World (server): crafting levels for the loot tier unlock's crafting
## path (LootRules, loot.cfg [unlock] crafting_path).
var tradeskills: TradeskillSystem
## Set by World (server): each character's completed quests and kept tiers
## for the loot tier unlock (LootRules).
var quests: QuestSystem
## Server: (peer, item_id) -> bool, true while a quest still names that quest
## item (QuestSystem.keeps_item): discarding it is refused. Set by World.
var keeps_quest_item: Callable

var _is_client := false
var _db: ItemDatabase
var _pickup_range := 2.5
# Server
var _tick := 0
var _lifetime_ticks := 0
var _scatter := 1.0
var _spot_attempts := 8
var _spot_probe := SphereShape3D.new()
## Drops whose first spot was blocked and that landed on another (or the body).
var _spots_moved := 0
## Of those, drops that fell back to the body's own spot.
var _spots_fallback := 0
var _slots := 0
var _ground := GroundLoot.new()
var _inventories: Dictionary[int, Inventory] = {}
var _equipment: Dictionary[int, Equipment] = {}
## Peer -> the gear change it's waiting on: ["equip", item uid, equip slot] or
## ["unequip", 0, equip slot].
var _pending: Dictionary[int, Array] = {}
var _equips := 0
var _unequips := 0
var _rng := RandomNumberGenerator.new()
var _verbose := false
var _kills_rolled := 0
var _drops := 0
var _items_dropped := 0
var _pickups := 0
var _items_picked := 0
var _expired := 0
var _full_refusals := 0
var _discards := 0
## Gear items salvaged (SalvageRules), and requests refused.
var _salvaged := 0
var _salvage_refused := 0
var _meals_eaten := 0
## Server: items taken by LostItems (lose_items), by cause.
var _lost_on_death := 0
var _lost_on_recall := 0
## Rarity id -> items dropped of it.
var _dropped_by_rarity: Dictionary[String, int] = {}
# Client
## The local player's inventory, as the server last sent it.
var inventory: Array[Item] = []
var capacity := 0
## The local player's equipped gear, as the server last sent it.
var equipment := Equipment.new()
var _equip_text := ""
var _equip_ticks := 1
## Client: seconds until the use prompt is worked out again.
var _prompt_in := 0.0
var _bot_next_equip_msec := 0
var _bot_last_phase := 0.0
## Drop id -> [position: Vector3, items: Array[Item], visual: LootDropVisual].
var _seen: Dictionary[int, Array] = {}
var _drops_seen := 0
var _picked_seen := 0
var _hud: LootHud
var _panel: InventoryPanel
var _bot := false
var _bot_next_pickup_msec := 0
var _bot_fetch_msec := -1
## Bot: one of its drops is gone from the ground: it picked it up.
var _bot_fetched := false


func _ready() -> void:
	_db = ItemDatabase.current()
	_pickup_range = Tuning.get_value("loot", "drops", "pickup_range")
	if multiplayer.is_server():
		_lifetime_ticks = roundi(Tuning.get_value("loot", "drops", "lifetime")
				* Engine.physics_ticks_per_second)
		_slots = Tuning.get_value("loot", "inventory", "slots")
		_scatter = Tuning.get_value("loot", "drops", "scatter")
		_spot_attempts = Tuning.get_value("loot", "drops", "spot_attempts")
		_spot_probe.radius = Tuning.get_value("loot", "drops", "spot_probe_radius")
		_rng.randomize()
		_verbose = LaunchArgs.has_flag("verbose")
		Net.player_left.connect(_on_peer_left)
	else:
		_is_client = true
		_bot = LaunchArgs.has_flag("bot")
		_hud = LootHud.new()
		add_child(_hud)
		_panel = InventoryPanel.new()
		_hud.add_child(_panel)
		_panel.setup(self, _db)
		# For checking the panel from --screenshot-dir frames.
		if LaunchArgs.has_flag("inventory-panel"):
			_panel.toggle()


func _physics_process(_delta: float) -> void:
	if _is_client:
		return
	_tick += 1
	# A change whose equip time ended without finishing (defeated meanwhile).
	for peer: int in _pending.keys():
		var player := players.get_node_or_null(str(peer)) as Player
		if player == null or not player.state.is_equipping():
			_pending.erase(peer)
			if player:
				_receive_notice.rpc_id(peer, "Gear change interrupted.")
	for drop in _ground.expire(_tick):
		_expired += 1
		if _has_player(drop.owner):
			_receive_drop_removed.rpc_id(drop.owner, drop.id)


func _process(delta: float) -> void:
	if not _is_client:
		return
	var local := local_player()
	var in_reach: Array[int] = []
	if local:
		in_reach = _drops_in_reach(local, _pickup_range)
	if _bot and local and not local.state.dead and Time.get_ticks_msec() >= _bot_next_pickup_msec \
			and not _drops_in_reach(local, _pickup_range * BOT_PICKUP_REACH).is_empty():
		_bot_next_pickup_msec = Time.get_ticks_msec() + BOT_PICKUP_INTERVAL_MS
		_request_pickup.rpc_id(1)
	var prompt := ""
	if not in_reach.is_empty() and not local.state.dead:
		var items: Array[Item] = []
		for id: int in in_reach:
			items.append_array(_seen[id][1])
		var best := Item.best_of(items, _db)
		prompt = "[%s] Pick up %s" % [InputActions.key_label(&"pickup"), best.display_name(_db)]
		if items.size() > 1:
			prompt += "  (+%d more)" % (items.size() - 1)
		_prompt_in = 0.0
		_hud.set_prompt(prompt, best.rarity_color(_db))
	elif fishing and local and fishing.line_out:
		_hud.set_prompt(fishing.prompt_text(local),
				FishingSystem.BITE_COLOR if fishing.biting else FishingSystem.PROMPT_COLOR)
	elif gathering and local and not local.state.is_equipping():
		_prompt_in -= delta
		if _prompt_in <= 0.0:
			_prompt_in = PROMPT_INTERVAL
			_show_use_prompt(local)
	else:
		_prompt_in = 0.0
		_hud.set_prompt("", Color.WHITE)
	# (No bar while fishing: how long a bite takes is a surprise.)
	if local and local.state.is_equipping() and not (fishing and fishing.line_out):
		_hud.set_equip_progress(_equip_text if not _equip_text.is_empty() else "Changing gear",
				1.0 - local.state.equip_left / float(_equip_ticks))
	else:
		_hud.set_equip_progress("", 0.0)
	if _bot and local:
		_bot_equip(local)


## Client: the prompt for what F would use here (a person, a quest object, a
## node or body, a station, the water), in F's order.
func _show_use_prompt(local: Player) -> void:
	var prompt := npcs.prompt_text(local) if npcs else ""
	var color := NpcSystem.PROMPT_COLOR
	if prompt.is_empty() and interact:
		prompt = interact.prompt_text(local)
		color = QuestSystem.QUEST_COLOR
	if prompt.is_empty():
		prompt = gathering.prompt_text(local)
		color = GatheringSystem.LOCKED_PROMPT_COLOR if gathering.prompt_locked(local) else GATHER_PROMPT_COLOR
	if prompt.is_empty() and crafting and not crafting.panel_open():
		prompt = crafting.prompt_text(local)
	if prompt.is_empty() and fishing and not (crafting and crafting.panel_open()):
		prompt = fishing.prompt_text(local)
		color = FishingSystem.PROMPT_COLOR
	_hud.set_prompt(prompt, color)


# --- Server ---

## A player joined (already in World/Players, build applied): their saved bag
## and gear (`save`; null or a new character = empty), and send them. Saved
## gear the class can't wear, and weapon items whose type isn't in the loadout,
## go back to the bag (past its capacity if need be: nothing is lost).
func add_player(peer: int, save: CharacterSave = null) -> void:
	_inventories[peer] = save.make_inventory(_slots) if save else Inventory.new(_slots)
	_equipment[peer] = save.make_equipment() if save else Equipment.new()
	var player := players.get_node_or_null(str(peer)) as Player
	if save and player and player.build:
		var bag := _inventories[peer]
		var worn := _equipment[peer]
		var class_def := player.build.class_def
		var back: Array[Item] = []
		for equip_slot in worn.slots_off_for_class(_db, class_def.id, class_def.weapons):
			back.append(worn.unequip(equip_slot))
		back.append_array(worn.sync_weapons(player.state.weapons, _db))
		for item in back:
			if not bag.add(item):
				bag.capacity += 1
				bag.add(item)
				bag.capacity -= 1
			print("[server] peer %d: saved %s can't be worn now, back in the bag" % [peer, item.describe(_db)])
	if player and player.build:
		_apply_gear(player)
	_send_inventory(peer)


## An enemy died: everyone who damaged it and is still here gets their own
## roll of its loot table, dropped on the ground `scatter` m from where it died.
func on_enemy_killed(enemy: Enemy) -> void:
	var table: ItemDatabase.LootTable = _db.tables.get(enemy.params.loot_table)
	if table == null:
		return
	var contributors: Array[int] = []
	for peer: int in enemy.damaged_by:
		if _inventories.has(peer) and _has_player(peer):
			contributors.append(peer)
	if contributors.is_empty():
		return
	_kills_rolled += 1
	var weights: Dictionary[int, Dictionary] = {}
	for peer in contributors:
		var player := players.get_node(str(peer)) as Player
		if player.build != null:
			var class_def := player.build.class_def
			weights[peer] = LootRoller.class_item_weights(table.item_weights, _db, class_def.id,
					class_def.weapons, _db.own_class_weight, _db.other_class_weight)
	var loot := LootRoller.roll_kill(table, _db, contributors, _rng, enemy.params.gear_score, weights,
			_unlocked_tiers(contributors))
	for peer: int in loot:
		var items: Array[Item] = []
		items.assign(loot[peer])
		var position := _drop_spot(enemy.global_position, _rng.randf() * TAU)
		var drop := _ground.add(peer, position, items, _tick, _lifetime_ticks)
		_drops += 1
		_items_dropped += items.size()
		for item in items:
			_dropped_by_rarity[item.rarity] = _dropped_by_rarity.get(item.rarity, 0) + 1
		if _verbose:
			var described := PackedStringArray()
			for item in items:
				described.append(item.describe(_db))
			print("[server] loot: enemy %d dropped for %d: %s" % [enemy.enemy_id, peer,
					", ".join(described)])
		_send_drop(drop)


## peer -> unlocked item tiers (LootRules.player_tiers): the quests each
## player completed, tiers kept from the old crafting rule and, with loot.cfg
## [unlock] crafting_path, its crafting levels; empty when the rule is off
## (drops then aren't capped).
func _unlocked_tiers(peers: Array[int]) -> Dictionary[int, Dictionary]:
	var result: Dictionary[int, Dictionary] = {}
	if not Tuning.get_optional("loot", "unlock", "enabled", true):
		return result
	var weapon_skill: String = Tuning.get_optional("loot", "unlock", "weapon_skill", "weaponsmithing")
	var armor_skill: String = Tuning.get_optional("loot", "unlock", "armor_skill", "armoring")
	var crafting_path: bool = Tuning.get_optional("loot", "unlock", "crafting_path", false)
	var wings_cap: int = Tuning.get_optional("loot", "unlock", "wings_cap", 0)
	var start_levels := TradeskillDefs.current().tier_start_level
	for peer in peers:
		var rules := quests.quests_of(peer) if quests else null
		var from_quests := LootRules.quest_tier(rules.completed, rules.defs) if rules else 1
		var kept := rules.kept_loot_tiers if rules else {}
		var crafting := {}
		if crafting_path and tradeskills:
			var levels := {weapon_skill: tradeskills.level(peer, weapon_skill),
					armor_skill: tradeskills.level(peer, armor_skill)}
			crafting = LootRules.unlocked_tiers(levels, weapon_skill, armor_skill, start_levels)
		result[peer] = LootRules.player_tiers(from_quests, kept, crafting, wings_cap,
				LootRules.wing_quest_tier(rules.completed, rules.defs) if rules else 1)
	return result


@rpc("any_peer", "call_remote", "reliable")
func _request_pickup() -> void:
	var peer := _sender()
	if peer == 0:
		return
	var player := players.get_node(str(peer)) as Player
	if player.state.dead:
		_receive_notice.rpc_id(peer, "You can't pick things up while defeated.", true)
		return
	var drops := _ground.in_reach(peer, player.global_position, _pickup_range)
	if drops.is_empty():
		_receive_notice.rpc_id(peer, "Nothing of yours to pick up here.", true)
		return
	var bag := _inventories[peer]
	var picked: Array = []
	for drop in drops:
		var moved := _ground.take_into(drop, bag)
		for item in moved:
			picked.append(item.to_dict())
		if _ground.drops.has(drop.id):
			_send_drop(drop)  # what's left of it
		else:
			_receive_drop_removed.rpc_id(peer, drop.id)
	if not picked.is_empty():
		_pickups += 1
		_items_picked += picked.size()
		_send_inventory(peer)
		_receive_picked.rpc_id(peer, picked)
	if bag.is_full() and _ground.in_reach(peer, player.global_position, _pickup_range).size() > 0:
		_full_refusals += 1
		_receive_notice.rpc_id(peer, "Inventory full (%d/%d). Discard something (%s) to make room." % [
				bag.items.size(), bag.capacity, InputActions.key_token(&"toggle_inventory")], true)


@rpc("any_peer", "call_remote", "reliable")
func _request_discard(uid: int) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var held := _inventories[peer].get_item(uid)
	var def: ItemDatabase.ItemDef = _db.items.get(held.item_id) if held else null
	if def and def.quest and keeps_quest_item.is_valid() and keeps_quest_item.call(peer, def.id):
		_receive_notice.rpc_id(peer, "%s is a quest item: it leaves with its quest." % def.name)
		return
	var item := _inventories[peer].remove(uid)
	if item == null:
		return
	_discards += 1
	_send_inventory(peer)
	_receive_notice.rpc_id(peer, "Discarded %s." % item.display_name(_db))


## Eat (I panel): one of the bag's meal stack `uid` (Meals): its status goes on,
## in place of any other meal's. Not in combat, defeated or busy.
@rpc("any_peer", "call_remote", "reliable")
func _request_eat(uid: int) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var player := players.get_node(str(peer)) as Player
	var held := _inventories[peer].get_item(uid)
	var def: ItemDatabase.ItemDef = _db.items.get(held.item_id) if held else null
	var error := Meals.eat_error(def, player.state.dead, player.state.is_equipping(), player.state.combat_ticks)
	if error.is_empty() and not Meals.eat(def, player.state, player.params):
		error = "You can't eat that."
	if not error.is_empty():
		_receive_notice.rpc_id(peer, error)
		return
	_inventories[peer].remove_count(def.id, 1)
	_meals_eaten += 1
	_send_inventory(peer)
	_receive_notice.rpc_id(peer, "Ate %s: %s." % [def.name, Meals.item_text(def)])


## Salvage (I panel): the bag's gear item `uid` back into part of its recipe's
## materials (SalvageRules, data/recipes.cfg [salvage]). Anywhere, no station,
## no tradeskill XP; not while defeated or while that item is being equipped.
@rpc("any_peer", "call_remote", "reliable")
func _request_salvage(uid: int) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var player := players.get_node(str(peer)) as Player
	var error := ""
	if player.state.dead:
		error = "You can't salvage while defeated."
	elif _pending.has(peer) and _pending[peer][0] == "equip" and _pending[peer][1] == uid:
		error = "That item is being equipped."
	var bag := _inventories[peer]
	var item := bag.get_item(uid)
	var gained: Array[Item] = []
	if error.is_empty():
		error = SalvageRules.apply(uid, bag, _db, RecipeDefs.current(), gained)
	if not error.is_empty():
		_salvage_refused += 1
		_receive_notice.rpc_id(peer, error)
		return
	_salvaged += 1
	_send_inventory(peer)
	_receive_notice.rpc_id(peer, "Salvaged %s: %s" % [item.display_name(_db),
			SalvageRules.yield_text(_yield_dict(gained), _db)])


static func _yield_dict(stacks: Array[Item]) -> Dictionary:
	var result := {}
	for stack in stacks:
		result[stack.item_id] = stack.count
	return result


# --- Server: equipping ---

@rpc("any_peer", "call_remote", "reliable")
func _request_equip(uid: int, equip_slot: String) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var player := players.get_node(str(peer)) as Player
	var item := _inventories[peer].get_item(uid)
	if item == null:
		return
	var error := _equip_error(player, item, equip_slot)
	if error.is_empty():
		var def: ItemDatabase.ItemDef = _db.items[item.item_id]
		if not def.weapon_type.is_empty():
			equip_slot = Equipment.weapon_target(def.weapon_type, equip_slot, player.state.weapons)
		error = _start_change(player, ["equip", uid, equip_slot], "Equipping " + item.display_name(_db))
	if not error.is_empty():
		_receive_notice.rpc_id(peer, error)


@rpc("any_peer", "call_remote", "reliable")
func _request_unequip(equip_slot: String) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var player := players.get_node(str(peer)) as Player
	var item := _equipment[peer].get_item(equip_slot)
	if item == null:
		return
	var error := "Your inventory is full." if _inventories[peer].is_full() else ""
	if error.is_empty():
		error = _start_change(player, ["unequip", 0, equip_slot], "Taking off " + item.display_name(_db))
	if not error.is_empty():
		_receive_notice.rpc_id(peer, error)


func _equip_error(player: Player, item: Item, equip_slot: String) -> String:
	if player.build == null:
		return "No build yet."
	var class_def := player.build.class_def
	return Equipment.check(item, equip_slot, _db, class_def.id, class_def.weapons)


## Starts the equip time for a change; "" or why it can't start.
func _start_change(player: Player, change: Array, text: String) -> String:
	if _pending.has(player.peer_id):
		return "You're already changing gear."
	if player.state.is_equipping():
		return "Finish what you're doing first."
	if player.state.dead:
		return "You can't change gear while defeated."
	var ticks := GearScore.current().equip_ticks
	if not player.state.start_equip(ticks):
		return "Finish what you're doing first."
	_pending[player.peer_id] = change
	_receive_equip_started.rpc_id(player.peer_id, text, ticks, change[2])
	return ""


## Server (Player.equip_finished): the equip time is over; makes the change.
func finish_equip(player: Player) -> void:
	var peer := player.peer_id
	if not _pending.has(peer):
		return
	var change: Array = _pending[peer]
	_pending.erase(peer)
	var bag := _inventories[peer]
	var worn := _equipment[peer]
	var equip_slot: String = change[2]
	if change[0] == "unequip":
		var item := worn.unequip(equip_slot)
		if item == null:
			return
		if not bag.add(item):
			worn.equip(equip_slot, item)
			_receive_notice.rpc_id(peer, "Your inventory is full.")
			return
		_unequips += 1
		_receive_notice.rpc_id(peer, "Took off %s." % item.display_name(_db))
	else:
		var item := bag.get_item(change[1])
		if item == null:
			return
		var error := _equip_error(player, item, equip_slot)
		var index := Equipment.weapon_index(equip_slot)
		var def: ItemDatabase.ItemDef = _db.items[item.item_id]
		if error.is_empty() and index >= 0 and player.state.weapons[index] != def.weapon_type:
			var loadout := player.state.weapons.duplicate()
			loadout[index] = def.weapon_type
			error = builds.apply_weapons(player, loadout)
		if not error.is_empty():
			_receive_notice.rpc_id(peer, error)
			return
		bag.remove(item.uid)
		var previous := worn.equip(equip_slot, item)
		var back: Array[Item] = worn.sync_weapons(player.state.weapons, _db)
		if previous:
			back.push_front(previous)
		for returned in back:
			if not bag.add(returned):  # can't happen: equipping freed a slot
				push_warning("Loot: no room for %s, lost" % returned.describe(_db))
		_equips += 1
		_receive_notice.rpc_id(peer, "Equipped %s." % item.display_name(_db))
		if _verbose:
			print("[server] loot: %d equipped %s in %s" % [peer, item.describe(_db), equip_slot])
	var level_before := player.state.wing_level
	_apply_gear(player)
	_send_inventory(peer)
	var glides_from := player.params.glide_min_wing_level
	if glides_from > 0 and level_before < glides_from and player.state.wing_level >= glides_from:
		_receive_notice.rpc_id(peer, "Your wings can carry you: hold %s while falling to glide."
				% InputActions.key_token("jump"))


## Server (gathering): how many more of resource `item_id` fit in `peer`'s bag.
func resource_room(peer: int, item_id: String) -> int:
	var def: ItemDatabase.ItemDef = _db.items.get(item_id)
	if def == null or not _inventories.has(peer):
		return 0
	return _inventories[peer].room_for(item_id, def.max_stack)


## Server (gathering): puts up to `amount` of resource `item_id` in `peer`'s
## bag as stacks, sends the bag and a feed line ("+3 Rustvein Ore"), and says
## what didn't fit. Returns how many went in.
func give_resources(peer: int, item_id: String, amount: int) -> int:
	var def: ItemDatabase.ItemDef = _db.items.get(item_id)
	if def == null or not _inventories.has(peer) or amount <= 0:
		return 0
	var left := _inventories[peer].add_stack(item_id, amount, def.max_stack)
	var added := amount - left
	if added > 0:
		_send_inventory(peer)
		_receive_picked.rpc_id(peer, [Item.resource(item_id, added).to_dict()])
	if left > 0:
		_full_refusals += 1
		_receive_notice.rpc_id(peer, "Inventory full: %d %s left behind." % [left, def.name], true)
	return added


## Server (crafting): `peer`'s bag, or null. Only change it through rules that
## keep it valid (CraftingRules.apply), then call bag_changed.
func bag_of(peer: int) -> Inventory:
	return _inventories.get(peer)


## Server (saving): `peer`'s equipped gear, or null.
func equipment_of(peer: int) -> Equipment:
	return _equipment.get(peer)


## Server (crafting): sends `peer` its bag after a change made elsewhere, and a
## feed line per entry of `gained` (Item.to_dict()s: "+2 Rustvein Ingot").
func bag_changed(peer: int, gained: Array) -> void:
	if not _has_player(peer) or not _inventories.has(peer):
		return
	_send_inventory(peer)
	if not gained.is_empty():
		_receive_picked.rpc_id(peer, gained)


## Server: `peer` was defeated (LostItems.DEATH) or arrived by Recall
## (LostItems.RECALL): the items that don't survive it (items.cfg
## lost_on_death / lost_on_recall) leave the bag, a feed line each. Returns
## how many items went.
func lose_items(peer: int, cause: String) -> int:
	var bag: Inventory = _inventories.get(peer)
	if bag == null:
		return 0
	var taken := LostItems.taken(LostItems.held_in(bag), _db, cause)
	var count := 0
	for item_id: String in taken:
		if bag.remove_count(item_id, int(taken[item_id])):
			count += int(taken[item_id])
			notify(peer, LostItems.line(item_id, _db))
	if count > 0:
		if cause == LostItems.DEATH:
			_lost_on_death += count
		else:
			_lost_on_recall += count
		_send_inventory(peer)
	return count


## Server: a line in `peer`'s loot feed.
func notify(peer: int, text: String) -> void:
	if _has_player(peer):
		_receive_notice.rpc_id(peer, text)


## Server: like notify, for the answer to something `peer` just did in the
## world (gathering, fishing): shown beside the crosshair (LootHud.add_action_line).
func notify_action(peer: int, text: String) -> void:
	if _has_player(peer):
		_receive_notice.rpc_id(peer, text, true)


## Server: shows `peer` the walk-only bar (gathering) labelled `text`, `ticks` long.
func show_busy_bar(peer: int, text: String, ticks: int) -> void:
	_receive_equip_started.rpc_id(peer, text, ticks)


## Server: the K panel is about to change the weapon types: "" if every weapon
## item whose type leaves the loadout fits in the bag, else why not.
func check_weapon_change(player: Player, weapons: PackedStringArray) -> String:
	var worn: Equipment = _equipment.get(player.peer_id)
	if worn == null:
		return ""
	var leaving := 0
	for equip_slot in ["weapon_1", "weapon_2"]:
		var item := worn.get_item(equip_slot)
		if item and _db.items[item.item_id].weapon_type not in weapons:
			leaving += 1
	if leaving > _inventories[player.peer_id].free_slots():
		return "No room in your inventory for the weapon you'd take off."
	return ""


## Server: "" if `player` can become `class_def` as far as gear goes: the bag
## has room for whatever of theirs the new class can't wear.
func check_class_change(player: Player, class_def: ClassDef) -> String:
	var worn: Equipment = _equipment.get(player.peer_id)
	if worn == null:
		return ""
	var off := worn.slots_off_for_class(_db, class_def.id, class_def.weapons)
	if off.size() > _inventories[player.peer_id].free_slots():
		return "No room in your inventory for the gear your new class can't use."
	return ""


## Server: the player's class changed (BuildService._request_class): gear the
## new class can't wear goes back to the bag; weapon items of its types follow
## the new loadout.
func class_changed(player: Player) -> void:
	var worn: Equipment = _equipment.get(player.peer_id)
	if worn == null:
		return
	var class_def := player.build.class_def
	for equip_slot in worn.slots_off_for_class(_db, class_def.id, class_def.weapons):
		_inventories[player.peer_id].add(worn.unequip(equip_slot))
	for item in worn.sync_weapons(player.state.weapons, _db):
		_inventories[player.peer_id].add(item)
	_apply_gear(player)
	_send_inventory(player.peer_id)


## Server: the weapon types changed (K panel): weapon items follow their type,
## or go back to the bag.
func weapons_changed(player: Player) -> void:
	var worn: Equipment = _equipment.get(player.peer_id)
	if worn == null:
		return
	var back := worn.sync_weapons(player.state.weapons, _db)
	for item in back:
		_inventories[player.peer_id].add(item)
	_apply_gear(player)
	_send_inventory(player.peer_id)


## Server: the gear totals the combat numbers use, max health (current
## health never goes above it) and the stamina stats the sim needs
## (PlayerState.set_gear_stamina, a server event when they change; so is the
## Steady Hands perk, set_guard_regen), and the
## wing level (LootRules.wing_level: the worn Wing Enhancement's tier).
func _apply_gear(player: Player) -> void:
	var stats := _equipment[player.peer_id].stats(_db, GearScore.current().average_weights)
	player.gear = stats
	player.bonus_max_health = stats.bonus("max_health")
	player.state.set_gear_stamina(stats.stamina_milli(), stats.stamina_regen_pm(), player.params)
	var steady := PerkDefs.current().get_perk("steady_hands") if stats.has_perk("steady_hands") else null
	player.state.set_guard_regen(roundi(steady.amount * 1000.0) if steady else 0)
	var wings := _equipment[player.peer_id].get_item("wings")
	player.state.set_wing_level(LootRules.wing_level(_db.items.get(wings.item_id) if wings else null,
			Tuning.get_optional("testing", "wings", "min_level", 0)))
	player.health = minf(player.health, player.max_health())


## The peer that sent this request, if it has a player and an inventory; else 0.
func _sender() -> int:
	if _is_client:
		return 0
	var peer := multiplayer.get_remote_sender_id()
	return peer if _has_player(peer) and _inventories.has(peer) else 0


func _has_player(peer: int) -> bool:
	return players.has_node(str(peer)) and peer in multiplayer.get_peers()


func _send_drop(drop: GroundLoot.Drop) -> void:
	var items: Array = []
	for item in drop.items:
		items.append(item.to_dict())
	_receive_drop.rpc_id(drop.owner, drop.id, drop.position, items)


## Sends `peer` its bag and gear: every change to either comes through here, so
## it's also where they're marked for saving.
func _send_inventory(peer: int) -> void:
	var bag := _inventories[peer]
	_receive_inventory.rpc_id(peer, bag.to_array(), bag.capacity, _equipment[peer].to_dict())
	save_changed.emit(peer)


## Where a drop lands: the ground straight below `from` (a launched enemy can
## die in the air), or `from` itself if there's no ground within 50 m.
func _ground_below(from: Vector3) -> Vector3:
	var space := players.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, from + Vector3.DOWN * 50.0, 1)
	var hit := space.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else from


## A drop's spot around a body at `center` (DropSpot): on the ground, not
## inside or on top of a world collider, and in sight of the body, so it never
## lands in a crate or past a wall. Always returns a spot.
func _drop_spot(center: Vector3, first_angle: float) -> Vector3:
	var space := players.get_world_3d().direct_space_state
	var lift := Vector3.UP * _spot_probe.radius
	var body := _ground_below(center)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _spot_probe
	query.collision_mask = 1
	var spots: Dictionary[int, Vector3] = {}
	var points := DropSpot.candidates(center, first_angle, _scatter, _spot_attempts)
	var blocked := func(point: Vector3) -> bool:
		var spot := _ground_below(point)
		spots[points.find(point)] = spot
		# Resting on the ground, nudged up so the ground itself isn't touched.
		query.transform = Transform3D(Basis.IDENTITY, spot + lift * 1.1)
		if not space.intersect_shape(query, 1).is_empty():
			return true
		var sight := PhysicsRayQueryParameters3D.create(body + lift, spot + lift, 1)
		return not space.intersect_ray(sight).is_empty()
	var index := DropSpot.choose(points, blocked)
	if index != 0:
		_spots_moved += 1
	if index < 0:
		_spots_fallback += 1
		return body
	return spots[index]


func _on_peer_left(peer: int) -> void:
	_inventories.erase(peer)
	_equipment.erase(peer)
	_pending.erase(peer)
	_ground.remove_owner(peer)


func print_summary() -> void:
	var rarities := PackedStringArray()
	for id in _db.rarity_order:
		rarities.append("%s:%d" % [id, _dropped_by_rarity.get(id, 0)])
	print("SUMMARY loot kills_rolled=%d drops=%d items_dropped=%d pickups=%d items_picked=%d expired=%d full=%d discards=%d rarities=%s drop_spots_moved=%d drop_spots_fallback=%d salvaged=%d salvage_refused=%d meals_eaten=%d" % [
			_kills_rolled, _drops, _items_dropped, _pickups, _items_picked, _expired,
			_full_refusals, _discards, ",".join(rarities), _spots_moved, _spots_fallback,
			_salvaged, _salvage_refused, _meals_eaten])
	print("SUMMARY gear equips=%d unequips=%d" % [_equips, _unequips])
	print("SUMMARY loot_lost death=%d recall=%d" % [_lost_on_death, _lost_on_recall])


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_drop(id: int, position: Vector3, item_data: Array) -> void:
	var items := Inventory.items_from_array(item_data)
	if _seen.has(id):
		var visual: LootDropVisual = _seen[id][2]
		visual.show_items(items, _db)
		_seen[id][1] = items
		return
	_drops_seen += 1
	var visual := LootDropVisual.new()
	add_child(visual)
	# On a pond's or stream's bed it's drawn floating at the surface (drawing
	# only: the drop stays where the server put it, and pickup reach is horizontal).
	var terrain: Array = WaterLevel.terrain_of(get_parent())
	var drawn := WaterLevel.lift_point(terrain[0], terrain[1], position)
	visual.global_position = drawn
	visual.floating = drawn.y > position.y
	visual.show_items(items, _db)
	_seen[id] = [position, items, visual]
	Sfx.loot_drop(items, _db, drawn)


@rpc("authority", "call_remote", "reliable")
func _receive_drop_removed(id: int) -> void:
	_bot_fetched = true
	if _seen.has(id):
		(_seen[id][2] as Node).queue_free()
		_seen.erase(id)


@rpc("authority", "call_remote", "reliable")
func _receive_inventory(item_data: Array, slots: int, worn: Dictionary) -> void:
	inventory = Inventory.items_from_array(item_data)
	capacity = slots
	var before := equipment
	equipment = Equipment.from_dict(worn)
	var local := local_player()
	if local:
		local.show_ranger_equipment(equipment)
	if _panel:
		_panel.gear_changed(before)


@rpc("authority", "call_remote", "reliable")
func _receive_equip_started(text: String, ticks: int, equip_slot := "") -> void:
	_equip_text = text
	_equip_ticks = maxi(1, ticks)
	if _panel and not equip_slot.is_empty():
		_panel.show_change(equip_slot, text, ticks / float(Engine.physics_ticks_per_second))


@rpc("authority", "call_remote", "reliable")
func _receive_picked(item_data: Array) -> void:
	Sfx.play("pickup")
	for item in Inventory.items_from_array(item_data):
		_picked_seen += 1
		var text := ("+%d %s" % [item.count, item.display_name(_db)]) if item.count > 1 \
				else "+ %s" % item.display_name(_db)
		_hud.add_action_line(text, item.rarity_color(_db), ItemIcon.for_item(item, _db, 22.0))


@rpc("authority", "call_remote", "reliable")
func _receive_notice(text: String, action := false) -> void:
	Sfx.play("ui_notice")
	if _panel:
		_panel.show_notice(text)
	if _hud and action:
		_hud.add_action_line(text, LootHud.NOTICE_COLOR)
	elif _hud:
		_hud.add_feed_line(text, LootHud.NOTICE_COLOR)


## Client: asks the server to throw away an inventory item.
func request_discard(uid: int) -> void:
	_request_discard.rpc_id(1, uid)


## Client: asks the server to eat one of a meal stack in the bag (Meals).
func request_eat(uid: int) -> void:
	_request_eat.rpc_id(1, uid)


## Client: asks the server to salvage a gear item in the bag (SalvageRules).
func request_salvage(uid: int) -> void:
	_request_salvage.rpc_id(1, uid)
	Sfx.play("salvage")


## Client: asks to equip an inventory item in an equip slot (Equipment.SLOTS).
func request_equip(uid: int, equip_slot: String) -> void:
	_request_equip.rpc_id(1, uid, equip_slot)
	Sfx.play("equip")


func request_unequip(equip_slot: String) -> void:
	_request_unequip.rpc_id(1, equip_slot)
	Sfx.play("equip")


## Client: the local character's class, or null before the server's build arrives.
func local_class() -> ClassDef:
	return builds.local_build.class_def if builds and builds.local_build else null


## Bot: until it has picked something up, the move toward its nearest drop
## (World presses nothing meanwhile), or null: none known, in reach already (it
## picks it up by itself), or over (BOT_FETCH_MS).
func bot_fetch_move(local: Player) -> Variant:
	if (_bot_fetched or _seen.is_empty() or local.state.dead
			or local.state.is_equipping()):  # (gathering too: a step would cancel it)
		return null
	if _bot_fetch_msec < 0:
		_bot_fetch_msec = Time.get_ticks_msec()
		if LaunchArgs.has_flag("verbose"):
			print("[client] walks to its first drop (frame %d)" % [_bot_fetch_msec / 250])
	if Time.get_ticks_msec() - _bot_fetch_msec > BOT_FETCH_MS:
		return null
	var at: Vector3 = _seen[_drops_in_reach(local, INF)[0]][0]
	var flat := Vector2(at.x - local.global_position.x, at.z - local.global_position.z)
	return null if flat.length() <= _pickup_range * BOT_PICKUP_REACH else flat.normalized()


## Bot: puts on armor or a Wing Enhancement from the bag when its slot is empty
## or the item's main stat beats what's worn (never weapons: the bot picks its
## weapons per cycle in the K panel). Not before a --bot-recall is over.
func _bot_equip(local: Player) -> void:
	if (get_parent() as World).recall.bot_busy():
		return
	var class_def := local_class()
	var phase := (get_parent() as World).bot_phase()
	var last := _bot_last_phase
	_bot_last_phase = phase
	# In a window, or just past its start (a slow frame can jump over it).
	var first := equipment.to_dict().is_empty() and phase < BOT_FIRST_EQUIP_BY
	var in_window := first or BOT_EQUIP_PHASES.any(func(w: Vector2) -> bool:
			return (phase >= w.x and phase < w.y) or (last < w.x and phase >= w.x))
	if class_def == null or local.state.dead or not local.state.can_change_loadout() \
			or not in_window or Time.get_ticks_msec() < _bot_next_equip_msec:
		return
	for item in inventory:
		var def: ItemDatabase.ItemDef = _db.items.get(item.item_id)
		if def == null or def.slot == "weapon":
			continue
		if not Equipment.check(item, def.slot, _db, class_def.id, class_def.weapons).is_empty():
			continue
		var worn := equipment.get_item(def.slot)
		if worn == null or item.primary_value > worn.primary_value:
			_bot_next_equip_msec = Time.get_ticks_msec() + 1000  # once per window
			request_equip(item.uid, def.slot)
			return


func _unhandled_input(event: InputEvent) -> void:
	if not _is_client or local_player() == null or event.is_echo():
		return
	if event.is_action_pressed(&"pickup"):
		# An open dialogue or Forge panel takes the key itself (its _input).
		if fishing and fishing.line_out:
			fishing.request_pull()
			return
		var local := local_player()
		var node_id := gathering.target_node(local) if gathering else -1
		var station_id := crafting.target_station(local) if crafting else -1
		var loot_near := not _drops_in_reach(local, _pickup_range).is_empty()
		var npc_id := npcs.target_npc(local) if npcs else ""
		var object_id := interact.target_object(local) if interact else ""
		var body_id := gathering.target_body(local) if gathering and node_id < 0 else 0
		match GatherNode.interact_choice(loot_near, node_id, station_id, not npc_id.is_empty(),
				not object_id.is_empty(), body_id != 0,
				fishing != null and fishing.can_cast(local)):
			GatherNode.Interact.TALK:
				npcs.request_talk(npc_id)
			GatherNode.Interact.USE:
				interact.request_interact(object_id)
			GatherNode.Interact.GATHER:
				gathering.request_gather(node_id)
			GatherNode.Interact.SKIN:
				gathering.request_skin(body_id)
			GatherNode.Interact.CRAFT:
				crafting.open_panel(station_id)
			GatherNode.Interact.FISH:
				fishing.request_cast()
			_:
				_request_pickup.rpc_id(1)
	elif event.is_action_pressed(&"toggle_inventory"):
		_panel.toggle()


## Ids of our drops within `reach` of where we're drawn, nearest first (the
## server checks again with its own positions).
func _drops_in_reach(local: Player, reach: float) -> Array[int]:
	var ids: Array[int] = []
	var here := Vector2(local.global_position.x, local.global_position.z)
	for id: int in _seen:
		var pos: Vector3 = _seen[id][0]
		if here.distance_to(Vector2(pos.x, pos.z)) <= reach:
			ids.append(id)
	ids.sort_custom(func(a: int, b: int) -> bool:
			var pa: Vector3 = _seen[a][0]
			var pb: Vector3 = _seen[b][0]
			return here.distance_to(Vector2(pa.x, pa.z)) < here.distance_to(Vector2(pb.x, pb.z)))
	return ids


func local_player() -> Player:
	if players == null:
		return null
	for player: Player in players.get_children():
		if player.is_local:
			return player
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d loot drops_seen=%d picked=%d inventory=%d equipped=%d" % [
			multiplayer.get_unique_id(), _drops_seen, _picked_seen, inventory.size(),
			equipment.items.size()])


## Client: a notice line in the loot feed (like the server's _receive_notice).
func notice(text: String) -> void:
	if _hud:
		_hud.add_feed_line(text, LootHud.NOTICE_COLOR)
