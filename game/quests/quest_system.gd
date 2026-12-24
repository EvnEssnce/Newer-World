class_name QuestSystem
extends Node
## World/Quests, on the server and every client (RPCs match by node path).
##
## Server: each player's QuestRules (the character's saved quests on join, see
## add_player; save_changed marks them for saving after any change). Only the
## server moves objectives on, from what it already sees: kills
## (on_enemy_killed, from World._damage_enemy: everyone in Enemy.damaged_by),
## gathers (on_gathered, World/Gathering's `gathered`), crafts (on_crafted,
## World/Crafting's `crafted`), reaching a place and the Ember level (checked
## every [rules] reach_interval s from the player's server position and
## PlayerState, only for players with such an objective open), talking to an
## NPC (on_talked; it also hands over deliver objectives' items) and
## interacting with something (on_interacted); NPCs and interactables call
## those two. A Rebirth (World._rebirth → on_rebirth). Quest items: a kill
## rolls each open quest_drop objective's chance (server RNG) for its item,
## a finished step gives its `give` items, both into the bag past its capacity
## if need be (quest items always fit); quest_drop progress is how many the
## bag holds (rechecked as the bag changes). Abandoning takes the quest's
## quest items back out; a quest's `consume` items are taken as it completes
## (a turn_in NPC refuses the hand-in without them). LootSystem asks
## keeps_item before a discard. A quest whose last step is done completes at once: its XP and
## mastery XP (the weapon out) through World/Progression's grant, its items
## into the bag (all or none). With no room for the items it waits, ready,
## and completes as soon as the bag changes and they fit (a notice says so).
##
## Client -> server, reliable: _request_accept(quest_id) (auto quests only;
## NPC givers call accept(peer, id, npc) on the server), _request_abandon(quest_id).
## Server -> owner, reliable: _receive_quests(QuestRules.to_dict()) on join and
## after every change, _receive_line(text) for the feed ("Quest accepted: X",
## "X: Husks slain 2/3", "Quest complete: X", refusals). Never in snapshots or
## PlayerState.
##
## Client: the local player's copy (`local`) and the feed lines (LootHud's feed).
##
## NPCs (World/Npcs, `npcs`): each quest is its own conversation. The server
## sets NpcSystem.options_hook to QuestRules.npc_options (one option per quest:
## to hand in there, under way and wanting a visit there, or offered) and takes
## NpcSystem.option_chosen ("offer:<id>" → hear the offer, "accept:<id>" →
## accept, "later" → not now, "complete:<id>" → hand_in, "continue:<id>" →
## visit, "topics" → back to the list). What was chosen
## becomes the peer's page (_pages): that quest's name, text and options only
## (NpcSystem.title_hook, lines_hook, page_hook). NpcSystem.talked (on_talked) starts a
## fresh conversation: the list, or straight into a visit or an offer that is all the NPC has.
## Clients set NpcSystem.mark_hook to QuestRules.npc_mark of `local` at the
## local character's level (asked every frame, so marks follow quest and
## level changes).

const QUEST_COLOR := Color(1.0, 0.78, 0.45)
const REFUSED_COLOR := Color(1.0, 0.6, 0.5)

## Server: `peer`'s quests changed (World/Saves marks it for saving).
signal save_changed(peer: int)
## Client: `local` was replaced by a new state from the server (the quest log
## and the tracker redraw).
signal local_changed

## Set by World before it's added.
var players: Node
var loot: LootSystem
var progression: ProgressionSystem
## World/Tradeskills (both sides): levels for quests' requires_skills, and
## the server grants quests' skill_xp through it. Set by World before it's added.
var tradeskills: TradeskillSystem
## World/Npcs (both sides), or null. Set by World before it's added.
var npcs: NpcSystem

var defs: QuestDefs
var _is_client := false

