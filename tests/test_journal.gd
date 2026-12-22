extends TestCase
## The journal: each find once, the save round trip, the panel's rows, the real
## data/journal.cfg, and where Ashvale's places and pages stand.


func _entry(id: String, at: Vector2, radius: float) -> JournalDefs.Entry:
	var entry := JournalDefs.Entry.new()
	entry.id = id
	entry.map = "m"
	entry.name = id.capitalize()
	entry.at = at
	entry.radius = radius
	entry.xp = 10
	return entry


func test_a_find_counts_once() -> void:
	var journal := Journal.new()
	assert_true(journal.add(JournalDefs.KILLS, "husk"))
	assert_false(journal.add(JournalDefs.KILLS, "husk"), "the second pays nothing")
	assert_true(journal.add(JournalDefs.GATHERS, "husk"), "each list is its own")
	assert_false(journal.add("songs", "x"), "no such list")
	assert_false(journal.add(JournalDefs.KILLS, ""))
	assert_eq(journal.count(JournalDefs.KILLS), 1)


func test_places_are_found_from_inside_only() -> void:
	var places: Array[JournalDefs.Entry] = [_entry("lake", Vector2(10, 0), 5.0), _entry("hill", Vector2(12, 0), 5.0)]
	var journal := Journal.new()
	assert_eq(journal.new_places_at(places, Vector2(0, 0)).size(), 0)
	assert_eq(journal.new_places_at(places, Vector2(5, 0)).size(), 1, "on the edge")
	assert_eq(journal.new_places_at(places, Vector2(11, 0)).size(), 2, "both at once")
	journal.add(JournalDefs.PLACES, "lake")
	assert_eq(journal.new_places_at(places, Vector2(11, 0))[0].id, "hill")


func test_saved_inside_the_progression() -> void:
	var journal := Journal.new()
	journal.add(JournalDefs.PLACES, "lake")
	journal.add(JournalDefs.PLACES, "attic")
	journal.add(JournalDefs.CRAFTS, "iron_spear")
	var levels := Progression.new(ProgressionDefs.new())
	levels.add_xp(30)
	var save := CharacterSave.capture("Ash", null, null, null, null, levels, null, journal)
	save.progression = Persistence.decode(Persistence.encode(save.progression))
	assert_eq(save.make_journal().to_dict(), journal.to_dict())
	assert_eq(save.make_progression(ProgressionDefs.new()).to_dict(), levels.to_dict(), "the levels are untouched")
	assert_eq(CharacterSave.new().make_journal().to_dict(), {}, "a save from before the journal")
	assert_false(CharacterSave.capture("Ash", null, null, null, null, levels, null, Journal.new())
			.progression.has(CharacterSave.JOURNAL_KEY), "an empty one isn't stored")
	assert_eq(Journal.from_dict({"places": [3, "lake"], "pages": "x", "songs": ["y"]}).to_dict(), {"places": ["lake"]})


func test_xp_by_category() -> void:
	var defs := JournalDefs.new()
	defs.places = [_entry("lake", Vector2.ZERO, 5.0)]
	defs.kill_xp = {"husk": 7}
	defs.craft_xp = [1, 2]
	assert_eq(defs.xp_for(JournalDefs.PLACES, "lake"), 10)
	assert_eq(defs.xp_for(JournalDefs.PAGES, "lake"), 0)
	assert_eq(defs.xp_for(JournalDefs.KILLS, "dummy"), 0, "not listed")
	assert_eq(defs.xp_for(JournalDefs.CRAFTS, "any", 2), 2)
	assert_eq(defs.xp_for(JournalDefs.CRAFTS, "any", 3), 0, "a tier with no bonus")


