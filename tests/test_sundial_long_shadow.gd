extends TestCase
## Side quest "The Sundial's Long Shadow" (Sunfall Vale, Elder Wyn): the real
## quest walked through QuestRules step by step (the flame's source wanted
## only while it's needed and not held, the defend step), its quest-gated
## Harvest Sheaf recipe (CraftingRules.quest_error / listed), the brazier's
## source in interactables.cfg, and where Ashvale places the two objects.


func _held(items: Dictionary) -> Callable:
	return func(item_id: String) -> int: return int(items.get(item_id, 0))


func test_the_walkthrough() -> void:
	var defs := QuestDefs.from_tuning()
	var quest := defs.get_quest("sundial_long_shadow")
	assert_true(quest != null, "quests.cfg has sundial_long_shadow")
	if quest == null:
		return
	assert_eq(quest.giver, "wyn")
	assert_eq(quest.turn_in, "wyn")
	assert_eq(quest.xp, 2800)
	var sources := QuestInteractable.Settings.from_tuning().sources
	var rules := QuestRules.new(defs)
	for required in quest.requires:
		rules.completed.append(required)
	assert_eq(rules.accept("sundial_long_shadow", 20, "wyn"), "")
	assert_eq(rules.on_reach(255.0, -390.0).size(), 1, "the Harvest Sundial")
	for i in 5:
		assert_eq(rules.on_kill("husk", "sunfall_fields").size(), 1)
	assert_eq(rules.on_kill("husk", "sunfall_fields").size(), 0, "5 is enough there")
	assert_eq(rules.on_kill("husk", "ashvale_east").size(), 0, "not any Husk")
	for i in 3:
		assert_eq(rules.on_kill("husk", "millrace").size(), 1)
	assert_false(rules.wanted_interactables(sources, _held({})).has("lanternford_flame"),
			"no flame before it's needed")
	assert_eq(rules.on_gather("silkreed", "harvesting", 10).size(), 1)
	assert_eq(rules.on_craft("harvest_sheaf", 1).size(), 1)
	var wanted := rules.wanted_interactables(sources, _held({"harvest_sheaf": 1}))
	assert_true(wanted.has("sundial_foot") and wanted.has("lanternford_flame"), str(wanted))
	assert_false(rules.wanted_interactables(sources, _held({"harvest_flame": 1})).has("lanternford_flame"),
			"one flame at a time")
	var take := {}
	var moved := rules.on_interact("sundial_foot", _held({"harvest_sheaf": 1}), take)
	assert_eq(moved.size(), 1, "the sheaf is laid; the flame went out on the way")
	assert_eq(take, {"harvest_sheaf": 1})
	assert_true(rules.wanted_interactables(sources, _held({})).has("lanternford_flame"),
			"light it again")
	take = {}
	assert_true(rules.on_interact("sundial_foot", _held({"harvest_flame": 1}), take)[0].step_done)
	assert_eq(take, {"harvest_flame": 1})
	assert_eq(rules.wanted_interactables(sources, _held({})), PackedStringArray(["sundial_foot"]),
			"the defence starts (or starts again) at the dial's foot")
	assert_true(rules.on_defended("harvest_rite")[0].step_done)
	assert_false(rules.is_ready("sundial_long_shadow"), "back to Wyn")
	rules.turn_in("sundial_long_shadow", "wyn")
	assert_true(rules.complete("sundial_long_shadow") != null)


func test_the_reward_is_a_rare_tier_2_class_weapon_and_harvesting_xp() -> void:
	var quest := QuestDefs.from_tuning().get_quest("sundial_long_shadow")
	assert_eq(quest.items.size(), 1)
	assert_true(quest.items[0].class_weapon, "the reward is a class weapon")
	assert_eq(quest.items[0].tier, 2)
	assert_eq(quest.items[0].rarity, "rare")
	assert_eq(quest.items[0].gear_score, 240)
	assert_eq(int(quest.skill_xp.get("harvesting", 0)), 300)


