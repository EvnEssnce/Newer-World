extends TestCase
## Astra's environment and Cragmaw (AstraArt): where the models go never moves a
## collider, the near/far switch doesn't flicker, the props pick the right model
## and size, and the Cragmaw's Slam clip follows its [attack] timings.


func test_near_far_has_a_margin() -> void:
	assert_true(DecorLod.is_near(false, 44.9, 45.0, 3.0), "inside: near")
	assert_false(DecorLod.is_near(false, 45.0, 45.0, 3.0), "on the line from far: stays far")
	assert_true(DecorLod.is_near(true, 47.5, 45.0, 3.0), "inside the margin: stays near")
	assert_false(DecorLod.is_near(true, 48.1, 45.0, 3.0), "past the margin: far again")


func test_palisade_stretch_spans_its_wall() -> void:
	var a := Vector3(36.0, 0.0, 0.0)
	var c := Vector3(35.5, 0.0, 3.0)
	var t := Palisade.stretch_transform(a, c)
	assert_true(t.origin.is_equal_approx((a + c) / 2.0), "at the wall's middle")
	assert_true((t * Vector3(-1.5, 0.0, 0.0)).is_equal_approx(a), "model's left end at corner a")
	assert_true((t * Vector3(1.5, 0.0, 0.0)).is_equal_approx(c), "right end at corner c")
	var inward := t.basis.z
	assert_true(inward.dot(-t.origin) > 0.0, "rails (+z) face the town's centre")
	assert_true(t.basis.determinant() > 0.0, "never mirrored")


func test_gate_model_sits_between_its_posts() -> void:
	var p := Palisade.new()
	var ring := p.corners()
	for gate in p.openings():
		var left := ring[gate.x]
		var right := ring[gate.y + 1]
		var t := Palisade.gate_transform(left, right)
		assert_true(t.basis.determinant() > 0.0, "never mirrored")
		assert_almost(t.basis.z.dot(Palisade.gate_frame(left, right).z), 1.0, 0.0001, "leaves open into town")
		var posts := [t * Vector3(-4.0, 0.0, 0.0), t * Vector3(4.0, 0.0, 0.0)]
		var near_left := minf((posts[0] as Vector3).distance_to(left), (posts[1] as Vector3).distance_to(left))
		var near_right := minf((posts[0] as Vector3).distance_to(right), (posts[1] as Vector3).distance_to(right))
		assert_true(near_left < 0.01 and near_right < 0.01, "model posts on the collider posts")
	p.free()


func test_prop_models() -> void:
	assert_eq(MapProp.astra_model("brazier", Vector3(1.2, 1.0, 1.2), ""), ["Brazier", Vector3.ONE])
	assert_eq(MapProp.astra_model("brazier", Vector3(0.6, 2.2, 0.6), ""), [], "a tall lantern stays code-built")
	assert_eq(MapProp.astra_model("stall", Vector3(3.0, 2.6, 1.6), "")[0], "MarketGreen")
	assert_eq(MapProp.astra_model("stall", Vector3(3.0, 2.6, 1.6), "blue"), ["MarketBlue", Vector3.ONE])
	assert_eq(MapProp.astra_model("crate", Vector3.ONE, ""), [])


func test_wilds_keys_cover_every_variant() -> void:
	assert_eq(WildsMeshes.TREE_KEYS.size(), DecorMeshes.TREE_VARIANTS)
	assert_eq(WildsMeshes.TREE_TURNS.size(), DecorMeshes.TREE_VARIANTS)
	assert_eq(WildsMeshes.ROCK_KEYS.size(), DecorMeshes.ROCK_VARIANTS)
	assert_eq(WildsMeshes.ROCK_TURNS.size(), DecorMeshes.ROCK_VARIANTS)
	for v in DecorMeshes.PINE_VARIANTS:
		assert_true(WildsMeshes.TREE_KEYS[v].begins_with("pine"), "pines stay pines")
	assert_eq(WildsMeshes.TREE_KEYS[DecorMeshes.TREE_VARIANTS - 1], "autumn")
	for key in WildsMeshes.TREE_KEYS + WildsMeshes.ROCK_KEYS:
		for suffix in ["", "_far"]:
			assert_true(ResourceLoader.exists(WildsMeshes.DIR + "Models/%s%s.glb" % [key, suffix]), key + suffix)


func test_astra_art_off_without_a_screen() -> void:
	assert_false(AstraArt.wanted("hold"), "headless: code-built")
	assert_false(AstraArt.wanted("wilds"))
	assert_false(AstraArt.wanted("cragmaw"))


func test_cragmaw_slam_follows_the_attack_phases() -> void:
	var look = load("res://game/enemy/looks/crag_look.gd").new()
	var params := EnemyParams.new()
	params.attack = AttackParams.new()
	params.attack.windup_ticks = 72
	params.attack.active_ticks = 9
	params.attack.recovery_ticks = 60
	look.params = params
	assert_eq(look.slam_seconds(-1.0), -1.0, "not swinging: walks or idles")
	assert_almost(look.slam_seconds(0.0), 0.0)
	assert_almost(look.slam_seconds(36.0), 0.6, 0.001, "half the windup")
	assert_almost(look.slam_seconds(72.0), 1.2, 0.001, "fists come down")
	assert_almost(look.slam_seconds(81.0), 1.35, 0.001, "recovery starts at the impact pose")
	assert_almost(look.slam_seconds(111.0), 1.85, 0.001)
	assert_almost(look.slam_seconds(500.0), 2.35, 0.001, "held at the end")
