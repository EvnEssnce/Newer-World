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
		var least := 0 if InputActions.is_optional(action) else 1
		assert_true(keys.size() >= least and keys.size() <= InputActions.MAX_KEYS, "%s key count" % action)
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


func test_actions_with_key() -> void:
	assert_eq(InputActions.actions_with(_table(), KEY_UP), [&"move_forward"] as Array[StringName])
	assert_eq(InputActions.actions_with(_table(), KEY_G).size(), 0, "an unbound key")
	var repeated := {&"jump": [KEY_SPACE], &"dodge": [KEY_SPACE]}
	assert_eq(InputActions.actions_with(repeated, KEY_SPACE).size(), 2, "both, if a file repeats one")


func test_rebind_key_press_is_released() -> void:
	# The key pressed to rebind already counts as a press of the action it had
	# (Input parses it before the panel sees it); release_key drops it, so the
	# game's polling never sees it. A test-only action, removed after.
	var action := &"test_rebind_release"
	InputMap.add_action(action)
	var bound := InputEventKey.new()
	bound.physical_keycode = KEY_F13
	InputMap.action_add_event(action, bound)
	var press := InputEventKey.new()
	press.physical_keycode = KEY_F13
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	assert_true(Input.is_action_pressed(action), "the press reached the action")
	InputActions.release_key(KEY_F13, {action: [KEY_F13], &"jump": [KEY_SPACE]})
	assert_false(Input.is_action_pressed(action), "released")
	assert_false(Input.is_action_just_pressed(action), "no press left to poll")
	var up := press.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	InputMap.erase_action(action)


func test_fill_keys_replaces_tokens() -> void:
	var label := func(action: StringName) -> String:
		return {&"toggle_inventory": "B", &"pickup": "G"}.get(action, "?")
	var token := InputActions.key_token(&"toggle_inventory")
	assert_eq(token, "{key:toggle_inventory}")
	assert_eq(InputActions.fill_keys("Discard something (%s) to make room." % token, label),
			"Discard something (B) to make room.")
	assert_eq(InputActions.fill_keys("{key:pickup} or {key:toggle_inventory}", label), "G or B", "several")
	assert_eq(InputActions.fill_keys("No tokens (I).", label), "No tokens (I).")
	assert_eq(InputActions.fill_keys("{key:nothing}", label), "?", "an unknown action")
	assert_eq(InputActions.fill_keys("Broken {key:pickup", label), "Broken {key:pickup", "no closing brace")


func test_side_mouse_buttons_bind_like_keys() -> void:
	var mouse_4 := InputActions.mouse_code(MOUSE_BUTTON_XBUTTON1)
	var mouse_5 := InputActions.mouse_code(MOUSE_BUTTON_XBUTTON2)
	assert_true(InputActions.is_mouse_code(mouse_4))
	assert_false(InputActions.is_mouse_code(KEY_SPACE), "a key isn't one")
	assert_false(InputActions.is_mouse_code(KEY_F13 | KEY_MASK_SHIFT | KEY_MASK_CTRL), "nor a masked key")
	assert_eq(InputActions.mouse_button_of(mouse_5), MOUSE_BUTTON_XBUTTON2)
	assert_eq(InputActions.key_text(mouse_4), "Mouse 4")
	assert_eq(InputActions.key_text(mouse_5), "Mouse 5")
	var r := InputActions.assign(_table(), &"dodge", 1, mouse_4)
	assert_eq(r["error"], "")
	assert_eq(r["bindings"][&"dodge"], [KEY_SHIFT, mouse_4], "a second key")
	var swapped := InputActions.assign(r["bindings"], &"jump", 0, mouse_4)
	assert_eq(swapped["swapped"], &"dodge", "taken from another action like a key")
	assert_eq(swapped["bindings"][&"jump"], [mouse_4])
	assert_eq(swapped["bindings"][&"dodge"], [KEY_SHIFT, KEY_SPACE])


func test_left_and_right_click_stay_attack_and_block() -> void:
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		var code := InputActions.mouse_code(button)
		assert_false(InputActions.is_bindable(code), "button %d" % button)
		var r := InputActions.assign(_table(), &"jump", 0, code)
		assert_true(r["error"] != "", "refused")
		assert_eq(r["bindings"][&"jump"], [KEY_SPACE])
	var m := InputActions.merged({"jump": [InputActions.mouse_code(MOUSE_BUTTON_LEFT)]})
	assert_eq(m[&"jump"], [KEY_SPACE], "a hand-edited left click is dropped")


