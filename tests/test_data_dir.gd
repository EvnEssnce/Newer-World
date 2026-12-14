extends TestCase
## Tuning.data_paths: which data file loads from where when a data/ folder sits
## beside an exported server (or --data-dir names one). A file there wins over
## the packed one; every other file stays packed.

const PACKED := "res://data/"
const OUTSIDE := "/srv/newer-world/data"


func _names(list: Array) -> PackedStringArray:
	return PackedStringArray(list)


func test_no_outside_folder_keeps_every_packed_file() -> void:
	var paths := Tuning.data_paths(_names(["combat.cfg", "world.cfg"]), _names([]),
			PACKED, "")
	assert_eq(paths, {"combat": "res://data/combat.cfg", "world": "res://data/world.cfg"})


func test_outside_file_wins_over_packed_one() -> void:
	var paths := Tuning.data_paths(_names(["combat.cfg", "world.cfg"]),
			_names(["world.cfg"]), PACKED, OUTSIDE)
	assert_eq(paths["world"], "/srv/newer-world/data/world.cfg")
	assert_eq(paths["combat"], "res://data/combat.cfg", "a file not outside stays packed")
	assert_eq(paths.size(), 2)


func test_outside_listing_ignored_without_a_folder() -> void:
	var paths := Tuning.data_paths(_names(["world.cfg"]), _names(["world.cfg"]), PACKED, "")
	assert_eq(paths["world"], "res://data/world.cfg")


func test_only_cfg_files_count() -> void:
	var paths := Tuning.data_paths(_names(["world.cfg", "README.md", "world.cfg.import"]),
			_names(["notes.txt", "world.cfg~", "combat.cfg"]), PACKED, OUTSIDE)
	assert_eq(paths.keys(), ["combat", "world"])


func test_file_only_outside_is_added() -> void:
	var paths := Tuning.data_paths(_names(["world.cfg"]), _names(["extra.cfg"]),
			PACKED, OUTSIDE)
	assert_eq(paths["extra"], "/srv/newer-world/data/extra.cfg")
	assert_eq(paths["world"], "res://data/world.cfg")


func test_paths_are_sorted_by_name() -> void:
	var paths := Tuning.data_paths(_names(["zones.cfg", "ammo.cfg"]), _names(["mid.cfg"]),
			PACKED, OUTSIDE)
	assert_eq(paths.keys(), ["ammo", "mid", "zones"])
