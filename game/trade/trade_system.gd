class_name TradeSystem
extends Node
## Trading items between two players. World adds one at World/Trade on the
## server and on every client (RPCs are matched by node path). Not part of the
## predicted sim: nothing here touches PlayerState or the inputs.
##
## Server: owns the TradeRules (requests, offers, confirmations, the swap) and
## changes bags only through LootSystem (bag_of, then bag_changed, which sends
## the bag and marks it for saving). Clients send reliable requests; the server
## checks each one: the sender has a player and a bag, the target exists, both
## are alive, within [trade] range of each other by the server's own positions
## (and, with [trade] out_of_combat, neither in combat), plus every rule in
## TradeRules. An open trade is cancelled when either player leaves, is
## defeated, gets farther apart than range + range_tolerance or (with
## out_of_combat) enters combat. When both have confirmed the current offers,
## TradeRules.complete swaps them all or nothing; both bags go out through
## LootSystem.bag_changed (feed lines for what each got) and both characters are
## saved at once, in one transaction (saved_hook: SaveService.save_now), so a
## crash can't keep one side of a trade. A bag that changes during a trade
## (crafting, a discard, an equip) drops what's gone from its offer
## (TradeRules.prune_offers, which clears the confirmations).
## Server -> each affected client: _receive_view(view) whenever it changes
## (TradeRules.view_for plus the offered items as Item.to_dict(), count = the
## count offered), _receive_traded(partner, gave, got) after a completed trade;
## notices go to the loot feed (LootSystem.notify).
## Client: G (InputActions "trade_request") asks the player nearest the
## crosshair within range. A request shows a prompt; Y/N answer it unless a
## party invite is waiting (the party's prompt goes first). An open trade shows
## the TradePanel (modal_ui: the mouse is free); closing it (Esc, its Cancel)
## cancels the trade. With --bot: the lower peer id asks the nearest other
## player once it has a resource stack in its bag (the higher one too, after
## BOT_HIGHER_ASKS_MS, in case the lower one never holds a resource: asking
## back accepts); a bot accepts every request, even with nothing to give (a
## crafted-away bag declined every request: the smoke trade flake); each offers
## one unit of a resource if it has one and confirms once its own offer is in
## (or it has none) and something is on the table; one trade per bot.

## Bot: milliseconds between trade steps, before its first request (after the
## local player appears), and before asking again after a refusal/expiry.
const BOT_STEP_MS := 500
const BOT_START_MS := 2500
const BOT_RETRY_MS := 3000
## Bot: cancels a trade that hasn't completed this long after it opened.
const BOT_TRADE_TIMEOUT_MS := 8000
## Bot: the higher peer id also asks this long after its first chance (ms).
const BOT_HIGHER_ASKS_MS := 6000
## The request prompt's colour.
const PROMPT_COLOR := Color(0.55, 0.95, 0.7)

## World/Players and World/Loot (bags, notices). Set by World before adding this node.
var players: Node3D
var loot: LootSystem
## World/Party: Y/N answer a trade request only while no party invite waits. Set by World.
var party: PartySystem
## Server: called with [peer_a, peer_b] after a completed trade (World: SaveService.save_now).
var saved_hook: Callable

var rules := TradeRules.new()
var _is_client := false
var _range := 6.0
var _tolerance := 2.0
var _out_of_combat := true
var _verbose := false
# Server
var _tick := 0
# Client
var _view: Dictionary = TradeRules.new().view_for(0, 0)
var _request_deadline_msec := 0
var _layer: CanvasLayer
var _panel: TradePanel
var _prompt_panel: PanelContainer
var _prompt: Label
var _shown_inventory: Array[Item] = []
var _completed_seen := 0
var _bot := false
var _bot_start_msec := -1
var _bot_next_msec := 0
var _bot_retry_msec := 0
var _bot_done := false
var _bot_trade_msec := 0
## --trade-panel: show the panel once with sample offers from our own bag (for
## checking it in --screenshot-dir frames; nothing is sent).
var _preview := false
## The partner of the trade whose panel we closed (its cancel is on its way), or 0.
var _closed_partner := 0


func _ready() -> void:
	_range = Tuning.get_value("trade", "trade", "range")
	_tolerance = Tuning.get_value("trade", "trade", "range_tolerance")
	_out_of_combat = Tuning.get_value("trade", "trade", "out_of_combat")
	_verbose = LaunchArgs.has_flag("verbose")
	if multiplayer.is_server():
		rules = TradeRules.from_tuning()
		Net.player_left.connect(_on_peer_left)
		return
	_is_client = true
	_bot = LaunchArgs.has_flag("bot")
	_preview = LaunchArgs.has_flag("trade-panel")
	_layer = CanvasLayer.new()
	_layer.layer = 2  # with the other panels, above the HUD
	add_child(_layer)
	_build_prompt()
	_panel = TradePanel.new()
	_panel.setup(self)
	_layer.add_child(_panel)
	_panel.closed.connect(_on_panel_closed)


