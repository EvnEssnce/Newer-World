extends TestCase
## Trades between players (TradeRules): requests, offers, confirmations (and
## their reset on any change), the all-or-nothing swap with its room checks,
## partial resource stacks, cancels. Data is built by hand.

const A := 2
const B := 3
const C := 4

var db: ItemDatabase
var rules: TradeRules
var bag_a: Inventory
var bag_b: Inventory


func before_each() -> void:
	db = ItemDatabase.new()
	_resource("ore", 10)
	_resource("log", 10)
	var cap := ItemDatabase.ItemDef.new()
	cap.id = "cap"
	cap.name = "Cap"
	cap.slot = "head"
	cap.primary_stat = "armor"
	db.items["cap"] = cap
	rules = TradeRules.new()
	rules.request_expiry_ticks = 100
	rules.max_offer_slots = 3
	bag_a = Inventory.new(4)
	bag_b = Inventory.new(4)


func _resource(id: String, max_stack: int) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = id.capitalize()
	def.slot = "resource"
	def.max_stack = max_stack
	db.items[id] = def


func _cap(gear_score: int) -> Item:
	var item := Item.new()
	item.item_id = "cap"
	item.rarity = "rare"
	item.gear_score = gear_score
	item.primary_value = 12.5
	item.affixes["max_health"] = 30.0
	return item


## A and B trading, nothing offered yet.
func _open() -> void:
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	assert_eq(rules.accept(B), TradeRules.DONE)


func _revision() -> int:
	return rules.trade_of(A).revision


func test_request_and_accept() -> void:
	assert_eq(rules.request(A, A, 0), TradeRules.IS_SELF)
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	assert_eq(rules.request(A, B, 0), TradeRules.ALREADY_ASKED)
	assert_eq(rules.request(A, C, 0), TradeRules.BUSY, "one request out at a time")
	assert_eq(rules.request(C, B, 0), TradeRules.TARGET_BUSY, "one request per target")
	assert_eq(rules.request_for(B)["from"], A)
	assert_eq(rules.outgoing(A), B)
	assert_eq(rules.view_for(B, 10)["request_from"], A)
	assert_eq(rules.view_for(B, 10)["request_ticks_left"], 90)
	assert_eq(rules.accept(C), TradeRules.NO_REQUEST)
	assert_eq(rules.accept(B), TradeRules.DONE)
	assert_eq(rules.partner(A), B)
	assert_eq(rules.partner(B), A)
	assert_eq(rules.view_for(A, 0)["partner"], B)
	assert_true(rules.request_for(B).is_empty())
	assert_eq(rules.request(C, A, 0), TradeRules.TARGET_BUSY, "already trading")
	assert_eq(rules.request(A, C, 0), TradeRules.BUSY)
	assert_eq(rules.requested, 1)


func test_asking_back_accepts() -> void:
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	assert_eq(rules.request(B, A, 0), TradeRules.DONE)
	assert_eq(rules.partner(B), A)


func test_accept_drops_other_requests() -> void:
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	assert_eq(rules.request(C, A, 0), TradeRules.DONE, "A can still be asked while it waits")
	assert_eq(rules.accept(B), TradeRules.DONE)
	assert_true(rules.request_for(A).is_empty(), "C's request to A is gone")
	assert_eq(rules.outgoing(C), 0)


func test_decline_and_expiry() -> void:
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	assert_eq(rules.decline(B), TradeRules.DONE)
	assert_eq(rules.decline(B), TradeRules.NO_REQUEST)
	assert_false(rules.is_trading(A))
	assert_eq(rules.request(A, B, 10), TradeRules.DONE, "can ask again")
	assert_eq(rules.expire_requests(109).size(), 0)
	var expired := rules.expire_requests(110)
	assert_eq(expired, [[A, B]] as Array[Array])
	assert_eq(rules.accept(B), TradeRules.NO_REQUEST)


func test_offers() -> void:
	bag_a.add(_cap(120))
	bag_a.add(Item.resource("ore", 8))
	assert_eq(rules.set_offer(A, 1, 1, bag_a), TradeRules.NOT_TRADING)
	_open()
	assert_eq(rules.set_offer(A, 99, 1, bag_a), TradeRules.NO_ITEM)
	assert_eq(rules.set_offer(A, 1, 2, bag_a), TradeRules.BAD_COUNT, "one piece of gear")
	assert_eq(rules.set_offer(A, 2, 9, bag_a), TradeRules.BAD_COUNT, "more than the stack")
	assert_eq(rules.set_offer(A, 2, -1, bag_a), TradeRules.BAD_COUNT)
	assert_eq(rules.set_offer(A, 1, 1, bag_a), TradeRules.DONE)
	assert_eq(rules.set_offer(A, 2, 5, bag_a), TradeRules.DONE, "part of a stack")
	assert_eq(rules.view_for(A, 0)["mine"], {1: 1, 2: 5})
	assert_eq(rules.view_for(B, 0)["theirs"], {1: 1, 2: 5})
	assert_eq(rules.set_offer(A, 2, 8, bag_a), TradeRules.DONE, "changing a count")
	assert_eq(rules.trade_of(A).offers[A][2], 8)
	assert_eq(rules.set_offer(A, 1, 0, bag_a), TradeRules.DONE, "taken back")
	assert_eq(rules.set_offer(A, 1, 0, bag_a), TradeRules.NO_ITEM)
	assert_eq(rules.view_for(A, 0)["mine"], {2: 8})


