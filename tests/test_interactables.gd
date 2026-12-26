extends TestCase
## Quest interactables (QuestInteractable): building them from markers, which
## one F means (only those the quests want), the start refusals and what stops
## a use under way, the prompt; QuestRules.open_targets and an interact
## objective moving a quest on; the real data/interactables.cfg; and where
## Ashvale and the test map place theirs.

const TPS := 60

var settings: QuestInteractable.Settings
var brazier: QuestInteractable
var body: QuestInteractable
var objects: Array[QuestInteractable] = []


func before_each() -> void:
	settings = QuestInteractable.Settings.new()
	settings.range = 3.0
	settings.range_tolerance = 1.0
	settings.aim_angle = deg_to_rad(45.0)
	settings.cast_time = 3.0
	settings.animation = "recall"
	settings.verb = "Use"
	settings.out_of_combat = false
	brazier = QuestInteractable.new("brazier", Vector3(0, 0, 0), "the great brazier", "Kneel at", 0.0)
	body = QuestInteractable.new("body", Vector3(1.5, 0, 0), "a fallen Husk", "", 1.5)
	objects = [brazier, body]


func _ready_state() -> PlayerState:
	return PlayerState.new()


# --- Building and picking ---

func test_from_entries_drops_missing_and_repeated_ids() -> void:
	var built: Array = QuestInteractable.from_entries([
			["A", "brazier", Vector3(1, 0, 2), "the brazier", "Kneel at", 2.0],
			["B", " ", Vector3.ZERO, "x", "", 0.0],
			["C", "brazier", Vector3.ZERO, "again", "", 0.0],
			["Stone", "stone", Vector3(5, 0, 5), "", "", 0.0]])
	var made: Array[QuestInteractable] = built[0]
	assert_eq(made.size(), 2)
	assert_eq((built[1] as PackedStringArray).size(), 2, str(built[1]))
	assert_eq(made[0].id, "brazier")
	assert_eq(made[0].verb, "Kneel at")
	assert_eq(made[0].cast_time, 2.0)
	assert_eq(made[1].name, "Stone", "no name: the marker's")


func test_any_body_of_its_kind_is_the_object() -> void:
	var built: Array = QuestInteractable.from_entries([
			["Husk", "husk", Vector3(20, 0, 0), "a fallen Husk", "Kneel beside", 0.0, "husk"]])
	var husk: QuestInteractable = built[0][0]
	assert_eq(husk.body_kind, "husk")
	var feet := Vector3(1, 0, 1)
	assert_eq(husk.nearest_place(feet, PackedVector3Array()), husk, "no bodies: the marker")
	var near := husk.nearest_place(feet, PackedVector3Array([Vector3(9, 0, 9), Vector3(2, 0, 2)]))
	assert_eq(near.position, Vector3(2, 0, 2))
	assert_eq(near.id, "husk")
	assert_eq(QuestInteractable.start_error(near, _ready_state(), feet, true, false, settings), "")
	assert_true(QuestInteractable.start_error(husk, _ready_state(), feet, true, false, settings) \
			.begins_with("Too far"))


## The fallen Husk can be knelt at without the camp beside it joining in.
func test_ashvales_fallen_husk_is_out_of_the_camps_reach() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var params := EnemyParams.for_kind("husk")
	var body: Node3D = map.get_node("Interactables/FallenHusk")
	assert_eq(body.get_meta("body_kind"), "husk")
	for marker in map.markers("EnemySpawns"):
		var apart := Vector2(marker.position.x - body.position.x, marker.position.z - body.position.z)
		assert_true(apart.length() > params.wander_radius + params.aggro_range, String(marker.name))
	map.free()


func test_reach_is_horizontal() -> void:
	assert_true(brazier.in_reach(Vector3(0, 9, 2.9), 3.0))
	assert_false(brazier.in_reach(Vector3(2.5, 0, 2.5), 3.0))


