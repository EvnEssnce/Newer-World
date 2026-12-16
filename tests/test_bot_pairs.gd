extends TestCase
## BotPairs: the --bot duel partners, paired off by sorted peer id.


func test_two_bots_pair_with_each_other() -> void:
	assert_eq(BotPairs.partner(700, [300, 700] as Array[int]), 300)
	assert_eq(BotPairs.partner(300, [300, 700] as Array[int]), 700)


func test_pairs_follow_sorted_ids_not_list_order() -> void:
	var peers: Array[int] = [60, 10, 50, 20, 40, 30]
	assert_eq(BotPairs.partner(10, peers), 20)
	assert_eq(BotPairs.partner(20, peers), 10)
	assert_eq(BotPairs.partner(30, peers), 40)
	assert_eq(BotPairs.partner(40, peers), 30)
	assert_eq(BotPairs.partner(50, peers), 60)
	assert_eq(BotPairs.partner(60, peers), 50)


func test_every_partner_names_it_back() -> void:
	var peers: Array[int] = [912, 33, 4501, 77, 1200, 5, 6060, 88]
	for peer in peers:
		var other := BotPairs.partner(peer, peers)
		assert_true(other != 0 and other != peer, "%d has a partner" % peer)
		assert_eq(BotPairs.partner(other, peers), peer)


func test_the_last_of_an_odd_number_has_no_partner() -> void:
	var peers: Array[int] = [30, 10, 20]
	assert_eq(BotPairs.partner(10, peers), 20)
	assert_eq(BotPairs.partner(30, peers), 0)


func test_alone_has_no_partner() -> void:
	assert_eq(BotPairs.partner(42, [] as Array[int]), 0)
	assert_eq(BotPairs.partner(42, [42] as Array[int]), 0)


func test_me_counts_when_not_listed_and_duplicates_and_non_players_are_ignored() -> void:
	assert_eq(BotPairs.partner(20, [10, 10, -3, 0] as Array[int]), 10)
	assert_eq(BotPairs.partner(10, [20, 30, 40] as Array[int]), 20)
