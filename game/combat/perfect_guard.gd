class_name PerfectGuard
extends RefCounted
## How well timed a player's guard is (the Broadsword's Perfect Guard capstone;
## data/combat.cfg [perfect_guard]): a hit blocked within `window` of a fresh
## press of the block button is a perfect block. A press is fresh only if the
## button had been up for `rest` first, so tapping it over and over doesn't
## work. Server only (World._perfect_guard decides what it does); one per
## Player, stepped with every simulated input. Pure logic, unit tested
## (tests/test_fighter_capstones.gd).

## Ticks after the press a blocked hit still counts.
var window_ticks := 21
## Ticks the button must have been up before a press counts.
var rest_ticks := 30

var _held_ticks := 0
var _up_ticks := 0
var _fresh := false


static func from_tuning() -> PerfectGuard:
	var g := PerfectGuard.new()
	var tps := float(Engine.physics_ticks_per_second)
	g.window_ticks = roundi(Tuning.get_value("combat", "perfect_guard", "window") * tps)
	g.rest_ticks = roundi(Tuning.get_value("combat", "perfect_guard", "rest") * tps)
	g._up_ticks = g.rest_ticks
	return g


## One simulated input: whether the block button was down.
func step(held: bool) -> void:
	if not held:
		_held_ticks = 0
		_up_ticks = mini(_up_ticks + 1, rest_ticks)
		return
	if _held_ticks == 0:
		_fresh = _up_ticks >= rest_ticks
	_held_ticks += 1
	_up_ticks = 0


## True if a hit blocked now is a perfect block.
func is_perfect() -> bool:
	return _fresh and _held_ticks > 0 and _held_ticks <= window_ticks
