extends TestCase
## Sound and music: the names in data/audio.cfg, what each attack sounds like
## and when, which music plays, and the volumes (game/audio/, client only).


func _rules() -> MusicRules:
	var rules := MusicRules.new()
	rules.battle_after = 3.0
	rules.battle_linger = 4.0
	rules.after_battle = 5.0
	rules.settle = 2.0
	rules.arrive = 1.0
	rules.gap_min = 10.0
	rules.gap_max = 20.0
	return rules


## `seconds` of the same situation, in steps of 0.5 s.
func _run(rules: MusicRules, seconds: float, place: String, in_combat := false,
		boss := false) -> String:
	for i in roundi(seconds * 2.0):
		rules.step(0.5, place, in_combat, boss, false)
	return rules.playing


func test_every_sound_named_in_the_data_has_a_file() -> void:
	assert_eq("\n".join(SoundDefs.current().validate()), "")


## A weapon, ability, creature, projectile or zone added without a line here
## would be silent: it must be listed, even as {} on purpose.
func test_everything_in_the_game_has_a_line() -> void:
	var missing := PackedStringArray()
	for name in DirAccess.get_files_at("res://data"):
		var file := name.get_basename()
		if file.begins_with("weapon_") and not Tuning.has_value("audio", "weapons",
				file.trim_prefix("weapon_")):
			missing.append(file)
		if file.begins_with("enemy_") and not Tuning.has_value("audio", "enemies",
				file.trim_prefix("enemy_")):
			missing.append(file)
		if file.begins_with("weapon_") or file.begins_with("wings_"):
			for section in Tuning.get_sections(file):
				var id := section.trim_prefix("ability_")
				if section.begins_with("ability_") and not Tuning.has_value("audio", "abilities", id):
					missing.append("%s %s" % [file, id])
	for section in Tuning.get_sections("zones"):
		if section.begins_with("zone_") and not Tuning.has_value("audio", "zones",
				section.trim_prefix("zone_")):
			missing.append(section)
	assert_eq(", ".join(missing), "")


func test_every_npc_has_a_motif_file() -> void:
	for section in Tuning.get_sections("npcs"):
		if section.begins_with("npc_"):
			var motif := SoundDefs.current().npc_motif(section.trim_prefix("npc_"))
			assert_true(ResourceLoader.exists(SoundDefs.ROOT + motif + ".ogg"), motif)
	assert_eq(SoundDefs.current().npc_motif("nobody_yet"), "npc/default")


func test_a_sounds_line_overrides_the_defaults() -> void:
	var plain := SoundDefs.make_def("x", {}, 40.0)
	assert_eq([plain.reach, plain.bus, plain.db], [40.0, "Effects", 0.0])
	var loud := SoundDefs.make_def("x", {"range": 90.0, "bus": "Menus", "voices": 2}, 40.0)
	assert_eq([loud.reach, loud.bus, loud.voices], [90.0, "Menus", 2])


func test_a_shot_takes_the_longest_name_it_begins_with() -> void:
	var table := {"arrow": "bow", "knife": "throw", "knife_recall": ""}
	assert_eq(SoundDefs.longest_match("arrow_snare", table), "bow")
	assert_eq(SoundDefs.longest_match("knife_recall", table), "")
	assert_eq(SoundDefs.longest_match("arrows", table), "")


func test_versions_never_repeat() -> void:
	for roll: float in [0.0, 0.3, 0.6, 0.999, 1.0]:
		for last in 4:
			var next := AudioDirector.next_version(last, 4, roll)
			assert_true(next != last and next >= 0 and next < 4)
	assert_eq(AudioDirector.next_version(-1, 1, 1.0), 0)
	assert_eq(AudioDirector.next_version(-1, 3, 1.0), 2)


func test_slider_volumes() -> void:
	assert_almost(AudioDirector.slider_db(1.0), 0.0, 0.001)
	assert_true(AudioDirector.slider_db(0.5) < -11.0 and AudioDirector.slider_db(0.5) > -13.0)


func test_attack_sounds_come_once_and_in_time() -> void:
	var events: Array[AttackSounds.Event] = [
		AttackSounds.Event.new(5, "a"), AttackSounds.Event.new(20, "b")]
	assert_eq(AttackSounds.due(events, 4).size(), 0)
	assert_eq(AttackSounds.due(events, 6)[0].sound, "a")
	assert_eq(AttackSounds.due(events, 7).size(), 0)
	# First seen long after it fell: dropped unheard.
	assert_eq(AttackSounds.due(events, 40).size(), 0)
	assert_true(events.is_empty())


func test_an_ability_strikes_at_each_window_or_as_it_arrives() -> void:
	var flurry := AbilityParams.new()
	flurry.windup_ticks = 10
	flurry.windows = 3
	flurry.window_interval_ticks = 8
	assert_eq(Array(AttackSounds.strike_ticks(flurry)), [6, 14, 22])
	var leap := AbilityParams.new()
	leap.windup_ticks = 10
	leap.dash_end_tick = 30
	assert_eq(Array(AttackSounds.strike_ticks(leap)), [30])