func _physics_process(_delta: float) -> void:
	if _is_client:
		return
	_tick += 1
	for pair in rules.expire_requests(_tick):
		loot.notify(pair[0], "%s didn't answer your trade request." % _name(pair[1]))
	for trade in rules.trades():
		var reason := _break_reason(trade.a, trade.b)
		if not reason.is_empty():
			_cancel(trade.a, reason)
	_push_views()


func _process(_delta: float) -> void:
	if not _is_client:
		return
	var local := _local_player()
	if local == null:
		return
	if _bot:
		_bot_step(local)
	_update_prompt()
	if _preview and not loot.inventory.is_empty():
		_show_preview(local)
	elif _panel.visible and _view["partner"] != 0 and not is_same(loot.inventory, _shown_inventory):
		_panel.show_view(_view)  # the bag changed: its column follows
		_shown_inventory = loot.inventory


# --- Server ---

@rpc("any_peer", "call_remote", "reliable")
func _request_trade(target_id: int) -> void:
	var from := _sender()
	if from == 0:
		return
	var target := players.get_node_or_null(str(target_id)) as Player if target_id > 0 else null
	if target == null or loot.bag_of(target_id) == null:
		loot.notify(from, "That player isn't here.")
		return
	var error := _start_error(from, target_id, _range)
	if not error.is_empty():
		loot.notify(from, error)
		return
	var accepting: bool = rules.request_for(from).get("from", 0) == target_id
	var result := rules.request(from, target_id, _tick)
	if result != TradeRules.DONE:
		loot.notify(from, TradeRules.MESSAGES[result])
	elif accepting:
		_log("%d and %d are trading" % [target_id, from])
	else:
		_log("%d asked %d to trade" % [from, target_id])
	_push_views()


@rpc("any_peer", "call_remote", "reliable")
func _request_answer(accept: bool) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var from: int = rules.request_for(peer).get("from", 0)
	if from == 0:
		loot.notify(peer, TradeRules.MESSAGES[TradeRules.NO_REQUEST])
		return
	if not accept:
		rules.decline(peer)
		loot.notify(from, "%s declined your trade request." % _name(peer))
		_log("%d declined %d's trade request" % [peer, from])
		_push_views()
		return
	var error := _start_error(peer, from, _range + _tolerance)
	if not error.is_empty():
		rules.decline(peer)
		loot.notify(peer, error)
		loot.notify(from, "The trade with %s couldn't start." % _name(peer))
		_push_views()
		return
	var result := rules.accept(peer)
	if result != TradeRules.DONE:
		loot.notify(peer, TradeRules.MESSAGES[result])
	else:
		_log("%d and %d are trading" % [from, peer])
	_push_views()


@rpc("any_peer", "call_remote", "reliable")
func _request_offer(uid: int, count: int) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var result := rules.set_offer(peer, uid, count, loot.bag_of(peer), ItemDatabase.current())
	if result != TradeRules.DONE:
		loot.notify(peer, TradeRules.MESSAGES[result])
	_push_views()


@rpc("any_peer", "call_remote", "reliable")
func _request_confirm(revision: int, yes: bool) -> void:
	var peer := _sender()
	if peer == 0:
		return
	var result := rules.confirm(peer, revision, yes)
	if result != TradeRules.DONE:
		loot.notify(peer, TradeRules.MESSAGES[result])
	elif rules.ready_to_swap(peer):
		_complete(peer)
	_push_views()


@rpc("any_peer", "call_remote", "reliable")
func _request_cancel() -> void:
	var peer := _sender()
	if peer != 0 and rules.is_trading(peer):
		_cancel(peer, "")


## Why `peer` can't start a trade with `other` (within `max_distance` m), or "".
func _start_error(peer: int, other: int, max_distance: float) -> String:
	var a := players.get_node_or_null(str(peer)) as Player
	var b := players.get_node_or_null(str(other)) as Player
	if a == null or b == null:
		return "That player isn't here."
	if a.state.dead:
		return "You can't trade while defeated."
	if b.state.dead:
		return "That player is defeated."
	if a.global_position.distance_to(b.global_position) > max_distance:
		return "That player is too far away to trade."
	if _out_of_combat and a.state.combat_ticks > 0:
		return "You can't trade in combat."
	if _out_of_combat and b.state.combat_ticks > 0:
		return "That player is in combat."
	return ""


