extends TestCase
## Gathering nodes in clusters (Evan, 2026-12-21; tools/gather_clusters.gd):
## wood stands 2 to 4 and fiber 3 to 6 together on Ashvale's map, wood among trees and
## fiber in the open; the maps draw one icon per cluster; trees don't glow.

const MERGE := 8.0


func _nodes_of(map: GameMap) -> Array[GatherNode]:
	var out: Array[GatherNode] = []
	for marker in map.markers("GatherNodes"):
		out.append(GatherNode.new(out.size(), String(marker.get_meta("kind")), marker.position, 1))
	return out


func test_wood_stands_2_to_4_together_and_fiber_3_to_6() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var nodes := _nodes_of(map)
	assert_true(nodes.size() >= 280, "more nodes than before: %d" % nodes.size())
	for icon in MapSource.group_nodes(nodes, MERGE):
		var first := nodes[icon.ids[0]]
		var look := GatherNodeParams.get_kind(first.kind).visual
		var label := "%s at %s" % [first.kind, icon.pos]
		if look == "ore":
			continue
		var sizes := Vector2i(3, 6) if look == "fiber" else Vector2i(2, 4)
		assert_true(icon.ids.size() >= sizes.x and icon.ids.size() <= sizes.y, "%s: %d together" % [label, icon.ids.size()])
		for a in icon.ids:
			for b in icon.ids:
				if a < b:
					# Room for a body (0.8 m) between two trunks.
					assert_true(nodes[a].position.distance_to(nodes[b].position) >= 2.5, label + ": room between them")
	map.free()


func test_wood_among_trees_and_fiber_in_the_open() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var region := map.regions().by_id("ashvale")
	for node in _nodes_of(map):
		var p := Vector2(node.position.x, node.position.z)
		if not region.contains(p) or not node.kind in ["wood", "fiber"]:
			continue
		var open := region.cover.kind_at(p.x, p.y) == GroundCover.Kind.OPEN
		assert_eq(open, node.kind == "fiber", "%s at %s" % [node.kind, p])
	map.free()


func test_a_cluster_shares_one_map_icon() -> void:
	var source := MapSource.new()
	source.nodes = [GatherNode.new(0, "wood", Vector3(0, 5, 0), 1), GatherNode.new(1, "fiber", Vector3(2, 0, 0), 1),
			GatherNode.new(2, "wood", Vector3(12, 0, 0), 1), GatherNode.new(3, "wood", Vector3(6, 0, 0), 1),
			GatherNode.new(4, "wood", Vector3(40, 0, 0), 1)]
	var icons := MapSource.group_nodes(source.nodes, MERGE)
	assert_eq(icons.size(), 3)
	assert_eq(icons[0].ids, PackedInt32Array([0, 3, 2]), "linked through the middle one, heights aside")
	assert_almost(icons[0].pos.x, 6.0, 0.001)
	assert_eq(icons[1].ids, PackedInt32Array([1]), "another kind stays its own")
	assert_true(source.icon_available(icons[0]))
	source.nodes[0].charges_left = 0
	source.nodes[3].charges_left = 0
	assert_true(source.icon_available(icons[0]), "one left")
	source.nodes[2].charges_left = 0
	assert_false(source.icon_available(icons[0]), "all used up")
	assert_eq(MapSource.group_nodes(source.nodes, 0.0).size(), 5, "0: one icon each")


func test_harvest_trees_do_not_glow() -> void:
	var harvest: GDScript = load(GatherNodeVisual.HARVEST_SCRIPT)
	for tier in [1, 2, 3]:
		for look: String in ["wood", "ore", "fiber"]:
			for far: bool in [false, true]:
				var mesh: ArrayMesh = harvest.geometry("%s%d" % [look, tier], far)
				var glint: Variant = (mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("glint")
				assert_eq(glint == null or float(glint) > 0.0, look != "wood", "%s%d" % [look, tier])
