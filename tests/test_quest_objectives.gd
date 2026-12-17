extends TestCase
## The Act 1 objective kinds and quest items (QuestDefs, QuestRules): ember
## (at_least, settle_to out of combat), rebirth, quest_drop (rolled per kill,
## progress = held, only on the current step), deliver (handed over on a talk
## while held), step gives, consume at completion; quest items: never traded,
## salvaged or left out of a full bag, kept while a quest names them, taken on
## abandoning; the save round trip. Quests and items are built by hand.

var defs: QuestDefs
var rules: QuestRules
var db: ItemDatabase
var bag: Inventory


func _o(data: Dictionary) -> QuestDefs.Objective:
	return QuestDefs.objective_from_dict(data)


func _quest(id: String, steps: Array) -> QuestDefs.Quest:
	var quest := defs.add_quest(id, id.capitalize())
	for objectives: Array in steps:
		var step := QuestDefs.Step.new()
		for objective: QuestDefs.Objective in objectives:
			step.objectives.append(objective)
		quest.steps.append(step)
	return quest


func _item(id: String, quest: bool, max_stack: int = 10) -> void:
	var def := ItemDatabase.ItemDef.new()
	def.id = id
	def.name = id.capitalize()
	def.slot = "resource"
	def.max_stack = max_stack
	def.icon = "thorn"
	def.quest = quest
	db.items[id] = def


func _held(item_id: String) -> int:
	return bag.count_of(item_id)


func before_each() -> void:
	defs = QuestDefs.new()
	defs.ember_tolerance = 1.0
	db = ItemDatabase.new()
	_item("thorn", true)
	_item("clasp", true, 1)
	_item("ore", false, 100)
	bag = Inventory.new(2)
	rules = QuestRules.new(defs)


# --- Definitions ---

func test_new_kinds_parse_and_validate() -> void:
	var ember := _o({"kind": "ember", "at_least": 75, "count": 4})
	assert_eq(ember.count, 1, "an ember objective counts to 1")
	assert_eq(ember.label(), "Ember at 75")
	assert_eq(_o({"kind": "ember", "settle_to": 50}).label(), "Ember settled to 50 out of combat")
	var drop := _o({"kind": "quest_drop", "target": "thorn", "item": "thorn", "chance": 0.5,
			"count": 3})
	assert_eq([drop.item, drop.chance, drop.count], ["thorn", 0.5, 3])
	_quest("ok", [[ember], [_o({"kind": "rebirth"})], [drop],
			[_o({"kind": "deliver", "target": "oren", "item": "thorn", "count": 3})]])
	assert_eq(defs.validate(), PackedStringArray())
	_quest("bad", [[_o({"kind": "ember"})], [_o({"kind": "ember", "at_least": 1, "settle_to": 2})],
			[_o({"kind": "quest_drop", "target": "husk"})],
			[_o({"kind": "quest_drop", "target": "husk", "item": "x", "chance": 0.0})],
			[_o({"kind": "deliver", "target": "oren"})]])
	assert_eq(defs.validate().size(), 5, str(defs.validate()))


func test_references_need_stackable_items_and_npcs() -> void:
	var gear := ItemDatabase.ItemDef.new()
	gear.id = "cap"
	gear.slot = "head"
	db.items["cap"] = gear
	var quest := _quest("q", [[_o({"kind": "quest_drop", "target": "husk", "item": "cap"}),
			_o({"kind": "deliver", "target": "ghost", "item": "missing"})]])
	var given := QuestDefs.ItemCount.new()
	given.item_id = "thorn"
	quest.steps[0].give.append(given)
	var problems := defs.validate_references(db, PackedStringArray(["husk"]), PackedStringArray(),
			PackedStringArray())
	assert_eq(problems.size(), 2, str(problems))
	assert_true(problems[0].contains("cap") or problems[1].contains("cap"))
	assert_eq(defs.validate_npcs(PackedStringArray(["oren"])).size(), 1, "deliver names an NPC")
	assert_eq(quest.item_ids(), PackedStringArray(["cap", "missing", "thorn"]))


