class_name ViewFade
extends RefCounted
## A remote player or enemy fading in as it comes into a client's view
## (interest management) or out as a ghost after it leaves, instead of
## popping (network.cfg [client] view_fade_in / view_fade_out / view_fade_near
## / view_fade_jump). One per body while it fades; `alpha()` multiplies the
## body's own alpha (the Assassin's veil, an enemy's tint), never its colour.
## Pure, unit tested (tests/test_view_fade.gd). Drawing only: nothing here
## touches PlayerState, snapshots or the server.

## Below this alpha a player's carried things (weapons, wings, the gathering
## tool) are hidden: their materials are shared, so they can't fade.
const CARRIED_FROM := 0.5

## 0 = hidden, 1 = fully shown. alpha() eases it (smoothstep).
var progress := 1.0
## +1 fading in, -1 fading out, 0 still.
var direction := 0
## Progress per second.
var _rate := 0.0


## Starts fading in over `seconds`, from `from_progress` (a ghost of the same
## body coming back keeps its progress, so it doesn't flicker). 0 s or less:
## shown at once.
static func fading_in(seconds: float, from_progress := 0.0) -> ViewFade:
	var fade := ViewFade.new()
	fade.progress = clampf(from_progress, 0.0, 1.0) if seconds > 0.0 else 1.0
	fade.direction = 1 if fade.progress < 1.0 else 0
	fade._rate = 1.0 / seconds if seconds > 0.0 else 0.0
	return fade


## Turns this fade (or a fully shown body's, from_progress 1) round to fade
## out over `seconds` from where it is.
static func fading_out(seconds: float, from_progress := 1.0) -> ViewFade:
	var fade := ViewFade.new()
	fade.progress = clampf(from_progress, 0.0, 1.0) if seconds > 0.0 else 0.0
	fade.direction = -1 if fade.progress > 0.0 else 0
	fade._rate = 1.0 / seconds if seconds > 0.0 else 0.0
	return fade


## Advances it by delta s.
func step(delta: float) -> void:
	if direction == 0:
		return
	progress = clampf(progress + direction * _rate * maxf(delta, 0.0), 0.0, 1.0)
	if (direction > 0 and progress >= 1.0) or (direction < 0 and progress <= 0.0):
		direction = 0


## The body's alpha factor, 0..1.
func alpha() -> float:
	return progress * progress * (3.0 - 2.0 * progress)


## Faded in all the way (the fade can be dropped).
func shown() -> bool:
	return direction == 0 and progress >= 1.0


## Faded out all the way (the ghost can be freed).
func gone() -> bool:
	return direction == 0 and progress <= 0.0


## Whether a body that just came into view (or just left it) fades, rather
## than appearing (or vanishing) at once. Not on this client's first snapshot
## (joining: the world is there at once), not when the local player moved more
## than `jump_limit` m since the previous snapshot (its respawn, Recall or a
## long teleport: the new surroundings are there at once), and not for a body
## nearer the local player than `near` m (it respawned or teleported there:
## only bodies at the edge of view fade). A duration of 0 = never.
static func fades(duration: float, first_snapshot: bool, local_jump: float, jump_limit: float,
		distance: float, near: float) -> bool:
	return (duration > 0.0 and not first_snapshot and local_jump <= jump_limit
			and distance >= near)


## A body's alpha with the fade applied: `own` (1, or the veil's) × the fade's.
static func times(own: float, fade: ViewFade) -> float:
	return own * (fade.alpha() if fade else 1.0)
