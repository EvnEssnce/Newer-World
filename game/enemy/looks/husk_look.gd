extends EnemyLook
## The Husk: a purple capsule with glowing eyes and a club it raises during the
## windup and brings down in the strike.
## With [astra_art] husk on: Astra's Husk, the Lost Firehawk (assets/enemies/husk).

const AstraCreature := preload("res://game/enemy/looks/astra_creature.gd")
const VISUAL := "res://assets/enemies/husk/husk_visual.tscn"

## Astra's model (graphics.cfg [astra_art]), or null for the code-built look.
var _astra: AstraCreature


## Club pitch at rest, raised at the end of the windup, and at the end of the strike.
const CLUB_IDLE := -0.6
const CLUB_WOUND := 1.9
const CLUB_STRUCK := -1.5


func build() -> void:
	var astra := AstraCreature.new()
	if astra.attach(self, "husk", VISUAL, "Husk"):
		_astra = astra
		return
	club_pivot.visible = true


func base_color() -> Color:
	return Color(0.42, 0.3, 0.48)


func pose(attack_tick: float) -> void:
	if _astra:
		_astra.pose(AstraCreature.phase_seconds(self, attack_tick, 0.6, 0.15, 0.6))
		return
	var club := CLUB_IDLE
	var strike := strike_fraction(attack_tick)
	var recovery := recovery_fraction(attack_tick)
	if strike >= 0.0:
		club = lerpf(CLUB_WOUND, CLUB_STRUCK, strike)
	elif recovery >= 0.0:
		club = lerpf(CLUB_STRUCK, CLUB_IDLE, recovery)
	elif attack_tick >= 0.0:
		club = lerpf(CLUB_IDLE, CLUB_WOUND, windup_fraction(attack_tick))
	club_pivot.rotation.x = club


func apply_tint(telegraph: float, flash: bool, dead: bool, alpha := 1.0) -> void:
	super.apply_tint(telegraph, flash, dead, alpha)
	if _astra:
		_astra.after_tint(flash, dead)


func dead_pose() -> void:
	super.dead_pose()
	if _astra:
		_astra.dead()