func test_quest_flag_only_on_resources() -> void:
	var gear := ItemDatabase.ItemDef.new()
	gear.id = "cap"
	gear.name = "Cap"
	gear.slot = "head"
	gear.quest = true
	db.items["cap"] = gear
	var problems := db.validate()
	var found := false
	for problem in problems:
		found = found or problem.contains("only resources can be quest items")
	assert_true(found, str(problems))


# --- Ember and Rebirth ---

func test_ember_at_least() -> void:
	_quest("dummy", [[_o({"kind": "ember", "at_least": 75})], [_o({"kind": "talk", "target": "tovin"})]])
	rules.accept("dummy", 1)
	assert_eq(rules.on_ember(74.9, 100).size(), 0)
	assert_true(rules.wants(QuestDefs.EMBER))
	var moved := rules.on_ember(75.0, 100)
	assert_eq(moved.size(), 1)
	assert_true(moved[0].step_done, "in combat counts for at_least")
	assert_false(rules.wants(QuestDefs.EMBER))


func test_ember_settle_to_needs_out_of_combat_and_the_tolerance() -> void:
	_quest("rest", [[_o({"kind": "ember", "at_least": 80})], [_o({"kind": "ember", "settle_to": 50})]])
	rules.accept("rest", 1)
	assert_eq(rules.on_ember(85.0, 30).size(), 1, "step 1")
	assert_eq(rules.on_ember(50.0, 30).size(), 0, "still in combat")
	assert_eq(rules.on_ember(52.5, 0).size(), 0, "outside the tolerance")
	var moved := rules.on_ember(49.2, 0)
	assert_eq(moved.size(), 1)
	assert_true(moved[0].quest_ready)


func test_rebirth_counts_only_on_its_step() -> void:
	_quest("rise", [[_o({"kind": "talk", "target": "maera"})], [_o({"kind": "rebirth", "count": 2})]])
	rules.accept("rise", 1)
	assert_eq(rules.on_rebirth().size(), 0, "not the current step yet")
	rules.on_talk("maera")
	assert_eq(rules.on_rebirth()[0].line(), "Rise in a Rebirth 1/2")
	assert_true(rules.on_rebirth()[0].quest_ready)


# --- Quest drops ---

func test_quest_drops_open_after_the_rebirth_step_and_count_what_is_held() -> void:
	_quest("fall", [[_o({"kind": "rebirth"})],
			[_o({"kind": "quest_drop", "target": "husk", "camp": "west", "item": "clasp",
					"chance": 0.25})]])
	rules.accept("fall", 1)
	assert_eq(rules.quest_drops("husk", "west"), [], "the drop step isn't current yet")
	rules.on_rebirth()
	assert_eq(rules.quest_drops("husk", "east"), [], "another camp")
	assert_eq(rules.quest_drops("husk", "west"),
			[{"item": "clasp", "chance": 0.25, "quest": "fall"}])
	assert_eq(rules.on_items(_held).size(), 0, "none held yet")
	bag.add_stack("clasp", 1, 1, true)
	var moved := rules.on_items(_held)
	assert_eq(moved.size(), 1)
	assert_true(moved[0].quest_ready)
	assert_eq(rules.quest_drops("husk", "west"), [], "done: nothing more drops")


func test_quest_drop_progress_never_goes_down_and_caps() -> void:
	_quest("thorns", [[_o({"kind": "quest_drop", "target": "thorn", "item": "thorn", "count": 3})],
			[_o({"kind": "deliver", "target": "oren", "item": "thorn", "count": 3})]])
	rules.accept("thorns", 1)
	bag.add_stack("thorn", 2, 10, true)
	assert_eq(rules.on_items(_held)[0].line(), "Thorn taken 2/3")
	bag.remove_count("thorn", 1)
	assert_eq(rules.on_items(_held).size(), 0, "held fell: progress stays")
	bag.add_stack("thorn", 5, 10, true)
	var moved := rules.on_items(_held)
	assert_eq(moved[0].count, 3, "capped at the count")
	assert_true(moved[0].step_done)


