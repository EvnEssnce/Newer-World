extends "res://game/enemy/looks/crag_stone_look.gd"
## The Cragmaw: Astra's stone guardian (Cragmaw v4, assets/enemies/cragmaw) on a
## client with a screen and data/graphics.cfg [astra_art] cragmaw on; else the
## code-built look (crag_stone_look.gd, which Old Cinderhide and the Rime Warden
## keep). Astra's model is already full size (2.95 m, fists up to 4 m in the
## windup), so the model isn't scaled up; it stands under the body pivot (feet on
## the ground), keeps the enemy's yaw, stagger tilt and dead pose, and plays its
## own clips: Idle, Wander/Chase/Return by how fast it's moving, and Slam through
## the windup, strike and recovery (AstraCreature does the shared work, and
## swaps in Astra's far mesh past 26 m). Cosmetic only: hits use the normal
## capsule and the [attack] cone.

const VISUAL := "res://assets/enemies/cragmaw/cragmaw_visual.tscn"
const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")

## Astra's model, or null for the code-built look.
var _astra: AstraCreature


func build() -> void:
	var astra := AstraCreature.new()
	if not astra.attach(self, "cragmaw", VISUAL, "Cragmaw"):
		super.build()
		return
	_astra = astra


func label_height() -> float:
	return 4.2 if _astra else super.label_height()


func pose(attack_tick: float) -> void:
	if _astra == null:
		super.pose(attack_tick)
		return
	_astra.pose(slam_seconds(attack_tick))


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)


func dead_pose() -> void:
	super.dead_pose()
	if _astra:
		_astra.dead()


## Seconds into Astra's Slam clip (windup 0-1.2 s, strike to 1.35 s, recovery
## to 2.35 s) for `attack_tick`, by the fraction of each phase the kind's
## [attack] timings have reached; -1 when not swinging (it walks or idles).
func slam_seconds(attack_tick: float) -> float:
	return AstraCreature.phase_seconds(self, attack_tick, 1.2, 0.15, 1.0)