# Server
var _rules: Dictionary[int, QuestRules] = {}
## Peer -> quest ids waiting for bag room (the notice went once).
var _waiting: Dictionary[int, PackedStringArray] = {}
## Peer -> [quest id, lines] of the quest conversation it is in at an NPC (none
## = the NPC's list).
var _pages: Dictionary[int, Array] = {}
## Server: peers whose conversation is over with the next dialogue sent (a quest
## taken with nothing else to talk about, or "Not now").
var _ending: Dictionary[int, bool] = {}
var _rng := RandomNumberGenerator.new()
var _reach_timer := 0.0
var _completing := false
var _accepted := 0
var _objectives_advanced := 0
var _steps_done := 0
var _completed := 0
var _abandoned := 0
var _refused := 0
var _reward_waits := 0
var _dropped_ids := 0
var _npc_accepts := 0
var _turn_ins := 0
var _quest_drops := 0
var _deliveries := 0
var _items_given := 0
var _items_taken := 0
var _rebirths := 0
var _loot_unlocks := 0
var _skill_xp_granted := 0
## Server: set while this system changes a bag itself (its save_changed call
## back is skipped; the caller rechecks quest items after).
var _bag_busy := false

var _defends_won := 0
# Client
## The local player's quests, as the server last sent them.
var local: QuestRules
## Client: defend event id -> the tracker's text for it while it runs
## ("52 s to hold"; DefendSystem keeps it), shown after its objective.
var defend_status: Dictionary = {}
var _updates_received := 0
var _lines_seen := 0
var _bot_asked := false


func _ready() -> void:
	defs = QuestDefs.current()
	if multiplayer.is_server():
		_rng.randomize()
		Net.player_left.connect(_on_peer_left)
		if npcs:
			npcs.options_hook = npc_options
			npcs.lines_hook = npc_lines
			npcs.title_hook = npc_title
			npcs.page_hook = npc_page
			npcs.option_chosen.connect(_on_npc_option)
			npcs.talked.connect(on_talked)
		return
	_is_client = true
	local = QuestRules.new(defs)
	local.skill_level = _local_skill_level
	if npcs:
		npcs.mark_hook = npc_mark


# --- Server ---

## A player joined: their saved quests (`save`; null = none), sent to them.
func add_player(peer: int, save: CharacterSave = null) -> void:
	var dropped := PackedStringArray()
	_rules[peer] = save.make_quests(defs, dropped) if save else QuestRules.new(defs)
	if not dropped.is_empty():
		_dropped_ids += dropped.size()
		print("[server] %s: dropped saved quests no longer in data/quests.cfg: %s" % [
				save.name, ", ".join(dropped)])
	# A save from before the quest loot rule keeps its crafting tiers (once).
	var rules := _rules[peer]
	rules.skill_level = func(skill: String) -> int:
		return tradeskills.level(peer, skill) if tradeskills else 0
	if rules.settle_loot_tiers(save.tradeskills if save else {},
			Tuning.get_optional("loot", "unlock", "weapon_skill", "weaponsmithing"),
			Tuning.get_optional("loot", "unlock", "armor_skill", "armoring"),
			TradeskillDefs.current().tier_start_level) and not rules.kept_loot_tiers.is_empty():
		print("[server] %s keeps loot tiers %s from the crafting unlock" % [
				save.name if save else str(peer), rules.kept_loot_tiers])
	_send(peer)
	_complete_ready(peer)


## A player's quests, or null (saving). Server.
func quests_of(peer: int) -> QuestRules:
	return _rules.get(peer)


## Server: `peer` takes quest `quest_id` (`npc` = the NPC giving it, "" = a
## request with no NPC). Returns the refusal ("" = accepted); refusals reach
## the player as a feed line.
func accept(peer: int, quest_id: String, npc: String = "") -> String:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return "No player."
	var error := rules.accept(quest_id, _level(peer), npc)
	if not error.is_empty():
		_refused += 1
		_line(peer, error, true)
		return error
	_accepted += 1
	_changed(peer)
	_line(peer, "Quest accepted: %s" % defs.get_quest(quest_id).name)
	# Taken in an NPC's dialogue: that counts as talking to it for this quest.
	_apply(peer, rules.on_accepted_from(quest_id, npc))
	# A quest can be done the moment it's taken (a reach objective where you stand).
	if rules.wants(QuestDefs.REACH):
		_check_reach(peer)
	return ""