# --- Deliveries, gives and consume ---

func test_deliver_needs_the_items_and_hands_them_over() -> void:
	_quest("brand", [[_o({"kind": "deliver", "target": "tovin", "item": "thorn", "count": 2})]])
	_quest("other", [[_o({"kind": "deliver", "target": "tovin", "item": "thorn", "count": 2})]])
	rules.accept("brand", 1)
	rules.accept("other", 1)
	bag.add_stack("thorn", 3, 10, true)
	var take := {}
	assert_eq(rules.on_deliver("maera", _held, take).size(), 0, "another NPC")
	var moved := rules.on_deliver("tovin", _held, take)
	assert_eq(moved.size(), 1, "3 held: only one delivery of 2 fits")
	assert_eq(take, {"thorn": 2})
	assert_true(rules.is_ready("brand"))
	assert_false(rules.is_ready("other"))


func test_consume_is_checked_and_taken_with_the_rewards() -> void:
	var quest := _quest("clasp", [[_o({"kind": "talk", "target": "maera"})]])
	var taken := QuestDefs.ItemCount.new()
	taken.item_id = "clasp"
	quest.consume.append(taken)
	rules.accept("clasp", 1)
	assert_eq(rules.consume_error("clasp", _held, db), "Clasp needs 1 Clasp.")
	bag.add_stack("ore", 100, 100)
	bag.add_stack("clasp", 1, 1, true)
	assert_eq(rules.consume_error("clasp", _held, db), "")
	var reward: Array[Item] = [Item.resource("ore", 50)]
	assert_true(QuestRules.put_in_bag(reward, bag, db, QuestRules.consume_of(quest)),
			"the clasp's slot makes room for the ore")
	assert_eq([bag.count_of("clasp"), bag.count_of("ore")], [0, 150])
	assert_false(QuestRules.put_in_bag([], bag, db, {"clasp": 1}), "not held: nothing changes")


func test_step_gives_parse_into_the_step() -> void:
	var quest := _quest("kneel", [[_o({"kind": "interact", "target": "brazier"})]])
	quest.steps[0].give.append(QuestDefs.item_count_from_dict({"item": "thorn", "count": 2}))
	assert_eq(quest.steps[0].give[0].count, 2)
	assert_eq(QuestDefs.item_count_from_dict({"item": "x"}).count, 1, "count defaults to 1")
	quest.steps[0].give.append(QuestDefs.item_count_from_dict({"item": ""}))
	assert_eq(defs.validate().size(), 1, "a give with no item")


# --- Quest items ---

func test_quest_items_always_fit_but_resources_do_not() -> void:
	bag.add_stack("ore", 200, 100)
	assert_true(bag.is_full())
	assert_eq(bag.add_stack("ore", 5, 100), 5, "a resource is left behind")
	assert_eq(bag.add_stack("thorn", 15, 10, true), 0, "a quest item goes past the slots")
	assert_eq(bag.items.size(), 4)
	assert_eq(bag.count_of("thorn"), 15)
	var reward: Array[Item] = [Item.resource("thorn", 1)]
	assert_true(QuestRules.put_in_bag(reward, bag, db), "quest item rewards fit a full bag")


