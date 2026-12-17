class_name TradeRules
extends RefCounted
## Trades between two players: requests, the two offers, confirmations and the
## swap. Pure logic with no scene, so it can be unit tested
## (tests/test_trade_rules.gd). On the server, TradeSystem owns the only
## instance; clients only see the views it builds from it.
##
## Players are peer ids (always positive). Time is in server ticks.
##
## Rules:
## - A player who isn't trading can ask one other player who isn't trading and
##   has no other request waiting (one request per target, one per requester).
##   A request expires after request_expiry_ticks. Asking someone who already
##   asked you accepts theirs.
## - Accepting opens the trade and drops every other request to or from either.
## - Each side offers bag items by uid: a piece of gear whole, a resource stack
##   whole or any count of it (1..its count). At most max_offer_slots uids per
##   side. Count 0 takes an uid back out. Equipped gear isn't in the bag, so it
##   can't be offered.
## - Any change to either offer clears both confirmations and moves the trade's
##   revision on. A confirmation names the revision it was given for: one for an
##   older revision (the other side changed their offer meanwhile) is refused,
##   so nobody confirms an offer they haven't seen.
## - When both have confirmed (and something is offered), the server swaps:
##   `swap` takes both offers out of both bags, then puts each into the other
##   bag (so the slots the gift frees count as room), first on copies of the
##   bags; only when that worked does it touch the real bags. A failed swap
##   changes nothing: items gone (prune_offers drops them) or no room clears the
##   confirmations and the trade stays open.
## - Either side cancelling, leaving (remove_peer) or the server's checks
##   (range, defeat, combat: TradeSystem) end it with nothing moved.

## Results. Anything but DONE means nothing changed.
const DONE := 0
const IS_SELF := 1
const BUSY := 2
const TARGET_BUSY := 3
const ALREADY_ASKED := 4
const NO_REQUEST := 5
const NOT_TRADING := 6
const NO_ITEM := 7
const BAD_COUNT := 8
const TOO_MANY := 9
const NOTHING_OFFERED := 10
const STALE := 11
## swap only: an offered item isn't in its bag any more (or fewer of it).
const MISSING := 12
## swap only: the receiving bag has no room.
const NO_ROOM := 13
## A quest item (items.cfg quest=true) can't be offered.
const QUEST_ITEM := 14
## Short explanations of each result, shown to the player who asked.
const MESSAGES := {
	DONE: "Done.",
	IS_SELF: "You can't trade with yourself.",
	BUSY: "You're already trading or waiting for an answer.",
	TARGET_BUSY: "That player is busy with another trade.",
	ALREADY_ASKED: "You already asked that player.",
	NO_REQUEST: "Nobody asked you to trade.",
	NOT_TRADING: "You aren't trading.",
	NO_ITEM: "That item isn't in your bag.",
	BAD_COUNT: "You don't have that many.",
	TOO_MANY: "You can't offer any more items in one trade.",
	NOTHING_OFFERED: "Nothing is offered yet.",
	STALE: "The offer changed: check it again before confirming.",
	MISSING: "An offered item is no longer in its bag.",
	NO_ROOM: "Not enough room in the bag.",
	QUEST_ITEM: "Quest items can't be traded.",
}


## One open trade between `a` (who asked) and `b`.
class Trade:
	extends RefCounted
	var a := 0
	var b := 0
	## Peer -> {uid: count} (what that peer gives).
	var offers: Dictionary[int, Dictionary] = {}
	## Peer -> confirmed the current revision.
	var confirmed: Dictionary[int, bool] = {}
	## Moves on every offer change (confirmations name it).
	var revision := 1

	func _init(first: int, second: int) -> void:
		a = first
		b = second
		offers[a] = {}
		offers[b] = {}
		confirmed[a] = false
		confirmed[b] = false

	func other(peer: int) -> int:
		return b if peer == a else a

	func both_confirmed() -> bool:
		return confirmed[a] and confirmed[b]

	func is_empty() -> bool:
		return offers[a].is_empty() and offers[b].is_empty()


var request_expiry_ticks := 1200
var max_offer_slots := 10
## For the SUMMARY line.
var requested := 0
var completed := 0
var cancelled := 0
var items_moved := 0

