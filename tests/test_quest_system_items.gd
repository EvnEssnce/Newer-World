extends TestCase
## QuestSystem's server wiring for quest items, outside a scene: a kill rolls
## a quest drop into the bag and counts it, a finished step gives its items,
## a talk hands over a delivery, a turn-in without the consume items is
## refused, abandoning takes the quest items back. Uses the real items.cfg
## quest items (ember_thorn, brazier_brand) and one hand-built quest.

const PEER := 7

var system: QuestSystem
var loot: LootSystem
var bag: Inventory
var nodes: Array[Node] = []


func before_each() -> void:
	var defs := QuestDefs.new()
	var quest := defs.add_quest("test_kindling", "Test Kindling")
	quest.turn_in = "maera"
	for objectives: Array in [
			[{"kind": "interact", "target": "brazier"}],
			[{"kind": "deliver", "target": "tovin", "item": "brazier_brand"}],
			[{"kind": "quest_drop", "target": "thorn", "item": "ember_thorn", "count": 2}]]:
		var step := QuestDefs.Step.new()
		for data: Dictionary in objectives:
			step.objectives.append(QuestDefs.objective_from_dict(data))
		quest.steps.append(step)
	quest.steps[0].give.append(QuestDefs.item_count_from_dict({"item": "brazier_brand"}))
	quest.consume.append(QuestDefs.item_count_from_dict({"item": "ember_thorn", "count": 2}))
	defs.finish(quest)
	loot = LootSystem.new()
	loot.players = Node3D.new()
	bag = Inventory.new(1)
	bag.add_stack("rustvein_ore", 100, 100)  # a full bag: quest items still fit
	loot._inventories[PEER] = bag
	system = QuestSystem.new()
	system.defs = defs
	system.loot = loot
	system._rules[PEER] = QuestRules.new(defs)
	nodes = [loot.players, loot, system]
	assert_eq(system.accept(PEER, "test_kindling", "maera"), "")


func _free() -> void:
	for node in nodes:
		node.free()


func test_the_items_move_through_a_quest() -> void:
	var rules := system.quests_of(PEER)
	assert_true(system.on_interacted(PEER, "brazier"))
	assert_eq(bag.count_of("brazier_brand"), 1, "the step gave the brand past the full bag")
	assert_false(system.keeps_item(PEER, "rustvein_ore"))
	assert_true(system.keeps_item(PEER, "brazier_brand"))
	assert_true(system.on_talked(PEER, "tovin"))
	assert_eq(bag.count_of("brazier_brand"), 0, "handed over")
	var enemy := Enemy.new()
	nodes.append(enemy)
	enemy.kind = "thorn"
	enemy.damaged_by[PEER] = {}
	system.on_enemy_killed(enemy)
	system.on_enemy_killed(enemy)
	assert_eq(bag.count_of("ember_thorn"), 2, "chance 1: one a kill")
	assert_true(rules.is_at_turn_in("test_kindling", "maera"), "two held: the drop step is done")
	bag.remove_count("ember_thorn", 1)
	assert_true(system.hand_in(PEER, "test_kindling", "maera").contains("needs 2"),
			"consume items missing: refused")
	bag.add_stack("ember_thorn", 1, 10, true)
	assert_eq(system.hand_in(PEER, "test_kindling", "maera"), "")
	assert_true(rules.is_completed("test_kindling"))
	assert_eq(bag.count_of("ember_thorn"), 0, "consumed")
	_free()


func test_abandoning_takes_the_quest_items() -> void:
	system.on_interacted(PEER, "brazier")
	assert_eq(bag.count_of("brazier_brand"), 1)
	assert_true(system.abandon(PEER, "test_kindling"))
	assert_eq(bag.count_of("brazier_brand"), 0)
	assert_eq(bag.count_of("rustvein_ore"), 100, "other items stay")
	_free()


