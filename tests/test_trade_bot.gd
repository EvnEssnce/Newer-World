extends TestCase
## TradeSystem.bot_should_confirm: when a --bot confirms an open trade (the
## smoke test's trade check depends on it).


func _view(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	return {"mine": mine, "theirs": theirs}


func test_waits_for_its_own_offer_when_it_has_a_resource() -> void:
	assert_false(TradeSystem.bot_should_confirm(_view({}, {7: 1}), true))


func test_confirms_once_its_offer_is_in() -> void:
	assert_true(TradeSystem.bot_should_confirm(_view({3: 1}, {}), true), "a gift counts")
	assert_true(TradeSystem.bot_should_confirm(_view({3: 1}, {7: 1}), true))


func test_with_nothing_to_give_confirms_what_the_other_offers() -> void:
	assert_true(TradeSystem.bot_should_confirm(_view({}, {7: 1}), false))


func test_never_confirms_an_empty_trade() -> void:
	assert_false(TradeSystem.bot_should_confirm(_view({}, {}), false))