## Why an open trade between `a` and `b` must end now, or "".
func _break_reason(a: int, b: int) -> String:
	var pa := players.get_node_or_null(str(a)) as Player
	var pb := players.get_node_or_null(str(b)) as Player
	if pa == null or pb == null:
		return "Trade cancelled: %s left." % _name(b if pb == null else a)
	if pa.state.dead or pb.state.dead:
		return "Trade cancelled: defeated."
	if pa.global_position.distance_to(pb.global_position) > _range + _tolerance:
		return "Trade cancelled: too far apart."
	if _out_of_combat and (pa.state.combat_ticks > 0 or pb.state.combat_ticks > 0):
		return "Trade cancelled: combat."
	return ""


## Ends `peer`'s trade; both are told (`reason` "" = cancelled by `peer`).
func _cancel(peer: int, reason: String) -> void:
	var other := rules.cancel(peer)
	if other == 0:
		return
	if reason.is_empty():
		loot.notify(peer, "Trade cancelled.")
		loot.notify(other, "%s cancelled the trade." % _name(peer))
		_log("%d cancelled the trade with %d" % [peer, other])
	else:
		loot.notify(peer, reason)
		loot.notify(other, reason)
		_log("trade %d/%d ended: %s" % [peer, other, reason])
	_push_views()


## Both confirmed: the swap, all or nothing.
func _complete(peer: int) -> void:
	var trade := rules.trade_of(peer)
	var a := trade.a
	var b := trade.b
	var db := ItemDatabase.current()
	var result := rules.complete(peer, loot.bag_of(a), loot.bag_of(b), db)
	match result["result"]:
		TradeRules.DONE:
			var to_a: Array = result["to_a"]
			var to_b: Array = result["to_b"]
			loot.bag_changed(a, _dicts(to_a))
			loot.bag_changed(b, _dicts(to_b))
			loot.notify(a, "Traded with %s." % _name(b))
			loot.notify(b, "Traded with %s." % _name(a))
			if _is_connected(a):
				_receive_traded.rpc_id(a, b, to_b.size(), to_a.size())
			if _is_connected(b):
				_receive_traded.rpc_id(b, a, to_a.size(), to_b.size())
			if saved_hook.is_valid():
				saved_hook.call([a, b] as Array[int])
			_log("%d and %d traded: %d gave %s; %d gave %s" % [a, b, a, _described(to_b, db),
					b, _described(to_a, db)])
		TradeRules.MISSING:
			rules.prune_offers(a, loot.bag_of(a))
			rules.prune_offers(b, loot.bag_of(b))
			loot.notify(a, TradeRules.MESSAGES[TradeRules.MISSING])
			loot.notify(b, TradeRules.MESSAGES[TradeRules.MISSING])
		TradeRules.NO_ROOM:
			rules.unconfirm(a)
			var who: int = result["who"]
			var other := a if who == b else b
			loot.notify(who, "Your bag has no room for the trade.")
			loot.notify(other, "%s's bag has no room for the trade." % _name(who))


## Server (LootSystem.save_changed): `peer`'s bag or gear changed; an offer
## loses what's no longer in the bag.
func on_bag_changed(peer: int) -> void:
	if _is_client or not rules.is_trading(peer):
		return
	if rules.prune_offers(peer, loot.bag_of(peer)):
		loot.notify(peer, "Your offer changed: an item left your bag.")
		_push_views()


## The peer that sent this request, if it has a player and a bag; else 0.
func _sender() -> int:
	if _is_client:
		return 0
	var peer := multiplayer.get_remote_sender_id()
	return peer if players.has_node(str(peer)) and loot.bag_of(peer) != null else 0


func _on_peer_left(peer: int) -> void:
	var other := rules.remove_peer(peer)
	if other != 0:
		loot.notify(other, "Trade cancelled: %s left." % _name(peer))
		_log("trade with %d ended: %d left" % [other, peer])
	# Deferred, like PartySystem: other peers leaving in the same poll can't be sent to yet.
	_push_views.call_deferred()


## Sends every client whose view changed its new view, with the offered items.
func _push_views() -> void:
	for peer in rules.take_dirty():
		if not _is_connected(peer) or not players.has_node(str(peer)):
			continue
		var view := rules.view_for(peer, _tick)
		view["mine_items"] = _offer_items(peer, view["mine"])
		view["theirs_items"] = _offer_items(view["partner"], view["theirs"])
		_receive_view.rpc_id(peer, view)