## Server: `peer` hands quest `quest_id` in to NPC `npc` (its turn_in): the
## turn-in step is done and the quest completes (or waits for bag room).
## Returns the refusal ("" = handed in).
func hand_in(peer: int, quest_id: String, npc: String) -> String:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return "No player."
	var bag := loot.bag_of(peer) if loot else null
	if rules.is_at_turn_in(quest_id, npc):
		var held: Callable = bag.count_of if bag else _none_held
		var missing := rules.consume_error(quest_id, held, ItemDatabase.current())
		if not missing.is_empty():
			_refused += 1
			_line(peer, missing, true)
			return missing
	var moved := rules.turn_in(quest_id, npc)
	if moved.is_empty():
		_refused += 1
		var error := "That quest isn't ready to hand in here."
		_line(peer, error, true)
		return error
	_turn_ins += 1
	_apply(peer, moved)
	return ""


func _none_held(_item_id: String) -> int:
	return 0


## Server: NpcSystem.options_hook: what `npc_id` has for `peer` now: the list
## of quests, or in a quest's conversation only that quest's options.
func npc_options(peer: int, npc_id: String) -> Array:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return []
	return rules.npc_options(npc_id, _level(peer), _held_by(peer),
			_pages[peer][0] if _pages.has(peer) else "")


## Server: NpcSystem.lines_hook: the quest conversation's text, else the NPC's
## greetings for the quests this character has completed (NpcDef.lines_for).
func npc_lines(peer: int, npc_id: String) -> PackedStringArray:
	if _pages.has(peer):
		return _pages[peer][1]
	var def := NpcDefs.current().get_npc(npc_id)
	return def.lines_for(_rules[peer].completed) if def and _rules.has(peer) else PackedStringArray()


## Server: NpcSystem.title_hook: the name of the quest being talked about.
func npc_title(peer: int, _npc_id: String) -> String:
	return defs.get_quest(_pages[peer][0]).name if _pages.has(peer) else ""


## Server: NpcSystem.page_hook: what the conversation is at, for the panel:
## {"quest": id, "stage": NpcDefs.STAGE_*} and "ends" true when it's over.
## Outside a quest's conversation, "hint" names what this NPC will offer at a
## higher level.
func npc_page(peer: int, npc_id: String) -> Dictionary:
	var page := {}
	if _pages.has(peer):
		page = {"quest": _pages[peer][0], "stage": _pages[peer][2]}
	elif _rules.has(peer):
		var hints := PackedStringArray()
		for id in _rules[peer].offers_later(npc_id, _level(peer)):
			hints.append("%s: from level %d" % [defs.get_quest(id).name, defs.get_quest(id).min_level])
		if not hints.is_empty():
			page["hint"] = "\n".join(hints)
	if _ending.erase(peer):
		page["ends"] = true
	return page


## How many of an item `peer`'s bag holds, as a Callable(item id) -> int.
func _held_by(peer: int) -> Callable:
	var bag := loot.bag_of(peer) if loot else null
	return bag.count_of if bag else _none_held


## Server: NpcSystem.option_chosen: a quest's conversation picked (taken,
## handed in or moved on), or back to the list. A refused one shows the list.
func _on_npc_option(peer: int, npc_id: String, option_id: String) -> void:
	_pages.erase(peer)
	_ending.erase(peer)
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return
	if option_id == QuestRules.LATER:
		_ending[peer] = true
	elif option_id.begins_with(QuestRules.READ_PREFIX):
		_read_offer(peer, npc_id, option_id.trim_prefix(QuestRules.READ_PREFIX))
	elif option_id.begins_with(QuestRules.OFFER_PREFIX):
		if accept(peer, option_id.trim_prefix(QuestRules.OFFER_PREFIX), npc_id).is_empty():
			_npc_accepts += 1
			if npc_options(peer, npc_id).is_empty():
				_ending[peer] = true  # taken, nothing else to talk about
	elif option_id.begins_with(QuestRules.TURN_IN_PREFIX):
		var id := option_id.trim_prefix(QuestRules.TURN_IN_PREFIX)
		if hand_in(peer, id, npc_id).is_empty():
			_pages[peer] = [id, rules.complete_lines(id), NpcDefs.STAGE_COMPLETE]
	elif option_id.begins_with(QuestRules.STEP_PREFIX):
		visit(peer, option_id.trim_prefix(QuestRules.STEP_PREFIX), npc_id)