## Target -> {"from": requester, "expires": tick}.
var _requests: Dictionary[int, Dictionary] = {}
## Peer -> its open trade (both peers point at the same one).
var _trade_of: Dictionary[int, Trade] = {}
## Peers whose view (view_for) may have changed since the last take_dirty().
var _dirty: Dictionary[int, bool] = {}


static func from_tuning() -> TradeRules:
	var rules := TradeRules.new()
	var timeout: float = Tuning.get_value("trade", "trade", "request_timeout")
	rules.request_expiry_ticks = maxi(1, roundi(timeout * Engine.physics_ticks_per_second))
	rules.max_offer_slots = Tuning.get_value("trade", "trade", "max_offer_slots")
	return rules


# --- Queries ---

func trade_of(peer: int) -> Trade:
	return _trade_of.get(peer)


func is_trading(peer: int) -> bool:
	return _trade_of.has(peer)


## The trade partner, or 0.
func partner(peer: int) -> int:
	var trade := trade_of(peer)
	return trade.other(peer) if trade else 0


## The request waiting for this target, or {}.
func request_for(target: int) -> Dictionary:
	return _requests.get(target, {})


## Who this peer has asked (still waiting), or 0.
func outgoing(peer: int) -> int:
	for target: int in _requests:
		if _requests[target]["from"] == peer:
			return target
	return 0


## Every peer with an open trade (each once per trade, the asker).
func trades() -> Array[Trade]:
	var result: Array[Trade] = []
	for peer: int in _trade_of:
		if _trade_of[peer].a == peer:
			result.append(_trade_of[peer])
	return result


## What one player is told, without the items themselves (TradeSystem adds
## those from the bags): the partner (0 = none), each side's offer (uid ->
## count), confirmations, the revision, the request waiting for them and
## whom they asked.
func view_for(peer: int, now: int) -> Dictionary:
	var trade := trade_of(peer)
	var request := request_for(peer)
	var other := trade.other(peer) if trade else 0
	return {
		"partner": other,
		"mine": trade.offers[peer].duplicate() if trade else {},
		"theirs": trade.offers[other].duplicate() if trade else {},
		"my_confirmed": trade.confirmed[peer] if trade else false,
		"their_confirmed": trade.confirmed[other] if trade else false,
		"revision": trade.revision if trade else 0,
		"request_from": request.get("from", 0),
		"request_ticks_left": maxi(0, request.get("expires", now) - now),
		"outgoing": outgoing(peer),
		"max_slots": max_offer_slots,
	}


## Peers whose view may have changed since the last call; clears the list.
func take_dirty() -> Array[int]:
	var result: Array[int] = []
	result.assign(_dirty.keys())
	_dirty.clear()
	return result


# --- Requests ---

func request(from: int, target: int, now: int) -> int:
	if from == target or from <= 0 or target <= 0:
		return IS_SELF
	if is_trading(from):
		return BUSY
	# They asked us first: asking back accepts.
	if request_for(from).get("from", 0) == target:
		return accept(from)
	var asked := outgoing(from)
	if asked == target:
		return ALREADY_ASKED
	if asked != 0:
		return BUSY
	if is_trading(target) or not request_for(target).is_empty():
		return TARGET_BUSY
	_requests[target] = {"from": from, "expires": now + request_expiry_ticks}
	requested += 1
	_mark(from)
	_mark(target)
	return DONE


## Opens the trade with whoever asked `peer`.
func accept(peer: int) -> int:
	var request := request_for(peer)
	if request.is_empty():
		return NO_REQUEST
	var from: int = request["from"]
	if is_trading(from) or is_trading(peer):
		_drop_request(peer)
		return TARGET_BUSY
	var trade := Trade.new(from, peer)
	_trade_of[from] = trade
	_trade_of[peer] = trade
	# Nothing else waits on either of them.
	for target: int in _requests.keys():
		var asker: int = _requests[target]["from"]
		if target in [from, peer] or asker in [from, peer]:
			_drop_request(target)
	_mark(from)
	_mark(peer)
	return DONE