func test_pick_only_takes_wanted_ones() -> void:
	var feet := Vector3(1, 0, 2)
	var eye := feet + Vector3.UP * 1.6
	var at_brazier := (brazier.position + Vector3.UP * QuestInteractable.AIM_HEIGHT - eye).normalized()
	var wanted := PackedStringArray(["brazier", "body"])
	assert_eq(QuestInteractable.pick(objects, wanted, 3.0, settings.aim_angle, feet, eye, at_brazier),
			"brazier")
	assert_eq(QuestInteractable.pick(objects, PackedStringArray(["body"]), 3.0, settings.aim_angle,
			feet, eye, at_brazier), "body", "the brazier isn't wanted; the body is near enough the aim")
	assert_eq(QuestInteractable.pick(objects, PackedStringArray(), 3.0, settings.aim_angle,
			feet, eye, at_brazier), "", "nothing wanted")


func test_pick_needs_reach_and_the_aim_angle() -> void:
	var wanted := PackedStringArray(["brazier"])
	var feet := Vector3(0, 0, 2)
	var eye := feet + Vector3.UP * 1.6
	assert_eq(QuestInteractable.pick(objects, wanted, 3.0, settings.aim_angle, feet, eye,
			Vector3(0, 0, 1)), "", "looking away")
	assert_eq(QuestInteractable.pick(objects, wanted, 1.0, settings.aim_angle, feet, eye,
			Vector3(0, -0.3, -1).normalized()), "", "out of reach")
	assert_eq(QuestInteractable.pick(objects, wanted, 3.0, settings.aim_angle, feet, eye,
			Vector3(0, -0.3, -1).normalized()), "brazier")


func test_cast_ticks_prompt_and_busy_text() -> void:
	assert_eq(brazier.cast_ticks(settings, TPS), 180, "the default 3 s")
	assert_eq(body.cast_ticks(settings, TPS), 90, "its own 1.5 s")
	assert_eq(brazier.prompt("F", settings), "[F] Kneel at the great brazier")
	assert_eq(body.prompt("F", settings), "[F] Use a fallen Husk", "the default verb")
	assert_eq(brazier.busy_text(settings), "Kneel at the great brazier")


# --- Starting and stopping ---

func test_start_refusals() -> void:
	var here := Vector3(0, 0, 2)
	assert_eq(QuestInteractable.start_error(null, _ready_state(), here, true, false, settings),
			QuestInteractable.UNKNOWN)
	assert_eq(QuestInteractable.start_error(brazier, _ready_state(), here, true, false, settings), "")
	var dead := _ready_state()
	dead.dead = true
	assert_eq(QuestInteractable.start_error(brazier, dead, here, true, false, settings),
			QuestInteractable.DEFEATED)
	assert_eq(QuestInteractable.start_error(brazier, _ready_state(), Vector3(0, 0, 3.9), true, false,
			settings), "", "inside range + tolerance")
	assert_true(QuestInteractable.start_error(brazier, _ready_state(), Vector3(0, 0, 4.1), true, false,
			settings).begins_with("Too far"))
	assert_eq(QuestInteractable.start_error(brazier, _ready_state(), here, false, false, settings),
			QuestInteractable.NOT_WANTED)
	assert_eq(QuestInteractable.start_error(brazier, _ready_state(), here, true, true, settings),
			QuestInteractable.BUSY)
	var locked := _ready_state()
	locked.equip_left = 30
	assert_eq(QuestInteractable.start_error(brazier, locked, here, true, false, settings),
			QuestInteractable.BUSY, "a gather or gear change under way")


func test_combat_refuses_only_when_the_rule_is_on() -> void:
	var fighting := _ready_state()
	fighting.combat_ticks = 10
	var here := Vector3(0, 0, 2)
	assert_eq(QuestInteractable.start_error(brazier, fighting, here, true, false, settings), "")
	settings.out_of_combat = true
	assert_eq(QuestInteractable.start_error(brazier, fighting, here, true, false, settings),
			QuestInteractable.IN_COMBAT)


func _using() -> PlayerState:
	var state := _ready_state()
	state.equip_left = 100
	return state