## Server: `peer` hears quest `quest_id`'s offer from `npc_id`: nothing is taken
## until they say so. One no longer on offer shows the list.
func _read_offer(peer: int, npc_id: String, quest_id: String) -> void:
	var rules := _rules[peer]
	if rules.offers_from(npc_id, _level(peer)).has(quest_id):
		_pages[peer] = [quest_id, rules.offer_lines(quest_id), NpcDefs.STAGE_OFFER]


## Server: `peer` drops quest `quest_id` (its progress is lost).
func abandon(peer: int, quest_id: String) -> bool:
	var rules: QuestRules = _rules.get(peer)
	if rules == null or not rules.is_active(quest_id):
		_refused += 1
		_line(peer, "That quest isn't under way.", true)
		return false
	# Its quest items leave with it (unless another active quest names them).
	var bag := loot.bag_of(peer) if loot else null
	var left_behind := rules.items_left_behind(quest_id, ItemDatabase.current())
	rules.abandon(quest_id)
	if bag:
		var taken := 0
		for item_id in left_behind:
			var held := bag.count_of(item_id)
			if held > 0 and bag.remove_count(item_id, held):
				taken += held
		if taken > 0:
			_items_taken += taken
			_bag_busy = true
			loot.bag_changed(peer, [])
			_bag_busy = false
	_abandoned += 1
	if _waiting.has(peer):
		var at := _waiting[peer].find(quest_id)
		if at >= 0:
			_waiting[peer].remove_at(at)
	_changed(peer)
	_line(peer, "Quest abandoned: %s" % defs.get_quest(quest_id).name)
	return true


## An enemy died: everyone with kill credit (Enemy.damaged_by) counts it and
## rolls its open quest drops. Server.
func on_enemy_killed(enemy: Enemy) -> void:
	if _is_client:
		return
	for peer: int in enemy.damaged_by:
		if not _rules.has(peer):
			continue
		var dropped: Dictionary = {}
		for drop in _rules[peer].quest_drops(enemy.kind, enemy.camp, enemy.marker_name):
			if _rng.randf() < float(drop["chance"]):
				dropped[drop["item"]] = 1
		if not dropped.is_empty():
			_quest_drops += dropped.size()
			_give(peer, dropped)
		_apply(peer, _rules[peer].on_kill(enemy.kind, enemy.camp, enemy.marker_name))
		_check_items(peer)


## Server: `peer` rose from a Rebirth (World._rebirth).
func on_rebirth(peer: int) -> void:
	if not _is_client and _rules.has(peer):
		if _apply(peer, _rules[peer].on_rebirth()):
			_rebirths += 1


## World/Gathering's `gathered`: `amount` units from a `node_kind` node of `skill`. Server.
func on_gathered(peer: int, skill: String, node_kind: String, amount: int) -> void:
	if not _is_client and _rules.has(peer):
		_apply(peer, _rules[peer].on_gather(node_kind, skill, amount))


## World/Crafting's `crafted`: `made` items of recipe `recipe_id` (its output
## item's slot and tier count for craft objectives with a slot). Server.
func on_crafted(peer: int, recipe_id: String, made: int) -> void:
	if _is_client or not _rules.has(peer):
		return
	var slot := ""
	var tier := 0
	var recipe := RecipeDefs.current().get_recipe(recipe_id)
	var output: ItemDatabase.ItemDef = ItemDatabase.current().items.get(recipe.output) if recipe else null
	if output:
		slot = output.slot
		tier = output.tier
	_apply(peer, _rules[peer].on_craft(recipe_id, made, slot, tier))


