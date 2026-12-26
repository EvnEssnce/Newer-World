class_name InputActions
## Gameplay key bindings, registered in code so they live in one readable place
## instead of the project.godot input map. KEY_BINDINGS are the defaults; the
## player can rebind keys in the settings panel (O), saved as overrides in
## PlayerSettings and applied here (`register`, `apply`). Hints that name a key
## read it with `key_label(action)`. The rebinding rules (`merged`, `assign`)
## are pure, unit tested (tests/test_key_bindings.gd). Left and right click
## (attack, block) are fixed; the side mouse buttons (Mouse 4 and 5) can be
## bound like keys: in a binding they are `mouse_code(button)`, past every
## keycode, so one list of ints holds both (and saves as before).

const KEY_BINDINGS: Dictionary[StringName, Array] = {
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"jump": [KEY_SPACE],
	&"dodge": [KEY_SHIFT],
	# Weapon abilities in slots 1-3, the two Wing abilities, and swapping between
	# the two equipped weapons. 1-9 are reserved for consumables and the like:
	# don't bind them to anything else.
	&"ability_1": [KEY_Q],
	&"ability_2": [KEY_E],
	&"ability_3": [KEY_R],
	&"wing_1": [KEY_Z],
	&"wing_2": [KEY_C],
	&"swap_weapon": [KEY_X],
	&"toggle_mastery": [KEY_K],
	# Loot (LootSystem): pick up your drops in reach, open the inventory.
	&"pickup": [KEY_F],
	&"toggle_inventory": [KEY_I],
	# Tradeskills panel (TradeskillSystem).
	&"toggle_tradeskills": [KEY_P],
	# The quest log (QuestLogPanel; the tracker on the right is always on).
	&"toggle_quest_log": [KEY_J],
	# The journal: places, lore pages, first-time bonuses (JournalPanel).
	&"toggle_journal": [KEY_H],
	# The full map (MapPanel; the minimap is always on).
	&"toggle_map": [KEY_M],
	# Zoom the full map while it's open (the mouse wheel does too).
	&"map_zoom_in": [KEY_EQUAL, KEY_KP_ADD],
	&"map_zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
	# Centre the full map on you again after dragging or zooming it elsewhere.
	&"map_center": [KEY_HOME],
	# Zoom the corner minimap one step (data/minimap.cfg zoom_steps; saved like
	# the O panel's Minimap zoom). No default key (optional: the player binds one
	# in O, Keys, and can clear it again with a right click).
	&"minimap_zoom_in": [],
	&"minimap_zoom_out": [],
	# Player settings (SettingsPanel): UI scale, minimap turning.
	&"toggle_settings": [KEY_O],
	# Recall to the nearest town (RecallSystem).
	&"recall": [KEY_B],
	&"toggle_hitboxes": [KEY_F3],
	# The keybinds list on the HUD (KeybindsPanel).
	&"toggle_keybinds": [KEY_F1],
	# Party (PartySystem). Invite/kick target the player nearest the crosshair.
	&"party_invite": [KEY_T],
	&"party_accept": [KEY_Y],
	&"party_decline": [KEY_N],
	&"party_leave": [KEY_L],
	&"party_kick": [KEY_DELETE],
	# Trade (TradeSystem): ask the player nearest the crosshair. A request is
	# answered with party_accept / party_decline while no party invite waits.
	&"trade_request": [KEY_G],
}

const MOUSE_BINDINGS: Dictionary[StringName, Array] = {
	# Tap for a light attack, hold for a heavy attack.
	&"attack": [MOUSE_BUTTON_LEFT],
	&"block": [MOUSE_BUTTON_RIGHT],
}