func test_equipped_gear_cannot_be_offered() -> void:
	# Equipped gear lives in Equipment, not the bag: its uid isn't in the bag.
	var worn := Equipment.new()
	var cap := _cap(130)
	cap.uid = 7
	worn.equip("head", cap)
	_open()
	assert_eq(rules.set_offer(A, 7, 1, bag_a), TradeRules.NO_ITEM)


func test_max_offer_slots() -> void:
	for i in 4:
		bag_a.add(_cap(100 + i))
	_open()
	for uid in [1, 2, 3]:
		assert_eq(rules.set_offer(A, uid, 1, bag_a), TradeRules.DONE)
	assert_eq(rules.set_offer(A, 4, 1, bag_a), TradeRules.TOO_MANY)
	assert_eq(rules.set_offer(A, 3, 1, bag_a), TradeRules.DONE, "re-offering one already in")


func test_any_change_clears_both_confirmations() -> void:
	bag_a.add(Item.resource("ore", 5))
	bag_b.add(Item.resource("log", 5))
	_open()
	assert_eq(rules.confirm(A, _revision()), TradeRules.NOTHING_OFFERED)
	rules.set_offer(A, 1, 2, bag_a)
	rules.set_offer(B, 1, 3, bag_b)
	var seen := _revision()
	assert_eq(rules.confirm(A, seen), TradeRules.DONE)
	assert_true(rules.view_for(B, 0)["their_confirmed"])
	assert_false(rules.ready_to_swap(A))
	rules.set_offer(B, 1, 1, bag_b)  # B lowers its offer after A confirmed
	assert_false(rules.view_for(A, 0)["my_confirmed"], "A's confirmation cleared")
	assert_eq(rules.confirm(B, seen), TradeRules.STALE, "B confirms what it saw before its own change")
	assert_eq(rules.confirm(A, seen), TradeRules.STALE, "A hasn't seen B's new offer")
	assert_eq(rules.confirm(A, _revision()), TradeRules.DONE)
	assert_eq(rules.confirm(B, _revision()), TradeRules.DONE)
	assert_true(rules.ready_to_swap(A))
	assert_eq(rules.confirm(B, 0, false), TradeRules.DONE, "taking it back")
	assert_false(rules.ready_to_swap(A))
	rules.confirm(B, _revision())
	var before := _revision()
	assert_eq(rules.set_offer(A, 1, 2, bag_a), TradeRules.DONE, "same count")
	assert_eq(_revision(), before, "no change: confirmations stand")
	assert_true(rules.ready_to_swap(A))


func test_swap_moves_gear_and_stacks() -> void:
	var cap := _cap(125)
	cap.crafted = true
	bag_a.add(cap)  # uid 1
	bag_a.add(Item.resource("ore", 8))  # uid 2
	bag_b.add(Item.resource("ore", 6))  # uid 1
	bag_b.add(Item.resource("log", 4))  # uid 2
	_open()
	rules.set_offer(A, 1, 1, bag_a)
	rules.set_offer(A, 2, 5, bag_a)
	rules.set_offer(B, 2, 4, bag_b)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	var result := rules.complete(A, bag_a, bag_b, db)
	assert_eq(result["result"], TradeRules.DONE)
	assert_false(rules.is_trading(A))
	assert_false(rules.is_trading(B))
	assert_eq(rules.completed, 1)
	assert_eq(rules.items_moved, 3)
	assert_eq(bag_a.count_of("ore"), 3, "kept 3 of 8")
	assert_eq(bag_a.count_of("log"), 4)
	assert_eq(bag_a.count_of("cap"), 0)
	assert_eq(bag_b.count_of("ore"), 11, "6 + 5, over two stacks")
	assert_eq(bag_b.count_of("log"), 0)
	var got: Item
	for item in bag_b.items:
		if item.item_id == "cap":
			got = item
	assert_true(got != null)
	assert_eq(got.gear_score, 125, "the same rolled piece")
	assert_eq(got.affixes["max_health"], 30.0)
	assert_true(got.crafted)
	assert_eq(bag_b.get_item(got.uid), got, "a uid of its new bag")
	assert_eq(result["to_a"].size(), 1)
	assert_eq(result["to_b"].size(), 2)