## Server: `peer` talked to NPC `npc_id` (once per conversation). One quest
## under way wanting this visit, with nothing else to talk about, goes straight
## into its conversation (visit), and a lone offer is told at once (not taken); otherwise nothing moves and the NPC lists its
## quests, each its own conversation. Returns whether it moved a quest on.
func on_talked(peer: int, npc_id: String) -> bool:
	_pages.erase(peer)
	_ending.erase(peer)
	if _is_client or not _rules.has(peer) or npc_options(peer, npc_id).size() != 1:
		return false
	var visits := _rules[peer].visits_to(npc_id, _held_by(peer))
	if visits.is_empty():
		for quest_id in _rules[peer].offers_from(npc_id, _level(peer)):
			_read_offer(peer, npc_id, quest_id)
		return false
	return visit(peer, visits[0], npc_id)


## Server: `peer`'s conversation with `npc_id` about quest `quest_id` under
## way: its delivery is handed over (taken from the bag) and its talk objective
## counts; no other quest moves. Returns whether it moved on.
func visit(peer: int, quest_id: String, npc_id: String) -> bool:
	if _is_client or not _rules.has(peer):
		return false
	var rules := _rules[peer]
	var take := {}
	var moved := rules.on_visit(quest_id, npc_id, _held_by(peer), take)
	if moved.is_empty():
		return false
	_pages[peer] = [quest_id, rules.visit_lines(moved), NpcDefs.STAGE_STEP]
	if not take.is_empty():
		var bag := loot.bag_of(peer)
		for item_id: String in take:
			bag.remove_count(item_id, int(take[item_id]))
			_items_taken += int(take[item_id])
		_deliveries += take.size()
		_bag_busy = true
		loot.bag_changed(peer, [])
		_bag_busy = false
	return _apply(peer, moved)


## Server: `peer` interacted with `target_id` (a quest object, a body, a
## brazier...). Returns whether it moved any quest on.
## An interact objective naming an item takes it from the bag (one per use).
func on_interacted(peer: int, target_id: String) -> bool:
	if _is_client or not _rules.has(peer):
		return false
	var bag := loot.bag_of(peer) if loot else null
	var take := {}
	var moved := _rules[peer].on_interact(target_id, bag.count_of if bag else _none_held, take)
	if bag and not take.is_empty():
		for item_id: String in take:
			bag.remove_count(item_id, int(take[item_id]))
			_items_taken += int(take[item_id])
		_bag_busy = true
		loot.bag_changed(peer, [])
		_bag_busy = false
	return _apply(peer, moved)


## Server: defend event `event_id` (DefendEvent) was won with `peer` holding
## its spot: its defend objectives are done. Returns whether a quest moved.
func on_defended(peer: int, event_id: String) -> bool:
	if _is_client or not _rules.has(peer):
		return false
	if _apply(peer, _rules[peer].on_defended(event_id)):
		_defends_won += 1
		return true
	return false


## Server: whether `peer`'s quests have defend event `event_id`'s objective
## open in a current step (a defender of it).
func defends(peer: int, event_id: String) -> bool:
	var rules: QuestRules = _rules.get(peer)
	return rules != null and rules.open_targets(QuestDefs.DEFEND).has(event_id)


## Server: puts `items` (item id -> count) in `peer`'s bag with feed lines
## (quest items always fit): a source object's item (InteractSystem).
func give_items(peer: int, items: Dictionary) -> void:
	_give(peer, items)
	_check_items(peer)


## World/Loot's `save_changed` (the bag or gear changed): quests waiting for
## room try again. Server.
func on_bag_changed(peer: int) -> void:
	if _is_client or _bag_busy:
		return
	if _waiting.has(peer) and not _waiting[peer].is_empty():
		_complete_ready(peer)
	_check_items(peer)