func test_what_stops_a_use() -> void:
	assert_eq(QuestInteractable.interruption(_using(), 500.0, 500.0, Vector2.ZERO, 0, false), "")
	assert_eq(QuestInteractable.interruption(_using(), 500.0, 500.0, Vector2(0, 1), 0, false),
			QuestInteractable.MOVED)
	assert_eq(QuestInteractable.interruption(_using(), 500.0, 500.0, Vector2.ZERO,
			PlayerState.BUTTON_JUMP, false), QuestInteractable.MOVED)
	assert_eq(QuestInteractable.interruption(_using(), 480.0, 500.0, Vector2.ZERO, 0, false),
			QuestInteractable.HIT)
	var fighting := _using()
	fighting.combat_ticks = 5
	assert_eq(QuestInteractable.interruption(fighting, 500.0, 500.0, Vector2.ZERO, 0, false), "")
	assert_eq(QuestInteractable.interruption(fighting, 500.0, 500.0, Vector2.ZERO, 0, true),
			QuestInteractable.COMBAT_STARTED)
	var staggered := _using()
	staggered.stagger_ticks = 4
	assert_eq(QuestInteractable.interruption(staggered, 500.0, 500.0, Vector2.ZERO, 0, false),
			QuestInteractable.INTERRUPTED)
	var ended := _ready_state()
	assert_eq(QuestInteractable.interruption(ended, 500.0, 500.0, Vector2.ZERO, 0, false),
			QuestInteractable.INTERRUPTED, "cancelled meanwhile")
	assert_eq(QuestInteractable.interruption(ended, 500.0, 500.0, Vector2.ZERO, 0, false, false), "",
			"the step it ran out")


func test_the_use_kneels_with_the_lock() -> void:
	var state := _ready_state()
	assert_true(state.start_gather(brazier.cast_ticks(settings, TPS),
			PlayerState.gather_anim_index(settings.animation), 0.5))
	assert_eq(PlayerState.GATHER_ANIMS[state.gather_anim], "recall")
	assert_eq(state.yaw, 0.5)
	assert_true(state.is_equipping())


func test_f_order_is_loot_npc_interactable_node_station() -> void:
	assert_eq(GatherNode.interact_choice(true, 3, 1, true, true), GatherNode.Interact.PICKUP)
	assert_eq(GatherNode.interact_choice(false, 3, 1, true, true), GatherNode.Interact.TALK)
	assert_eq(GatherNode.interact_choice(false, 3, 1, false, true), GatherNode.Interact.USE)
	assert_eq(GatherNode.interact_choice(false, 3, 1, false, false), GatherNode.Interact.GATHER)


# --- Quests ---

func _quest_defs() -> QuestDefs:
	var defs := QuestDefs.new()
	var quest := defs.add_quest("waking", "The Waking Core")
	for objectives: Array in [
			[{"kind": "talk", "target": "maera"}],
			[{"kind": "interact", "target": "brazier", "text": "Kneel at the brazier"},
			 {"kind": "interact", "target": "dummy", "count": 2}],
			[{"kind": "talk", "target": "tovin"}]]:
		var step := QuestDefs.Step.new()
		for entry: Dictionary in objectives:
			step.objectives.append(QuestDefs.objective_from_dict(entry))
		quest.steps.append(step)
	return defs


