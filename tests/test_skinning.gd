extends TestCase
## Skinning: the pure rules (who may skin a body, refusals, interruptions,
## which body F means, F's order) on hand-built params, then the real data
## (the Emberhart's [skinning], the Skinning and Tanning tradeskills, a save
## from before Skinning).

var params: GatherNodeParams


func before_each() -> void:
	params = GatherNodeParams.new()
	params.id = "stag"
	params.name = "Stag"
	params.action = "Skin"
	params.resource = "hide"
	params.tradeskill = "skinning"
	params.yield_min = 1
	params.yield_max = 1
	params.charges = 1
	params.gather_ticks = 120
	params.reach = 2.5
	params.level = 1
	params.animation = "pick"


func _body() -> Skinning.Body:
	return Skinning.body_for(-3, "stag", Vector3(10, 0, 0), [5, 7], params)


func _error(body: Skinning.Body, peer: int, feet: Vector3, defeated := false, busy := false,
		level := 1, room := 10) -> String:
	return Skinning.start_error(body, params, peer, feet, 0.5, defeated, busy, level, "Skinning", room)


func test_a_body_is_for_everyone_with_kill_credit() -> void:
	var body := _body()
	assert_true(body != null)
	assert_eq(body.enemy_id, -3)
	assert_true(body.can_skin(5) and body.can_skin(7))
	assert_false(body.can_skin(9), "no credit, no skinning")
	assert_true(Skinning.body_for(-3, "stag", Vector3.ZERO, [], params) == null, "nobody to skin it")
	assert_true(Skinning.body_for(-3, "stag", Vector3.ZERO, [0, -2], params) == null, "only players count")
	assert_true(Skinning.body_for(-3, "husk", Vector3.ZERO, [5], null) == null, "a kind without [skinning]")


func test_each_player_skins_once() -> void:
	var body := _body()
	assert_eq(_error(body, 5, Vector3(11, 0, 0)), "")
	assert_true(body.take(5))
	assert_false(body.take(5))
	assert_true(_error(body, 5, Vector3(11, 0, 0)).contains("once"), "already skinned")
	assert_eq(_error(body, 7, Vector3(11, 0, 0)), "", "the other contributor still can")


func test_refusals() -> void:
	var body := _body()
	assert_eq(_error(null, 5, Vector3.ZERO), "There's nothing to skin there.")
	assert_eq(_error(body, 5, Vector3(11, 0, 0), true), "You can't skin while defeated.")
	assert_eq(_error(body, 5, Vector3(11, 0, 0), false, true), "Finish what you're doing first.")
	assert_eq(_error(body, 5, Vector3(13.2, 0, 0)), "Too far from the Stag.")
	assert_eq(_error(body, 5, Vector3(12.9, 0, 0)), "", "reach + tolerance")
	params.level = 5
	assert_eq(_error(body, 5, Vector3(11, 0, 0), false, false, 4), "Needs Skinning 5.")
	params.level = 1
	assert_eq(_error(body, 5, Vector3(11, 0, 0), false, false, 1, 0), "Your inventory is full.")


func test_interruptions() -> void:
	var body := _body()
	var at := Vector3(11, 0, 0)
	assert_eq(Skinning.interruption(body, params, at, 0.5, false, true, false), "")
	assert_eq(Skinning.interruption(body, params, at, 0.5, true, true, false), "Skinning interrupted.")
	assert_eq(Skinning.interruption(body, params, at, 0.5, false, false, false), "Skinning interrupted.")
	assert_eq(Skinning.interruption(body, params, at, 0.5, false, true, true),
			"Skinning interrupted: you were hit.")
	assert_eq(Skinning.interruption(null, params, at, 0.5, false, true, false), "The Stag is gone.")
	assert_eq(Skinning.interruption(body, params, Vector3(14, 0, 0), 0.5, false, true, false),
			"You moved away from the Stag.")


