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
## The last frame's Slam clip time (-1: not slamming), to catch the impact once.
var _last_slam := -1.0

## Seconds into the Slam clip where the fists meet the ground.
const IMPACT := 1.25
## Metres ahead of the body where the fists land, and the ring's reach (the
## [attack] range) and how long it takes to get there.
const IMPACT_AHEAD := 1.7
const RING_REACH := 3.2
const RING_TIME := 0.35
const RING_COLOR := Color(1.0, 0.55, 0.22)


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
	var seconds := slam_seconds(attack_tick)
	_astra.pose(seconds)
	if _last_slam < IMPACT and seconds >= IMPACT and seconds < IMPACT + 0.4:
		_impact()
	_last_slam = seconds


## The slam landing (client, cosmetic): dust kicked up where the fists hit
## and a ring along the ground out to the slam's reach.
func _impact() -> void:
	if AstraArt.value("cragmaw_slam_ring", 1.0) <= 0.0 or model == null or not model.is_inside_tree():
		return
	var forward := -model.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return
	var at := model.global_position + forward.normalized() * IMPACT_AHEAD
	var map := model.get_node_or_null("/root/Main/World/Map") as GameMap
	var dust := LandingDustVisual.new()
	dust.top_level = true
	model.add_child(dust)
	dust.setup(at, RING_REACH, LandingDust.ground_color_at(map, at),
			LandingDust.seed_for(model.get_instance_id(), Time.get_ticks_msec()),
			LandingDust.tuned())
	var ring := ShockRingVisual.new()
	ring.top_level = true
	model.add_child(ring)
	ring.setup(at, RING_REACH / RING_TIME, RING_REACH, 0.8, RING_COLOR, 0.0)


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
