extends TestCase
## Where the lines beside the crosshair go (ActionFeed.place).

const SCREEN := Vector2(1920, 1080)
const BOX := Vector2(200, 60)
const OFFSET := Vector2(56, 0)


func _place(obstacles: Array[Rect2], screen := SCREEN) -> Vector2:
	return ActionFeed.place(BOX, screen, OFFSET, obstacles, 8.0)


func test_it_sits_right_of_the_crosshair_centred_on_it() -> void:
	assert_eq(_place([Rect2(1650, 800, 260, 260)]), Vector2(1016, 510))


func test_it_moves_left_when_a_box_is_in_the_way() -> void:
	assert_eq(_place([Rect2(1200, 300, 260, 400)]), Vector2(704, 510))


func test_it_stays_right_when_neither_side_is_free() -> void:
	assert_eq(_place([Rect2(0, 300, 1920, 400)]), Vector2(1016, 510))


func test_it_moves_left_only_onto_the_screen() -> void:
	assert_eq(_place([], Vector2(500, 300)), Vector2(306, 120), "no room on either side")
