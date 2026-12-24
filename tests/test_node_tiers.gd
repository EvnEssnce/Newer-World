extends TestCase
## Node tiers (build order F2/F3): a node kind's gathering level, its refusal
## text, the validation against the tradeskills, the tiered materials and
## recipes in the real data, and the tier 2 nodes placed on Ashvale. Rules use
## params built by hand; the data tests read the real files.

var params: GatherNodeParams
var skills: TradeskillDefs


func before_each() -> void:
	params = GatherNodeParams.new()
	params.id = "deep_ore"
	params.name = "Deep Vein"
	params.resource = "deep_ore"
	params.tradeskill = "mining"
	params.tier = 2
	params.level = 40
	skills = TradeskillDefs.new()
	skills.level_cap = 100
	var mining := skills.add_skill("mining", "Mining", "gathering")
	mining.xp_per_gather = 10
	mining.xp_per_unit = 5
	mining.node_xp = {"deep_ore": 2.0}
	skills.add_skill("smelting", "Smelting", "refining")


func _db_with(item_id: String) -> ItemDatabase:
	var db := ItemDatabase.new()
	var ore := ItemDatabase.ItemDef.new()
	ore.id = item_id
	ore.name = "Deep Ore"
	ore.slot = "resource"
	ore.max_stack = 100
	ore.icon = "ore"
	db.items[item_id] = ore
	return db


func test_a_node_needs_its_level() -> void:
	assert_false(params.can_gather(1))
	assert_false(params.can_gather(39))
	assert_true(params.can_gather(40), "the level itself is enough")
	assert_true(params.can_gather(100))
	assert_eq(params.level_error(39, "Mining"), "Needs Mining 40.")
	assert_eq(params.level_error(40, "Mining"), "")
	params.level = 1
	assert_true(params.can_gather(Tradeskills.START_LEVEL), "level 1 nodes: anyone")


func test_tier_xp_comes_from_node_xp() -> void:
	assert_eq(skills.gather_xp("mining", "deep_ore", 3), 50, "(10 + 5 * 3) * 2.0")
	assert_eq(skills.gather_xp("mining", "plain_ore", 3), 25, "an unlisted kind counts 1.0")


func test_validate_checks_level_and_skill() -> void:
	var db := _db_with("deep_ore")
	assert_eq(params.validate(db, skills), PackedStringArray())
	assert_eq(params.validate(db), PackedStringArray(), "without skills: items only")
	params.level = 101
	assert_eq(params.validate(db, skills).size(), 1, "past the level cap")
	params.level = 0
	assert_eq(params.validate(db, skills).size(), 1, "level below 1")
	params.level = 40
	params.tier = 0
	assert_eq(params.validate(db, skills).size(), 1, "tier below 1")
	params.tier = 2
	params.tradeskill = "smelting"
	assert_eq(params.validate(db, skills).size(), 1, "not a gathering skill")


func test_resource_icon_colour_is_resources_only() -> void:
	var db := _db_with("deep_ore")
	db.items["deep_ore"].icon_color = Color(0.6, 0.7, 0.9)
	assert_eq(db.validate(), PackedStringArray())
	assert_eq(ItemIcon.resource_color(db.items["deep_ore"]), Color(0.6, 0.7, 0.9))
	assert_eq(ItemIcon.resource_color(ItemDatabase.ItemDef.new()), ItemIcon.RESOURCE_COLOR, "none set")
	var cap := ItemDatabase.ItemDef.new()
	cap.id = "cap"
	cap.slot = "head"
	cap.primary_stat = "armor"
	cap.icon_color = Color.RED
	db.items["cap"] = cap
	assert_eq(db.validate().size(), 1, "gear has rarity colours")


func test_tier_looks_have_every_part() -> void:
	for tier: int in GatherNodeVisual.TIER_PALETTES:
		for part: String in GatherNodeVisual.TIER_PALETTES[1]:
			assert_true(GatherNodeVisual.palette_for(tier).has(part), "tier %d %s" % [tier, part])
	assert_eq(GatherNodeVisual.palette_for(9), GatherNodeVisual.TIER_PALETTES[1], "unknown tier: tier 1")
	assert_true(GatherNodeVisual.scale_for(3) > GatherNodeVisual.scale_for(2))
	assert_true(GatherNodeVisual.scale_for(2) > GatherNodeVisual.scale_for(1))


# --- The real data (design/progression.md) ---

const TIERS := {
	"mining": ["ore", "gloomsteel", "cinderglass"],
	"logging": ["wood", "frostbark", "scorched_cedar"],
	"harvesting": ["fiber", "silkreed", "ashbloom"],
}
const LEVELS := [1, 20, 45]
## Refining: skill -> refined item per tier.
const REFINED := {
	"smelting": ["rustvein_ingot", "gloomsteel_ingot", "cinderglass_ingot"],
	"timbercraft": ["pine_plank", "frostbark_plank", "embercedar_plank"],
	"spinning": ["thistle_linen", "silkreed_weave", "ashbloom_silk"],
}


