extends TestCase
## Rebindable keys: InputActions' pure rules (merge, assign/swap, reserved keys,
## overrides) and PlayerSettings' [keys] section. Bindings built by hand.

const PATH := "user://test_key_bindings.cfg"


func _table() -> Dictionary:
	return {&"jump": [KEY_SPACE], &"dodge": [KEY_SHIFT], &"move_forward": [KEY_W, KEY_UP],
			&"move_back": [KEY_S, KEY_DOWN], &"pickup": [KEY_F]}


func test_every_action_has_a_name_and_defaults_are_free() -> void:
	var seen := {}
	for action: StringName in InputActions.KEY_BINDINGS:
		assert_true(InputActions.ACTION_NAMES.has(action), "%s has a name" % action)
		var keys: Array = InputActions.KEY_BINDINGS[action]
		assert_true(keys.size() >= 1 and keys.size() <= InputActions.MAX_KEYS, "%s key count" % action)
		for key: int in keys:
			assert_false(seen.has(key), "%s shares a default key" % action)
			assert_false(InputActions.is_reserved(key), "%s default is reserved" % action)
			seen[key] = true
	assert_eq(InputActions.ACTION_NAMES.size(), InputActions.KEY_BINDINGS.size())


func test_assign_free_key() -> void:
	var r := InputActions.assign(_table(), &"jump", 0, KEY_V)
	assert_eq(r["error"], "")
	assert_eq(r["bindings"][&"jump"], [KEY_V])
	assert_eq(r["swapped"], &"")
	var second := InputActions.assign(r["bindings"], &"jump", 1, KEY_B)
	assert_eq(second["bindings"][&"jump"], [KEY_V, KEY_B], "a second key is added")


func test_assign_swaps_with_other_action() -> void:
	var table := _table()
	var r := InputActions.assign(table, &"jump", 0, KEY_F)
	assert_eq(r["error"], "")
	assert_eq(r["swapped"], &"pickup")
	assert_eq(r["bindings"][&"jump"], [KEY_F])
	assert_eq(r["bindings"][&"pickup"], [KEY_SPACE], "pickup takes jump's old key")
	assert_eq(table[&"jump"], [KEY_SPACE], "the input table isn't changed")
	var arrows := InputActions.assign(table, &"move_back", 1, KEY_UP)
	assert_eq(arrows["bindings"][&"move_back"], [KEY_S, KEY_UP])
	assert_eq(arrows["bindings"][&"move_forward"], [KEY_W, KEY_DOWN], "same slot swapped")


func test_assign_new_second_key_takes_from_other() -> void:
	# jump has no second key: forward's arrow moves over, forward keeps W.
	var r := InputActions.assign(_table(), &"jump", 1, KEY_UP)
	assert_eq(r["bindings"][&"jump"], [KEY_SPACE, KEY_UP])
	assert_eq(r["bindings"][&"move_forward"], [KEY_W])
	# ...but an action's only key can't be taken that way.
	var only := InputActions.assign(_table(), &"jump", 1, KEY_F)
	assert_true(only["error"] != "", "pickup would have no key")
	assert_eq(only["bindings"][&"pickup"], [KEY_F])


func test_assign_within_action_trades_places() -> void:
	var r := InputActions.assign(_table(), &"move_forward", 0, KEY_UP)
	assert_eq(r["bindings"][&"move_forward"], [KEY_UP, KEY_W])
	assert_eq(r["swapped"], &"")


func test_reserved_keys_refused() -> void:
	for key in [KEY_1, KEY_5, KEY_9, KEY_ESCAPE]:
		var r := InputActions.assign(_table(), &"jump", 0, key)
		assert_true(r["error"] != "", "key %d refused" % key)
		assert_eq(r["bindings"][&"jump"], [KEY_SPACE])
	assert_eq(InputActions.assign(_table(), &"jump", 0, KEY_0)["error"], "", "0 is free")
	assert_true(InputActions.assign(_table(), &"nothing", 0, KEY_V)["error"] != "")


func test_clear_second() -> void:
	var t := InputActions.clear_second(_table(), &"move_forward")
	assert_eq(t[&"move_forward"], [KEY_W])
	assert_eq(InputActions.clear_second(t, &"jump")[&"jump"], [KEY_SPACE], "a first key stays")


func test_merge_and_overrides_round_trip() -> void:
	var base := InputActions.defaults()
	assert_eq(InputActions.merged({}), base)
	assert_eq(InputActions.overrides_of(base), {}, "defaults save nothing")
	var r := InputActions.assign(base, &"jump", 0, KEY_F)  # swaps with pickup
	var saved := InputActions.overrides_of(r["bindings"])
	assert_eq(saved.size(), 2)
	assert_eq(saved["jump"], [KEY_F])
	assert_eq(saved["pickup"], [KEY_SPACE])
	assert_eq(InputActions.merged(saved), r["bindings"], "overrides rebuild the table")


func test_merge_drops_bad_overrides() -> void:
	var m := InputActions.merged({"jump": [KEY_1, "x", KEY_V, KEY_V, KEY_B, KEY_N],
			"no_such_action": [KEY_V], "dodge": [KEY_ESCAPE], "pickup": "F"})
	assert_eq(m[&"jump"], [KEY_V, KEY_B], "reserved, non-ints, repeats and past MAX_KEYS dropped")
	assert_false(m.has(&"no_such_action"))
	assert_eq(m[&"dodge"], InputActions.defaults()[&"dodge"], "nothing usable: the default")
	assert_eq(m[&"pickup"], [KEY_F])


func test_merge_override_takes_key_from_default() -> void:
	# A saved override that collides with another action's default (e.g. a new
	# default in a later version): the override wins, the other keeps the rest.
	var m := InputActions.merged({"jump": [KEY_UP]})
	assert_eq(m[&"jump"], [KEY_UP])
	assert_eq(m[&"move_forward"], [KEY_W])
	var only := InputActions.merged({"jump": [KEY_F]})
	assert_eq(only[&"pickup"], [KEY_F], "an action never left without a key")


func test_settings_save_load_keys() -> void:
	var s := PlayerSettings.new()
	s.key_overrides = {"jump": [KEY_F], "pickup": [KEY_SPACE]}
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.key_overrides, {"jump": [KEY_F], "pickup": [KEY_SPACE]})
	var cfg := ConfigFile.new()
	cfg.set_value("keys", "jump", "space")
	cfg.set_value("keys", "dodge", [KEY_V, "x"])
	cfg.save(PATH)
	var odd := PlayerSettings.load_from(PATH)
	assert_false(odd.key_overrides.has("jump"), "not an array: ignored")
	assert_eq(odd.key_overrides["dodge"], [KEY_V])
	assert_eq(PlayerSettings.new().key_overrides, {}, "untouched: no overrides")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