## Server: whether quest item `item_id` must stay in `peer`'s bag (a quest it
## hasn't completed names it): LootSystem refuses discarding it.
func keeps_item(peer: int, item_id: String) -> bool:
	var rules: QuestRules = _rules.get(peer)
	return rules != null and rules.keeps_item(item_id)


## Puts `items` (item id -> count) in `peer`'s bag: quest items always fit
## (past the capacity), anything else as far as room goes (a notice for the
## rest). Feed lines for what went in.
func _give(peer: int, items: Dictionary) -> void:
	var bag := loot.bag_of(peer) if loot else null
	if bag == null:
		return
	var db := ItemDatabase.current()
	var gained := []
	for item_id: String in items:
		var def: ItemDatabase.ItemDef = db.items.get(item_id)
		if def == null:
			continue
		var count := int(items[item_id])
		var left := bag.add_stack(item_id, count, def.max_stack, def.quest)
		if count - left > 0:
			gained.append(Item.resource(item_id, count - left).to_dict())
			_items_given += count - left
		if left > 0:
			loot.notify(peer, "Inventory full: %d %s left behind." % [left, def.name])
	if not gained.is_empty():
		_bag_busy = true
		loot.bag_changed(peer, gained)
		_bag_busy = false


## quest_drop objectives catch up with what the bag holds.
func _check_items(peer: int) -> void:
	var rules: QuestRules = _rules.get(peer)
	var bag := loot.bag_of(peer) if loot else null
	if rules and bag and rules.wants(QuestDefs.QUEST_DROP):
		_apply(peer, rules.on_items(bag.count_of))


func _physics_process(delta: float) -> void:
	if _is_client:
		return
	_reach_timer += delta
	if _reach_timer < defs.reach_interval:
		return
	_reach_timer = 0.0
	for peer: int in _rules:
		if _rules[peer].wants(QuestDefs.REACH):
			_check_reach(peer)
		if _rules.has(peer) and _rules[peer].wants(QuestDefs.EMBER):
			_check_ember(peer)


func _check_ember(peer: int) -> void:
	var player := players.get_node_or_null(str(peer)) as Player if players else null
	if player == null or player.state.dead:
		return
	_apply(peer, _rules[peer].on_ember(player.state.ember, player.state.combat_ticks))


func _check_reach(peer: int) -> void:
	var player := players.get_node_or_null(str(peer)) as Player if players else null
	if player == null or player.state.dead:
		return
	var bag := loot.bag_of(peer) if loot else null
	_apply(peer, _rules[peer].on_reach(player.global_position.x, player.global_position.z,
			bag.count_of if bag else _none_held))


## Feed lines for what moved, then completes ready quests. True if anything moved.
func _apply(peer: int, moved: Array[QuestRules.Advance]) -> bool:
	if moved.is_empty():
		return false
	var gives := {}
	for advance in moved:
		_objectives_advanced += 1
		_line(peer, "%s: %s" % [defs.get_quest(advance.quest_id).name, advance.line()])
		if advance.step_done:
			_steps_done += 1
			var step := defs.get_quest(advance.quest_id).step(advance.step)
			if step:
				for given in step.give:
					gives[given.item_id] = int(gives.get(given.item_id, 0)) + given.count
	_changed(peer)
	if not gives.is_empty():
		_give(peer, gives)
	_complete_ready(peer)
	_check_items(peer)  # a new step may already be held (quest_drop)
	return true