func test_real_node_tiers() -> void:
	var db := ItemDatabase.from_tuning()
	var real_skills := TradeskillDefs.from_tuning()
	for skill: String in TIERS:
		var kinds: Array = TIERS[skill]
		for t in 3:
			var kind := GatherNodeParams.get_kind(kinds[t])
			assert_true(kind != null, kinds[t])
			if kind == null:
				continue
			assert_eq(kind.validate(db, real_skills), PackedStringArray(), kind.id)
			assert_eq(kind.tier, t + 1, kind.id)
			assert_eq(kind.level, LEVELS[t], kind.id)
			assert_eq(kind.tradeskill, skill, kind.id)
			assert_true(db.items[kind.resource].is_resource(), kind.id)
			if t > 0:
				var lower := GatherNodeParams.get_kind(kinds[t - 1])
				# Evan, 2026-12-14: higher tiers gather and grow back like tier 1;
				# only the level differs.
				assert_eq(kind.respawn_ticks, lower.respawn_ticks, "%s grows back like tier 1" % kind.id)
				assert_eq(kind.gather_ticks, lower.gather_ticks, "%s gathers like tier 1" % kind.id)
				assert_true(float(real_skills.skills[skill].node_xp.get(kind.id, 1.0))
						> float(real_skills.skills[skill].node_xp.get(lower.id, 1.0)), "%s gives more XP" % kind.id)


func test_real_refining_tiers() -> void:
	var recipes := RecipeDefs.from_tuning()
	for skill: String in REFINED:
		var outputs: Array = REFINED[skill]
		for t in range(1, 3):
			var recipe: RecipeDefs.Recipe = null
			for r in recipes.recipes.values():
				if r.output == outputs[t]:
					recipe = r
			assert_true(recipe != null, outputs[t])
			if recipe == null:
				continue
			assert_eq(recipe.tradeskill, skill, recipe.id)
			assert_eq(recipe.level, LEVELS[t], recipe.id)
			assert_eq(int(recipe.inputs.get(outputs[t - 1], 0)), 1, "%s takes 1 of the tier below" % recipe.id)
			var raw := 0
			for item_id: String in recipe.inputs:
				if item_id != outputs[t - 1]:
					raw += int(recipe.inputs[item_id])
			assert_eq(raw, 3, "%s takes 3 raw" % recipe.id)


func test_ashvale_tier_2_nodes_stand_on_open_level_ground() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	# [position, gather node kind or ""]: only a node's own cluster stands nearer.
	var others: Array[Array] = []
	for group in GameMap.MARKER_GROUPS:
		for marker in map.markers(group):
			others.append([marker.position, String(marker.get_meta("kind", "")) if group == "GatherNodes" else ""])
	for prop: Node in map.get_node(GameMap.PROPS).get_children():
		others.append([(prop as Node3D).position, ""])
	var tier_2 := 0
	for marker in map.markers("GatherNodes"):
		var kind := GatherNodeParams.get_kind(String(marker.get_meta("kind", "")))
		if kind == null or kind.tier < 2:
			continue
		if marker.position.z < -600.0:  # Drowsmere's tier 3 (test_drowsmere.gd)
			continue
		tier_2 += 1
		assert_true(kind.tier == 2, "%s: no tier 3 nodes south of Drowsmere" % marker.name)
		var p := marker.position
		var label := "%s at (%d, %d)" % [marker.name, p.x, p.z]
		assert_true(p.z <= -85.0, label + ": in the harder north")
		for d: Vector2 in [Vector2.ZERO, Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
			assert_true(s.surface_normal(p.x + d.x, p.z + d.y).y > 0.85, label + ": walkable around it")
		assert_true(s.road_distance(p.x, p.z) > 4.0, label + ": off the roads")
		assert_true(s.shore_distance(p.x, p.z) > 6.0, label + ": out of the water")
		for flat: Array in s.flats:
			var gap: float = (Vector2(p.x, p.z) - (flat[0] as Vector2)).length() - float(flat[1]) - float(flat[2])
			assert_true(gap > 0.0, "%s: off the flat at %s" % [label, flat[0]])
		for other in others:
			var q: Vector3 = other[0]
			if q != p and other[1] != kind.id:
				assert_true(Vector2(q.x - p.x, q.z - p.z).length() > 8.0, "%s: clear of (%d, %d)" % [label, q.x, q.z])
	for skill: String in TIERS:
		var count := 0
		for marker in map.markers("GatherNodes"):
			if String(marker.get_meta("kind", "")) == TIERS[skill][1]:
				count += 1
		assert_true(count >= 3, "3 %s nodes" % TIERS[skill][1])
	assert_true(tier_2 >= 9)
	map.free()