## Item.to_dict() of each offered uid in `peer`'s bag, count = the count offered.
func _offer_items(peer: int, offer: Dictionary) -> Array:
	var bag := loot.bag_of(peer)
	var items := []
	if bag == null:
		return items
	for uid: int in offer:
		var item := bag.get_item(uid)
		if item:
			var data := item.to_dict()
			data["count"] = offer[uid]
			items.append(data)
	return items


func _is_connected(peer: int) -> bool:
	return Net.is_peer_connected(peer)


func print_summary() -> void:
	print("SUMMARY trade requested=%d completed=%d cancelled=%d items_moved=%d" % [
			rules.requested, rules.completed, rules.cancelled, rules.items_moved])


static func _dicts(items: Array) -> Array:
	var result := []
	for item: Item in items:
		result.append(item.to_dict())
	return result


static func _described(items: Array, db: ItemDatabase) -> String:
	var parts := PackedStringArray()
	for item: Item in items:
		parts.append(("%d %s" % [item.count, item.display_name(db)]) if item.count > 1
				else item.display_name(db))
	return ", ".join(parts) if not parts.is_empty() else "nothing"


func _log(text: String) -> void:
	print("[server] trade: %s" % text)


# --- Client ---

@rpc("authority", "call_remote", "reliable")
func _receive_view(view: Dictionary) -> void:
	var was_trading: int = _view["partner"]
	if view["request_from"] != 0 and view["request_from"] != _view["request_from"]:
		Sfx.play("invite")
	_view = view
	var seconds_left: float = view["request_ticks_left"] / float(Engine.physics_ticks_per_second)
	_request_deadline_msec = Time.get_ticks_msec() + roundi(seconds_left * 1000.0)
	var partner: int = view["partner"]
	if partner != 0:
		# Bots never open it (it would close a crafting panel they use), but
		# still fill it, so the smoke test runs its code.
		if not _panel.visible and not _bot and partner != _closed_partner:
			_panel.open()
		_panel.show_view(view)
		_shown_inventory = loot.inventory
		if was_trading == 0:
			_bot_trade_msec = Time.get_ticks_msec()
	else:
		_closed_partner = 0
		if was_trading != 0:
			_panel.close(false)


@rpc("authority", "call_remote", "reliable")
func _receive_traded(_partner: int, _gave: int, _got: int) -> void:
	_completed_seen += 1
	Sfx.play("trade_done")
	_bot_done = true


## Client (TradePanel): put `count` of bag item `uid` in our offer (0 = take it out).
func offer(uid: int, count: int) -> void:
	_request_offer.rpc_id(1, uid, count)


## Client (TradePanel): confirm the offers as shown (or take it back).
func confirm(yes: bool) -> void:
	_request_confirm.rpc_id(1, int(_view["revision"]), yes)


## Client: the trade view the server last sent.
func view() -> Dictionary:
	return _view


## The name shown for `peer` (the character name, or "Player N").
func name_of(peer: int) -> String:
	return _name(peer)


## The panel was closed by Esc, its Cancel button or another panel: that ends the trade.
func _on_panel_closed() -> void:
	if _view["partner"] != 0:
		# Views already on their way don't reopen it.
		_closed_partner = _view["partner"]
		_request_cancel.rpc_id(1)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_client or _local_player() == null or event.is_echo():
		return
	if event.is_action_pressed(&"trade_request"):
		if _view["partner"] != 0:
			return
		var target := _player_at_crosshair()
		if target:
			_request_trade.rpc_id(1, target.peer_id)
		else:
			loot.notice("No player within %d m at your crosshair to trade with." % roundi(_range))
	elif _view["request_from"] != 0 and not _party_invite_waiting():
		if event.is_action_pressed(&"party_accept"):
			_request_answer.rpc_id(1, true)
		elif event.is_action_pressed(&"party_decline"):
			_request_answer.rpc_id(1, false)


func _party_invite_waiting() -> bool:
	return party != null and party.has_invite()


## The other player drawn nearest the middle of the screen, within range of us.
func _player_at_crosshair() -> Player:
	var camera := get_viewport().get_camera_3d()
	var local := _local_player()
	if camera == null or local == null:
		return null
	var center := get_viewport().get_visible_rect().size / 2.0
	var best_distance := INF
	var best: Player
	for player: Player in players.get_children():
		if player.is_local or player.global_position.distance_to(local.global_position) > _range:
			continue
		var chest := player.global_position + Vector3.UP
		if camera.is_position_behind(chest):
			continue
		var distance := camera.unproject_position(chest).distance_to(center)
		if distance < best_distance:
			best_distance = distance
			best = player
	return best