func test_open_targets_follow_the_current_step() -> void:
	var rules := QuestRules.new(_quest_defs())
	assert_eq(rules.open_targets(QuestDefs.INTERACT).size(), 0, "nothing under way")
	assert_eq(rules.accept("waking", 1), "")
	assert_eq(rules.open_targets(QuestDefs.INTERACT).size(), 0, "step 1 is a talk")
	rules.on_talk("maera")
	assert_eq(rules.open_targets(QuestDefs.INTERACT), PackedStringArray(["brazier", "dummy"]))
	assert_eq(rules.open_targets(QuestDefs.TALK).size(), 0)
	var moved := rules.on_interact("brazier")
	assert_eq(moved.size(), 1)
	assert_eq(moved[0].line(), "Kneel at the brazier: done")
	assert_false(moved[0].step_done)
	assert_eq(rules.open_targets(QuestDefs.INTERACT), PackedStringArray(["dummy"]),
			"a done objective isn't wanted any more")
	assert_eq(rules.on_interact("brazier").size(), 0, "using it again counts nothing")
	rules.on_interact("dummy")
	assert_true(rules.on_interact("dummy")[0].step_done)
	assert_eq(rules.open_targets(QuestDefs.INTERACT).size(), 0, "on to the talk step")
	assert_true(rules.on_talk("tovin")[0].quest_ready)


# --- Data and maps ---

func test_the_real_settings_validate() -> void:
	var real := QuestInteractable.Settings.from_tuning()
	assert_eq(real.validate().size(), 0, str(real.validate()))
	var bad := QuestInteractable.Settings.new()
	bad.range = 0.0
	bad.cast_time = -1.0
	bad.animation = "dance"
	bad.verb = " "
	assert_eq(bad.validate().size(), 4, str(bad.validate()))


func _placed(map: GameMap) -> Array[QuestInteractable]:
	var entries: Array = []
	for marker in map.markers("Interactables"):
		entries.append([marker.name, str(marker.get_meta("id", "")), marker.position,
				str(marker.get_meta("name", "")), str(marker.get_meta("verb", "")),
				float(marker.get_meta("cast_time", 0.0))])
	var built: Array = QuestInteractable.from_entries(entries)
	assert_eq((built[1] as PackedStringArray).size(), 0, str(built[1]))
	return built[0]


func test_ashvale_places_the_plaza_brazier_beside_the_brazier() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var placed := _placed(map)
	var found: QuestInteractable = null
	for object in placed:
		if object.id == "plaza_brazier":
			found = object
	assert_true(found != null, "plaza_brazier is placed")
	if found == null:
		map.free()
		return
	var prop := map.get_node("Props/TownBrazier") as Node3D
	var flat := Vector2(found.position.x - prop.position.x, found.position.z - prop.position.z)
	assert_true(flat.length() < 2.0, "beside the brazier (%s)" % flat)
	var size: Vector3 = prop.get("size")
	assert_true(absf(flat.x) > size.x / 2.0 or absf(flat.y) > size.z / 2.0, "outside its collider")
	var s := (map.get_node("Terrain") as Terrain).shape()
	for d: Vector2 in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, -1.5)]:
		assert_true(s.surface_normal(found.position.x + d.x, found.position.z + d.y).y > 0.9,
				"level ground")
	assert_false(found.name.is_empty())
	map.free()


func test_the_test_map_has_one_by_the_yard() -> void:
	var map := GameMap.instantiate_map("test_map")
	var placed := _placed(map)
	assert_eq(placed.size(), 1)
	if placed.size() == 1:
		assert_eq(placed[0].id, "plaza_brazier", "the same id, so a quest works on both maps")
		assert_true(Vector2(placed[0].position.x - 10.0, placed[0].position.z - 12.0).length() < 5.0)
	map.free()


func test_every_quest_interact_target_is_placed_on_ashvale() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var ids := {}
	for object in _placed(map):
		ids[object.id] = object
	var s := (map.get_node("Terrain") as Terrain).shape()
	var defs := QuestDefs.from_tuning()
	var named := 0
	for id in defs.order:
		for step in defs.quests[id].steps:
			for objective in step.objectives:
				if objective.kind != QuestDefs.INTERACT:
					continue
				named += 1
				assert_true(ids.has(objective.target), "quest %s's %s is placed" % [id, objective.target])
				if ids.has(objective.target):
					var p: Vector3 = ids[objective.target].position
					assert_true(s.surface_normal(p.x, p.z).y > 0.85, "%s on walkable ground" % objective.target)
	assert_true(named >= 2, "Act 1 uses the brazier and the fallen Husk")
	map.free()