## Readable names for the Keys list in the settings panel (O), in its order.
const ACTION_NAMES: Dictionary[StringName, String] = {
	&"move_forward": "Move forward",
	&"move_back": "Move back",
	&"move_left": "Move left",
	&"move_right": "Move right",
	&"jump": "Jump",
	&"dodge": "Dodge",
	&"ability_1": "Ability 1",
	&"ability_2": "Ability 2",
	&"ability_3": "Ability 3",
	&"wing_1": "Wing ability 1",
	&"wing_2": "Wing ability 2",
	&"swap_weapon": "Swap weapon",
	&"pickup": "Interact (pick up, gather, use)",
	&"toggle_inventory": "Inventory",
	&"toggle_mastery": "Mastery trees",
	&"toggle_tradeskills": "Tradeskills",
	&"toggle_quest_log": "Quest log",
	&"toggle_journal": "Journal",
	&"toggle_map": "Map",
	&"map_zoom_in": "Map zoom in",
	&"map_zoom_out": "Map zoom out",
	&"map_center": "Map: centre on you",
	&"minimap_zoom_in": "Minimap zoom in",
	&"minimap_zoom_out": "Minimap zoom out",
	&"toggle_settings": "Settings",
	&"recall": "Recall to town",
	&"party_invite": "Party invite",
	&"party_accept": "Party join",
	&"party_decline": "Party decline",
	&"party_leave": "Party leave",
	&"party_kick": "Party kick",
	&"trade_request": "Trade (player at crosshair)",
	&"toggle_hitboxes": "Hitboxes",
	&"toggle_keybinds": "Keybinds list",
}

## Keys an action can never take: 1-9 (kept for consumables) and Esc (frees
## the mouse and closes panels: Godot's ui_cancel).
const RESERVED_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7,
		KEY_8, KEY_9, KEY_ESCAPE]
## Mouse buttons an action can take in place of a key (the side buttons, shown
## as Mouse 4 and Mouse 5).
const BINDABLE_MOUSE: Array[MouseButton] = [MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]
## A mouse button in a binding is this plus its MouseButton index: far past
## any keycode (modifier masks included), so the two never meet.
const MOUSE_CODE_BASE := 1 << 32
## Keys per action the settings panel offers (a primary and a second one).
const MAX_KEYS := 2
## How a key token starts (key_token, fill_keys).
const KEY_TOKEN_START := "{key:"

## Moves on every apply(): labels built from the bindings (HUD slots, the F1
## list) rebuild when it changes.
static var version := 0
## The bindings in use (action -> physical keycodes), after the player's overrides.
static var _current: Dictionary = {}