func _build_prompt() -> void:
	_prompt_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.07, 0.06, 0.85)
	style.border_color = PROMPT_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	_prompt_panel.add_theme_stylebox_override(&"panel", style)
	_prompt_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.offset_top = 200.0  # below the party invite prompt
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	_layer.add_child(_prompt_panel)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override(&"font_size", 18)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)


func _update_prompt() -> void:
	var from: int = _view["request_from"]
	_prompt_panel.visible = from != 0 and _view["partner"] == 0
	if not _prompt_panel.visible:
		return
	var seconds_left := maxi(0, ceili((_request_deadline_msec - Time.get_ticks_msec()) / 1000.0))
	var keys := "Answer the party invite first" if _party_invite_waiting() else \
			"[%s] Trade     [%s] Decline" % [InputActions.key_label(&"party_accept"),
			InputActions.key_label(&"party_decline")]
	_prompt.text = "%s wants to trade with you\n%s     %d s" % [_name(from), keys, seconds_left]


func _bot_step(local: Player) -> void:
	var now := Time.get_ticks_msec()
	if _bot_start_msec < 0:
		_bot_start_msec = now + BOT_START_MS
	if now < _bot_start_msec or now < _bot_next_msec or _bot_done or local.state.dead:
		return
	_bot_next_msec = now + BOT_STEP_MS
	var resource := _bot_resource()
	if _view["partner"] != 0:
		if now - _bot_trade_msec > BOT_TRADE_TIMEOUT_MS:
			_request_cancel.rpc_id(1)
			_bot_trade_msec = now
			_bot_retry_msec = now + BOT_RETRY_MS
		elif (_view["mine"] as Dictionary).is_empty() and resource:
			offer(resource.uid, 1)
		elif not _view["my_confirmed"] and bot_should_confirm(_view, resource != null):
			confirm(true)
		return
	if _view["request_from"] != 0:
		_request_answer.rpc_id(1, true)
		return
	if resource == null or _view["outgoing"] != 0 or now < _bot_retry_msec:
		return
	var other: Player
	for player: Player in players.get_children():
		if not player.is_local and (other == null or player.global_position.distance_to(
				local.global_position) < other.global_position.distance_to(local.global_position)):
			other = player
	# Only the lower id asks, so two bots don't ask each other at once.
	if other and (multiplayer.get_unique_id() < other.peer_id
			or now >= _bot_start_msec + BOT_HIGHER_ASKS_MS):
		_request_trade.rpc_id(1, other.peer_id)
		_bot_retry_msec = now + BOT_RETRY_MS


## Bot: whether to confirm the trade `view` shows: our own offer is in (or
## we have nothing to give) and at least one side offers something. Pure.
static func bot_should_confirm(view: Dictionary, has_resource: bool) -> bool:
	var mine := view["mine"] as Dictionary
	var theirs := view["theirs"] as Dictionary
	if mine.is_empty() and has_resource:
		return false
	return not mine.is_empty() or not theirs.is_empty()


## --trade-panel: the panel with our first bag item offered and a copy of the
## last one as the other side's (a view built here, never sent anywhere).
func _show_preview(local: Player) -> void:
	_preview = false
	var first := loot.inventory[0]
	var last := loot.inventory[-1]
	var mine_item := first.to_dict()
	@warning_ignore("integer_division")
	mine_item["count"] = maxi(1, first.count / 2)
	var view := TradeRules.new().view_for(0, 0)
	view["partner"] = local.peer_id
	view["mine"] = {first.uid: mine_item["count"]}
	view["mine_items"] = [mine_item]
	view["theirs_items"] = [last.to_dict()]
	view["their_confirmed"] = true
	view["max_slots"] = 10
	_panel.open()
	_panel.show_view(view)


## Bot: the first resource stack in its bag (not a quest item), or null.
func _bot_resource() -> Item:
	var db := ItemDatabase.current()
	for item in loot.inventory:
		var def: ItemDatabase.ItemDef = db.items.get(item.item_id)
		if def and def.is_resource() and not def.quest:
			return item
	return null


func print_client_summary() -> void:
	print("SUMMARY client=%d trade completed=%d" % [multiplayer.get_unique_id(), _completed_seen])


func _local_player() -> Player:
	if players == null:
		return null
	for player: Player in players.get_children():
		if player.is_local:
			return player
	return null


func _name(peer: int) -> String:
	return AccountService.player_name(self, peer)
