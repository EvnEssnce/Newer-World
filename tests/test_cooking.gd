extends TestCase
## Meals (Meals, items.cfg eat_status) and the campfires that cook them.

var params: PlayerParams
var state: PlayerState


func before_each() -> void:
	params = PlayerParams.new()
	params.statuses = StatusDefs.new()
	for id in ["stew", "roast"]:
		var def := StatusDef.new()
		def.id = id
		def.category = StatusDef.CATEGORY_BUFF
		def.affects = StatusDef.AFFECTS_DAMAGE
		def.duration_ticks = 54000
		def.meal = true
		params.statuses.add(def)
	params.statuses.defs[0].damage_taken = -0.05
	params.statuses.defs[0].health_regen = 1.0
	params.statuses.defs[1].damage_dealt = 0.08
	var other := StatusDef.new()
	other.id = "blessing"
	other.display_name = "Blessed"
	other.category = StatusDef.CATEGORY_BUFF
	other.affects = StatusDef.AFFECTS_DAMAGE
	other.duration_ticks = 600
	params.statuses.add(other)
	state = PlayerState.new()


func _food(status: String) -> ItemDatabase.ItemDef:
	var item := ItemDatabase.ItemDef.new()
	item.id = status
	item.slot = ItemDatabase.RESOURCE_SLOT
	item.eat_status = status
	return item


func test_a_new_meal_replaces_the_last_and_nothing_else() -> void:
	state.apply_status(params, 2)
	assert_true(Meals.eat(_food("stew"), state, params))
	assert_true(state.statuses.has(0))
	assert_true(Meals.eat(_food("roast"), state, params))
	assert_false(state.statuses.has(0), "one meal at a time")
	assert_true(state.statuses.has(1) and state.statuses.has(2), "other buffs stay")
	assert_almost(state.statuses.damage_dealt_multiplier(params.statuses), 1.08)
	assert_eq(state.statuses.summary(params.statuses), "Blessed", "meals aren't listed over heads")


func test_eating_the_same_meal_again_refills_its_time() -> void:
	Meals.eat(_food("stew"), state, params)
	state.statuses.entries[0].ticks_left = 100
	Meals.eat(_food("stew"), state, params)
	assert_eq(state.statuses.ticks_left(0), 54000)
	assert_eq(state.statuses.stacks(0), 1)


func test_when_you_cant_eat() -> void:
	var food := _food("stew")
	assert_eq(Meals.eat_error(food, false, false, 0), "")
	assert_false(Meals.eat_error(food, true, false, 0).is_empty(), "defeated")
	assert_false(Meals.eat_error(food, false, true, 0).is_empty(), "busy")
	assert_false(Meals.eat_error(food, false, false, 30).is_empty(), "in combat")
	assert_false(Meals.eat_error(_food(""), false, false, 0).is_empty(), "an ore")
	assert_false(Meals.eat_error(null, false, false, 0).is_empty(), "nothing")
	assert_false(Meals.eat(_food("nonsense"), state, params), "an unknown status")


func test_the_words() -> void:
	assert_eq(Meals.effect_text(params.statuses.defs[0], 60.0),
			"-5% damage taken, +100% health regeneration out of combat, for 15 min")
	assert_eq(Meals.effect_text(params.statuses.defs[1], 60.0), "+8% damage, for 15 min")
	assert_eq(Meals.time_text(4.21), "4.2s")
	assert_eq(Meals.time_text(61.0), "2 min")


func test_the_real_meals() -> void:
	var db := ItemDatabase.from_tuning()
	var recipes := RecipeDefs.from_tuning()
	assert_eq(StatusDefs.current().validate(), "")
	assert_eq(StatusDefs.current().defs.filter(func(d: StatusDef) -> bool: return d.meal).size(), 6)
	assert_true(recipes.recipes_for("campfire").size() >= 6)
	for recipe in recipes.recipes_for("campfire"):
		assert_eq(recipe.tradeskill, "cooking", recipe.id)
		assert_false(db.items[recipe.output].eat_status.is_empty(), recipe.id + " can be eaten")
		assert_false(Meals.item_text(db.items[recipe.output]).is_empty(), recipe.id)
		for input in recipe.inputs:
			assert_true(FishingRules.current().has_fish(input), "%s: %s is caught" % [recipe.id, input])


func test_every_region_has_campfires() -> void:
	var map: Node = (load("res://game/maps/ashvale.tscn") as PackedScene).instantiate()
	var regions := RegionRules.for_map("ashvale")
	var found := {}
	for marker: Node3D in map.get_node("Stations").get_children():
		if marker.get_meta("kind") == "campfire":
			var region := regions.region_at(marker.position)
			found[region.id] = int(found.get(region.id, 0)) + 1
	for id in ["ashvale", "coldmarch", "sunfall_vale"]:
		assert_true(int(found.get(id, 0)) >= 2, "%s: %d campfires" % [id, found.get(id, 0)])
	map.free()


func test_quests_send_you_to_the_right_kind_of_station() -> void:
	var places := QuestTargets.Places.new()
	places.stations = PackedVector2Array([Vector2(1, 0), Vector2(9, 0)])
	places.station_kinds = PackedStringArray(["campfire", "forge"])
	assert_eq(QuestTargets.stations_for(places, "pine_plank"), PackedVector2Array([Vector2(9, 0)]))
	assert_eq(QuestTargets.stations_for(places, "grilled_silverfin"), PackedVector2Array([Vector2(1, 0)]))
	assert_eq(QuestTargets.stations_for(places, ""), PackedVector2Array([Vector2(9, 0)]))
