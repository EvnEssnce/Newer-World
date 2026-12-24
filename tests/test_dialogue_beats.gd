extends TestCase
## DialogueBeats (what an NPC says, cut into pieces), and the dialogue data
## itself: greetings that follow the story, and each NPC's class and weapon.


func test_short_text_stays_whole() -> void:
	assert_eq(DialogueBeats.split("Mind the step.", 40), PackedStringArray(["Mind the step."]))
	assert_eq(DialogueBeats.split("  ", 40), PackedStringArray())
	assert_eq(DialogueBeats.split("One. Two. Three.", 0).size(), 1, "0 = never cut")


func test_long_text_is_cut_between_sentences_and_loses_nothing() -> void:
	var text := "Careful. Careful! Drip that on my floor and you're scrubbing it. In the hearth. There. Go on."
	var beats := DialogueBeats.split(text, 40)
	assert_true(beats.size() > 1)
	assert_eq(" ".join(beats), text)
	for beat in beats:
		assert_true(beat[beat.length() - 1] in [".", "!", "?"], beat)


func test_an_ellipsis_before_a_small_letter_isnt_an_end() -> void:
	assert_eq(DialogueBeats.split("So many sheaves... that's a count. Go.", 5),
			PackedStringArray(["So many sheaves... that's a count.", "Go."]))


func test_letters_come_out_over_time() -> void:
	assert_eq(DialogueBeats.letters_out(10, 0.0, 20.0), 0)
	assert_eq(DialogueBeats.letters_out(10, 0.25, 20.0), 5)
	assert_eq(DialogueBeats.letters_out(10, 9.0, 20.0), 10)
	assert_eq(DialogueBeats.letters_out(10, 0.0, 0.0), 10, "0 = all at once")


func test_greetings_take_turns() -> void:
	var lines := PackedStringArray(["a", "b"])
	assert_eq(DialogueBeats.greeting(lines, 0), "a")
	assert_eq(DialogueBeats.greeting(lines, 3), "b")
	assert_eq(DialogueBeats.greeting(PackedStringArray(), 3), "")


func test_greetings_change_as_the_story_moves() -> void:
	var def := NpcDefs.NpcDef.new()
	def.lines = PackedStringArray(["Before."])
	def.lines_after = {"first": PackedStringArray(["After one."]), "second": PackedStringArray(["After two."])}
	assert_eq(def.lines_for(PackedStringArray()), PackedStringArray(["Before."]))
	assert_eq(def.lines_for(PackedStringArray(["first"])), PackedStringArray(["After one."]))
	assert_eq(def.lines_for(PackedStringArray(["first", "second"])), PackedStringArray(["After two."]))


func test_the_real_npcs_have_a_class_its_weapon_and_known_quests() -> void:
	var defs := NpcDefs.from_tuning()
	var quests := QuestDefs.from_tuning()
	for id: String in defs.npcs:
		var npc: NpcDefs.NpcDef = defs.npcs[id]
		var class_def := ClassDef.for_id(npc.class_id)
		assert_true(class_def != null, "%s: class '%s'" % [id, npc.class_id])
		if class_def:
			assert_true(class_def.weapons.has(npc.weapon), "%s: a %s holds a %s" % [id, npc.class_id, npc.weapon])
		assert_true(npc.body in ["male", "female"], id)
		assert_true(npc.lines.size() >= 2, "%s: greetings take turns" % id)
		for quest_id: String in npc.lines_after:
			assert_true(quests.get_quest(quest_id) != null, "%s: lines_after names '%s'" % [id, quest_id])


func test_every_weapon_has_a_model_an_npc_can_hold() -> void:
	for weapon in PlayerParams.current().weapons:
		assert_true(NpcWeapons.has(weapon), weapon)
		var held := NpcWeapons.build(weapon)
		assert_true(held.size() >= 1, weapon)
		for part in held:
			assert_true(part.pivot != null and part.pivot.get_parent() == null, weapon)
			if part.pivot:
				part.pivot.free()


func test_a_staff_stands_upright_in_any_hand() -> void:
	var grip := CharacterModel.grip(CharacterModel.Grip.HILT, true)
	var hand := Transform3D(Basis.from_euler(Vector3(0.7, 1.1, -0.4)), Vector3(0.3, 1.0, 0.1))
	var up := NpcWeapons.placed(grip, hand, NpcWeapons.Rest.UPRIGHT)
	assert_almost((-up.basis.z.normalized()).y, 1.0, 0.01, "points up")
	var down := NpcWeapons.placed(grip, hand, NpcWeapons.Rest.HEAD_DOWN)
	assert_almost((-down.basis.z.normalized()).y, -1.0, 0.01, "head down")
	assert_eq(NpcWeapons.placed(grip, hand, NpcWeapons.Rest.HELD), hand * grip)