func test_one_sided_gift() -> void:
	bag_a.add(_cap(110))
	_open()
	rules.set_offer(A, 1, 1, bag_a)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	assert_eq(rules.complete(B, bag_a, bag_b, db)["result"], TradeRules.DONE)
	assert_eq(bag_a.items.size(), 0)
	assert_eq(bag_b.items.size(), 1)


func test_room_counts_what_is_given() -> void:
	# B's bag is full, but giving its only stack away frees the slot it needs.
	for i in 4:
		bag_b.add(_cap(100 + i))
	bag_a.add(_cap(140))
	_open()
	rules.set_offer(A, 1, 1, bag_a)
	rules.set_offer(B, 2, 1, bag_b)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	assert_eq(rules.complete(A, bag_a, bag_b, db)["result"], TradeRules.DONE)
	assert_eq(bag_b.items.size(), 4)
	assert_eq(bag_a.items[0].gear_score, 101)


func test_no_room_changes_nothing() -> void:
	for i in 4:
		bag_b.add(_cap(100 + i))
	bag_a.add(_cap(140))
	bag_a.add(Item.resource("ore", 3))
	_open()
	rules.set_offer(A, 1, 1, bag_a)
	rules.set_offer(A, 2, 3, bag_a)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	var before_a := bag_a.to_dict()
	var before_b := bag_b.to_dict()
	var result := rules.complete(A, bag_a, bag_b, db)
	assert_eq(result["result"], TradeRules.NO_ROOM)
	assert_eq(result["who"], B, "B's bag is the full one")
	assert_eq(bag_a.to_dict(), before_a, "A's bag untouched")
	assert_eq(bag_b.to_dict(), before_b, "B's bag untouched")
	assert_true(rules.is_trading(A), "the trade stays open")
	rules.unconfirm(A)
	assert_false(rules.ready_to_swap(A))
	assert_eq(rules.completed, 0)


func test_stack_room_tops_up_partial_stacks() -> void:
	# B is full but its ore stack has room for 4 more.
	bag_b.add(Item.resource("ore", 6))
	for i in 3:
		bag_b.add(_cap(100 + i))
	bag_a.add(Item.resource("ore", 9))
	_open()
	rules.set_offer(A, 1, 4, bag_a)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	assert_eq(rules.complete(A, bag_a, bag_b, db)["result"], TradeRules.DONE)
	assert_eq(bag_b.count_of("ore"), 10)
	assert_eq(bag_b.items.size(), 4)
	rules.request(A, B, 0)
	rules.accept(B)
	rules.set_offer(A, 1, 1, bag_a)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	assert_eq(rules.complete(A, bag_a, bag_b, db)["result"], TradeRules.NO_ROOM, "the stack is full now")


func test_missing_item_at_swap() -> void:
	bag_a.add(Item.resource("ore", 5))
	bag_b.add(_cap(120))
	_open()
	rules.set_offer(A, 1, 5, bag_a)
	rules.set_offer(B, 1, 1, bag_b)
	rules.confirm(A, _revision())
	rules.confirm(B, _revision())
	bag_a.remove_count("ore", 2)  # crafted with meanwhile
	var before_b := bag_b.to_dict()
	var result := rules.complete(A, bag_a, bag_b, db)
	assert_eq(result["result"], TradeRules.MISSING)
	assert_eq(result["who"], A)
	assert_eq(bag_a.count_of("ore"), 3)
	assert_eq(bag_b.to_dict(), before_b)
	assert_true(rules.prune_offers(A, bag_a), "the offer shrinks to what's left")
	assert_eq(rules.trade_of(A).offers[A][1], 3)
	assert_false(rules.ready_to_swap(A), "and confirmations are cleared")
	assert_false(rules.prune_offers(A, bag_a), "nothing more to prune")
	bag_a.remove(1)
	assert_true(rules.prune_offers(A, bag_a))
	assert_true(rules.trade_of(A).offers[A].is_empty())


func test_cancel_and_disconnect() -> void:
	_open()
	assert_eq(rules.cancel(C), 0)
	assert_eq(rules.cancel(B), A)
	assert_false(rules.is_trading(A))
	assert_eq(rules.cancelled, 1)
	assert_eq(rules.complete(A, bag_a, bag_b, db)["result"], TradeRules.NOT_TRADING)
	_open()
	assert_eq(rules.request(C, B, 0), TradeRules.TARGET_BUSY)
	assert_eq(rules.remove_peer(A), B)
	assert_false(rules.is_trading(B))
	assert_eq(rules.request(C, A, 0), TradeRules.DONE)
	assert_eq(rules.remove_peer(A), 0, "no trade")
	assert_eq(rules.outgoing(C), 0, "requests to a departed player go too")


func test_dirty_views() -> void:
	rules.take_dirty()
	assert_eq(rules.request(A, B, 0), TradeRules.DONE)
	var dirty := rules.take_dirty()
	dirty.sort()
	assert_eq(dirty, [A, B] as Array[int])
	assert_eq(rules.take_dirty().size(), 0)
