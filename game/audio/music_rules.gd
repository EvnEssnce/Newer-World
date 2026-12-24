class_name MusicRules
extends RefCounted
## Which piece of music should be playing: a place's own, played once and then
## left quiet for a while, or a boss's, which takes over at once and lets go a
## little after its fight ends. Ordinary fights change nothing. Pure logic, unit
## tested (tests/test_audio.gd); MusicPlayer does the playing.

## Places that never wait to settle in: the start screens.
const MENU := "menu"

var boss_linger := 5.0
var after_boss := 14.0
var settle := 4.0
var arrive := 5.0
var gap_min := 35.0
var gap_max := 80.0

## What plays now: a place id, a boss's piece or "" (quiet).
var playing := ""
## Whether `playing` is a boss's piece.
var fight := false

var _place := ""
var _next_place := ""
var _settled := 0.0
var _wait := 0.0
var _calm := 0.0


## One step of `delta` s. `place`: where the player is; `boss`: the piece of the
## boss fighting nearby, "" = none; `finished`: the piece that was playing has
## ended by itself; `roll` 0..1 picks the quiet's length.
func step(delta: float, place: String, boss: String, finished: bool, roll := 0.5) -> String:
	if place == MENU:  # no fight reaches the start screens
		boss = ""
		_calm = boss_linger
	if not boss.is_empty():
		playing = boss
		fight = true
		_calm = 0.0
		return playing
	if fight:
		_calm += delta
		if _calm >= boss_linger:
			playing = ""
			fight = false
			_wait = after_boss
		return playing

	if place != _next_place:
		_next_place = place
		_settled = 0.0
	_settled += delta
	if _next_place != _place and (_place in ["", MENU] or place == MENU or _settled >= settle):
		_wait = 0.0 if place == MENU or _place.is_empty() \
				else maxf(arrive, minf(_wait, after_boss))  # a fight's quiet isn't cut short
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
