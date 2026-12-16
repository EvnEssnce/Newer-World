extends TestCase
## ViewFade: bodies fading in as they come into view and out as ghosts.


func test_fades_in_over_its_duration() -> void:
	var fade := ViewFade.fading_in(0.5)
	assert_eq(fade.alpha(), 0.0)
	fade.step(0.25)
	assert_almost(fade.progress, 0.5, 0.0001)
	assert_almost(fade.alpha(), 0.5, 0.0001, "smoothstep's middle")
	assert_false(fade.shown())
	fade.step(0.3)
	assert_eq(fade.alpha(), 1.0)
	assert_true(fade.shown())
	assert_false(fade.gone())


func test_eases_at_both_ends() -> void:
	var fade := ViewFade.fading_in(1.0)
	fade.step(0.1)
	assert_true(fade.alpha() < 0.1, "slow start")
	fade.step(0.8)
	assert_true(fade.alpha() > 0.9, "slow finish")


func test_fades_out_then_is_gone() -> void:
	var fade := ViewFade.fading_out(0.4)
	assert_eq(fade.alpha(), 1.0)
	fade.step(0.2)
	assert_almost(fade.alpha(), 0.5, 0.0001)
	assert_false(fade.gone())
	fade.step(0.5)
	assert_eq(fade.alpha(), 0.0)
	assert_true(fade.gone())
	assert_false(fade.shown())


func test_a_ghost_coming_back_keeps_its_progress() -> void:
	var ghost := ViewFade.fading_out(1.0)
	ghost.step(0.3)
	var back := ViewFade.fading_in(1.0, ghost.progress)
	assert_almost(back.alpha(), ghost.alpha(), 0.0001, "no flicker")
	back.step(0.3)
	assert_true(back.shown())


func test_zero_seconds_is_at_once() -> void:
	var fade := ViewFade.fading_in(0.0)
	fade.step(0.0)
	assert_true(fade.shown())
	var out := ViewFade.fading_out(0.0)
	out.step(0.0)
	assert_true(out.gone())


func test_negative_delta_does_nothing() -> void:
	var fade := ViewFade.fading_in(1.0)
	fade.step(-1.0)
	assert_eq(fade.progress, 0.0)


func test_when_bodies_fade() -> void:
	assert_true(ViewFade.fades(0.6, false, 0.2, 20.0, 55.0, 30.0), "at the edge of view")
	assert_false(ViewFade.fades(0.6, true, 0.0, 20.0, 55.0, 30.0), "joining: there at once")
	assert_false(ViewFade.fades(0.6, false, 120.0, 20.0, 55.0, 30.0), "the local player teleported")
	assert_false(ViewFade.fades(0.6, false, 0.2, 20.0, 5.0, 30.0), "near: a respawn or teleport")
	assert_false(ViewFade.fades(0.0, false, 0.2, 20.0, 55.0, 30.0), "turned off")
	assert_true(ViewFade.fades(0.6, false, 20.0, 20.0, 30.0, 30.0), "limits included")


func test_multiplies_the_bodys_own_alpha() -> void:
	assert_eq(ViewFade.times(0.18, null), 0.18, "no fade: the veil as is")
	var fade := ViewFade.fading_in(1.0)
	fade.step(0.5)
	assert_almost(ViewFade.times(0.18, fade), 0.09, 0.0001, "veiled and half faded")
	assert_almost(ViewFade.times(1.0, fade), 0.5, 0.0001)
