extends TestCase
## The Fighter's capstones: a well timed guard (PerfectGuard), the light combo's
## crit (Third Strike), Last Stand's lifesteal, and (last test) that no weapon's
## tree in data/ sells a node that does nothing.


func _guard() -> PerfectGuard:
	var g := PerfectGuard.new()
	g.window_ticks = 10
	g.rest_ticks = 20
	return g


func _step(g: PerfectGuard, held: bool, times: int) -> void:
	for i in times:
		g.step(held)


func test_a_block_just_after_the_press_is_perfect() -> void:
	var g := _guard()
	_step(g, false, 20)
	assert_false(g.is_perfect(), "no guard up")
	g.step(true)
	assert_true(g.is_perfect())
	_step(g, true, 9)
	assert_true(g.is_perfect(), "the window's last tick")
	g.step(true)
	assert_false(g.is_perfect(), "held too long")


func test_tapping_block_over_and_over_is_not_perfect() -> void:
	var g := _guard()
	_step(g, false, 20)
	_step(g, true, 3)
	_step(g, false, 19)
	g.step(true)
	assert_false(g.is_perfect(), "up for one tick too few")
	_step(g, false, 20)
	g.step(true)
	assert_true(g.is_perfect(), "rested")


func test_only_the_combos_third_light_crits() -> void:
	var tree := MasteryTree.new()
	tree.branches = PackedStringArray(["a"])
	tree.branch_names = PackedStringArray(["A"])
	tree.tier_requirements = PackedInt32Array([0])
	tree.points = 10
	var n := tree.add_node("third", "a", 1, MasteryTree.KIND_PASSIVE, 2)
	n.effect = "crit_combo"
	n.applies_to = "light"
	n.count = 3
	var nodes := PackedStringArray(["third"])
	assert_almost(tree.crit_multiplier(nodes, "light", "", false, 1.5, false, 1), 1.0, 0.001)
	assert_almost(tree.crit_multiplier(nodes, "light", "", false, 1.5, false, 2), 1.0, 0.001)
	assert_almost(tree.crit_multiplier(nodes, "light", "", false, 1.5, false, 3), 1.5, 0.001)
	assert_almost(tree.crit_multiplier(nodes, "heavy", "", true, 1.5, true, 0), 1.0, 0.001,
			"not a light")
	assert_almost(tree.crit_multiplier(PackedStringArray(), "light", "", false, 1.5, false, 3),
			1.0, 0.001, "not learned")


func test_lifesteal_status() -> void:
	var defs := StatusDefs.new()
	var d := StatusDef.new()
	d.id = "stand"
	d.category = StatusDef.CATEGORY_BUFF
	d.affects = StatusDef.AFFECTS_DAMAGE
	d.duration_ticks = 60
	d.lifesteal = 0.25
	var index := defs.add(d)
	var s := StatusEffects.new()
	assert_almost(s.lifesteal(defs), 0.0, 0.001)
	s.apply(defs, index)
	assert_almost(s.lifesteal(defs), 0.25, 0.001)


## Every weapon node a player can buy does something, and what it names exists.
func test_every_weapon_node_in_the_data_works() -> void:
	var statuses := StatusDefs.current()
	for class_id in ClassDef.all_ids():
		for weapon_id in ClassDef.for_id(class_id).weapons:
			var tree := MasteryTree.for_weapon(weapon_id)
			for id in tree.node_order:
				var n := tree.get_node(id)
				var where := "%s %s" % [weapon_id, id]
				if n.kind != MasteryTree.KIND_ACTIVE:
					assert_true(n.effect != "none", where + " has an effect")
				if n.effect == "last_stand":
					assert_true(statuses.index_of(n.status) >= 0, where + "'s status")
				if n.effect == "spread_status":
					assert_true(statuses.index_of(n.applies_to) >= 0, where + "'s status")
