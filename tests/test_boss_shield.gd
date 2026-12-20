extends TestCase
## A boss's shield tied to living adds (BossShield; the Rime Warden and its
## Gloamwardens): warded while a warder lives, broken for the rest of a fight
## once they all fall, re-armed when the boss is idle again; the [shield]
## section's checks; enemy casts placed at the target (EnemyCasts.placement);
## and the real Rime Warden's kind file.


func test_warded_while_any_warder_lives() -> void:
	var shield := BossShield.new()
	assert_true(shield.step(2, true), "idle with both warders: warded")
	assert_true(shield.step(2, false), "fighting with both")
	assert_true(shield.step(1, false), "one left still wards it")
	assert_false(shield.broken)


func test_unwarded_once_every_warder_falls_in_a_fight() -> void:
	var shield := BossShield.new()
	shield.step(1, false)
	assert_false(shield.step(0, false), "the last warder fell: the shield breaks")
	assert_true(shield.broken)
	assert_false(shield.step(2, false), "warders respawning mid-fight don't re-ward it")
	assert_false(shield.step(1, false))


func test_idle_again_re_arms_it() -> void:
	var shield := BossShield.new()
	shield.step(0, false)
	assert_true(shield.broken)
	assert_false(shield.step(0, true), "idle (walked home) with no warder: still unwarded")
	assert_false(shield.broken, "but re-armed")
	assert_true(shield.step(1, true), "a warder back while it is idle wards it again")
	assert_true(shield.step(1, false), "and through the next fight")


func test_warders_killed_while_it_idles_leave_it_open_until_one_returns() -> void:
	var shield := BossShield.new()
	assert_false(shield.step(0, true), "no warder: never warded")
	assert_false(shield.step(0, false), "pulled with them dead: open")
	assert_true(shield.broken)


func test_just_broke_only_in_a_fight() -> void:
	assert_true(BossShield.just_broke(true, false, false))
	assert_false(BossShield.just_broke(true, false, true), "idle: not a break worth a feed line")
	assert_false(BossShield.just_broke(false, false, false))
	assert_false(BossShield.just_broke(true, true, false))


func test_shield_problems() -> void:
	var known := func(id: String) -> bool: return id in ["warden", "rime_shield"]
	var def := BossShield.Def.new()
	def.warder_kind = "warden"
	def.status = "rime_shield"
	assert_eq(BossShield.problems(def, known, known).size(), 0)
	assert_eq(BossShield.problems(null, known, known).size(), 0, "no [shield] is fine")
	def.warder_kind = "nobody"
	assert_eq(BossShield.problems(def, known, known).size(), 1)
	def.warder_kind = "warden"
	def.status = ""
	assert_eq(BossShield.problems(def, known, known).size(), 1, "a shield needs a status to show")
	def.status = "unknown"
	assert_eq(BossShield.problems(def, known, known).size(), 1)


func test_cast_placement() -> void:
	var at_feet := EnemyCasts.Cast.new()
	at_feet.zone = "nova"
	var at_target := EnemyCasts.Cast.new()
	at_target.zone = "ring"
	at_target.at = EnemyCasts.AT_TARGET
	var casts: Array[EnemyCasts.Cast] = [at_feet, at_target]
	assert_eq(EnemyCasts.placement(casts, "nova"), EnemyCasts.AT_SELF)
	assert_eq(EnemyCasts.placement(casts, "ring"), EnemyCasts.AT_TARGET)
	assert_eq(EnemyCasts.placement(casts, "other"), EnemyCasts.AT_SELF, "unknown: at its feet")
	at_feet.at = "somewhere"
	var bad := EnemyCasts.problems(casts)
	var found := false
	for problem in bad:
		found = found or problem.contains("at must be")
	assert_true(found, str(bad))


func test_the_real_rime_warden() -> void:
	var params := EnemyParams.for_kind("rime_warden")
	assert_eq(params.validate(ItemDatabase.current()).size(), 0, str(params.validate(ItemDatabase.current())))
	assert_true(params.shield != null, "it has a [shield]")
	assert_eq(params.shield.warder_kind, "warden")
	var defs := StatusDefs.current()
	var status := defs.get_def(defs.index_of(params.shield.status))
	assert_true(status != null and status.marker_color.a > 0.0, "players see the shield (a ring)")
	assert_eq(status.category, "buff")
	assert_true(status.force_immune and status.stagger_immune and status.cc_immune,
			"shielded: no pushes, staggers or crowd control")
	var target_cast := false
	for cast in params.casts:
		target_cast = target_cast or cast.at == EnemyCasts.AT_TARGET
	assert_true(target_cast, "frost rings at its target's feet")
	assert_true(params.gear_score >= 200 and params.gear_score <= 299, "tier 2's band")
	assert_eq(EnemyParams.for_kind("warden").shield, null, "ordinary kinds have none")