func test_an_offer_and_a_delivery_are_separate_conversations() -> void:
	var defs := system.defs
	var offer := defs.add_quest("test_offer", "Test Offer")
	offer.auto = false
	offer.giver = "tovin"
	offer.offer_text = "Dig."
	var step := QuestDefs.Step.new()
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "gather", "target": "ore"}))
	offer.steps.append(step)
	defs.get_quest("test_kindling").steps[1].objectives[0].says = "Maera's flame."
	system.on_interacted(PEER, "brazier")
	var ids := func() -> Array:
		return system.npc_options(PEER, "tovin").map(func(o: Dictionary) -> String: return o["id"])

	assert_false(system.on_talked(PEER, "tovin"), "two topics: nothing moves by itself")
	assert_eq(bag.count_of("brazier_brand"), 1, "the brand isn't handed over yet")
	assert_eq(ids.call(), ["continue:test_kindling", "offer:test_offer"])
	assert_eq(system.npc_title(PEER, "tovin"), "")
	assert_eq(system.npc_lines(PEER, "tovin"), NpcDefs.current().get_npc("tovin").lines, "the usual lines")
	assert_eq(system.npc_page(PEER, "tovin"), {})

	system._on_npc_option(PEER, "tovin", "offer:test_offer")
	assert_eq(system.npc_title(PEER, "tovin"), "Test Offer")
	assert_eq(system.npc_lines(PEER, "tovin"), PackedStringArray(["Dig."]))
	assert_eq(system.npc_page(PEER, "tovin"), {"quest": "test_offer", "stage": NpcDefs.STAGE_OFFER})
	assert_eq(ids.call(), ["accept:test_offer", "later", "topics"], "take it or not, or the way back")
	assert_false(system.quests_of(PEER).is_active("test_offer"), "told, not taken")
	system._on_npc_option(PEER, "tovin", "accept:test_offer")
	assert_true(system.quests_of(PEER).is_active("test_offer"))
	assert_false(system.npc_page(PEER, "tovin").has("ends"), "there's still the brand to hand over")
	assert_eq(bag.count_of("brazier_brand"), 1)

	system._on_npc_option(PEER, "tovin", "topics")
	assert_eq(ids.call(), ["continue:test_kindling"])
	assert_eq(system.npc_title(PEER, "tovin"), "")
	system._on_npc_option(PEER, "tovin", "continue:test_kindling")
	assert_eq(bag.count_of("brazier_brand"), 0, "handed over in its own conversation")
	assert_eq(system.npc_lines(PEER, "tovin"), PackedStringArray(["Maera's flame."]))
	assert_eq(ids.call(), [])

	system._on_npc_option(PEER, "maera", "complete:test_kindling")
	assert_eq(system.npc_title(PEER, "maera"), "", "a refused hand-in shows the list, not its thanks")
	_free()


func test_a_lone_offer_is_told_at_once_and_ends_with_the_answer() -> void:
	var offer := system.defs.add_quest("test_offer", "Test Offer")
	offer.auto = false
	offer.giver = "corra"
	offer.offer_text = "Count them."
	var step := QuestDefs.Step.new()
	step.objectives.append(QuestDefs.objective_from_dict({"kind": "gather", "target": "ore"}))
	offer.steps.append(step)

	assert_false(system.on_talked(PEER, "corra"), "nothing moves")
	assert_eq(system.npc_lines(PEER, "corra"), PackedStringArray(["Count them."]), "straight to it")
	assert_false(system.quests_of(PEER).is_active("test_offer"))
	system._on_npc_option(PEER, "corra", "later")
	assert_true(bool(system.npc_page(PEER, "corra").get("ends", false)), "not now: over")
	assert_false(system.npc_page(PEER, "corra").has("ends"), "once")
	assert_false(system.quests_of(PEER).is_active("test_offer"))

	system.on_talked(PEER, "corra")
	system._on_npc_option(PEER, "corra", "accept:test_offer")
	assert_true(system.quests_of(PEER).is_active("test_offer"))
	assert_true(bool(system.npc_page(PEER, "corra").get("ends", false)), "taken, nothing else to say: over")
	_free()
