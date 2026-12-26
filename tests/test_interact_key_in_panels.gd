extends TestCase
## The interact key inside the full-screen mouse panels it works in (dialogue,
## Forge), bound to a keyboard key and to a mouse button: a mouse button stops
## at the panel, so the panel has to read it itself (Evan's playtest, 2026-12-26).

const KEYS: Array[int] = [KEY_F, InputActions.MOUSE_CODE_BASE + MOUSE_BUTTON_XBUTTON1]


## Presses the interact key bound to `code` in `viewport`, over its middle.
func _press(viewport: Viewport, code: int) -> void:
	InputMap.action_erase_events(&"pickup")
	InputMap.action_add_event(&"pickup", InputActions.event_for(code))
	var event := InputActions.event_for(code)
	if event is InputEventMouseButton:
		(event as InputEventMouseButton).position = Vector2(viewport.size) / 2.0
	event.set(&"pressed", true)
	viewport.push_input(event)


func _viewport() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	(Engine.get_main_loop() as SceneTree).root.add_child(viewport)
	return viewport


func test_it_moves_a_dialogue_on_and_then_closes_it() -> void:
	InputActions.register()
	for code in KEYS:
		var viewport := _viewport()
		var panel := DialoguePanel.new()
		viewport.add_child(panel)
		panel.show_dialogue({"npc": "test", "name": "Test", "stage": NpcDefs.STAGE_NOTE,
				"lines": ["One line.", "Another line."]})
		var pieces := panel._beats.size()
		assert_true(panel.speaking, "types out")
		for i in pieces:
			_press(viewport, code)
			assert_false(panel.speaking, "%d: finishes piece %d" % [code, i])
			assert_true(panel.visible, "%d: still open at piece %d" % [code, i])
			_press(viewport, code)
			assert_eq(panel.visible, i + 1 < pieces, "%d: after piece %d" % [code, i])
		viewport.free()
	InputActions.register()  # the default keys back


func test_it_closes_the_forge_panel() -> void:
	InputActions.register()
	for code in KEYS:
		var viewport := _viewport()
		var panel := CraftingPanel.new()
		viewport.add_child(panel)
		panel.visible = true
		_press(viewport, code)
		assert_false(panel.visible, "%d closes it" % code)
		viewport.free()
	InputActions.register()  # the default keys back