func test_quest_gated_recipes() -> void:
	var defs := RecipeDefs.new()
	var open := defs.add_recipe("plank", "timbercraft", "forge")
	var gated := defs.add_recipe("sheaf", "spinning", "forge")
	gated.quest = "rite"
	assert_eq(CraftingRules.quest_error(open, false), "")
	assert_eq(CraftingRules.quest_error(gated, true), "")
	assert_eq(CraftingRules.quest_error(gated, false, "The Rite"), "Only while The Rite is under way.")
	var all: Array[RecipeDefs.Recipe] = [open, gated]
	var none := func(_id: String) -> bool: return false
	var rite := func(id: String) -> bool: return id == "rite"
	assert_eq(CraftingRules.listed(all, none), [open] as Array[RecipeDefs.Recipe])
	assert_eq(CraftingRules.listed(all, rite).size(), 2)


func test_the_real_sheaf_recipe() -> void:
	var recipe := RecipeDefs.current().get_recipe("harvest_sheaf")
	assert_true(recipe != null, "recipes.cfg has harvest_sheaf")
	if recipe == null:
		return
	assert_eq(recipe.quest, "sundial_long_shadow")
	assert_true(QuestDefs.current().has_quest(recipe.quest))
	assert_eq(recipe.inputs.get("silkreed_fiber"), 10)
	assert_eq(recipe.station, "forge")
	var db := ItemDatabase.current()
	assert_true(db.items["harvest_sheaf"].quest)
	# A quest item output fits a full bag (quest items always fit).
	var bag := Inventory.new(1)
	bag.add_stack("silkreed_fiber", 10, db.items["silkreed_fiber"].max_stack)
	assert_eq(CraftingRules.check(recipe, 1, bag, 1, db, 50), "")
	# Without its quest, a quest item output is refused by validate().
	recipe.quest = ""
	var problems := RecipeDefs.current().validate(db, TradeskillDefs.current())
	recipe.quest = "sundial_long_shadow"
	assert_true(", ".join(problems).contains("harvest_sheaf"), str(problems))


func test_the_brazier_hands_out_the_flame() -> void:
	var settings := QuestInteractable.Settings.from_tuning()
	assert_eq(settings.sources.get("lanternford_flame"), "harvest_flame")
	assert_eq(settings.validate().size(), 0, str(settings.validate()))
	assert_true(ItemDatabase.current().items.has(settings.sources["lanternford_flame"]))


func _marker(map: GameMap, id: String) -> Marker3D:
	for marker in map.markers("Interactables"):
		if String(marker.get_meta("id", "")) == id:
			return marker
	return null


func _check_beside(map: GameMap, marker: Marker3D, prop_path: String, within: float) -> void:
	var prop := map.get_node(prop_path) as Node3D
	var flat := Vector2(marker.position.x - prop.position.x, marker.position.z - prop.position.z)
	assert_true(flat.length() < within, "%s %.1f m from %s" % [marker.name, flat.length(), prop_path])
	var size: Vector3 = prop.get("size")
	assert_true(absf(flat.x) > size.x / 2.0 + 0.4 or absf(flat.y) > size.z / 2.0 + 0.4,
			"%s outside the collider" % marker.name)
	var s := (map.get_node("Terrain") as Terrain).shape()
	assert_true(s.surface_normal(marker.position.x, marker.position.z).y > 0.9, "level ground")


func test_ashvale_places_the_flame_and_the_dial_foot() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var flame := _marker(map, "lanternford_flame")
	var foot := _marker(map, "sundial_foot")
	assert_true(flame != null and foot != null, "both placed")
	if flame and foot:
		_check_beside(map, flame, "Props/LanternfordBrazier", 2.5)
		_check_beside(map, foot, "Props/HarvestSundial", 6.0)
		var markers := map.markers("Interactables")
		var thaw := markers.find(_marker(map, "frostfang_ring"))
		assert_true(markers.find(flame) > thaw and markers.find(foot) > thaw,
				"appended last: older objects keep their index (wave enemy ids carry it)")
		# The defence circle is the Sundial's stone dial: walkable all round.
		var rite: DefendEvent.Def = QuestDefs.current().defends["harvest_rite"]
		var s := (map.get_node("Terrain") as Terrain).shape()
		for i in 8:
			var angle := TAU * i / 8.0
			var x := foot.position.x + cos(angle) * rite.spawn_distance
			var z := foot.position.z + sin(angle) * rite.spawn_distance
			assert_true(s.surface_normal(x, z).y > 0.77, "the waves' ground is walkable at %d" % i)
	map.free()