func decline(peer: int) -> int:
	if request_for(peer).is_empty():
		return NO_REQUEST
	_drop_request(peer)
	return DONE


## Drops expired requests; returns them as [from, target] pairs.
func expire_requests(now: int) -> Array[Array]:
	var expired: Array[Array] = []
	for target: int in _requests.keys():
		if _requests[target]["expires"] <= now:
			expired.append([_requests[target]["from"], target])
			_drop_request(target)
	return expired


# --- Offers and confirming ---

## Puts `count` of bag item `uid` in `peer`'s offer (replacing what was offered
## of it), or takes it out with count 0. `bag` is the peer's bag; with `db`,
## quest items are refused (QUEST_ITEM).
func set_offer(peer: int, uid: int, count: int, bag: Inventory, db: ItemDatabase = null) -> int:
	var trade := trade_of(peer)
	if trade == null:
		return NOT_TRADING
	var offer: Dictionary = trade.offers[peer]
	if count == 0:
		if not offer.has(uid):
			return NO_ITEM
		offer.erase(uid)
		_changed(trade)
		return DONE
	var item := bag.get_item(uid) if bag else null
	if item == null:
		return NO_ITEM
	if db and db.items.has(item.item_id) and db.items[item.item_id].quest:
		return QUEST_ITEM
	if count < 0 or count > item.count:
		return BAD_COUNT
	if not offer.has(uid) and offer.size() >= max_offer_slots:
		return TOO_MANY
	if offer.get(uid, 0) == count:
		return DONE  # no change: confirmations stand
	offer[uid] = count
	_changed(trade)
	return DONE


## `peer` confirms (or takes back, `yes` false) the offers as of `revision`.
## Both confirmed = ready_to_swap.
func confirm(peer: int, revision: int, yes: bool = true) -> int:
	var trade := trade_of(peer)
	if trade == null:
		return NOT_TRADING
	if yes and revision != trade.revision:
		return STALE
	if yes and trade.is_empty():
		return NOTHING_OFFERED
	trade.confirmed[peer] = yes
	_mark(trade.a)
	_mark(trade.b)
	return DONE


func ready_to_swap(peer: int) -> bool:
	var trade := trade_of(peer)
	return trade != null and trade.both_confirmed() and not trade.is_empty()


## A bag changed outside the trade (crafted from, discarded, equipped...): its
## offer loses what's no longer there (and counts above what's left). True if
## the offer changed (the confirmations are cleared then).
func prune_offers(peer: int, bag: Inventory) -> bool:
	var trade := trade_of(peer)
	if trade == null:
		return false
	var offer: Dictionary = trade.offers[peer]
	var changed := false
	for uid: int in offer.keys():
		var item := bag.get_item(uid) if bag else null
		if item == null:
			offer.erase(uid)
			changed = true
		elif item.count < offer[uid]:
			offer[uid] = item.count
			changed = true
	if changed:
		_changed(trade)
	return changed


## Clears both confirmations (a swap that failed), keeping the trade open.
func unconfirm(peer: int) -> void:
	var trade := trade_of(peer)
	if trade:
		_changed(trade)


# --- Ending ---

## `peer` (or the server for them) ends their trade with nothing moved.
## Returns the partner, or 0 if there was no trade.
func cancel(peer: int) -> int:
	var trade := trade_of(peer)
	if trade == null:
		return 0
	_end(trade)
	cancelled += 1
	return trade.other(peer)


## A disconnected player: their trade is cancelled and requests to and from
## them are dropped. Returns the trade partner, or 0.
func remove_peer(peer: int) -> int:
	var other := cancel(peer)
	for target: int in _requests.keys():
		if target == peer or _requests[target]["from"] == peer:
			_drop_request(target)
	return other


