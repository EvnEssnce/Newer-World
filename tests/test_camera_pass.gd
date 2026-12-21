extends TestCase
## The camera passes tree trunks and nothing else (CameraPass): trunks sit in
## bodies of their own, in the group, still on layer 1 for everyone else.


func test_only_trunks_are_passed() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var decor := map.get_node("Decor") as MapDecor
	decor.rebuild()
	var trunks := decor.get_node("Trunks") as StaticBody3D
	assert_true(trunks.is_in_group(CameraPass.GROUP))
	assert_eq(trunks.collision_layer, 1, "players, enemies and throws still stop at them")
	assert_eq(trunks.get_child_count(), decor.trees.size(), "every trunk")
	assert_false(decor.is_in_group(CameraPass.GROUP), "rocks still stop the camera")
	var rocks := 0
	for child in decor.get_children():
		if child is CollisionShape3D:
			rocks += 1
	assert_eq(rocks, decor.rocks.size(), "every rock, and no trunk, in the decor's own body")
	map.free()


func test_body_is_solid_and_grouped() -> void:
	var body := CameraPass.body("Trunks")
	assert_eq(body.collision_layer, 1)
	assert_true(body.is_in_group(CameraPass.GROUP))
	body.free()