## Adds every action to the InputMap: the mouse buttons and the keys, with
## `overrides` (PlayerSettings.key_overrides, action -> keycodes) on top.
static func register(overrides: Dictionary = {}) -> void:
	for action: StringName in MOUSE_BINDINGS:
		for button: MouseButton in MOUSE_BINDINGS[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			_add(action, event)
	apply(merged(overrides))


## Puts `bindings` (action -> keycodes and mouse codes) into the InputMap,
## replacing each action's keys and side mouse buttons; attack and block's
## mouse buttons stay.
static func apply(bindings: Dictionary) -> void:
	for action: StringName in KEY_BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for event in InputMap.action_get_events(action):
			if event is InputEventKey or (event is InputEventMouseButton
					and BINDABLE_MOUSE.has((event as InputEventMouseButton).button_index)):
				InputMap.action_erase_event(action, event)
		for key: int in bindings.get(action, KEY_BINDINGS[action]):
			InputMap.action_add_event(action, event_for(key))
	_current = bindings.duplicate(true)
	version += 1


## The InputMap event for a binding's int: a side mouse button for a
## mouse_code, else a physical key.
static func event_for(code: int) -> InputEvent:
	if is_mouse_code(code):
		var button := InputEventMouseButton.new()
		button.button_index = mouse_button_of(code)
		return button
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	return event


## A mouse button as a binding's int (MOUSE_CODE_BASE + its index).
static func mouse_code(button: MouseButton) -> int:
	return MOUSE_CODE_BASE + int(button)


static func is_mouse_code(code: int) -> bool:
	return code > MOUSE_CODE_BASE and code < MOUSE_CODE_BASE + 256


## The MouseButton of a mouse_code (MOUSE_BUTTON_NONE for a key).
static func mouse_button_of(code: int) -> MouseButton:
	return (code - MOUSE_CODE_BASE) as MouseButton if is_mouse_code(code) else MOUSE_BUTTON_NONE


## Whether an action may take `code`: a key that isn't reserved (1-9, Esc) or
## a side mouse button (left and right click belong to attack and block).
static func is_bindable(code: int) -> bool:
	if is_mouse_code(code):
		return BINDABLE_MOUSE.has(mouse_button_of(code))
	return code > 0 and code < MOUSE_CODE_BASE and not is_reserved(code)


static func _add(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_add_event(action, event)


## The bindings in use (the defaults before apply()).
static func current() -> Dictionary:
	return _current if not _current.is_empty() else defaults()


## A copy of KEY_BINDINGS as action -> Array of ints.
static func defaults() -> Dictionary:
	var out := {}
	for action: StringName in KEY_BINDINGS:
		out[action] = Array(KEY_BINDINGS[action]).map(func(k: Variant) -> int: return int(k))
	return out


## The defaults with `overrides` (action name -> keycodes) on top. Unknown
## actions, reserved keys, non-ints, repeats and keys past MAX_KEYS are
## dropped; an override left empty keeps the default. A key an override took
## leaves any default action that had it (one that would be left with no key
## keeps it).
static func merged(overrides: Dictionary) -> Dictionary:
	var out := defaults()
	var taken := {}
	var overridden := {}
	for name: Variant in overrides:
		var action := StringName(str(name))
		if not KEY_BINDINGS.has(action) or not overrides[name] is Array:
			continue
		var keys: Array = []
		for key: Variant in overrides[name]:
			if not (key is int or key is float):
				continue
			var k := int(key)
			if not is_bindable(k) or keys.has(k) or taken.has(k) or keys.size() >= MAX_KEYS:
				continue
			keys.append(k)
		if keys.is_empty():
			continue
		out[action] = keys
		overridden[action] = true
		for k: int in keys:
			taken[k] = action
	for action: StringName in out:
		if overridden.has(action):
			continue
		var left: Array = (out[action] as Array).filter(func(k: int) -> bool: return not taken.has(k))
		if not left.is_empty():
			out[action] = left
	return out


## The actions whose keys differ from the defaults, action name (String) ->
## keycodes: what PlayerSettings saves.
static func overrides_of(bindings: Dictionary) -> Dictionary:
	var out := {}
	var base := defaults()
	for action: StringName in base:
		var keys: Array = bindings.get(action, base[action])
		if keys != base[action]:
			out[String(action)] = keys.duplicate()
	return out


static func is_reserved(key: int) -> bool:
	return RESERVED_KEYS.has(key)


## The action holding `key` in `bindings` (&"" if none).
static func action_with(bindings: Dictionary, key: int) -> StringName:
	for action: StringName in bindings:
		if (bindings[action] as Array).has(key):
			return action
	return &""


## Every action holding `key` in `bindings` (one after assign(); a hand-edited
## settings file could repeat a key).
static func actions_with(bindings: Dictionary, key: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for action: StringName in bindings:
		if (bindings[action] as Array).has(key):
			out.append(action)
	return out


## The key just pressed to rebind (O, Keys) must not reach the game: Input
## already counted it as a press of every action it was bound to (`before`,
## the bindings when it went down) by the time the panel sees it, and World
## polls those (jump, dodge, abilities...). Releasing them drops the press,
## and also keeps an action from staying held once the key belongs to another
## (its key-up would only release the new one). The new action never saw the
## press, so nothing fires until the key is pressed again.
static func release_key(key: int, before: Dictionary) -> void:
	for action in actions_with(before, key):
		if InputMap.has_action(action):
			Input.action_release(action)


## Text with `{key:<action>}` tokens (key_token) replaced by `label`'s name for
## that action's key (key_label when `label` is left empty; "?" for an action
## with no key): the server writes notices with tokens, since only the client
## knows its own bindings. A token with no closing brace stays as it is.
static func fill_keys(text: String, label := Callable()) -> String:
	if not label.is_valid():
		label = key_label
	var out := text
	var at := out.find(KEY_TOKEN_START)
	while at >= 0:
		var end := out.find("}", at)
		if end < 0:
			break
		var action := out.substr(at + KEY_TOKEN_START.length(), end - at - KEY_TOKEN_START.length())
		var shown: String = label.call(StringName(action))
		out = out.substr(0, at) + shown + out.substr(end + 1)
		at = out.find(KEY_TOKEN_START, at + shown.length())
	return out


## The token fill_keys turns into `action`'s key ("{key:toggle_inventory}").
static func key_token(action: StringName) -> String:
	return "%s%s}" % [KEY_TOKEN_START, action]


## Binds `key` as `action`'s key number `slot` (0 = primary, 1 = second).
## Returns {"bindings": the new table (a copy; unchanged on an error),
## "error": "" or why not, "swapped": the other action that gave the key up
## (&"" if none)}. A key another action has is swapped: that action takes the
## key `action` had in this slot, or loses it if there was none (refused when
## it was that action's only key). A key the action has in its other slot
## trades places with this one.
static func assign(bindings: Dictionary, action: StringName, slot: int, key: int) -> Dictionary:
	var result := {"bindings": bindings, "error": "", "swapped": &""}
	if not bindings.has(action) or slot < 0 or slot >= MAX_KEYS:
		result["error"] = "Unknown key slot."
		return result
	if key == KEY_ESCAPE:
		result["error"] = "Esc is fixed: it frees the mouse and closes panels."
		return result
	if is_reserved(key):
		result["error"] = "1-9 are kept for consumables."
		return result
	if is_mouse_code(key) and not is_bindable(key):
		result["error"] = "Left and right click are fixed: attack and block."
		return result
	if not is_bindable(key):
		result["error"] = "That key can't be bound."
		return result
	var out := bindings.duplicate(true)
	var mine: Array = out[action]
	slot = mini(slot, mine.size())  # a second key with no first one becomes the first
	var old: int = mine[slot] if slot < mine.size() else 0
	if old == key:
		result["bindings"] = out
		return result
	var mine_at := mine.find(key)
	if mine_at >= 0:  # the action's other slot: trade places
		mine[mine_at] = old
		mine[slot] = key
		result["bindings"] = out
		return result
	var other := action_with(out, key)
	if other != &"":
		var theirs: Array = out[other]
		var at := theirs.find(key)
		if old != 0:
			theirs[at] = old
		elif theirs.size() > 1:
			theirs.remove_at(at)
		else:
			result["error"] = "%s is %s's only key." % [key_text(key), ACTION_NAMES.get(other, String(other))]
			return result
		result["swapped"] = other
	if slot < mine.size():
		mine[slot] = key
	else:
		mine.append(key)
	result["bindings"] = out
	return result


## Clears `action`'s second key (the first can't be cleared: every action keeps one).
static func clear_second(bindings: Dictionary, action: StringName) -> Dictionary:
	var out := bindings.duplicate(true)
	if out.has(action) and (out[action] as Array).size() > 1:
		(out[action] as Array).resize(1)
	return out


## An optional action: no default key (KEY_BINDINGS []), so it may be left
## with none (the minimap zoom keys).
static func is_optional(action: StringName) -> bool:
	return KEY_BINDINGS.has(action) and (KEY_BINDINGS[action] as Array).is_empty()


## Clears `action`'s key number `slot`: the second key of any action
## (clear_second), either key of an optional one (its second moves up). Every
## other action keeps its first key.
static func clear_key(bindings: Dictionary, action: StringName, slot: int) -> Dictionary:
	if slot != 0 or not is_optional(action):
		return clear_second(bindings, action) if slot == 1 else bindings.duplicate(true)
	var out := bindings.duplicate(true)
	if out.has(action) and not (out[action] as Array).is_empty():
		(out[action] as Array).remove_at(0)
	return out


## An action's first key as shown ("Q", "Space", "Delete"; "?" if it has none),
## from the bindings in use: every on-screen hint that names a key uses it.
static func key_label(action: StringName) -> String:
	var names := key_labels(action)
	return names[0] if not names.is_empty() else "?"


## Every key of an action, as shown.
static func key_labels(action: StringName) -> PackedStringArray:
	var names := PackedStringArray()
	for key: int in current().get(action, []):
		names.append(key_text(key))
	return names


## A physical keycode's name on this keyboard's layout (AZERTY's A for Q), or
## a side mouse button's ("Mouse 4", "Mouse 5").
static func key_text(key: int) -> String:
	if is_mouse_code(key):
		return mouse_text(mouse_button_of(key))
	var shown := key
	if DisplayServer.get_name() != "headless":
		var layout := int(DisplayServer.keyboard_get_keycode_from_physical(key as Key))
		if layout != 0:
			shown = layout
	return OS.get_keycode_string(shown as Key)


## A mouse button's name: the side buttons as players count them (Mouse 4, 5).
static func mouse_text(button: MouseButton) -> String:
	match button:
		MOUSE_BUTTON_LEFT:
			return "Left click"
		MOUSE_BUTTON_RIGHT:
			return "Right click"
		MOUSE_BUTTON_MIDDLE:
			return "Middle click"
		MOUSE_BUTTON_XBUTTON1:
			return "Mouse 4"
		MOUSE_BUTTON_XBUTTON2:
			return "Mouse 5"
	return "Mouse %d" % int(button)