func test_f_picks_the_body_nearest_the_crosshair_in_reach() -> void:
	var bodies: Array[Skinning.Body] = [Skinning.Body.new(-1, "stag", Vector3(1, 0, -2)),
			Skinning.Body.new(-2, "stag", Vector3(-1, 0, -2)), Skinning.Body.new(-4, "stag", Vector3(0, 0, -9))]
	var reach := {"stag": 2.5}
	var eye := Vector3(0, 1.6, 0)
	assert_eq(Skinning.pick(bodies, reach, Vector3.ZERO, eye, Vector3(0.45, -0.6, -1).normalized()), -1)
	assert_eq(Skinning.pick(bodies, reach, Vector3.ZERO, eye, Vector3(-0.45, -0.6, -1).normalized()), -2)
	assert_eq(Skinning.pick(bodies, reach, Vector3(0, 0, -9), eye, Vector3(0, 0, -1)), -4,
			"only bodies in reach of the feet")
	assert_eq(Skinning.pick(bodies, {}, Vector3.ZERO, eye, Vector3(0, 0, -1)), 0, "unknown kind: no reach")


func test_f_skins_after_nodes_and_before_stations() -> void:
	assert_eq(GatherNode.interact_choice(false, -1, 2, false, false, true), GatherNode.Interact.SKIN)
	assert_eq(GatherNode.interact_choice(false, 4, 2, false, false, true), GatherNode.Interact.GATHER)
	assert_eq(GatherNode.interact_choice(true, -1, 2, false, false, true), GatherNode.Interact.PICKUP)
	assert_eq(GatherNode.interact_choice(false, -1, 2, true, false, true), GatherNode.Interact.TALK)
	assert_eq(GatherNode.interact_choice(false, -1, 2, false, true, true), GatherNode.Interact.USE)
	assert_eq(GatherNode.interact_choice(false, -1, 2, false, false, false), GatherNode.Interact.CRAFT)


# --- The real data ---

func test_the_emberhart_can_be_skinned() -> void:
	var hart := Skinning.params_for("hart")
	assert_true(hart != null, "enemy_hart.cfg has [skinning]")
	if hart == null:
		return
	assert_eq(hart.resource, "emberhart_hide")
	assert_eq(hart.tradeskill, "skinning")
	assert_eq(hart.action, "Skin")
	assert_eq(hart.name, "Emberhart")
	assert_true(hart.gather_anim() > 0, "a gathering clip")
	assert_eq(hart.validate(ItemDatabase.from_tuning(), TradeskillDefs.from_tuning()), PackedStringArray())
	assert_true(Skinning.params_for("husk") == null, "Husks can't be skinned")
	assert_true(Skinning.skinnable_kinds().has("hart"))


func test_skinning_and_tanning_are_tradeskills() -> void:
	var skills := TradeskillDefs.from_tuning()
	assert_true(skills.is_gathering("skinning"))
	assert_true(skills.gather_xp("skinning", "hart", 1) > 0, "skinning gives XP")
	assert_true(skills.has_skill("tanning") and not skills.is_gathering("tanning"))
	var cure := RecipeDefs.from_tuning().get_recipe("cured_leather")
	assert_true(cure != null and cure.tradeskill == "tanning" and cure.inputs.has("emberhart_hide"))


func test_a_save_from_before_skinning_loads_at_level_1() -> void:
	var skills := TradeskillDefs.from_tuning()
	var old := Tradeskills.from_dict({"mining": [7, 30], "smelting": [3, 0]}, skills)
	assert_eq(old.level("mining"), 7)
	assert_eq(old.level("skinning"), Tradeskills.START_LEVEL)
	assert_eq(old.level("tanning"), Tradeskills.START_LEVEL)
	assert_eq(Tradeskills.from_dict(old.to_dict(), skills).level("mining"), 7, "and saves again")


func test_the_emberhart_flees_and_its_herd_is_placed() -> void:
	var hart := EnemyParams.from_tuning("enemy_hart")
	assert_eq(hart.validate(ItemDatabase.from_tuning()), PackedStringArray())
	assert_true(hart.flee_range > 0.0 and hart.flee_radius < hart.leash_range)
	assert_true(hart.flee_speed > PlayerParams.current().move_speed, "outruns a player: it has to be cornered")
	var map := GameMap.instantiate_map("ashvale")
	var herd := 0
	for marker in map.markers("EnemySpawns"):
		if str(marker.get_meta("kind", "")) == "hart":
			herd += 1
			assert_eq(str(marker.get_meta("camp", "")), "emberhart_meadow", marker.name)
			assert_true(marker.position.x < -40.0 and marker.position.z > 120.0, "%s in the south-west meadows" % marker.name)
	assert_true(herd >= 3 and herd <= 4, "a herd of 3-4 (%d)" % herd)
	map.free()