## Completes every ready quest of `peer` whose items fit in the bag.
func _complete_ready(peer: int) -> void:
	var rules: QuestRules = _rules.get(peer)
	if rules == null:
		return
	if _completing:
		return  # the reward's bag change calls back in; the loop below carries on
	_completing = true
	for id in rules.ready_ids():
		if not rules.is_ready(id):
			continue
		var quest := defs.get_quest(id)
		var bag := loot.bag_of(peer) if loot else null
		var items := QuestRules.reward_items(quest, ItemDatabase.current(), _rng, _weapon_out(peer))
		# Its consume items come out first (only what's held: a turn_in NPC
		# already refused a hand-in without them).
		var take := QuestRules.consume_of(quest)
		for item_id: String in take.keys():
			take[item_id] = mini(int(take[item_id]), bag.count_of(item_id) if bag else 0)
			if take[item_id] <= 0:
				take.erase(item_id)
		if (not items.is_empty() or not take.is_empty()) and (bag == null
				or not QuestRules.put_in_bag(items, bag, ItemDatabase.current(), take)):
			var waiting: PackedStringArray = _waiting.get(peer, PackedStringArray())
			if not waiting.has(id):
				waiting.append(id)
				_waiting[peer] = waiting
				_reward_waits += 1
				_line(peer, "%s: make room in your bag for the reward (%d items)." % [
						quest.name, items.size()], true)
			continue
		if _waiting.has(peer):
			var at := _waiting[peer].find(id)
			if at >= 0:
				_waiting[peer].remove_at(at)
		var tier_before := LootRules.quest_tier(rules.completed, defs)
		rules.complete(id)
		_completed += 1
		for item_id: String in take:
			_items_taken += int(take[item_id])
		_changed(peer)
		_line(peer, "Quest complete: %s" % quest.name)
		if npcs and not quest.letter.is_empty():
			npcs.send_note(peer, quest.letter_title, quest.letter)
		var unlocked := LootRules.unlock_line(tier_before, LootRules.quest_tier(rules.completed, defs))
		if not unlocked.is_empty() and Tuning.get_optional("loot", "unlock", "enabled", true):
			_loot_unlocks += 1
			_line(peer, unlocked)
		if not items.is_empty() or not take.is_empty():
			var gained := []
			for item in items:
				gained.append(item.to_dict())
			loot.bag_changed(peer, gained)
		if progression and (quest.xp > 0 or quest.mastery_xp > 0):
			var mastery: Dictionary[String, int] = {}
			var weapon := _weapon_out(peer)
			if quest.mastery_xp > 0 and not weapon.is_empty():
				mastery[weapon] = quest.mastery_xp
			progression.grant(peer, quest.xp, mastery)
		# Tradeskill XP (feed lines, level-ups; character XP too, as every
		# tradeskill gain gives).
		if tradeskills:
			for skill in quest.skill_xp:
				if quest.skill_xp[skill] > 0:
					_skill_xp_granted += quest.skill_xp[skill]
					tradeskills.grant_xp(peer, skill, quest.skill_xp[skill])
	_completing = false


func _weapon_out(peer: int) -> String:
	var player := players.get_node_or_null(str(peer)) as Player if players else null
	return player.state.weapon_id() if player else ""


func _level(peer: int) -> int:
	var progress := progression.progression_of(peer) if progression else null
	return progress.level() if progress else Progression.START_LEVEL


func _changed(peer: int) -> void:
	save_changed.emit(peer)
	_send(peer)


func _send(peer: int) -> void:
	if _connected(peer):
		_receive_quests.rpc_id(peer, _rules[peer].to_dict())


func _line(peer: int, text: String, refused := false) -> void:
	if _connected(peer):
		_receive_line.rpc_id(peer, text, refused)


func _connected(peer: int) -> bool:
	return Net.is_peer_connected(peer)


func _on_peer_left(peer: int) -> void:
	_rules.erase(peer)
	_waiting.erase(peer)
	_pages.erase(peer)
	_ending.erase(peer)


## The sender, if it has quests (a player in the world); else 0.
func _sender() -> int:
	var peer := multiplayer.get_remote_sender_id()
	return peer if _rules.has(peer) else 0


