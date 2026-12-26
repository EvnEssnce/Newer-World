extends TestCase
## NPCs and dialogue: the definitions (NpcDefs, hand-built and the real
## data/npcs.cfg), reach and which NPC F means (Npc.pick), building them from
## markers, the options a dialogue carries, F's order with NPCs, and where
## Ashvale's Act 1 cast stands.

## Ashvale's NPCs (design/quests.md Act 1) and what each stands beside.
const ACT_1 := ["maera", "tovin", "corra", "oren"]
## Meters an NPC keeps from a spawn point or town (players appear in a ring
## World.SPAWN_RADIUS out), a gather node, and a prop's collider.
const SPAWN_GAP := 4.0
const NODE_GAP := 3.0
const PROP_GAP := 0.5

var defs: NpcDefs


func before_each() -> void:
	defs = NpcDefs.new()
	defs.talk_range = 4.0
	defs.range_tolerance = 1.0
	defs.aim_angle = deg_to_rad(45.0)
	var keeper := defs.add("keeper", "Test Keeper", "Keeper of Tests")
	keeper.lines = PackedStringArray(["Hello.", "Goodbye."])
	var smith := defs.add("smith", "Test Smith")
	smith.lines = PackedStringArray(["Hammer."])


# --- Definitions ---

func test_hand_built_definitions_validate() -> void:
	assert_eq(defs.validate().size(), 0, str(defs.validate()))


func test_validate_finds_missing_names_lines_and_bad_rules() -> void:
	defs.add("nobody", " ")
	defs.talk_range = 0.0
	defs.aim_angle = 0.0
	var problems := defs.validate()
	assert_true(problems.size() >= 4, str(problems))
	assert_true(" ".join(problems).contains("npc_nobody has no name"), str(problems))
	assert_true(" ".join(problems).contains("npc_nobody has no lines"), str(problems))


func test_the_real_data_validates_and_has_the_act_1_cast() -> void:
	var real := NpcDefs.from_tuning()
	assert_eq(real.validate().size(), 0, str(real.validate()))
	for id: String in ACT_1:
		assert_true(real.has_npc(id), id)
	assert_eq(real.get_npc("maera").name, "Maera Dawnplume")
	assert_true(real.talk_range > 0.0)


# --- Reach and pick ---

func test_reach_is_horizontal() -> void:
	var npc := Npc.new("keeper", Vector3(0, 0, 0))
	assert_true(npc.in_reach(Vector3(3.9, 5.0, 0), 4.0), "height doesn't count")
	assert_false(npc.in_reach(Vector3(3.0, 0, 3.0), 4.0))


func _npcs() -> Array[Npc]:
	var out: Array[Npc] = []
	out.append(Npc.new("keeper", Vector3(2, 0, -2)))
	out.append(Npc.new("smith", Vector3(-2, 0, -2)))
	return out


func test_pick_takes_the_one_nearest_the_crosshair_in_reach() -> void:
	var origin := Vector3(0, 1.5, 2)
	var right := (Vector3(2, 1.2, -2) - origin).normalized()
	var left := (Vector3(-2, 1.2, -2) - origin).normalized()
	assert_eq(Npc.pick(_npcs(), 4.0, deg_to_rad(45.0), Vector3.ZERO, origin, right), "keeper")
	assert_eq(Npc.pick(_npcs(), 4.0, deg_to_rad(45.0), Vector3.ZERO, origin, left), "smith")


func test_pick_needs_reach_and_the_aim_angle() -> void:
	var origin := Vector3(0, 1.5, 2)
	assert_eq(Npc.pick(_npcs(), 2.0, deg_to_rad(45.0), Vector3.ZERO, origin, Vector3.FORWARD), "",
			"both 2.8 m away")
	assert_eq(Npc.pick(_npcs(), 4.0, deg_to_rad(45.0), Vector3.ZERO, origin, Vector3.BACK), "",
			"looking away")
	assert_eq(Npc.pick([] as Array[Npc], 4.0, PI, Vector3.ZERO, origin, Vector3.FORWARD), "")


func test_markers_with_unknown_or_repeated_ids_are_left_out() -> void:
	var built: Array = Npc.from_entries([
			["A", "keeper", Vector3(1, 0, 2), 0.5],
			["B", "stranger", Vector3.ZERO, 0.0],
			["C", "keeper", Vector3.ZERO, 0.0],
			["D", "smith", Vector3(3, 0, 0), 0.0]], defs)
	var npcs: Array[Npc] = built[0]
	assert_eq(npcs.size(), 2)
	assert_eq(npcs[0].id, "keeper")
	assert_eq(npcs[0].position, Vector3(1, 0, 2))
	assert_almost(npcs[0].yaw, 0.5)
	assert_eq(npcs[1].id, "smith")
	assert_eq((built[1] as PackedStringArray).size(), 2, str(built[1]))


