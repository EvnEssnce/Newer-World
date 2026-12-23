class_name AttackSounds
extends RefCounted
## When in an attack each of its sounds falls: the whoosh just before a blow
## lands, a shot as it's let go, an ability's own sounds, a wingbeat for the
## Wing abilities. Planned once as the attack starts, played as its tick is
## reached, and dropped if the attack is cut short. Pure, unit tested
## (tests/test_audio.gd).

## A swing's whoosh peaks a little into the sound: it starts this many ticks
## before the hit window.
const LEAD := 4
## An event this late when first seen (someone who came into view mid-swing) is
## skipped.
const TOO_LATE := 12
## Each step of a light combo sounds a touch higher.
const COMBO_PITCH := 0.05


class Event:
	extends RefCounted
	var tick := 0
	var sound := ""
	var pitch := 1.0

	func _init(at: int, id: String, pitch_scale := 1.0) -> void:
		tick = maxi(at, 0)
		sound = id
		pitch = pitch_scale


## Every sound of the attack `state` has just started, in order.
static func plan(state: PlayerState, params: PlayerParams, defs: SoundDefs) -> Array[Event]:
	var attack := state.attack_params(params)
	var out: Array[Event] = []
	if attack == null:
		return out
	if state.attack_type in [PlayerState.ATTACK_LIGHT, PlayerState.ATTACK_HEAVY]:
		var heavy := state.attack_type == PlayerState.ATTACK_HEAVY
		_add(out, attack.windup_ticks - LEAD,
				defs.weapon(state.weapon_id(), "heavy" if heavy else "light"),
				1.0 if heavy else 1.0 + COMBO_PITCH * state.light_step)
	else:
		var ability := attack as AbilityParams
		if ability:
			if state.is_using_wing():
				_add(out, 0, "wing_flap")
			_add(out, 0, defs.ability(ability.id, "start"))
			for tick in strike_ticks(ability):
				_add(out, tick, defs.ability(ability.id, "strike"))
	if not attack.projectile.is_empty():
		_add(out, attack.projectile_tick, defs.projectile(attack.projectile))
	out.sort_custom(func(a: Event, b: Event) -> bool: return a.tick < b.tick)
	return out


static func _add(out: Array[Event], tick: int, sound: String, pitch := 1.0) -> void:
	if not sound.is_empty():
		out.append(Event.new(tick, sound, pitch))


## When an ability strikes: each of its hit windows, or for a leap or charge
## with one, no earlier than it arrives.
static func strike_ticks(ability: AbilityParams) -> PackedInt32Array:
	var out := PackedInt32Array()
	if ability.windows <= 1:
		out.append(maxi(ability.windup_ticks - LEAD, ability.dash_end_tick))
		return out
	for i in ability.windows:
		out.append(ability.windup_ticks + i * ability.window_interval_ticks - LEAD)
	return out


## Takes the events reached at `tick` out of `events`; ones long past are
## dropped unheard.
static func due(events: Array[Event], tick: int) -> Array[Event]:
	var out: Array[Event] = []
	while not events.is_empty() and events[0].tick <= tick:
		var event: Event = events.pop_front()
		if tick - event.tick <= TOO_LATE:
			out.append(event)
	return out