## The swap of `peer`'s trade, with `bag_a`/`bag_b` the bags of trade.a and
## trade.b. Returns {"result": DONE or MISSING/NO_ROOM, "who": the peer whose
## bag it was about (0 when DONE), "to_a": Array[Item] a received, "to_b":
## Array[Item] b received}. DONE ends the trade; otherwise nothing changed
## (the caller prunes or unconfirms).
func complete(peer: int, bag_a: Inventory, bag_b: Inventory, db: ItemDatabase) -> Dictionary:
	var trade := trade_of(peer)
	if trade == null:
		return {"result": NOT_TRADING, "who": 0, "to_a": [], "to_b": []}
	var result := swap(bag_a, trade.offers[trade.a], bag_b, trade.offers[trade.b], db)
	var who := 0
	if result["result"] == DONE:
		_end(trade)
		completed += 1
		items_moved += result["to_a"].size() + result["to_b"].size()
	else:
		who = trade.a if result["side"] == 0 else trade.b
	return {"result": result["result"], "who": who, "to_a": result["to_a"], "to_b": result["to_b"]}


## Swaps `give_a` ({uid: count} out of bag_a) for `give_b` (out of bag_b),
## all or nothing: tried on copies first. Returns {"result": DONE/MISSING/
## NO_ROOM, "side": 0 (bag_a) or 1 (bag_b) the failure was about, "to_a":
## items bag_a received, "to_b": items bag_b received} (as they went in;
## gear gets a new uid in its new bag, resources merge into stacks).
static func swap(bag_a: Inventory, give_a: Dictionary, bag_b: Inventory, give_b: Dictionary,
		db: ItemDatabase) -> Dictionary:
	var trial := _swap_into(bag_a.copy(), give_a, bag_b.copy(), give_b, db)
	if trial["result"] != DONE:
		return trial
	# The same steps just worked on copies, so they can't fail here.
	return _swap_into(bag_a, give_a, bag_b, give_b, db)


static func _swap_into(bag_a: Inventory, give_a: Dictionary, bag_b: Inventory,
		give_b: Dictionary, db: ItemDatabase) -> Dictionary:
	var result := {"result": DONE, "side": 0, "to_a": [], "to_b": []}
	var from_a: Variant = _take(bag_a, give_a)
	if from_a == null:
		result["result"] = MISSING
		return result
	var from_b: Variant = _take(bag_b, give_b)
	if from_b == null:
		result["result"] = MISSING
		result["side"] = 1
		return result
	if not _put(bag_b, from_a, db):
		result["result"] = NO_ROOM
		result["side"] = 1
		return result
	if not _put(bag_a, from_b, db):
		result["result"] = NO_ROOM
		return result
	result["to_a"] = from_b
	result["to_b"] = from_a
	return result


## Takes each offered uid's count out of `bag`: whole items as they are, part
## of a resource stack as a new stack. null if one is missing or short (the
## bag is then partly changed: only ever called on a copy first).
static func _take(bag: Inventory, give: Dictionary) -> Variant:
	var taken: Array[Item] = []
	for uid: int in give:
		var count: int = give[uid]
		var item := bag.get_item(uid)
		if item == null or count < 1 or item.count < count:
			return null
		if count == item.count:
			bag.remove(uid)
			taken.append(item)
		else:
			item.count -= count
			var part := Item.from_dict(item.to_dict())
			part.uid = 0
			part.count = count
			taken.append(part)
	return taken


## Puts `items` into `bag`: resources onto their stacks (then new slots), gear
## in a slot each. False if something didn't fit.
static func _put(bag: Inventory, items: Array[Item], db: ItemDatabase) -> bool:
	for item in items:
		var def: ItemDatabase.ItemDef = db.items.get(item.item_id) if db else null
		if def and def.is_resource():
			if bag.add_stack(item.item_id, item.count, def.max_stack) > 0:
				return false
		elif not bag.add(item):
			return false
	return true


func _changed(trade: Trade) -> void:
	trade.revision += 1
	trade.confirmed[trade.a] = false
	trade.confirmed[trade.b] = false
	_mark(trade.a)
	_mark(trade.b)


func _end(trade: Trade) -> void:
	_trade_of.erase(trade.a)
	_trade_of.erase(trade.b)
	_mark(trade.a)
	_mark(trade.b)


func _drop_request(target: int) -> void:
	var request: Dictionary = _requests.get(target, {})
	if request.is_empty():
		return
	_requests.erase(target)
	_mark(target)
	_mark(request["from"])


func _mark(peer: int) -> void:
	_dirty[peer] = true