# --- Dialogue and options ---

func test_clean_options_keeps_only_well_formed_ones() -> void:
	var options := NpcDefs.clean_options([
			{"id": "q1", "text": "The Waking Core", "kind": "offer", "reply": ["Kneel."], "extra": 5},
			{"id": "q1", "text": "Again"},
			{"id": "", "text": "No id"},
			{"id": "q2"},
			"not a dictionary",
			{"id": "q3", "text": "Odd kind", "kind": "dance"}])
	assert_eq(options.size(), 2)
	assert_eq(options[0], {"id": "q1", "text": "The Waking Core", "kind": "offer",
			"reply": PackedStringArray(["Kneel."])})
	assert_eq(options[1]["kind"], NpcDefs.KIND_TALK, "an unknown kind is plain talk")
	assert_eq(NpcDefs.clean_options(null), [])


func test_only_offered_options_are_found() -> void:
	var options := NpcDefs.clean_options([{"id": "q1", "text": "Take it"}])
	assert_eq(NpcDefs.find_option(options, "q1")["text"], "Take it")
	assert_true(NpcDefs.find_option(options, "q2").is_empty())
	assert_true(NpcDefs.find_option([], "q1").is_empty())


func test_a_dialogue_falls_back_to_the_data_lines_and_hides_replies() -> void:
	var keeper := defs.get_npc("keeper")
	var options := NpcDefs.clean_options([{"id": "q1", "text": "Take it", "kind": "turn_in",
			"reply": ["Thanks."]}])
	var data := NpcDefs.dialogue(keeper, PackedStringArray(), options)
	assert_eq(data["npc"], "keeper")
	assert_eq(data["name"], "Test Keeper")
	assert_eq(data["role"], "Keeper of Tests")
	assert_eq(data["lines"], PackedStringArray(["Hello.", "Goodbye."]))
	assert_eq(data["options"], [{"id": "q1", "text": "Take it", "kind": "turn_in"}], "no reply sent")
	data = NpcDefs.dialogue(keeper, PackedStringArray(["Quest text."]), [])
	assert_eq(data["lines"], PackedStringArray(["Quest text."]))
	assert_eq(data["options"], [])


# --- F ---

func test_f_order_is_loot_then_npc_then_node_then_station() -> void:
	assert_eq(GatherNode.interact_choice(true, 3, 1, true), GatherNode.Interact.PICKUP, "loot wins")
	assert_eq(GatherNode.interact_choice(false, 3, 1, true), GatherNode.Interact.TALK, "then an NPC")
	assert_eq(GatherNode.interact_choice(false, 3, 1, false), GatherNode.Interact.GATHER)
	assert_eq(GatherNode.interact_choice(false, -1, 1, false), GatherNode.Interact.CRAFT)
	assert_eq(GatherNode.interact_choice(false, -1, -1, false), GatherNode.Interact.PICKUP)


# --- Placement ---

func test_every_map_places_known_npcs_once() -> void:
	var real := NpcDefs.from_tuning()
	for id in ["ashvale", "test_map"]:
		var map := GameMap.instantiate_map(id)
		var entries: Array = []
		for marker in map.markers("Npcs"):
			entries.append([marker.name, String(marker.get_meta("npc", "")), marker.position, marker.rotation.y])
		assert_true(entries.size() > 0, "%s has NPCs" % id)
		var built: Array = Npc.from_entries(entries, real)
		assert_eq((built[1] as PackedStringArray).size(), 0, "%s: %s" % [id, built[1]])
		map.free()


func test_ashvale_places_the_act_1_cast_where_the_story_has_them() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var at := {}
	for marker in map.markers("Npcs"):
		at[String(marker.get_meta("npc", ""))] = Vector2(marker.position.x, marker.position.z)
	for id: String in ACT_1:
		assert_true(at.has(id), "%s is placed" % id)
	if at.size() < ACT_1.size():
		map.free()
		return
	assert_true(at["maera"].distance_to(Vector2(0, 105)) < 7.0, "Maera at the plaza's brazier")
	assert_true(at["tovin"].distance_to(Vector2(9, 95)) < 5.0, "Tovin at the Forge")
	assert_true(at["corra"].distance_to(Vector2(-36, 105)) < 10.0, "Corra at the west gate")
	assert_true(at["oren"].distance_to(Vector2(-115, 5)) < 10.0, "Oren at the west shrine")
	for id in ["maera", "tovin", "corra"]:
		assert_true(at[id].distance_to(Vector2(0, 105)) < 34.0, "%s inside the Hold's wall" % id)
	map.free()


