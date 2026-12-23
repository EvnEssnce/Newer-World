class_name MusicRules
extends RefCounted
## Which piece of music should be playing: a place's own, played once and then
## left quiet for a while, or a fight's, which takes over once a fight has
## lasted and lets go a little after it ends. Pure logic, unit tested
## (tests/test_audio.gd); MusicPlayer does the playing.

## Places that never wait to settle in: the start screens.
const MENU := "menu"

var battle_after := 6.0
var battle_linger := 5.0
var after_battle := 14.0
var settle := 4.0
var arrive := 5.0
var gap_min := 35.0
var gap_max := 80.0

## What plays now: a place id, "battle", "boss" or "" (quiet).
var playing := ""

var _place := ""
var _next_place := ""
var _settled := 0.0
var _wait := 0.0
var _fighting := 0.0
var _calm := 0.0


## One step of `delta` s. `place`: where the player is; `finished`: the piece
## that was playing has ended by itself; `roll` 0..1 picks the quiet's length.
func step(delta: float, place: String, in_combat: bool, boss: bool, finished: bool,
		roll := 0.5) -> String:
	if in_combat or boss:
		_fighting += delta
		_calm = 0.0
	else:
		_fighting = 0.0
		_calm += delta
	if place == MENU:  # no fight reaches the start screens
		_fighting = 0.0
		_calm = battle_linger
	var fight := playing in ["battle", "boss"]
	if boss and place != MENU:
		playing = "boss"
		return playing
	if fight:
		if _calm >= battle_linger:
			playing = ""
			_wait = after_battle
		return playing
	if in_combat and _fighting >= battle_after:
		playing = "battle"
		return playing

	if place != _next_place:
		_next_place = place
		_settled = 0.0
	_settled += delta
	if _next_place != _place and (_place in ["", MENU] or place == MENU or _settled >= settle):
		_wait = 0.0 if place == MENU or _place.is_empty() \
				else maxf(arrive, minf(_wait, after_battle))  # a fight's quiet isn't cut short
		_place = _next_place
		playing = ""
	if finished and not playing.is_empty():
		playing = ""
		_wait = lerpf(gap_min, gap_max, roll)
	if playing.is_empty() and not _place.is_empty():
		_wait -= delta
		if _wait <= 0.0:
			playing = _place
	return playing