func test_the_real_data() -> void:
	var kinds := PackedStringArray()
	for file in DirAccess.get_files_at("res://data"):
		if file.begins_with("enemy_") and file.ends_with(".cfg"):
			kinds.append(file.trim_prefix("enemy_").trim_suffix(".cfg"))
	var nodes := PackedStringArray()
	for node in GatherNodeParams.all_kinds():
		nodes.append(node.id)
	for fish in FishingRules.current().fish:
		nodes.append(fish.id)
	var defs := JournalDefs.from_tuning()
	assert_eq(Array(defs.validate(kinds, nodes)), [])
	for node in nodes:
		assert_true(defs.gather_xp.has(node), "a first for " + node)
	assert_true(defs.pages.size() >= 18 and defs.places.size() >= 28)
	for page in defs.pages:
		assert_true(page.text.length() < 420, page.id + " is short enough to read in a glance")


func test_rows_hide_what_isnt_found() -> void:
	var journal := Journal.new()
	journal.add(JournalDefs.PLACES, "mirror_lake")
	var defs := JournalDefs.from_tuning()
	var rows := JournalView.rows(defs, journal, JournalDefs.PLACES, "ashvale")
	assert_eq(JournalView.count_text(rows), "1 / 28")
	for row in rows:
		assert_eq(row["name"], "Mirror Lake" if row["id"] == "mirror_lake" else JournalView.HIDDEN)
	var groups := JournalView.by_region(defs, JournalDefs.PLACES, rows)
	assert_eq(groups[0]["region"], "Ashvale")
	assert_eq(groups[0]["found"].size(), 1)
	assert_eq(groups[0]["left"], "11 more to find, 250 XP each")
	assert_eq(groups[1]["left"], "8 to find, 400 XP each")
	for category in JournalDefs.CATEGORIES:
		for row in JournalView.rows(defs, journal, category, "ashvale"):
			assert_true(row["xp"] > 0, "%s %s pays" % [category, row["id"]])
	assert_eq(JournalSystem.first_line(JournalDefs.KILLS, "husk"), "First Husk defeated")
	assert_eq(JournalView.region_name(defs.find(JournalDefs.PLACES, "rimewood")), "Coldmarch")


func test_pages_stand_in_the_open_on_ashvale() -> void:
	var map := GameMap.instantiate_map("ashvale")
	var s := (map.get_node("Terrain") as Terrain).shape()
	var decor := map.get_node("Decor") as MapDecor
	decor.rebuild()
	var defs := JournalDefs.from_tuning()
	var pages := JournalDefs.on_map(defs.pages, "ashvale")
	for page in pages:
		var p := Vector3(page.at.x, 0.0, page.at.y)
		assert_true(s.surface_normal(p.x, p.z).y > 0.85, page.id + ": level ground")
		assert_true(s.shore_distance(p.x, p.z) > 1.0, page.id + ": out of the water")
		for i in s.streams.size():
			assert_true(s.stream_offset(i, p.x, p.z) > 1.0, page.id + ": out of stream %d" % i)
		for t in decor.trees:
			assert_true(Vector2(t.x - p.x, t.z - p.z).length() > 0.35 * t.w + 1.5, "%s: clear of a tree at (%d, %d)" % [page.id, t.x, t.z])
		for rock in decor.rocks:
			assert_true(Vector2(rock.x - p.x, rock.z - p.z).length() > rock.w + 1.0, "%s: clear of a rock at (%d, %d)" % [page.id, rock.x, rock.z])
		for group in ["GatherNodes", "Npcs", "Stations", "Interactables", "PlayerSpawns"]:
			for marker in map.markers(group):
				assert_true(Vector2(marker.position.x - p.x, marker.position.z - p.z).length() > 4.0,
						"%s: clear of %s" % [page.id, marker.name])
		for prop: Node in map.get_node(GameMap.PROPS).get_children():
			var body := prop as Node3D
			if body == null or not body.get("size") is Vector3:
				continue
			var local := body.transform.affine_inverse() * Vector3(p.x, body.position.y, p.z)
			var size: Vector3 = body.get("size")
			assert_true(absf(local.x) > size.x / 2.0 + 0.8 or absf(local.z) > size.z / 2.0 + 0.8,
					"%s: outside %s" % [page.id, prop.name])
		for other in pages:
			assert_true(other == page or other.at.distance_to(page.at) > 20.0, "%s and %s apart" % [page.id, other.id])
	map.free()
