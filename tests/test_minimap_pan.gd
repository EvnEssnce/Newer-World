extends TestCase
## MinimapPan: the minimap dragged off you and back.

const MAP := Rect2(-400, -600, 800, 800)
const HERE := Vector2(10, -100)


func _dragged() -> MinimapPan:
	var pan := MinimapPan.new()
	pan.press()
	pan.drag_by(Vector2(20, 0), HERE, MAP, 50.0, 0.0, 2.0)
	return pan


func test_centred_on_you_until_dragged() -> void:
	var pan := MinimapPan.new()
	assert_eq(pan.centre(HERE), HERE)
	pan.press()
	assert_false(pan.panned, "a press alone doesn't pan")
	pan.drag_by(Vector2.ZERO, HERE, MAP, 50.0, 0.0, 2.0)
	assert_false(pan.panned, "nor a zero move")
	pan.drag_by(Vector2(20, 0), HERE, MAP, 50.0, 0.0, 2.0)
	assert_true(pan.panned)
	assert_almost_vec(pan.centre(HERE), HERE - Vector2(10, 0), "panned from where you stand")


func test_moving_without_a_press_does_nothing() -> void:
	var pan := MinimapPan.new()
	pan.drag_by(Vector2(20, 0), HERE, MAP, 50.0, 0.0, 2.0)
	assert_false(pan.panned)


func test_capturing_the_mouse_centres_on_you() -> void:
	var pan := _dragged()
	pan.release()
	pan.step(0.1, true, 5.0)
	assert_false(pan.panned)
	assert_eq(pan.centre(HERE), HERE)


func test_returns_after_the_idle_time_but_not_while_dragging() -> void:
	var pan := _dragged()
	pan.step(10.0, false, 5.0)
	assert_true(pan.panned, "held: no return")
	pan.release()
	pan.step(4.9, false, 5.0)
	assert_true(pan.panned, "not yet")
	pan.step(0.2, false, 5.0)
	assert_false(pan.panned, "back after 5 s")


func test_a_drag_restarts_the_idle_time() -> void:
	var pan := _dragged()
	pan.release()
	pan.step(4.0, false, 5.0)
	pan.press()
	pan.drag_by(Vector2(2, 0), HERE, MAP, 50.0, 0.0, 2.0)
	pan.release()
	pan.step(4.0, false, 5.0)
	assert_true(pan.panned)


func test_zero_return_time_never_returns_by_time() -> void:
	var pan := _dragged()
	pan.release()
	pan.step(1000.0, false, 0.0)
	assert_true(pan.panned)


func test_reset_centres_on_you() -> void:
	var pan := _dragged()
	pan.reset()
	assert_false(pan.panned)
	assert_false(pan.dragging)


func assert_almost_vec(actual: Vector2, expected: Vector2, message: String = "") -> void:
	assert_true(actual.distance_to(expected) < 0.001, "%s: got %s, expected %s" % [message, actual, expected])