func test_keeping_and_abandoning_quest_items() -> void:
	_quest("a", [[_o({"kind": "quest_drop", "target": "husk", "item": "thorn", "count": 3})]])
	_quest("b", [[_o({"kind": "deliver", "target": "oren", "item": "thorn", "count": 3}),
			_o({"kind": "deliver", "target": "oren", "item": "ore", "count": 3})]])
	_quest("c", [[_o({"kind": "deliver", "target": "oren", "item": "clasp"})]])
	assert_true(rules.keeps_item("thorn"), "a quest not yet completed names it")
	rules.accept("a", 1)
	rules.accept("b", 1)
	assert_eq(rules.items_left_behind("a", db), PackedStringArray(), "b still names the thorn")
	rules.abandon("b")
	assert_eq(rules.items_left_behind("a", db), PackedStringArray(["thorn"]),
			"only quest items, never the ore")
	rules.completed.append_array(PackedStringArray(["a", "b", "c"]))
	rules.active.clear()
	assert_false(rules.keeps_item("thorn"), "every quest naming it is done: it may go")


func test_trade_and_salvage_refuse_quest_items() -> void:
	bag.add_stack("thorn", 2, 10, true)
	var uid := bag.items[0].uid
	var trade := TradeRules.new()
	trade.max_offer_slots = 3
	trade.request_expiry_ticks = 100
	trade.request(2, 3, 0)
	trade.accept(3)
	assert_eq(trade.set_offer(2, uid, 1, bag, db), TradeRules.QUEST_ITEM)
	assert_eq(SalvageRules.check(uid, bag, db, RecipeDefs.new()), "Quest items can't be salvaged.")


func test_the_save_round_trip_keeps_quest_progress_and_items() -> void:
	_quest("thorns", [[_o({"kind": "ember", "at_least": 80})],
			[_o({"kind": "quest_drop", "target": "thorn", "item": "thorn", "count": 3})]])
	rules.accept("thorns", 1)
	rules.on_ember(90.0, 10)
	bag.add_stack("thorn", 2, 10, true)
	rules.on_items(_held)
	var save := CharacterSave.capture("Kindle", null, bag, null, null, null, rules)
	var back := CharacterSave.new()
	back.inventory = Persistence.decode(Persistence.encode(save.inventory))
	back.quests = Persistence.decode(Persistence.encode(save.quests))
	var loaded := back.make_quests(defs)
	assert_eq(loaded.to_dict(), rules.to_dict())
	assert_eq(loaded.active["thorns"].step, 1)
	assert_eq(loaded.active["thorns"].counts, PackedInt32Array([2]))
	assert_eq(back.make_inventory(2).count_of("thorn"), 2)


func test_interact_with_an_item_needs_it_and_lays_it_in() -> void:
	_quest("cores", [[_o({"kind": "interact", "target": "brazier", "item": "clasp"})]])
	rules.accept("cores", 1)
	var take := {}
	assert_eq(rules.on_interact("brazier", _held, take).size(), 0, "nothing held: no use")
	assert_eq(take, {})
	bag.add_stack("clasp", 1, 1, true)
	assert_eq(rules.on_interact("well", _held, take).size(), 0, "another object")
	assert_eq(rules.on_interact("brazier", _held, take).size(), 1, "held: laid in")
	assert_eq(take, {"clasp": 1})
	assert_true(rules.is_ready("cores"))
	assert_true(defs.get_quest("cores").item_ids().has("clasp"), "the quest keeps it in the bag")


func test_interact_without_an_item_still_counts_without_a_bag() -> void:
	_quest("kneel", [[_o({"kind": "interact", "target": "brazier"})]])
	rules.accept("kneel", 1)
	assert_eq(rules.on_interact("brazier").size(), 1)
	assert_true(rules.is_ready("kneel"))


func test_a_kill_and_its_drop_in_one_step_both_count() -> void:
	_quest("boss", [[_o({"kind": "kill", "target": "cinderhide"}),
			_o({"kind": "quest_drop", "target": "cinderhide", "item": "clasp", "chance": 1.0})]])
	rules.accept("boss", 1)
	var drops := rules.quest_drops("cinderhide")
	assert_eq(drops.size(), 1, "the drop is open with the kill")
	bag.add_stack("clasp", 1, 1, true)
	rules.on_kill("cinderhide")
	rules.on_items(_held)
	assert_true(rules.is_ready("boss"), "kill and drop done together")