func test_gathering_blows() -> void:
	# Three swings in 6 s, each landing half way through.
	assert_eq(WorldSounds.blows_by(0.9, 6.0, 3, 0.5), 0)
	assert_eq(WorldSounds.blows_by(1.0, 6.0, 3, 0.5), 1)
	assert_eq(WorldSounds.blows_by(3.1, 6.0, 3, 0.5), 2)
	assert_eq(WorldSounds.blows_by(9.0, 6.0, 3, 0.5), 3)
	assert_eq(WorldSounds.blows_by(1.0, 0.0, 3, 0.5), 0)


func test_the_ground_underfoot() -> void:
	assert_eq(WorldSounds.strongest(PackedFloat32Array([0.2, 0.1, 0.0, 0.0, 0.0, 0.7])), "frost")
	assert_eq(WorldSounds.strongest(PackedFloat32Array([0.0, 1.0, 0.0, 0.0, 0.0, 0.0])), "dirt")


func test_hit_outcomes() -> void:
	assert_eq(WorldSounds.outcome_sound(World.HIT_BLOCKED, false), "block")
	assert_eq(WorldSounds.outcome_sound(World.HIT_CRITICAL, true), "crit")
	assert_eq(WorldSounds.outcome_sound(World.HIT_CRITICAL, false), "")
	assert_eq(WorldSounds.outcome_sound(World.HIT_DAMAGED, true), "")


func test_a_places_music_plays_then_rests() -> void:
	var rules := _rules()
	assert_eq(rules.step(0.5, "menu", false, false, false), "menu")
	# Into the game: the menu's stops at once and the place's starts.
	assert_eq(_run(rules, 3.0, "town"), "town")
	assert_eq(rules.step(0.5, "town", false, false, true, 0.0), "")
	assert_eq(_run(rules, 8.0, "town"), "")
	assert_eq(_run(rules, 3.0, "town"), "town")


func test_a_border_crossed_briefly_changes_nothing() -> void:
	var rules := _rules()
	_run(rules, 3.0, "town")
	assert_eq(_run(rules, 1.0, "ashvale"), "town")
	assert_eq(_run(rules, 5.0, "town"), "town")
	assert_eq(_run(rules, 4.0, "ashvale"), "ashvale")


func test_battle_music_waits_for_a_real_fight() -> void:
	var rules := _rules()
	_run(rules, 3.0, "ashvale")
	assert_eq(_run(rules, 2.0, "ashvale", true), "ashvale")
	assert_eq(_run(rules, 2.0, "ashvale", true), "battle")
	assert_eq(_run(rules, 3.0, "ashvale"), "battle")  # lingers
	assert_eq(_run(rules, 1.0, "ashvale", true), "battle")
	assert_eq(_run(rules, 4.5, "ashvale"), "")
	assert_eq(_run(rules, 6.0, "ashvale"), "ashvale")


func test_leaving_a_fights_place_keeps_its_quiet() -> void:
	var rules := _rules()
	_run(rules, 3.0, "ashvale")
	_run(rules, 5.0, "ashvale", true)
	assert_eq(_run(rules, 4.5, "town"), "")
	assert_eq(_run(rules, 3.0, "town"), "", "the 5 s after a battle, not the 1 s of a new place")
	assert_eq(_run(rules, 4.0, "town"), "town")


func test_a_boss_has_its_own_music_at_once() -> void:
	var rules := _rules()
	_run(rules, 3.0, "ashvale")
	assert_eq(rules.step(0.5, "ashvale", true, true, false), "boss")
	# Back to character select mid-fight: the menu's music, not the fight's.
	assert_eq(_run(rules, 1.0, "menu"), "menu")


func test_quest_sounds() -> void:
	assert_eq(UiSounds.quest_sound({"a": 0}, {"a": 0}, false), "")
	assert_eq(UiSounds.quest_sound({"a": 0}, {"a": 1}, false), "quest_step")
	assert_eq(UiSounds.quest_sound({"a": 0}, {"a": 1, "b": 0}, false), "quest_accept")
	assert_eq(UiSounds.quest_sound({"a": 0}, {"b": 0}, true), "quest_complete")


## Game code calls Sfx everywhere, on the server too: without a director it
## must do nothing.
func test_sfx_is_silent_without_a_director() -> void:
	assert_true(Sfx.director == null)
	Sfx.play("ui_click")
	Sfx.play_at("slam", Vector3.ZERO)
	Sfx.sting("level_up")
	Sfx.hit(1, null, World.HIT_DAMAGED)
	Sfx.zone(null, null, 0)
	Sfx.volumes_changed()


## A river that hasn't come back yet (StoryWorld) makes no sound: WorldSounds
## leaves dry streams out.
func test_a_dry_stream_is_told_apart() -> void:
	var shape := TerrainShape.new()
	assert_false(shape.is_stream_dry(0))
	shape.set_stream_dry(0, true)
	assert_true(shape.is_stream_dry(0))
	shape.set_stream_dry(0, false)
	assert_false(shape.is_stream_dry(0))