func test_side_mouse_buttons_merge_save_and_load() -> void:
	var mouse_5 := InputActions.mouse_code(MOUSE_BUTTON_XBUTTON2)
	var m := InputActions.merged({"recall": [mouse_5]})
	assert_eq(m[&"recall"], [mouse_5])
	assert_eq(InputActions.overrides_of(m), {"recall": [mouse_5]})
	var s := PlayerSettings.new()
	s.key_overrides = {"recall": [mouse_5, KEY_V]}
	s.save(PATH)
	var back := PlayerSettings.load_from(PATH)
	assert_eq(back.key_overrides, {"recall": [mouse_5, KEY_V]}, "saved as an int, loaded back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_apply_puts_side_mouse_buttons_in_the_input_map() -> void:
	var before := InputActions.current()
	var mouse_4 := InputActions.mouse_code(MOUSE_BUTTON_XBUTTON1)
	InputActions.apply(InputActions.merged({"jump": [mouse_4]}))
	# A fixed mouse button (as attack's left click) must survive a re-apply.
	var fixed := InputEventMouseButton.new()
	fixed.button_index = MOUSE_BUTTON_MIDDLE
	InputMap.action_add_event(&"jump", fixed)
	var buttons := _mouse_events(&"jump")
	assert_eq(buttons.size(), 2)
	assert_true(buttons.any(func(e: InputEventMouseButton) -> bool:
			return e.button_index == MOUSE_BUTTON_XBUTTON1), "Mouse 4 bound")
	assert_eq(InputActions.key_label(&"jump"), "Mouse 4")
	InputActions.apply(InputActions.defaults())
	buttons = _mouse_events(&"jump")
	assert_eq(buttons.size(), 1, "Mouse 4 replaced")
	assert_eq((buttons[0] as InputEventMouseButton).button_index, MOUSE_BUTTON_MIDDLE, "the fixed one stays")
	InputMap.action_erase_event(&"jump", fixed)
	InputActions.apply(before)


func _mouse_events(action: StringName) -> Array:
	return InputMap.action_get_events(action).filter(
			func(e: InputEvent) -> bool: return e is InputEventMouseButton)


func test_minimap_zoom_actions_have_no_default_key() -> void:
	assert_true(InputActions.is_optional(&"minimap_zoom_in"))
	assert_true(InputActions.is_optional(&"minimap_zoom_out"))
	assert_false(InputActions.is_optional(&"jump"))
	assert_false(InputActions.is_optional(&"no_such_action"))
	assert_eq(InputActions.defaults()[&"minimap_zoom_in"], [])
	assert_eq(InputActions.overrides_of(InputActions.defaults()).size(), 0, "nothing to save unbound")
	var merged := InputActions.merged({})
	assert_eq(merged[&"minimap_zoom_out"], [], "stays unbound")


func test_optional_action_binds_and_clears() -> void:
	var table := _table()
	table[&"minimap_zoom_in"] = []
	var r := InputActions.assign(table, &"minimap_zoom_in", 1, KEY_J)
	assert_eq(r["error"], "")
	assert_eq(r["bindings"][&"minimap_zoom_in"], [KEY_J], "a second key with no first becomes the first")
	var taken := InputActions.assign(table, &"minimap_zoom_in", 0, KEY_F)
	assert_true(taken["error"] != "", "an action's only key isn't taken")
	var two: Dictionary = InputActions.assign(r["bindings"], &"minimap_zoom_in", 1, KEY_H)["bindings"]
	assert_eq(two[&"minimap_zoom_in"], [KEY_J, KEY_H])
	var cleared := InputActions.clear_key(two, &"minimap_zoom_in", 0)
	assert_eq(cleared[&"minimap_zoom_in"], [KEY_H], "the second moves up")
	assert_eq(InputActions.clear_key(cleared, &"minimap_zoom_in", 0)[&"minimap_zoom_in"], [],
			"an optional action can be left with no key")
	assert_eq(InputActions.clear_key(_table(), &"jump", 0)[&"jump"], [KEY_SPACE], "a first key stays")
	assert_eq(InputActions.clear_key(_table(), &"move_forward", 1)[&"move_forward"], [KEY_W])


func test_optional_binding_saves_and_merges() -> void:
	var bound: Dictionary = InputActions.assign(InputActions.defaults(), &"minimap_zoom_out", 0, KEY_J)["bindings"]
	var saved := InputActions.overrides_of(bound)
	assert_eq(saved, {"minimap_zoom_out": [KEY_J]})
	assert_eq(InputActions.merged(saved)[&"minimap_zoom_out"], [KEY_J])
	var cleared := InputActions.clear_key(bound, &"minimap_zoom_out", 0)
	assert_eq(InputActions.overrides_of(cleared).size(), 0, "cleared: back to the default")
