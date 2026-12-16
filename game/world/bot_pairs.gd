class_name BotPairs
## --bot duel partners (World._bot_input): every playing peer id, sorted, paired
## off in order (1st with 2nd, 3rd with 4th, ...), so with any number of bots
## each one's partner names it back. Every client knows who plays from
## AccountService.names (sent as each peer chooses a character, whatever is in
## view), so they all agree once every bot has joined. Pure.


## The partner of `me` among `peers` (`me` counted whether listed or not), or 0
## when there is none: alone, or the last of an odd number.
static func partner(me: int, peers: Array[int]) -> int:
	var ids: Array[int] = []
	for peer in peers:
		if peer > 0 and not peer in ids:
			ids.append(peer)
	if me > 0 and not me in ids:
		ids.append(me)
	ids.sort()
	var index := ids.find(me)
	if index < 0:
		return 0
	var other := index ^ 1
	return ids[other] if other < ids.size() else 0