@rpc("any_peer", "call_remote", "reliable")
func _request_accept(quest_id: String) -> void:
	if _is_client:
		return
	var peer := _sender()
	if peer != 0:
		accept(peer, quest_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_abandon(quest_id: String) -> void:
	if _is_client:
		return
	var peer := _sender()
	if peer != 0:
		abandon(peer, quest_id)


func print_summary() -> void:
	var active := 0
	for rules in _rules.values():
		active += rules.active.size()
	print("SUMMARY quests accepted=%d objectives_advanced=%d completed=%d abandoned=%d refused=%d steps_done=%d reward_waits=%d active_now=%d dropped_ids=%d npc_accepts=%d turn_ins=%d quest_drops=%d deliveries=%d items_given=%d items_taken=%d rebirths=%d loot_unlocks=%d skill_xp=%d defends_won=%d" % [
			_accepted, _objectives_advanced, _completed, _abandoned, _refused, _steps_done,
			_reward_waits, active, _dropped_ids, _npc_accepts, _turn_ins, _quest_drops,
			_deliveries, _items_given, _items_taken, _rebirths, _loot_unlocks, _skill_xp_granted, _defends_won])


# --- Client ---

## Client: NpcSystem.mark_hook: the mark over `npc_id` for the local
## character (its quests as last sent, its level).
func npc_mark(npc_id: String) -> String:
	if local == null:
		return NpcDefs.MARK_NONE
	return local.npc_mark(npc_id, local_level(), _local_held)


## Client: the local character's level, as last sent.
func local_level() -> int:
	var progress := progression.local if progression else null
	return progress.level() if progress else Progression.START_LEVEL


func _local_held(item_id: String) -> int:
	return Inventory.count_in(loot.inventory, item_id) if loot else 0


## Client: the local character's level in a tradeskill, as last sent.
func _local_skill_level(skill: String) -> int:
	return tradeskills.local.level(skill) if tradeskills and tradeskills.local else 0


## Client: the quest tracker's extra text per objective line
## (QuestLogView.counter_key -> text): a running defend event's time left.
func tracker_suffixes() -> Dictionary:
	var out := {}
	if local == null or defend_status.is_empty():
		return out
	for id in local.active:
		var quest := defs.get_quest(id)
		var entry: QuestRules.Active = local.active[id]
		var step := quest.step(entry.step) if quest else null
		if step == null:
			continue
		for i in step.objectives.size():
			var objective := step.objectives[i]
			if objective.kind == QuestDefs.DEFEND and defend_status.has(objective.target):
				out[QuestLogView.counter_key(id, entry.step, i)] = str(defend_status[objective.target])
	return out


## Client: asks the server to take an auto quest.
func request_accept(quest_id: String) -> void:
	_request_accept.rpc_id(1, quest_id)


## Client: asks the server to drop a quest under way.
func request_abandon(quest_id: String) -> void:
	_request_abandon.rpc_id(1, quest_id)


@rpc("authority", "call_remote", "reliable")
func _receive_quests(data: Dictionary) -> void:
	local = QuestRules.from_dict(data, defs)
	local.skill_level = _local_skill_level
	_updates_received += 1
	local_changed.emit()
	# --bot: takes the test quests (data/testing.cfg [quests] bot_quests) once,
	# after its first state arrives (it's in the world then).
	if not _bot_asked and LaunchArgs.has_flag("bot"):
		_bot_asked = true
		for id: Variant in Tuning.get_optional("testing", "quests", "bot_quests", []):
			if not local.is_active(str(id)) and not local.is_completed(str(id)):
				request_accept(str(id))


@rpc("authority", "call_remote", "reliable")
func _receive_line(text: String, refused: bool) -> void:
	_lines_seen += 1
	if refused:
		Sfx.play("ui_error")
	var feed := _feed()
	if feed:
		feed.add_feed_line(text, REFUSED_COLOR if refused else QUEST_COLOR)
	if feed == null or LaunchArgs.has_flag("verbose"):
		print("[client] quest: %s" % text)


## The loot feed (LootHud under World/Loot).
func _feed() -> LootHud:
	var loot_node := get_parent().get_node_or_null(^"Loot")
	if loot_node == null:
		return null
	for child in loot_node.get_children():
		if child is LootHud:
			return child
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d quests updates=%d active=%d completed=%d lines_seen=%d" % [
			multiplayer.get_unique_id(), _updates_received, local.active.size(),
			local.completed.size(), _lines_seen])