func test_ashvale_npcs_stand_on_level_open_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	var decor := map.get_node("Decor") as MapDecor
	decor.rebuild()
	var avoid: Array[Marker3D] = map.markers("PlayerSpawns") + map.markers("Towns")
	for marker in map.markers("Npcs"):
		var p := marker.position
		var label := "%s at (%d, %d)" % [marker.name, p.x, p.z]
		for d: Vector2 in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
			assert_true(s.surface_normal(p.x + d.x, p.z + d.y).y > 0.9, label + ": level ground")
		assert_true(s.shore_distance(p.x, p.z) > 4.0, label + ": out of the water")
		for i in s.streams.size():
			assert_true(s.stream_offset(i, p.x, p.z) > 4.0, label + ": out of stream %d" % i)
		for other in avoid:
			assert_true(_flat(other.position).distance_to(_flat(p)) >= SPAWN_GAP,
					"%s: clear of where players appear at %s" % [label, other.name])
		for node in map.markers("GatherNodes"):
			assert_true(_flat(node.position).distance_to(_flat(p)) >= NODE_GAP, "%s: clear of %s" % [label, node.name])
		for station in map.markers("Stations"):
			var local := station.transform.affine_inverse() * Vector3(p.x, station.position.y, p.z)
			var box := StationMeshes.FORGE_BOUNDS.grow(PROP_GAP)
			assert_false(box.has_point(Vector3(local.x, box.position.y + 0.1, local.z)),
					"%s: outside %s" % [label, station.name])
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			var body := prop as Node3D
			if body is Palisade:
				# Inside the ring, clear of the wall and the gate leaves swung in.
				var r := _flat(p).distance_to(_flat(body.position))
				var wall: float = (body as Palisade).radius
				assert_true(r < wall - (body as Palisade).gate_width / 2.0 - 1.0 or r > wall + 3.0,
						label + ": clear of the palisade")
				continue
			if body == null or not body.get("size") is Vector3:
				continue
			var size: Vector3 = body.get("size")
			var local := body.transform.affine_inverse() * Vector3(p.x, body.position.y, p.z)
			assert_true(absf(local.x) > size.x / 2.0 + PROP_GAP or absf(local.z) > size.z / 2.0 + PROP_GAP,
					"%s: outside %s" % [label, prop.name])
		for t in decor.trees:
			assert_true(Vector2(t.x - p.x, t.z - p.z).length() > 0.35 * t.w + 1.0, label + ": clear of a tree")
		for rock in decor.rocks:
			assert_true(Vector2(rock.x - p.x, rock.z - p.z).length() > rock.w + 1.0, label + ": clear of a rock")
	map.free()


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func test_the_bot_picks_a_hand_in_then_an_offer_never_plain_talk() -> void:
	var talk := {"id": "t", "kind": NpcDefs.KIND_TALK}
	var offer := {"id": "accept:a", "kind": NpcDefs.KIND_OFFER}
	var hand_in := {"id": "complete:b", "kind": NpcDefs.KIND_TURN_IN}
	assert_eq(NpcSystem.bot_option([talk, offer, hand_in]), "complete:b")
	assert_eq(NpcSystem.bot_option([talk, offer]), "accept:a")
	assert_eq(NpcSystem.bot_option([talk]), "")
	assert_eq(NpcSystem.bot_option([]), "")


func test_an_npc_out_of_view_is_told_apart() -> void:
	# A box-shaped view 10 m wide around the origin, its planes facing outward.
	var planes: Array[Plane] = [Plane(Vector3.RIGHT, 5.0), Plane(Vector3.LEFT, 5.0),
			Plane(Vector3.FORWARD, 5.0), Plane(Vector3.BACK, 5.0)]
	assert_true(NpcVisual.in_view(Vector3.ZERO, 1.0, planes), "in the middle")
	assert_true(NpcVisual.in_view(Vector3(5.5, 0, 0), 1.0, planes), "partly in")
	assert_true(not NpcVisual.in_view(Vector3(6.5, 0, 0), 1.0, planes), "all of it past the side")
	# Godot's own camera planes face the same way.
	var camera := Camera3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(camera)
	assert_true(NpcVisual.in_view(Vector3(0, 0, -10), 1.0, camera.get_frustum()), "ahead of the camera")
	assert_true(not NpcVisual.in_view(Vector3(0, 0, 10), 1.0, camera.get_frustum()), "behind it")
	camera.free()
