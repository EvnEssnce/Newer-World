class_name Player
extends CharacterBody3D
## A player character. The same scene plays three roles:
##
## - Server: simulates one step per input received from its client, and owns
##   health. Emits attack_stepped while an attack's hitbox is live; World
##   resolves the hits.
## - Local client player: predicts from the keyboard immediately, then corrects
##   itself when a server snapshot disagrees (reconciliation).
## - Remote client player: drawn slightly in the past, interpolating between
##   server snapshots.
##
## Inputs are [seq: int, move: Vector2, buttons: int, aim_yaw: float,
## aim_pitch: float, view_tick: int]. "move" is a world-space XZ direction with
## length <= 1, already rotated by the client's camera; "buttons" holds
## PlayerState.BUTTON_* bits; "aim_yaw" and "aim_pitch" are the camera's yaw and
## pitch (up = positive); "view_tick" is the server tick the client was drawing
## everyone else at (lag compensation; -1 = none yet). It isn't sim state.

## Server only: emitted after each sim step in which an attack's hitbox is live.
signal attack_stepped(player: Player)
## Server only: emitted on the sim step an ability starts (not a parry counter).
signal ability_started(player: Player)
## Server only: emitted on the sim step a weapon swap starts.
signal weapon_swapped(player: Player)
## Server only: emitted on the sim step a light combo's later step (2, 3...)
## starts (PlayerState.light_step > 0).
signal light_chained(player: Player)
## Server only: the step that finished putting on or taking off gear
## (PlayerState.equip_left reached 0); LootSystem applies the change.
signal equip_finished(player: Player)
## Server, and the local client's own prediction (not replays): emitted on the
## sim step an attack releases its projectiles (AttackParams.projectile_tick).
## The server throws the real ones; the local client shows a cosmetic copy.
signal projectile_released(player: Player)
## Server: a roll started this step (the Ranger's Parting Shot capstone).
signal dodged(player: Player)
## Server: the roll that started at roll_start ended (or was cut short) by this
## step: Fire Trail's strip (ZoneSystem.server_roll_ended).
signal roll_ended(player: Player)
## Server: the current attack reached its zone_tick (it places a zone).
signal zone_placed(player: Player)

## Body opacity while Veiled (stealth, Ember Double).
const VEILED_ALPHA := 0.18

const MAX_PENDING_INPUTS := 120
const MAX_SNAPSHOTS := 30
## Meters the server may differ from our prediction before we rewind and replay.
const RECONCILE_TOLERANCE := 0.01
## Must match the capsule in player.tscn. Used by server hit detection.
const BODY_RADIUS := 0.4
const BODY_HEIGHT := 1.8

# Placeholder visuals (cosmetic only; replaced by real animation/VFX later).
const LOCAL_COLOR := Color(0.25, 0.55, 0.95)
const REMOTE_COLOR := Color(0.95, 0.55, 0.2)
## Body color while i-frames are active, so they're visible while tuning.
const INVULNERABLE_COLOR := Color(0.95, 0.95, 1.0)
const HIT_COLOR := Color(1.0, 0.15, 0.1)
const DEAD_COLOR := Color(0.35, 0.35, 0.38)
const HIT_FLASH_MS := 150
## How much darker the body's joints are than its colour (0..1).
const JOINT_DARKEN := 0.45
## Nameplate colour of party members (others' are white).
const PARTY_NAME_COLOR := Color(0.45, 0.9, 1.0)
## Shield pivot position/yaw at the left side, and raised in front while blocking.
const SHIELD_REST := Vector3(-0.5, 0.0, 0.0)
const SHIELD_REST_YAW := PI / 2.0
const SHIELD_RAISED := Vector3(-0.1, 0.2, -0.5)
## Sword pivot pose (x = pitch, y = sweep, z = meters pulled back, negative =
## thrust forward) at rest and at each swing's extremes.
const SWORD_IDLE := Vector3(-0.7, 0.0, 0.0)
const LIGHT_WOUND := Vector3(0.0, -1.4, 0.0)
const LIGHT_STRUCK := Vector3(0.0, 1.4, 0.0)
const HEAVY_WOUND := Vector3(1.7, 0.0, 0.0)
const HEAVY_STRUCK := Vector3(-1.3, 0.0, 0.0)
## Sword held out to the side for Whirlwind Edge, and across the body for Riposte.
const SWORD_SPIN := Vector3(0.0, -PI / 2.0, 0.0)
const SWORD_PARRY := Vector3(0.3, 0.9, 0.0)
## Opening Strike: pointed forward and drawn back, then thrust out. Diving
## Strike: the same, angled down at what it lands on.
const SWORD_THRUST_WOUND := Vector3(0.05, 0.0, 0.35)
const SWORD_THRUST_STRUCK := Vector3(0.0, 0.0, -0.6)
const SWORD_DIVE_WOUND := Vector3(0.1, 0.0, 0.35)
const SWORD_DIVE_STRUCK := Vector3(-0.6, 0.0, -0.5)
## Axe pivot pitch at rest, raised, and at the end of a chop.
const AXE_IDLE := -0.9
const AXE_WOUND := 1.6
const AXE_STRUCK := -1.1
## Weapon pitch at the start of a swap (lowered), raised back to idle over the swap.
const WEAPON_LOWERED := -1.7
## Body color during a parry window.
const PARRY_COLOR := Color(0.55, 0.85, 1.0)
## Hyper armor (Juggernaut heavies): the body is tinted this much toward a
## bronze color and turns metallic (uniforms only, so no shader recompile).
const ARMOR_COLOR := Color(0.95, 0.65, 0.3)
const ARMOR_TINT := 0.5
const ARMOR_METALLIC := 0.35
const ARMOR_ROUGHNESS := 0.35
## Rising Cut: sword low at the side, then swept up high.
const RISING_WOUND := Vector3(-1.5, 0.4, 0.0)
const RISING_STRUCK := Vector3(1.7, 0.0, 0.0)
## Spear pivot pose: x = pitch (up), y = sweep (left), z = meters pulled back
## (negative = thrust forward).
const SPEAR_REST := Vector3(0.0, 0.0, 0.0)
const SPEAR_IDLE := Vector3(0.25, 0.0, 0.0)
const SPEAR_LIGHT_WOUND := Vector3(0.1, 0.0, 0.35)
const SPEAR_LIGHT_STRUCK := Vector3(0.0, 0.0, 0.0)  # z from the attack's range
const SPEAR_HEAVY_WOUND := Vector3(0.2, 0.0, 0.6)
const SPEAR_HEAVY_STRUCK := Vector3(-0.05, 0.0, 0.0)  # z from the attack's range
## Meters from the spear pivot to its tip (Head in player.tscn: z -1.86, 0.36
## long). A thrust pushes the pivot forward so the tip reaches the hitbox's range.
const SPEAR_TIP_DISTANCE := 2.04
## Low Sweep: low, swept from the right across to the left.
const SPEAR_SWEEP_WOUND := Vector3(-0.45, -1.3, 0.0)
const SPEAR_SWEEP_STRUCK := Vector3(-0.45, 1.3, 0.0)
## Vault: the tip planted on the ground in front.
const SPEAR_PLANTED := Vector3(-0.9, 0.0, -0.2)
## Vault's real launch: the spear points straight down from the hand while
## the body rises at least this fast (m/s), letting go as the rise slows.
const VAULT_PLANT_FULL_SPEED := 4.0
## Phoenix placeholder look: wing color, the Rebirth's fire, and the body's
## glow as it rises. Wings show during Wing abilities and Rebirth.
const WING_COLOR := Color(1.0, 0.5, 0.12, 0.85)
const REBIRTH_FIRE_COLOR := Color(1.0, 0.45, 0.08, 0.55)
const REBIRTH_GLOW_COLOR := Color(1.0, 0.6, 0.2)
## Meters the Rebirth's fire column reaches at its peak.
const REBIRTH_FIRE_HEIGHT := 2.6
## Wing angle (radians, up from horizontal) folded and fully spread.
const WING_FOLDED := -0.9
const WING_SPREAD := 0.5
## Glow of the code's placeholder wings, and more per wing level.
const WING_GLOW := 1.5
const WING_GLOW_PER_LEVEL := 1.2
## Seconds the wings take to spread for a glide and to fold after it.
const GLIDE_SPREAD_TIME := 0.18

## Shows attack hitboxes on all players. Toggled with F3.
static var show_hitboxes := false
## --verbose: log dropped inputs (server) and unexpected corrections (client).
static var verbose := LaunchArgs.has_flag("verbose")

var peer_id := 0
var is_local := false
## Client: which body to draw (CharacterModel.body, e.g. "fighter_female";
## AccountService.body_of), set before the player enters the tree.
var body := ""
var state := PlayerState.new()
var params := PlayerParams.current()
## Server-authoritative; clients copy it from snapshots.
var health := 0.0
## Max health from gear (Hearth); in snapshots, so clients draw the right bar.
var bonus_max_health := 0.0
## Server: what this player's equipped gear adds up to (LootSystem sets it).
var gear := Equipment.Stats.new()
## Server: out-of-combat health regeneration (World._regen_health).
var regen := HealthRegen.from_tuning()
## Server: the class's level bonus (set_level_bonus, from BuildService.set_points):
## its points and the parts only the server uses (the sim's are in PlayerState).
var level_bonus_points := 0
var level_bonus_health := 0.0
var level_bonus_damage := 0.0
var level_bonus_healing := 0.0
## Counted once per real simulation step (not on replays); for the smoke test.
var dodges := 0
var air_dodges := 0
## Air jumps (Second Wind) made.
var air_jumps := 0
## Light and heavy attacks started.
var attacks := 0
var abilities_used := 0
var swaps := 0

# Server
var last_processed_seq := 0
## The character's class, weapons and mastery (server only; see BuildService).
var build: CharacterBuild
## Server: cooldowns and ammo of the weapons taken out of the loadout, restored
## when one comes back (BuildService.apply_build). A class change forgets them.
var stowed := StowedWeapons.new()
## Targets the current hit window has already been resolved against:
## true = hit (can't be hit again), false = evaded so far (can still be hit).
## Cleared when a new attack or a new hit window (e.g. each Frenzy chop) starts.
var attack_results: Dictionary[int, bool] = {}
## [attack_serial, window] that attack_results belongs to.
var _results_key := Vector2i(-1, -1)
## On-hit statuses (Bloodlust's bleed) already taken for the current hit window:
## one charge per swing, given to every target that swing hits.
var _window_on_hit: Array[Vector2i] = []
var _window_on_hit_taken := false
## Server tick at which a dead player respawns.
var respawn_at_tick := -1
## Hold the Line (World._hold_the_line): target ids inside the poke's reach
## last tick, and per target the server tick it can be poked again.
var line_inside: Dictionary[int, bool] = {}
var line_ready_at: Dictionary[int, int] = {}
## Damage over time (bleed) from this tick's sim steps, not yet applied to
## health. World applies it after processing inputs.
var status_damage_pending := 0.0
## Healing over time (Pyre Heart) from this tick's sim steps, not yet applied.
var status_heal_pending := 0.0
## Server: War Hammer heavies counted for the Earthshaker capstone.
var heavy_counter := HeavyCounter.new()
## Server: counts this player's knife throws (light and heavy) for the Throwing
## Knives' Flurry capstone ("knife_flurry").
var throw_counter := HeavyCounter.new()
## Server: server_tick of this player's last light or heavy projectile release
## (the Crossbow's Siege capstone, "loaded_chamber"); -1 = none yet.
var last_release_tick := -1
## Server: server_tick of this player's last heavy that connected (the Great
## Staff's Focus capstone); -1 = none yet.
var last_heavy_hit_tick := -1
## Server: what's left of this player's Ward shield (only while it has the
## absorb status; World._absorb).
var absorb := 0.0
## Server: counts this player's attacks that connect, once each (the Dual
## Shortstaffs' Devotion capstone, "hit_pulse_heal").
var hit_counter := HeavyCounter.new()
## Server: server_tick when this player's Phoenix Blessing extra Rebirth runs
## out (taken back if unused); -1 = none.
var blessing_until_tick := -1
## Server: the player whose knockback is moving this one and who has the
## Tempest Wings capstone (a wall hit stuns), or 0.
var wall_stun_source := 0
## Server and the local client: aim_yaw / aim_pitch of the last simulated input
## (aim_ray; not sim state: only projectiles, server state, use it).
var last_aim_yaw := 0.0
var last_aim_pitch := 0.0
## Server and the local client: the move direction and buttons of the last
## simulated input (CraftingSystem: moving at a station cancels the craft).
var last_move := Vector2.ZERO
var last_buttons := 0
## Server: the server tick this player's client was drawing everyone else at
## when it sent the input being simulated (-1 = unknown); World._lag_position
## tests its hits there. Unchecked here: World clamps it.
var last_view_tick := -1
## Server: where the current (or last) roll started, and whether the last step
## ended rolling (for roll_ended).
var roll_start := Vector3.ZERO
var _was_rolling := false
var _input_queue: Array[Array] = []
var _last_queued_seq := 0
## Server: inputs of this player's that never arrived (every packet holding
## one was lost), and ones dropped because the queue was full. Each is a
## correction on its client.
var inputs_lost := 0
var inputs_dropped := 0

# Local client
var corrections := 0
## Corrections after a server event (a hit, a stagger, a status: not counted
## in `corrections`), and the furthest an unexpected one moved the body (m).
var expected_corrections := 0
## Rewinds for a difference under RECONCILE_TOLERANCE, not counted either.
var hair_corrections := 0
var worst_correction := 0.0
var _last_equipped := 0
var _next_seq := 1
var _pending_inputs: Array[Array] = []
var _predictions: Dictionary[int, Array] = {}  # seq -> [position, PlayerState] after that input
var _latest_ack: Array = []  # [pos, vel, seq, state array] from the newest snapshot
var _last_ack_seq := 0
var _reconciled_seq := 0
var _camera_pivot: Node3D
var _camera_pivot_height := 0.0
var _spring_arm: SpringArm3D
## camera.cfg shoulder_offset (m right of the pivot), and the swept sphere
## that keeps the shoulder and arm out of walls (_clear_arm_length).
var _shoulder_offset := 0.0
var _camera_probe: PhysicsShapeQueryParameters3D
## The tree trunks' bodies, which the camera's casts leave out (CameraPass).
var _camera_passes: Array[RID] = []
const CAMERA_PROBE_RADIUS := 0.22
var _camera: Camera3D
## camera.cfg [clearance]: meters the camera stays over the ground and water.
var _ground_clearance := 0.0
var _water_clearance := 0.0
## camera.cfg [trees] see_through_radius (m): see see_through.gdshaderinc.
var _see_through_radius := 0.0
## Meters below the camera's orbit point the see-through line ends (the chest).
const SEE_THROUGH_DROP := 0.8
## The map's Terrain (null on a map without one), found on the first frame.
var _camera_terrain: Terrain
var _camera_terrain_looked := false
## Glides the drawn model and camera after a correction (null until the camera exists).
var _smoothing: CorrectionSmoothing
## Where the model is drawn relative to the body (the smoothing; zero for others).
var _draw_offset := Vector3.ZERO

# Remote client
var _snapshots: Array[Array] = []  # [server_time, pos, PlayerState]
## The last sample interpolate() dropped (before _snapshots[0]): with it, a
## body past its newest sample carries on (SnapshotGap).
var _dropped: Array = []
## Client: eases a remote player to where it really is after a gap in its
## snapshots (set by World).
var glide: RemoteGlide = null
var distance_seen := 0.0
## The state currently being drawn (remote players only); the test bot reads it.
var view_state := PlayerState.new()
## Client, a remote player: fading in as it came into view, or out as a ghost
## after it left (World, ViewFade); null = fully shown. Drawing only.
var view_fade: ViewFade = null

var _material: StandardMaterial3D
var _base_color := REMOTE_COLOR
var _hit_flash_until := 0
var _status_text := ""
var _hitbox_material: StandardMaterial3D
var _box_mesh: BoxMesh
var _radial_mesh: CylinderMesh
## Placeholder phoenix visuals, built in code (client): two wing pivots and
## the Rebirth's fire column.
var _wing_pivots: Array[Node3D] = []
var _wing_material: StandardMaterial3D
## The wing level whose look is on (_show_wing_level).
var _drawn_wing_level := 0
## --wing-fx=N: every player's look, whatever their level; -1 = their own.
var _wing_fx_override := -1
## How far the wings are out for a glide (0..1), and when that was last drawn (ms).
var _glide_spread := 0.0
var _glide_drawn_msec := 0
var _rebirth_fire: MeshInstance3D
var _rebirth_mesh: CylinderMesh
## Drawn rebirthing last frame (the burst ring starts when it ends).
var _was_rebirthing := false
## Air jumps (Second Wind) in the drawn state last frame, and when the wing flap
## of the newest started (Time msec; -1 = none showing).
var _drawn_air_jumps := 0
var _flap_start_msec := -1
const REBIRTH_BURST_COLOR := Color(1.0, 0.5, 0.12, 1.0)
## Seconds the burst ring takes to reach its radius.
const REBIRTH_BURST_RING_TIME := 0.3
## Beam attacks' look (client; `beam_color` in the weapon file).
var _beam: BeamVisual
## The area the local player's own attack reaches (null for everyone else).
var _attack_area: AttackAreaVisual
## Placeholder War Hammer, built in code (client; _build_hammer_model).
var _hammer_pivot: Node3D
## Upheaval's impact puff was shown for the current use (_upheaval_puff).
var _upheaval_puffed := false
## A pulse_color attack's ring was shown for the current use (_pulse_ring).
var _pulse_shown := false
## The attack serial the last landing dust (LandingDust) was shown for, so a
## landing makes one burst however often the prediction replays it.
var _dust_serial := -1
## The attack serial and ability tick drawn on the last frame (-1 = none), so a
## slow frame that jumps past a landing still shows its dust.
var _dust_drawn_serial := -1
var _dust_drawn_tick := -1.0
## Seconds a pulse ring takes to reach the attack's range, and its band (m).
const PULSE_RING_TIME := 0.4
const PULSE_RING_BAND := 1.2
## A mark's ring around the body (StatusMarker; Sapped): height over the
## feet and radius (m).
var _marker: StatusMarker
const MARKER_HEIGHT := 1.2
const MARKER_RADIUS := 0.75

## The rigged body (client) and what follows its hands: each carried weapon's
## pivot sits in a hand (CharacterModel.hand_transform) at its grip
## (CharacterModel.grip), so the clips swing it. The code-made swing poses the
## _show_* functions still set are overwritten by the grips (_hold_weapons)
## until per-weapon clips replace them.
var _character: CharacterModel
## The last drawn frame's attack played over walking legs (PlayerAnimation.pick).
var _attack_on_move := false
var _joint_material: StandardMaterial3D
var _right_hand: Node3D
var _left_hand: Node3D
## Follows the right hand while a gathering clip plays, holding that clip's
## tool (ToolMeshes: axe, pickaxe, sickle) at its grip; the weapons are put
## away meanwhile.
var _tool_hand: Node3D
var _tool: MeshInstance3D
var _tool_kind := ""
## Each carried weapon pivot -> its transform in its hand.
var _grips: Dictionary[Node3D, Transform3D] = {}
## The carried weapons held by a handle (Grip.HILT): a dive points them ahead.
var _hilt_pivots: Array[Node3D] = []
## How far a dive points the weapons ahead (0..1, _hold_weapons): its pitch
## over [dive] pitch.
var _dive_lead := 0.0
## The last drawn pick played a gathering loop (PlayerAnimation.gathering).
var _drawn_gathering := false
## The two-handed weapon ([two_hand]: the Juggernaut's) whose handle the left
## hand holds or last held, easing off ("" = none yet): CharacterModel.
## hold_handle puts the hand there, _hold_weapons runs the handle between them.
var _two_hand_model := ""
## When the drawn death / stagger began (ms; client): their clips play from it.
var _dead_since := 0
var _stagger_since := 0
var _drawn_dead := false
var _drawn_staggered := false
## When the drawn gather (PlayerState.gather_anim) began (ms; client): its clip
## loops from it.
var _gather_since := 0
var _drawn_gather := 0
## The gathering pose (GATHER_ANIMS index, 0 none) the body is getting up from
## and when its gather ended (ms; client): the recall kneel's stand-up plays
## from then (PlayerAnimation.stand_up), drawing only, the owner and others alike.
var _stand_anim := 0
var _stand_since := 0
## When the drawn body's last Hold the Line poke begins (ms, client; -1 none):
## the server's poke event's arrival, plus the interpolation delay for others
## (show_line_poke).
var _poke_at := -1
## When the drawn body left the floor (ms; client): a fall shows the jump clip
## after [jump] air_delay.
var _air_since := 0
## The drawn model's height when it last left the floor (m; client): a
## launch's height above the ground is measured from it (LaunchPose).
var _takeoff_y := 0.0
## Tipped back while launched upward, eased back on landing (client).
var _launch := LaunchPose.new()
var _launch_at_ms := -1
var _drawn_on_floor := true

@onready var _model: Node3D = $Model
@onready var _roll_pivot: Node3D = $Model/RollPivot
@onready var _sword_pivot: Node3D = $Model/RollPivot/SwordPivot
@onready var _shield_pivot: Node3D = $Model/RollPivot/ShieldPivot
@onready var _axe_right_pivot: Node3D = $Model/RollPivot/AxeRightPivot
@onready var _axe_left_pivot: Node3D = $Model/RollPivot/AxeLeftPivot
@onready var _spear_pivot: Node3D = $Model/RollPivot/SpearPivot
@onready var _spear_rest_position: Vector3 = _spear_pivot.position
@onready var _sword_rest_position: Vector3 = _sword_pivot.position
var _axe_thrown := false
const FighterArsenal = preload("fighter_arsenal.gd")
const FighterPose = preload("fighter_weapon_pose.gd")
var _arsenal: FighterArsenal
var _fighter_pose: FighterPose

@onready var _hitbox_debug: MeshInstance3D = $Model/HitboxDebug
@onready var _name_label: Label3D = $NameLabel


func axe_tier() -> String:
	return _arsenal.axe_tier if _arsenal else "iron"


func _ready() -> void:
	state.stamina = state.max_stamina(params)
	state.ember = params.ember_resting
	health = max_health()
	if multiplayer.is_server():
		_name_label.visible = false
		return
	_base_color = LOCAL_COLOR if is_local else REMOTE_COLOR
	_material = StandardMaterial3D.new()
	_material.albedo_color = _base_color
	_joint_material = StandardMaterial3D.new()
	_character = CharacterModel.new()
	_character.body = body
	_character.position = Vector3.DOWN * BODY_HEIGHT / 2.0  # feet on the ground
	_roll_pivot.add_child(_character)
	_character.set_materials(_material, _joint_material)
	# One wing effect tier on everyone, for a look (drawing only).
	var wing_fx := LaunchArgs.get_value("wing-fx")
	if wing_fx.is_valid_int():
		_wing_fx_override = wing_fx.to_int()
	if _character.shows_own_materials():
		# The model's own textures: the code's colours tint them (multiplied,
		# CharacterModel.show_look), so the resting colour is white.
		_base_color = Color.WHITE
		_material.albedo_color = _base_color
	# A view fade or the veil turns these to alpha and back: their shaders in
	# both modes are kept for the run, or each fade rebuilt them (a hitch).
	var faded: Array = [_material, _joint_material]
	faded.append_array(_character.own_materials())
	FadePrewarm.keep("player", faded)
	_hitbox_material = StandardMaterial3D.new()
	_hitbox_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hitbox_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hitbox_debug.material_override = _hitbox_material
	_box_mesh = _hitbox_debug.mesh as BoxMesh
	_radial_mesh = CylinderMesh.new()
	_build_phoenix_visuals()
	build_weapon_models()
	_attach_to_body()
	_beam = BeamVisual.new()
	_model.add_child(_beam)
	if is_local:
		_attack_area = AttackAreaVisual.new()
		add_child(_attack_area)
	_marker = StatusMarker.new()
	add_child(_marker)
	_marker.setup(MARKER_HEIGHT, MARKER_RADIUS)
	var accounts := get_node_or_null("/root/Main/Accounts") as AccountService
	if accounts:
		accounts.name_changed.connect(_on_name_changed)
	_update_label()
	if is_local:
		_setup_camera()


## Client: every weapon's model under the roll pivot, hidden. NpcWeapons calls
## it on a Player that never enters the tree, for an NPC's weapon.
func build_weapon_models() -> void:
	if _roll_pivot == null:  # not in the tree: the scene's own pivots
		_roll_pivot = $Model/RollPivot
		_sword_pivot = $Model/RollPivot/SwordPivot
		_shield_pivot = $Model/RollPivot/ShieldPivot
		_axe_right_pivot = $Model/RollPivot/AxeRightPivot
		_axe_left_pivot = $Model/RollPivot/AxeLeftPivot
		_spear_pivot = $Model/RollPivot/SpearPivot
	if _character and _character._motion and body in ["fighter_male", "fighter_female"]:
		_fighter_pose = FighterPose.new(_character.skeleton)
		_arsenal = FighterArsenal.new([_sword_pivot, _shield_pivot, _spear_pivot,
				_axe_right_pivot, _axe_left_pivot])
	else:
		_swap_weapon_model(_sword_pivot, "sword_model")
		_swap_weapon_model(_shield_pivot, "shield_model")
	_build_halberd_greataxe()
	_build_hammer_model()
	_build_assassin_models()
	_build_ranger_models()


## Client: data/graphics.cfg [character] `key` (a model, e.g. Astra's Iron
## Broadsword) in place of the pivot's placeholder box, at the pivot's origin
## (the model's grip point; the pivot already holds the hand's grip). "" or a
## model that doesn't load keeps the box.
func _swap_weapon_model(pivot: Node3D, key: String) -> void:
	var path := str(Tuning.get_optional("graphics", "character", key, ""))
	if path.is_empty():
		return
	var scene: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		push_error("Player: can't load %s ([character] %s); keeping the placeholder" % [path, key])
		return
	for child in pivot.get_children():
		if child is MeshInstance3D:
			pivot.remove_child(child)
			child.queue_free()
	pivot.add_child(scene.instantiate())


## Client, after the weapon models are built: every carried weapon goes into a
## hand with its grip (the left: shield, bow, the left axe/talon/knife/stave/
## wrap; two-handers in the right), and the wings ride the upper back.
func _attach_to_body() -> void:
	_right_hand = Node3D.new()
	_left_hand = Node3D.new()
	_roll_pivot.add_child(_right_hand)
	_roll_pivot.add_child(_left_hand)
	_tool_hand = Node3D.new()
	_tool_hand.visible = false
	_roll_pivot.add_child(_tool_hand)
	_tool = MeshInstance3D.new()
	_tool.material_override = ToolMeshes.material()
	_tool.transform = CharacterModel.grip(CharacterModel.Grip.HILT, true)
	_tool_hand.add_child(_tool)
	const HILT := CharacterModel.Grip.HILT
	const FIST := CharacterModel.Grip.FIST
	var held := [
		[_sword_pivot, true, HILT], [_shield_pivot, false, CharacterModel.Grip.SHIELD],
		[_axe_right_pivot, true, HILT], [_axe_left_pivot, false, HILT],
		[_spear_pivot, true, HILT], [_halberd_pivot, true, HILT], [_greataxe_pivot, true, HILT],
		[_hammer_pivot, true, HILT], [_knife_right, true, HILT], [_knife_left, false, HILT],
		[_shortstaff_right, true, HILT], [_shortstaff_left, false, HILT],
		[_longstaff, true, HILT], [_staff, true, HILT],
		[_talon_right, true, FIST], [_talon_left, false, FIST],
		[_wrap_right, true, FIST], [_wrap_left, false, FIST],
		[_gauntlet, true, FIST], [_crossbow, true, FIST],
		[_bow, false, CharacterModel.Grip.BOW],
	]
	for entry: Array in held:
		var pivot: Node3D = entry[0]
		pivot.reparent(_right_hand if entry[1] else _left_hand, false)
		_grips[pivot] = CharacterModel.grip(entry[2], entry[1])
		if entry[2] == HILT:
			_hilt_pivots.append(pivot)
	var back := _character.mount(CharacterModel.UPPER_SPINE)
	for wing in _wing_pivots:
		wing.reparent(back, false)
		# The mount's space is the model's (origin at the feet), not the roll pivot's.
		wing.position.y += BODY_HEIGHT / 2.0


func _process(delta: float) -> void:
	if is_local:
		if _smoothing:
			_draw_offset = _smoothing.step(delta)
			_camera_pivot.position = Vector3(0.0, _camera_pivot_height, 0.0) + _draw_offset
		if _camera:
			_place_camera()
		_show(state, state.yaw, state.dodge_progress(params), state.attack_tick, velocity)


func _simulate(move: Vector2, buttons: int, aim_yaw: float, aim_pitch: float, delta: float) -> void:
	last_aim_yaw = aim_yaw
	last_aim_pitch = aim_pitch
	last_move = move
	last_buttons = buttons
	var was_on_floor := is_on_floor()
	var was_equipping := state.is_equipping()
	var air_jumps_before := state.air_jumps_used
	var before := global_position
	PlayerMovement.step(self, state, move, buttons, aim_yaw, params, delta, aim_pitch)
	if multiplayer.is_server():
		if _was_rolling and (not state.is_dodging() or state.dodge_tick == 0):
			roll_ended.emit(self)
		_was_rolling = state.is_dodging()
	if state.dodge_tick == 0:
		dodges += 1
		if multiplayer.is_server():
			roll_start = before
			dodged.emit(self)
		if not was_on_floor:
			air_dodges += 1
	if state.air_jumps_used > air_jumps_before:
		air_jumps += 1
	var server := multiplayer.is_server()
	if state.attack_tick == 0:
		if state.is_using_ability():
			abilities_used += 1
			if server:
				ability_started.emit(self)
		else:
			attacks += 1
			if server and state.attack_type == PlayerState.ATTACK_LIGHT and state.light_step > 0:
				light_chained.emit(self)
	var current := state.current_attack(params)
	if current and current.releases_projectile_at(state.attack_tick):
		projectile_released.emit(self)
	if server and current and not current.zone.is_empty() and state.attack_tick == current.zone_tick:
		zone_placed.emit(self)
	if server and state.swap_tick == 0:
		swaps += 1
		weapon_swapped.emit(self)
	if server and was_equipping and not state.is_equipping() and not state.dead:
		equip_finished.emit(self)
	if server:
		status_damage_pending += state.status_damage
		status_heal_pending += state.status_heal
	var window := state.attack_window(params)
	if server and window >= 0:
		var key := Vector2i(state.attack_serial, window)
		if key != _results_key:
			_results_key = key
			attack_results.clear()
			_window_on_hit = []
			_window_on_hit_taken = false
		attack_stepped.emit(self)


# --- Server ---

## Server: the attacker's on-hit statuses for a damaging hit in the current hit
## window. The window's first damaging hit uses up the charges (e.g. one
## Bloodlust stack); other targets the same swing hits get the same statuses
## without using more, so a swing through a group doesn't burn every charge.
func on_hit_statuses_for_window() -> Array[Vector2i]:
	if not _window_on_hit_taken:
		_window_on_hit_taken = true
		_window_on_hit = state.take_on_hit_statuses(params)
	return _window_on_hit

func server_queue_inputs(inputs: Array, max_buffer: int) -> void:
	for input: Variant in inputs:
		if not (input is Array and input.size() == 6 and input[0] is int
				and input[1] is Vector2 and input[2] is int and input[3] is float
				and input[4] is float and input[5] is int):
			continue
		var seq: int = input[0]
		var move: Vector2 = input[1]
		var aim_yaw: float = input[3]
		var aim_pitch: float = input[4]
		if (seq <= _last_queued_seq or not move.is_finite() or not is_finite(aim_yaw)
				or not is_finite(aim_pitch)):
			continue
		if seq != _last_queued_seq + 1 and _last_queued_seq > 0:
			inputs_lost += seq - _last_queued_seq - 1
			if verbose:
				print("[server] peer %d inputs %d-%d never arrived" % [peer_id, _last_queued_seq + 1, seq - 1])
		_input_queue.append([seq, move.limit_length(1.0), input[2] & PlayerState.ALL_BUTTONS,
				aim_yaw, clampf(aim_pitch, -PI / 2.0, PI / 2.0), input[5]])
		_last_queued_seq = seq
	while _input_queue.size() > max_buffer:
		if verbose:
			print("[server] peer %d input queue full, dropped input %d" % [peer_id, _input_queue[0][0]])
		_input_queue.pop_front()
		inputs_dropped += 1


## Server: inputs waiting to be simulated.
func queued_inputs() -> int:
	return _input_queue.size()


## Runs at most max_per_tick queued inputs. With no input queued the player
## doesn't move, so server and client always simulate the same number of steps.
func server_process_inputs(max_per_tick: int, delta: float) -> void:
	for i in mini(max_per_tick, _input_queue.size()):
		var input: Array = _input_queue.pop_front()
		last_view_tick = input[5]
		_simulate(input[1], input[2], input[3], input[4], delta)
		last_processed_seq = input[0]


## The inventory payload is private to this client. Other bodies use the base
## art for the weapon type in their public loadout.
func show_weapon_equipment(worn: Equipment) -> void:
	if _character == null or (not _arsenal and not _character.ranger_pose):
		return
	var ids := []
	for slot in ["weapon_1", "weapon_2"]:
		var item := worn.get_item(slot)
		if item:
			ids.append(item.item_id)
	if _arsenal:
		_arsenal.equip(ids)
	else:
		_character.ranger_pose.equipped = ids


## Server: this player's snapshot entry for its own client (everything
## reconciliation needs). Other clients get get_view_snapshot().
func get_snapshot() -> Array:
	# Health and max health in one Vector2: the same size as a float health alone
	# (snapshots are near the MTU).
	return [peer_id, global_position, velocity, last_processed_seq, state.to_array(),
			Vector2(health, max_health())]


## Server: forgets the server-only state an old class's abilities and
## capstones left (counters, Ward shield, Phoenix Blessing, Hold the Line
## targets, stowed weapons' cooldowns) on a class change
## (BuildService._request_class).
func reset_class_state() -> void:
	stowed.clear()
	line_inside.clear()
	line_ready_at.clear()
	status_damage_pending = 0.0
	status_heal_pending = 0.0
	heavy_counter = HeavyCounter.new()
	throw_counter = HeavyCounter.new()
	hit_counter = HeavyCounter.new()
	last_release_tick = -1
	last_heavy_hit_tick = -1
	absorb = 0.0
	blessing_until_tick = -1
	wall_stun_source = 0


## Base max health (the class's: base_max_health) plus gear's and the level bonus.
func max_health() -> float:
	return base_max_health() + bonus_max_health + level_bonus_health


## Server: this tick's out-of-combat regeneration (HealthRegen), times gear's
## health_regen_pct and statuses' health_regen.
func regen_step() -> float:
	var multiplier := ((1.0 + gear.bonus("health_regen_pct"))
			* state.statuses.health_regen_multiplier(params.statuses))
	return regen.step(state.combat_ticks, params.ember_combat_ticks, state.dead, health,
			max_health(), multiplier)


## The class's [class] base_health (ClassDef.base_health), else combat.cfg's
## [health] max. Clients draw the max the snapshots carry (World sets
## bonus_max_health to make up the difference).
func base_max_health() -> float:
	if build and build.class_def and build.class_def.base_health > 0.0:
		return build.class_def.base_health
	return params.max_health


## Server: `points` level bonus points (levels past a full Wing tree) of the
## class's [level_bonus] stat (ClassDef.level_bonus): max health, damage and
## healing here; walking speed, roll and Ember costs in PlayerState (a server
## event). Raising max health doesn't heal.
func set_level_bonus(points: int) -> void:
	level_bonus_points = points
	var class_def: ClassDef = build.class_def if build else null
	var amount := class_def.level_bonus(points) if class_def else 0.0
	var stat := class_def.level_bonus_stat if class_def else ""
	level_bonus_health = amount if stat == "max_health" else 0.0
	level_bonus_damage = amount if stat == "damage" else 0.0
	level_bonus_healing = amount if stat == "healing" else 0.0
	state.set_level_bonus(roundi(amount * 1000.0) if stat == "move_speed" else 0,
			roundi(amount * 1000.0) if stat == "dodge_cost" else 0,
			roundi(amount * 1000.0) if stat == "ember_cost" else 0)
	health = minf(health, max_health())


## Client, drawing only: the look of wing level `level` (the drawn state's
## wing_level, so every player's): Astra's effect on a body with its own wings,
## a brighter glow on the code's placeholder wings. A --wing-fx=N look wins.
func _show_wing_level(level: int) -> void:
	if _wing_fx_override >= 0:
		level = _wing_fx_override
	if level == _drawn_wing_level:
		return
	_drawn_wing_level = level
	_character.set_wing_tier(level)
	_wing_material.emission_energy_multiplier = WING_GLOW + WING_GLOW_PER_LEVEL * level


## Server: this player's snapshot entry for other clients: what drawing it
## needs (PlayerState.view_array).
func get_view_snapshot() -> Array:
	return [peer_id, global_position, state.view_array(), Vector2(health, max_health())]


## Server: the damage modifier from this player's mastery passives and
## upgrades and gear (the weapon's weapon power, or the Wing Enhancement's wing
## power for a Wing ability, times Blaze) for one of its attacks (or abilities).
func damage_multiplier(attack: AttackParams) -> float:
	if build == null or attack == null:
		return 1.0
	var kind := _attack_kind(attack)
	# A Wing ability only gets the Wing tree's modifiers.
	var weapon_id := "" if state.is_using_wing() else state.weapon_id()
	var power := gear.wing_power if state.is_using_wing() else gear.weapon_power_for(weapon_id)
	return (build.damage_multiplier(weapon_id, kind[0], kind[1], health / max_health())
			* power * (1.0 + gear.bonus("damage_pct")) * (1.0 + level_bonus_damage))


## Server: the gear score this player's hits count as against armor: the
## weapon that's out (the Wing Enhancement's during a Wing ability), or the
## base gear score without an item.
func attack_gear_score(base: int) -> int:
	if state.is_using_wing():
		return gear.wing_gear_score if gear.wing_gear_score > 0 else base
	return gear.weapon_gear_score_for(state.weapon_id(), base)


## "light", "heavy" or "ability": what kind of attack this is for this
## player's weapon out (as the mastery trees name them).
func attack_kind(attack: AttackParams) -> String:
	return _attack_kind(attack)[0]


## [attack kind ("light", "heavy" or "ability"), ability id] of one of this
## player's attacks, as the mastery trees name them.
func _attack_kind(attack: AttackParams) -> PackedStringArray:
	if attack is AbilityParams:
		return PackedStringArray(["ability", (attack as AbilityParams).id])
	var heavy := attack == state.weapon(params).heavy_attack
	return PackedStringArray(["heavy" if heavy else "light", ""])


## Server: the crit multiplier (Headsman, Predator: [crit] in data/combat.cfg)
## of the weapon tree that's out for this attack on a target that was (or
## wasn't) staggered before the hit, and is (or isn't) a backstab; 1 = no crit
## (and always during a Wing ability).
func crit_multiplier(attack: AttackParams, target_staggered: bool, backstab := false) -> float:
	if build == null or attack == null or state.is_using_wing():
		return 1.0
	var kind := _attack_kind(attack)
	return build.crit_multiplier(state.weapon_id(), kind[0], kind[1], target_staggered,
			params.crit_damage_multiplier, backstab)


## Server: the weapon tree's damage multiplier for this attack when it's a
## backstab (Backstab passives); 1 otherwise or during a Wing ability.
func backstab_multiplier(attack: AttackParams) -> float:
	if build == null or attack == null or state.is_using_wing():
		return 1.0
	var kind := _attack_kind(attack)
	return build.backstab_multiplier(state.weapon_id(), kind[0], kind[1])


## Server: the execute bonus (Finishing Thrust) of the weapon that's out, as
## (amount, threshold) for MasteryTree.execute_multiplier; zero during a Wing
## ability.
func execute_bonus() -> Vector2:
	if build == null or state.is_using_wing():
		return Vector2.ZERO
	return build.execute_bonus(state.weapon_id())


## Server: the perk `id` (PerkDefs) if this player's gear has it working now:
## a head, chest, legs or Wing Enhancement perk while worn; a weapon perk only
## while its weapon is out and not during a Wing ability. Else null.
func perk(id: String) -> PerkDefs.PerkDef:
	if gear.has_perk(id) or (not state.is_using_wing()
			and gear.weapon_perk(state.weapon_id()) == id):
		return PerkDefs.current().get_perk(id)
	return null


## Server: the mastery modifier on the stamina this player's blocked hits cost.
func block_stamina_multiplier() -> float:
	var gear_cut := maxf(0.0, 1.0 - gear.bonus("block_stamina_reduction"))
	return (build.block_stamina_multiplier(state.weapon_id()) if build else 1.0) * gear_cut


## Server: the Wing tree's modifier on damage this player takes.
func damage_taken_multiplier() -> float:
	return build.damage_taken_multiplier() if build else 1.0


# --- Local client ---

## Predicts one step from this tick's input and returns the inputs to send.
## move_input is camera-relative (x right, y back).
func client_predict(move_input: Vector2, buttons: int, aim_yaw: float, aim_pitch: float,
		delta: float, redundancy: int, view_tick: int = -1) -> Array:
	_reconcile(delta)
	var world := Vector3(move_input.x, 0.0, move_input.y).rotated(Vector3.UP, get_camera_yaw())
	var move := Vector2(world.x, world.z).limit_length(1.0)
	var input := [_next_seq, move, buttons, aim_yaw, aim_pitch, view_tick]
	_next_seq += 1
	_pending_inputs.append(input)
	if _pending_inputs.size() > MAX_PENDING_INPUTS:
		_predictions.erase(_pending_inputs.pop_front()[0])
	_simulate(move, buttons, aim_yaw, aim_pitch, delta)
	# Counted here rather than in _simulate: a swap that only happens in a
	# reconcile replay (the server let it through sooner) still counts.
	if state.equipped != _last_equipped:
		swaps += 1
	_last_equipped = state.equipped
	_predictions[input[0]] = [global_position, state.copy()]
	return _pending_inputs.slice(-redundancy)


func client_receive_ack(pos: Vector3, vel: Vector3, ack_seq: int, state_data: Array) -> void:
	if ack_seq < _last_ack_seq:
		return
	_last_ack_seq = ack_seq
	_latest_ack = [pos, vel, ack_seq, state_data]


## If the server disagrees with what we predicted for its last processed input,
## rewinds to the server's state and replays every input it hasn't processed yet.
func _reconcile(delta: float) -> void:
	if _latest_ack.is_empty():
		return
	var server_pos: Vector3 = _latest_ack[0]
	var server_vel: Vector3 = _latest_ack[1]
	var ack_seq: int = _latest_ack[2]
	var server_state := PlayerState.from_array(_latest_ack[3])
	_latest_ack = []
	var predicted: Variant = _predictions.get(ack_seq)
	# Keep the entry for ack_seq itself: the next snapshot may acknowledge the same
	# input again (no new input processed in between) and needs it to compare.
	while not _pending_inputs.is_empty() and _pending_inputs[0][0] <= ack_seq:
		var seq: int = _pending_inputs.pop_front()[0]
		if seq != ack_seq:
			_predictions.erase(seq)
	if _reconciled_seq != ack_seq:
		_predictions.erase(_reconciled_seq)
		_reconciled_seq = ack_seq
	var agrees: bool = (predicted != null
			and server_pos.distance_to(predicted[0]) < RECONCILE_TOLERANCE
			and server_state.matches(predicted[1]))
	if agrees and server_pos == predicted[0]:
		return
	# Agreeing, but a hair off: taken over below all the same (uncounted, too
	# small to see). Left alone, it grew to a few cm at the next corner.

	# Seq 0 is just the initial sync to the spawn point, and server events (stagger,
	# death, respawn) can't be predicted; only other disagreements are real errors.
	var expected: bool = agrees or ack_seq == 0 or (predicted != null
			and server_state.server_events != predicted[1].server_events)
	if not expected:
		corrections += 1
		if verbose:
			print("[client] unexpected correction at seq %d: server %s, predicted %s\n  server state %s\n  predicted state %s" % [
					ack_seq, server_pos, predicted[0] if predicted != null else "none",
					server_state.to_array(), predicted[1].to_array() if predicted != null else "none"])
	var drawn_at := global_position
	global_position = server_pos
	velocity = server_vel
	state = server_state
	# The body's own floor flag also steers move_and_slide's floor snapping, so
	# it must agree with the restored state, both ways.
	PlayerMovement.match_floor_flag(self, state.on_floor)
	_predictions[ack_seq] = [server_pos, server_state.copy()]
	for input in _pending_inputs:
		PlayerMovement.step(self, state, input[1], input[2], input[3], params, delta, input[4])
		_predictions[input[0]] = [global_position, state.copy()]
	if agrees:
		hair_corrections += 1
	elif expected:
		expected_corrections += 1
	else:
		worst_correction = maxf(worst_correction, global_position.distance_to(drawn_at))
	# The model and camera glide from where they were drawn (CorrectionSmoothing).
	if _smoothing:
		_smoothing.add_jump(global_position - drawn_at)


## Where the body is drawn (the position plus a correction's glide; client).
func drawn_position() -> Vector3:
	return global_position + _draw_offset


## Client: the way the drawn body faces (radians).
func drawn_yaw() -> float:
	return _model.rotation.y


## Client: whether the body is drawn fishing (FishingLines), standing with its rod out.
func drawn_fishing() -> bool:
	return _tool_kind == "rod" and _tool_hand != null and _tool_hand.visible


## Client: the drawn rod's tip, where its line leaves it.
func rod_tip() -> Vector3:
	return _tool.global_transform * ToolMeshes.ROD_TIP


func get_camera_yaw() -> float:
	return _camera_pivot.rotation.y if _camera_pivot else 0.0


## Radians, up = positive (the camera below the player looking up).
func get_camera_pitch() -> float:
	return _spring_arm.rotation.x if _spring_arm else 0.0


## Test bot screenshots: turn the camera to look where the bot aims.
func set_camera_yaw(yaw: float) -> void:
	if _camera_pivot:
		_camera_pivot.rotation.y = yaw


## Test bot screenshots: the bot's aim pitch (so the crosshair shows its aim).
func set_camera_pitch(pitch: float) -> void:
	if _spring_arm:
		_spring_arm.rotation.x = pitch


## Where this player's crosshair line runs (AimRay), from its position and the
## aim of its last simulated input (server: the authoritative one). The aim
## point along it is World.aim_point.
func aim_ray() -> AimRay:
	return AimRay.create(global_position, last_aim_yaw, last_aim_pitch, AimRay.tuned())


func _setup_camera() -> void:
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	_camera_pivot_height = Tuning.get_value("camera", "camera", "pivot_height")
	_camera_pivot.position.y = _camera_pivot_height
	add_child(_camera_pivot)
	_smoothing = CorrectionSmoothing.new(
			Tuning.get_value("network", "client", "correction_smoothing"),
			Tuning.get_value("network", "client", "correction_snap_distance"))
	_spring_arm = SpringArm3D.new()
	# Over the shoulder: the arm's origin is AimRay.shoulder (right of the yaw).
	_shoulder_offset = Tuning.get_value("camera", "camera", "shoulder_offset")
	_spring_arm.position.x = _shoulder_offset
	_spring_arm.spring_length = Tuning.get_value("camera", "camera", "distance")
	_spring_arm.collision_mask = 1
	_spring_arm.margin = 0.2
	_spring_arm.rotation.x = deg_to_rad(Tuning.get_value("camera", "camera", "start_pitch"))
	_camera_pivot.add_child(_spring_arm)
	_camera = Camera3D.new()
	_spring_arm.add_child(_camera)
	_camera.make_current()
	_ground_clearance = Tuning.get_value("camera", "clearance", "ground")
	_water_clearance = Tuning.get_value("camera", "clearance", "water")
	_see_through_radius = Tuning.get_value("camera", "trees", "see_through_radius")


## Every frame, after the pivot moved: the camera at the spring arm's length
## (walls, houses, props: its cast on layer 1 at the last physics tick),
## pulled in further to stay out of the terrain and water (CameraClamp).
## The arm alone let the camera under the ground: its cast (the camera's
## near-plane pyramid against the terrain's trimesh) left the camera touching
## the ground, so the near plane cut through it, and now and then missed the
## terrain entirely and went to full length under it (a probe on Mirror Lake's
## shore: 8% of upward looks); and it only runs on physics ticks, so turning
## the camera between ticks swung it at the old length. Tree trunks don't stop
## it (CameraPass): the trees' shaders draw them see-through. Drawing only.
func _place_camera() -> void:
	if not _camera_terrain_looked:
		_camera_terrain_looked = true
		_camera_passes = CameraPass.rids(get_tree())
		for rid in _camera_passes:
			_spring_arm.add_excluded_object(rid)
		var world := get_node_or_null("/root/Main/World")
		var map: GameMap = world.get("map") if world else null
		_camera_terrain = map.terrain if map else null
	var length := minf(_spring_arm.get_hit_length(), _clear_arm_length())
	if is_instance_valid(_camera_terrain):
		var shape := _camera_terrain.shape()
		var offset := _camera_terrain.global_position.y
		var ground := _ground_clearance
		var water := _water_clearance
		length = CameraClamp.arm_length(_spring_arm.global_position,
				_spring_arm.global_basis.z.normalized(), length,
				func(x: float, z: float) -> float:
					return CameraClamp.floor_on(shape, offset, x, z, ground, water))
	_camera.position = Vector3(0.0, 0.0, length)
	# The middle of the body as the camera sees it: between the crosshair's
	# line (the shoulder) and the player, at the chest.
	var focus := (_spring_arm.global_position + _camera_pivot.global_position) / 2.0
	focus.y -= SEE_THROUGH_DROP
	RenderingServer.global_shader_parameter_set(&"see_through_focus",
			Vector4(focus.x, focus.y, focus.z, _see_through_radius))


## Every frame: pulls the shoulder (the arm's origin, shoulder_offset right
## of the pivot) in when a wall stands beside the head, and returns how far
## the arm may reach from there before a wall (layer 1), so the camera never
## sees through one (tree trunks aside, CameraPass). Standing against the palisade put the shoulder inside the
## wall collider, where the spring arm's own cast found nothing and the
## camera went to full length behind the wall (Evan's 2026-12-21 playtest).
## A sphere a little larger than the near plane is swept, from the pivot to
## the shoulder, then back along the arm. Drawing only.
func _clear_arm_length() -> float:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return INF
	if _camera_probe == null:
		_camera_probe = PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = CAMERA_PROBE_RADIUS
		_camera_probe.shape = ball
		_camera_probe.collision_mask = _spring_arm.collision_mask
		_camera_probe.exclude = [get_rid()] + _camera_passes
	var pivot := _camera_pivot.global_position
	var side := _camera_pivot.global_basis.x * _shoulder_offset
	_camera_probe.transform = Transform3D(Basis.IDENTITY, pivot)
	_camera_probe.motion = side
	var free := space.cast_motion(_camera_probe)
	var safe: float = free[0] if free.size() == 2 else 1.0
	_spring_arm.position.x = _shoulder_offset * safe
	var origin := pivot + side * safe
	var back := _spring_arm.global_basis.z.normalized() * _spring_arm.spring_length
	_camera_probe.transform = Transform3D(Basis.IDENTITY, origin)
	_camera_probe.motion = back
	free = space.cast_motion(_camera_probe)
	var reach: float = free[0] if free.size() == 2 else 1.0
	return _spring_arm.spring_length * reach


func _modal_ui_open() -> bool:
	for node in get_tree().get_nodes_in_group(&"modal_ui"):
		if node is CanvasItem and node.visible:
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		# Clicks recapture the mouse, but not wheel scrolls (a scroll that a
		# panel's list didn't use falls through to here) or while a panel is open.
		var wheel: bool = event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
		if not wheel and not _modal_ui_open():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensitivity := deg_to_rad(Tuning.get_value("camera", "camera", "mouse_sensitivity"))
		var min_pitch := deg_to_rad(Tuning.get_value("camera", "camera", "min_pitch"))
		var max_pitch := deg_to_rad(Tuning.get_value("camera", "camera", "max_pitch"))
		_camera_pivot.rotation.y -= event.relative.x * sensitivity
		_spring_arm.rotation.x = clampf(
				_spring_arm.rotation.x - event.relative.y * sensitivity, min_pitch, max_pitch)


# --- Remote client ---

func push_snapshot(server_time: float, pos: Vector3, state_data: Array) -> void:
	if _snapshots.is_empty():
		global_position = pos
	_snapshots.append([server_time, pos, PlayerState.from_array(state_data)])
	if _snapshots.size() > MAX_SNAPSHOTS:
		_snapshots.pop_front()


## The server time of its newest snapshot sample.
func newest_sample() -> float:
	return _snapshots[-1][0] if not _snapshots.is_empty() else INF


## `max_ahead`: seconds it may be drawn past its newest sample, carrying on at
## its last velocity if under `max_speed` m/s (a skipped or lost snapshot:
## SnapshotGap).
func interpolate(render_time: float, max_ahead := 0.0, max_speed := 0.0) -> void:
	if _snapshots.is_empty():
		return
	while _snapshots.size() >= 2 and _snapshots[1][0] <= render_time:
		_dropped = _snapshots.pop_front()
	var from: Array = _snapshots[0]
	var from_state: PlayerState = from[2]
	var new_pos: Vector3 = from[1]
	var yaw := from_state.yaw
	var dodge_progress := from_state.dodge_progress(params)
	var attack_tick := float(from_state.attack_tick)
	var drawn_velocity := Vector3.ZERO
	if _snapshots.size() >= 2 and render_time > from[0]:
		var to: Array = _snapshots[1]
		var to_state: PlayerState = to[2]
		var step: Vector3 = to[1] - from[1]
		drawn_velocity = step / maxf(to[0] - from[0], 0.001)
		var weight: float = (render_time - from[0]) / (to[0] - from[0])
		new_pos = from[1].lerp(to[1], weight)
		var teleport_ago := to_state.ticks_since_teleport(from_state, params)
		if teleport_ago >= 0:
			# A teleport (Blink) between the two: snap across the gap, don't glide.
			var at: float = to[0] - teleport_ago / float(Engine.physics_ticks_per_second)
			new_pos = to[1] if render_time >= at else from[1]
		yaw = lerp_angle(from_state.yaw, to_state.yaw, weight)
		if from_state.is_dodging() and to_state.dodge_tick > from_state.dodge_tick:
			dodge_progress = lerpf(dodge_progress, to_state.dodge_progress(params), weight)
		if (from_state.is_attacking() and to_state.attack_serial == from_state.attack_serial
				and to_state.attack_tick > from_state.attack_tick):
			attack_tick = lerpf(from_state.attack_tick, to_state.attack_tick, weight)
	elif render_time > from[0]:
		var attack := from_state.current_attack(params)
		if attack:
			attack_tick = SnapshotGap.attack_tick(from[0], attack_tick, render_time, max_ahead,
					attack.total_ticks(), Engine.physics_ticks_per_second)
	if render_time > from[0] and _snapshots.size() < 2 and not _dropped.is_empty() \
			and from_state.ticks_since_teleport(_dropped[2], params) < 0:
		drawn_velocity = SnapshotGap.velocity(_dropped[0], _dropped[1], from[0], from[1])
		new_pos = SnapshotGap.position(from[0], from[1], drawn_velocity, render_time, max_ahead, max_speed)
	if glide:
		new_pos = glide.step(new_pos, render_time, newest_sample())
	distance_seen += global_position.distance_to(new_pos)
	global_position = new_pos
	view_state = from_state
	_set_status_text(from_state.statuses.summary(params.statuses))
	_show(from_state, yaw, dodge_progress, attack_tick, drawn_velocity)


# --- Client feedback ---

func set_health(value: float) -> void:
	if value == health:
		return
	health = value
	_update_label()


## Client: the server says this player's Hold the Line poked (drawing only,
## PlayerAnimation.poke_time). `delay` s: others are drawn that far in the
## past, so their poke starts then.
func show_line_poke(delay: float) -> void:
	_poke_at = Time.get_ticks_msec() + roundi(maxf(delay, 0.0) * 1000.0)


## Shows a hit, evade, block or defeat reported by the server.
func show_hit(damage: float, result: int) -> void:
	HitFeedback.spawn_label(self, 2.4, damage, result)
	if HitFeedback.flashes(result):
		_hit_flash_until = Time.get_ticks_msec() + HIT_FLASH_MS


func _update_label() -> void:
	# Your own health is on the HUD; a label over your head just covers others'.
	_name_label.visible = not is_local
	var status := "Defeated" if health <= 0.0 else str(ceili(health))
	_name_label.text = "%s\n%s" % [AccountService.player_name(self, peer_id), status]
	if not _status_text.is_empty():
		_name_label.text += "\n" + _status_text


## Client: the server sent (or forgot) a player's character name.
## Not on a body just taken out of World/Players and not yet freed (it left
## view in the same network poll as a name came: a player back from
## character select at once).
func _on_name_changed(peer: int) -> void:
	if peer == peer_id and is_inside_tree():
		_update_label()


## The status line under a remote player's health ("Bleed x3, Slow"; client).
func _set_status_text(text: String) -> void:
	if text == _status_text:
		return
	_status_text = text
	_update_label()


## Nameplate colour for players in your party (client, cosmetic). Set by
## PartySystem every frame.
func set_party_member(member: bool) -> void:
	var color := PARTY_NAME_COLOR if member else Color.WHITE
	_name_label.modulate = Color(color, _name_label.modulate.a)  # keeps a view fade's alpha


## A nameplate (and its health and status lines) at `alpha`: its text and
## outline, keeping their colours (client, drawing only; Enemy uses it too).
static func fade_label(label: Label3D, alpha: float) -> void:
	if label.modulate.a != alpha:
		label.modulate.a = alpha
		label.outline_modulate.a = alpha


## True while one of this player's thrown axes is in flight: the right hand's
## axe is hidden (client, cosmetic). Set by ProjectileSystem every frame.
func set_axe_thrown(thrown: bool) -> void:
	_axe_thrown = thrown


## Applies facing, the body's animation (PlayerAnimation: idle/walk/run, jump, roll,
## attack, block, stagger, death), weapon model and swing, hitbox and color.
## Client only. view supplies the discrete state (attack type, ability, weapon,
## dead, staggered, i-frames, parry); yaw, dodge_progress and attack_tick may
## be interpolated, and attack_tick is -1 when not attacking; drawn_velocity is
## the drawn velocity (m/s, world).
func _show(view: PlayerState, yaw: float, dodge_progress: float, attack_tick: float,
		drawn_velocity: Vector3) -> void:
	var attack := view.attack_params(params) if attack_tick >= 0.0 else null
	var ability := attack as AbilityParams
	var ability_id := ability.id if ability else ""

	# Whirlwind Edge and Spinning Staves turn the body round with their clip
	# ([move_spin]); Vortex and Talon Spin also spin the whole model fast in
	# code ([move_fast_spin], PlayerAnimation.model_spin).
	var lift := ability.leap_lift(attack_tick) if ability else 0.0
	_model.rotation.y = yaw + PlayerAnimation.spin_for(view, attack, attack_tick,
			PlayerAnimation.tuned())
	_model.position = _draw_offset + Vector3.UP * lift
	_animate_body(view, attack, attack_tick, dodge_progress,
			PlayerAnimation.facing_velocity(Vector2(drawn_velocity.x, drawn_velocity.z), yaw),
			drawn_velocity.y)

	var model := view.weapon(params).model
	var axes := model == "dual_axes"
	var spear := model == "spear"
	var polearm_or_greataxe := model in ["halberd", "greataxe"]
	var own_model := polearm_or_greataxe or model in ASSASSIN_MODELS or model in RANGER_MODELS
	_sword_pivot.visible = not axes and not spear and not own_model
	_shield_pivot.visible = not axes and not spear and not own_model
	_axe_right_pivot.visible = axes and not _axe_thrown
	_axe_left_pivot.visible = axes
	_spear_pivot.visible = spear
	var shield_up := view.blocking or ability_id in ["shield_charge", "riposte", "shield_wall"]
	_shield_pivot.position = SHIELD_RAISED if shield_up else SHIELD_REST
	_shield_pivot.rotation.y = 0.0 if shield_up else SHIELD_REST_YAW
	# A swap starts with the (new) weapon lowered and raises it.
	var lowered := 1.0 - view.swap_tick / float(params.swap_ticks) if view.is_swapping() else 0.0
	if axes:
		var pitches := _axe_pitches(attack, view.attack_type, ability_id, attack_tick)
		_axe_right_pivot.rotation.x = lerpf(pitches.x, WEAPON_LOWERED, lowered)
		_axe_left_pivot.rotation.x = lerpf(pitches.y, WEAPON_LOWERED, lowered)
	elif spear:
		var spear_pose := _spear_pose(attack, view.attack_type, ability_id, attack_tick)
		_spear_pivot.rotation = Vector3(lerpf(spear_pose.x, WEAPON_LOWERED, lowered), spear_pose.y, 0.0)
		_spear_pivot.position = _spear_rest_position + Vector3(0.0, 0.0, spear_pose.z)
	else:
		var pose := _sword_pose(attack, view.attack_type, ability_id, attack_tick)
		_sword_pivot.rotation = Vector3(lerpf(pose.x, WEAPON_LOWERED, lowered), pose.y, 0.0)
		_sword_pivot.position = _sword_rest_position + Vector3(0.0, 0.0, pose.z)
	_show_halberd_greataxe(model, view, attack, ability_id, attack_tick, lowered)
	_show_hammer(model == "war_hammer", attack, view.attack_type, ability_id, attack_tick, lowered)
	_show_assassin(model, attack, view.attack_type, ability_id, attack_tick, lowered)
	_show_ranger(model, attack, attack_tick, lowered)
	_hold_weapons(_vault_plant(attack, ability_id, attack_tick, drawn_velocity.y), _dive_lead)

	var line := _beam_line(view, attack, yaw)
	_show_hitbox(attack, attack_tick, line)
	_beam.update(attack, attack_tick, line[0], line[1], line[2])
	if _attack_area:
		_attack_area.update(_in_reach(attack), attack_tick, global_position + _draw_offset, yaw,
				state.on_floor, get_node_or_null("/root/Main/World/Map") as GameMap)
	_pulse_ring(attack, attack_tick)
	_landing_dust(view, ability, attack_tick)
	if _marker:
		_marker.show_for(view.statuses, params.statuses)
	_show_phoenix(view, attack, attack_tick)

	# Hyper armor, from the drawn attack timeline (predicted or interpolated).
	var armored := (not view.dead and attack != null
			and attack.has_hyper_armor(floori(attack_tick)))
	if view.dead:
		var progress := view.rebirth_progress(params)
		_material.albedo_color = (DEAD_COLOR.lerp(REBIRTH_GLOW_COLOR, progress) if progress >= 0.0
				else DEAD_COLOR)
	elif Time.get_ticks_msec() < _hit_flash_until:
		_material.albedo_color = HIT_COLOR
	elif view.is_invulnerable(params):
		_material.albedo_color = INVULNERABLE_COLOR
	elif view.is_parrying(params):
		_material.albedo_color = PARRY_COLOR
	elif armored:
		_material.albedo_color = _base_color.lerp(ARMOR_COLOR, ARMOR_TINT)
	else:
		_material.albedo_color = _base_color
	_material.metallic = ARMOR_METALLIC if armored else 0.0
	_material.roughness = ARMOR_ROUGHNESS if armored else 1.0
	# Stealth (Veiled): faint to everyone, its own player included; others
	# also lose its nameplate. Visual only: its position is still sent.
	var veiled := view.statuses.veiled(params.statuses) and not view.dead
	# Coming into view or leaving it (ViewFade, World): the fade multiplies
	# the veil's alpha, never the colour, so tints and the veil keep theirs.
	var alpha := ViewFade.times(VEILED_ALPHA if veiled else 1.0, view_fade)
	var mode := (BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0
			else BaseMaterial3D.TRANSPARENCY_DISABLED)
	if _material.transparency != mode:  # a set queues a shader update, even the same
		_material.transparency = mode
		_joint_material.transparency = mode
	_material.albedo_color.a = alpha
	# The joints: the same colour, darker (flashes and the fade included).
	_joint_material.albedo_color = Color(_material.albedo_color.darkened(JOINT_DARKEN),
			_material.albedo_color.a)
	_joint_material.metallic = _material.metallic
	_joint_material.roughness = _material.roughness
	# A model with its own materials: the same colour tints its textures.
	_character.show_look(_material.albedo_color,
			Vector2(ARMOR_METALLIC, ARMOR_ROUGHNESS) if armored else CharacterModel.NO_SHEEN,
			1.0 if not view.dead and Time.get_ticks_msec() < _hit_flash_until else 0.0)
	_name_label.visible = not is_local and not veiled
	fade_label(_name_label, view_fade.alpha() if view_fade else 1.0)
	# Weapons, wings and the gathering tool share their materials with other
	# players, so they can't fade: hidden for the faint half of a fade.
	if view_fade and view_fade.alpha() < ViewFade.CARRIED_FROM:
		for carried: Node3D in [_right_hand, _left_hand, _tool_hand, _rebirth_fire]:
			carried.visible = false
		for wing: Node3D in _wing_pivots:
			wing.visible = false


## The rigged body's clip for this frame (PlayerAnimation) and the hands'
## followers. Weapons are hidden while dead (the body lies, they'd stand) and
## while a gathering clip plays (the right hand holds its tool instead).
func _animate_body(view: PlayerState, attack: AttackParams, attack_tick: float,
		dodge_progress: float, ground_velocity: Vector2, vertical_speed: float) -> void:
	var now := Time.get_ticks_msec()
	if not view.on_floor and _drawn_on_floor:
		_air_since = now
		_takeoff_y = _model.global_position.y
	_drawn_on_floor = view.on_floor
	if view.dead and not _drawn_dead:
		_dead_since = now
	_drawn_dead = view.dead
	var staggered := view.is_staggered() or view.is_forced()
	if staggered and not _drawn_staggered:
		_stagger_since = now
	_drawn_staggered = staggered
	var timing := PlayerAnimation.tuned()
	if view.gather_anim != _drawn_gather:
		_gather_since = now - roundi(PlayerAnimation.gather_started_ago(view, timing.tick_seconds) * 1000.0)
		# A gather that ended (done or cancelled) while its pose showed: the
		# body gets up (if the pose has a way out, standing still).
		_stand_anim = _drawn_gather if view.gather_anim == 0 and _drawn_gathering else 0
		_stand_since = now
	_drawn_gather = view.gather_anim
	var ability := attack as AbilityParams
	var action := ability.id if ability else ""
	if not ability and view.attack_type == PlayerState.ATTACK_LIGHT and attack:
		action = "light"
	elif not attack and view.blocking:
		action = "guard"
	# Spear light and Perforate drive the arms from hit windows. Keep locomotion
	# underneath instead of layering the shared stab on the same joints.
	var thrust := (_fighter_pose != null and view.weapon(params).model == "spear"
			and action in ["perforate", "light"])
	var poke_age := (now - _poke_at) / 1000.0 if _poke_at >= 0 else -1.0
	var pick := PlayerAnimation.pick(view, null if thrust else attack,
			-1.0 if thrust else attack_tick, dodge_progress, ground_velocity,
			vertical_speed, -1.0 if view.on_floor else (now - _air_since) / 1000.0,
			(now - _dead_since) / 1000.0, (now - _stagger_since) / 1000.0, _rebirth_rise(view),
			timing, _attack_on_move, (now - _gather_since) / 1000.0,
			poke_age,
			_stand_anim, (now - _stand_since) / 1000.0)
	if not pick.standing_up:
		_stand_anim = 0  # over, or cut short (moving, blocking, an attack...)
	_attack_on_move = pick.attack_on_move
	_character.contact = view.on_floor and not view.dead
	if _character.ranger_pose != null:
		_character.ranger_pose.prepare(view.weapon(params).model, attack, attack_tick)
	var blend := pick.blend_from(_character.clip, timing, _drawn_gathering)
	_character.show_pick(pick, blend, timing.upper_blend, view.weapon(params).model)
	_drawn_gathering = pick.gathering
	_hold_handle(view, pick, timing)
	# A dive pitches the whole body forward about its middle (Diving Strike),
	# the weapons pointing ahead of the head.
	_roll_pivot.rotation.x = -deg_to_rad(pick.pitch) + _launch_tilt(view, staggered, now)
	_dive_lead = clampf(pick.pitch / timing.dive_pitch, 0.0, 1.0) if timing.dive_pitch > 0.0 else 0.0
	if _fighter_pose:
		if view.dead or pick.gathering or pick.standing_up:
			action = "skip"
		elif staggered:
			action = "stagger"
		elif action == "diving_strike" and pick.clip == PlayerAnimation.DIVE_STRIKE:
			_roll_pivot.rotation.x = _fighter_pose.dive_pitch(ability, attack_tick,
					FighterPose.progress(attack, attack_tick))
		# Ease cosmetic height and pitch together on interruption. Keep
		# the weapon floor in the same frame as the visible actor.
		var dive := _fighter_pose.dive_transform(action == "diving_strike",
				_model.position.y - _draw_offset.y, _roll_pivot.rotation.x, _character._delta)
		_model.position.y = _draw_offset.y + dive.x
		_roll_pivot.rotation.x = dive.y
		var height := dive.x
		if action == "vault" and not view.on_floor:
			height = maxf(height, _model.global_position.y - _takeoff_y)
		var frame := Transform3D(Basis(Vector3.UP, PI), Vector3.UP * height)
		frame = frame * _roll_pivot.transform * _character.transform * _character._model.transform
		_fighter_pose.apply(_character, view.weapon(params).model, action, attack, attack_tick,
				dodge_progress, poke_age, frame * _character.skeleton.transform, vertical_speed, blend)
	_right_hand.transform = _character.hand_transform(true)
	_left_hand.transform = _character.hand_transform(false)
	# Weapons are put away while a gathering pose (or the recall kneel) plays;
	# a gathering clip's tool comes out.
	var gathering := pick.gathering
	_right_hand.visible = not view.dead and not gathering
	_left_hand.visible = not view.dead and not gathering
	var tool := ToolMeshes.kind_for_gather_anim(view.gather_anim) if gathering and not view.dead else ""
	_tool_hand.visible = tool != ""
	if tool != "":
		_tool_hand.transform = _right_hand.transform
		if tool != _tool_kind:
			_tool.mesh = ToolMeshes.mesh(tool)
			_tool_kind = tool


## A two-handed weapon ([two_hand]: Greataxe, War Hammer, Halberd) out: the
## left hand goes onto its handle below the right (CharacterModel.hold_handle)
## in every pick that holds it with both hands
## (PlayerAnimation.holds_with_both_hands), and off for the rest, the weapon
## thrown (Hurl) or another weapon out.
func _hold_handle(view: PlayerState, pick: PlayerAnimation, timing: PlayerAnimation.Timing) -> void:
	var model := view.weapon(params).model
	var two_handed := timing.two_hand.has(model) and _two_hand_pivot(model) != null
	if two_handed:
		_two_hand_model = model
	if _two_hand_model == "":
		return
	var on := (two_handed and pick.holds_with_both_hands() and not view.dead
			and not (model == "greataxe" and _axe_thrown))
	var hold: Vector2 = timing.two_hand.get(_two_hand_model, Vector2.ZERO)
	_character.hold_handle(on, pick.two_hand_carry(), _grips[_two_hand_pivot(_two_hand_model)],
			hold.x, timing)


## The carried pivot of a two-handed weapon model, or null.
func _two_hand_pivot(model: String) -> Node3D:
	match model:
		"halberd":
			return _halberd_pivot
		"greataxe":
			return _greataxe_pivot
		"war_hammer":
			return _hammer_pivot
	return null


## A launch (a forced move with height: Rising Cut) tips the body back, face
## up, over the stagger clip while it rises and falls, eased away on landing
## (LaunchPose; radians, positive = back). Height above where it left the
## floor; dead = no tilt (the death clip wins).
func _launch_tilt(view: PlayerState, moved: bool, now: int) -> float:
	var delta := 0.0 if _launch_at_ms < 0 else (now - _launch_at_ms) / 1000.0
	_launch_at_ms = now
	if view.dead:
		_launch.reset()
		return 0.0
	if not moved and not _launch.launched:
		return 0.0
	var height := 0.0 if view.on_floor else _model.global_position.y - _takeoff_y
	return _launch.step(delta, view.is_forced(), height, 0.0, LaunchPose.tuned())


## Puts every carried weapon back at its grip in its hand (after the _show_*
## functions' code-made poses). In a clip that holds one long weapon in both
## hands (PlayerAnimation.TWO_HANDED: the spear's thrust and guard), the spear
## points from the right hand through the left instead, and in the guard its
## shaft slides toward the butt ([block_spear] shaft_slide) so the hands hold
## it nearer its middle. In a one-handed stab (PlayerAnimation.LEVEL_THRUSTS:
## Perforate, the Riposte counter) the spear or sword points straight ahead
## of the body, its point leading the thrust; in a throw (Javelin Cast) the
## spear points ahead and a little up ([move_throw] spear_pitch), its point
## leading toward the aim. `plant` (0..1, Vault) turns the spear to point
## straight down from the hand; `lead` (0..1, a dive) turns every handled
## weapon to point the way the head does (down the dive, ahead of the hands).
func _hold_weapons(plant := 0.0, lead := 0.0) -> void:
	for pivot in _grips:
		pivot.transform = _grips[pivot]
	if _fighter_pose and (_spear_pivot.visible or _sword_pivot.visible or _axe_left_pivot.visible):
		if _spear_pivot.visible:
			_spear_pivot.transform = _fighter_pose.grip_right
		elif _sword_pivot.visible:
			_sword_pivot.transform = _fighter_pose.grip_right
		return
	var timing := PlayerAnimation.tuned()
	var ahead := -_model.global_transform.basis.z
	var both := _character.two_hand_weight()
	if both > 0.0 and _spear_pivot.visible:
		var grip := _grips[_spear_pivot]
		var aimed := CharacterModel.two_hand_aim(grip,
				_right_hand.transform.affine_inverse() * _left_hand.transform.origin)
		_spear_pivot.transform = Transform3D(grip.basis.slerp(aimed.basis, both), grip.origin)
		var guard := _character.clip_weight([PlayerAnimation.BLOCK_SPEAR])
		_spear_pivot.transform = CharacterModel.slide_along(_spear_pivot.transform,
				timing.spear_guard_slide * guard)
	var on_handle := _character.handle_weight()
	var two_hander := _two_hand_pivot(_two_hand_model)
	if on_handle > 0.0 and two_hander and two_hander.visible:
		# The handle runs from the left fist through the right toward the
		# head, the right hand that much nearer the head ([two_hand_<model>]).
		var grip := _grips[two_hander]
		var left := (_right_hand.transform.affine_inverse()
				* (_left_hand.transform * CharacterModel.GRIP_FIST))
		var aimed := CharacterModel.two_hand_aim(grip, grip.origin * 2.0 - left)
		var slide: float = timing.two_hand.get(_two_hand_model, Vector2.ZERO).y
		two_hander.transform = CharacterModel.slide_along(Transform3D(
				grip.basis.slerp(aimed.basis, on_handle), grip.origin), slide * on_handle)
	var level := _character.clip_weight(PlayerAnimation.LEVEL_THRUSTS)
	for pivot: Node3D in [_spear_pivot, _sword_pivot]:
		if level > 0.0 and pivot.visible:
			pivot.transform = CharacterModel.point_toward(pivot.transform,
					_right_hand.global_transform.basis.inverse() * ahead, level)
	var thrown := _character.clip_weight([PlayerAnimation.THROW])
	if thrown > 0.0 and _spear_pivot.visible:
		var pitch := deg_to_rad(timing.throw_spear_pitch)
		var up := _model.global_transform.basis.y.normalized()
		var throw_dir := ahead.normalized() * cos(pitch) + up * sin(pitch)
		_spear_pivot.transform = CharacterModel.point_toward(_spear_pivot.transform,
				_right_hand.global_transform.basis.inverse() * throw_dir, thrown)
	if plant > 0.0 and _spear_pivot.visible:
		var down := _right_hand.global_transform.basis.inverse() * Vector3.DOWN
		_spear_pivot.transform = CharacterModel.point_toward(_spear_pivot.transform, down, plant)
	if lead > 0.0:
		var ahead_world := _roll_pivot.global_transform.basis.y.normalized()
		for pivot in _hilt_pivots:
			if not pivot.visible:
				continue
			var hand := pivot.get_parent() as Node3D
			var held := pivot.transform
			var toward := hand.global_transform.basis.inverse() * ahead_world
			var aimed := CharacterModel.two_hand_aim(held, held.origin + toward)
			pivot.transform = Transform3D(held.basis.slerp(aimed.basis, lead), held.origin)


## How planted Vault's spear is (0..1): fully while the drawn body rises at
## VAULT_PLANT_FULL_SPEED or faster, letting go toward the top (the windup and
## recovery hold it as usual).
static func _vault_plant(attack: AttackParams, ability_id: String, attack_tick: float,
		vertical_speed: float) -> float:
	if ability_id != "vault" or attack == null or attack_tick >= attack.recovery_start_tick():
		return 0.0
	return clampf(vertical_speed / VAULT_PLANT_FULL_SPEED, 0.0, 1.0)


## Where a beam attack is drawn, in model space: [start, unit direction, length
## (m)]. An aimed beam (AttackParams.aimed_beam) runs from AimRay.beam_origin
## toward the aim point, as the server tests it (World._beam_of): the local
## player casts its own crosshair (World.aim_point, like its cosmetic throws);
## for others it heads for their crosshair's line at the beam's range, rebuilt
## from the drawn facing and the synced PlayerState.beam_pitch. Anything else:
## level from the hands (BeamVisual.START) to the hitbox's far end.
func _beam_line(view: PlayerState, attack: AttackParams, yaw: float) -> Array:
	if attack == null or not attack.aimed_beam:
		var reach := attack.hitbox_range + BeamVisual.START.z if attack else 1.0
		return [BeamVisual.START, Vector3.FORWARD, reach]
	var tuning := AimRay.tuned()
	var origin := AimRay.beam_origin(global_position, yaw, tuning)
	var direction: Vector3
	var world := get_node_or_null("/root/Main/World") as World
	if is_local and world:
		direction = AimRay.beam_direction(origin, world.aim_point(self, attack.allies_only),
				aim_ray(), tuning)
	else:
		var reach := attack.aim_reach(tuning.melee_reach_fraction)
		var ray := AimRay.create(global_position, AimRay.aim_yaw_for_facing(yaw, reach, tuning),
				deg_to_rad(view.beam_pitch), tuning)
		direction = AimRay.beam_direction(origin, ray.point_at(attack.hitbox_range), ray, tuning)
	var to_model := _model.global_transform.affine_inverse()
	return [to_model * origin, (to_model.basis * direction).normalized(), attack.hitbox_range]


## Maelstrom ("ability_range" nodes): the ability in use with its hitbox range
## times the weapon tree's multiplier for it (Vortex reaches 7 m instead of
## 3.5). The one rule: the server's hit test (World._with_range_upgrade) and
## the local player's F3 hitbox. No build (a remote player on a client) or a
## Wing ability = the attack unchanged.
static func with_range_upgrade(char_build: CharacterBuild, view: PlayerState,
		attack: AttackParams) -> AttackParams:
	var ability := attack as AbilityParams
	if ability == null or char_build == null or view.is_using_wing():
		return attack
	var factor := char_build.range_multiplier(view.weapon_id(), ability.id)
	return attack if is_equal_approx(factor, 1.0) else attack.range_copy(attack.hitbox_range * factor)


## Client: `attack` with the local player's range upgrades. Their own build is
## known here (World/Builds); others' aren't, so theirs keep the base range.
func _in_reach(attack: AttackParams) -> AttackParams:
	var builds := get_node_or_null("/root/Main/World/Builds") as BuildService if is_local else null
	return with_range_upgrade(builds.local_build, state, attack) if builds and attack else attack


func _show_hitbox(attack: AttackParams, attack_tick: float, beam_line: Array) -> void:
	_hitbox_debug.visible = (show_hitboxes and attack != null
			and attack.shape != AttackParams.SHAPE_NONE)
	if not _hitbox_debug.visible:
		return
	attack = _in_reach(attack)
	_hitbox_debug.basis = Basis.IDENTITY
	if attack.aimed_beam:
		# The beam's capsule, drawn as a box along its line.
		var length: float = beam_line[2]
		_hitbox_debug.mesh = _box_mesh
		_box_mesh.size = Vector3(attack.hitbox_width, attack.hitbox_width, length)
		_hitbox_debug.basis = BeamVisual.line_basis(beam_line[1])
		_hitbox_debug.position = beam_line[0] + (beam_line[1] as Vector3) * length / 2.0
	elif attack.shape == AttackParams.SHAPE_RADIAL:
		_hitbox_debug.mesh = _radial_mesh
		_radial_mesh.top_radius = attack.hitbox_range
		_radial_mesh.bottom_radius = attack.hitbox_range
		_radial_mesh.height = attack.hitbox_height
		_hitbox_debug.position = Vector3(0.0, attack.hitbox_height / 2.0, 0.0)
	else:
		_hitbox_debug.mesh = _box_mesh
		_box_mesh.size = Vector3(attack.hitbox_width, attack.hitbox_height, attack.hitbox_range)
		_hitbox_debug.position = Vector3(0.0, attack.hitbox_height / 2.0, -attack.hitbox_range / 2.0)
	var active := attack.window_at(floori(attack_tick)) >= 0
	_hitbox_material.albedo_color = Color(1.0, 0.2, 0.2, 0.45 if active else 0.1)


## Rest → wound (over the windup) → struck (over the hit windows) → rest (over
## the recovery).
static func _phase_pose(attack: AttackParams, tick: float, rest: Vector2, wound: Vector2,
		struck: Vector2) -> Vector2:
	var windup := float(attack.windup_ticks)
	var strike_end := float(attack.recovery_start_tick())
	if tick < windup:
		return rest.lerp(wound, tick / maxf(windup, 1.0))
	if tick < strike_end:
		return wound.lerp(struck, (tick - windup) / maxf(strike_end - windup, 1.0))
	return struck.lerp(rest, (tick - strike_end) / maxf(attack.recovery_ticks, 1.0))


## Sword pivot pose (see SWORD_IDLE): thrusts for Opening Strike and Diving
## Strike.
static func _sword_pose(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float) -> Vector3:
	if attack == null:
		return SWORD_IDLE
	match ability_id:
		"whirlwind_edge":
			return _phase_pose3(attack, tick, SWORD_IDLE, SWORD_SPIN, SWORD_SPIN)
		"shield_charge":
			return SWORD_IDLE
		"riposte", "shield_wall":
			return _phase_pose3(attack, tick, SWORD_IDLE, SWORD_PARRY, SWORD_PARRY)
		"rising_cut":
			return _phase_pose3(attack, tick, SWORD_IDLE, RISING_WOUND, RISING_STRUCK)
		"opening_strike":
			return _phase_pose3(attack, tick, SWORD_IDLE, SWORD_THRUST_WOUND, SWORD_THRUST_STRUCK)
		"diving_strike":
			return _phase_pose3(attack, tick, SWORD_IDLE, SWORD_DIVE_WOUND, SWORD_DIVE_STRUCK)
	if attack_type == PlayerState.ATTACK_HEAVY:
		return _phase_pose3(attack, tick, SWORD_IDLE, HEAVY_WOUND, HEAVY_STRUCK)
	return _phase_pose3(attack, tick, SWORD_IDLE, LIGHT_WOUND, LIGHT_STRUCK)


## Spear pivot pose (see SPEAR_IDLE): thrusts for light, heavy, Lunge and
## Skewer, repeated thrusts for Perforate, a low sweep for Low Sweep, planted
## for Vault.
static func _spear_pose(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float) -> Vector3:
	if attack == null:
		return SPEAR_IDLE
	match ability_id:
		"low_sweep":
			return _phase_pose3(attack, tick, SPEAR_IDLE, SPEAR_SWEEP_WOUND, SPEAR_SWEEP_STRUCK)
		"vault":
			return _phase_pose3(attack, tick, SPEAR_IDLE, SPEAR_PLANTED, SPEAR_PLANTED)
	# Thrusts: the tip goes as far as the hitbox reaches, so a longer range is a
	# longer thrust.
	var thrust := Vector3(0.0, 0.0, -maxf(0.0, attack.hitbox_range - SPEAR_TIP_DISTANCE))
	if ability_id == "perforate":
		return _repeated_thrust_pose(attack, tick, SPEAR_LIGHT_STRUCK + thrust)
	if attack_type == PlayerState.ATTACK_LIGHT:
		return _phase_pose3(attack, tick, SPEAR_IDLE, SPEAR_LIGHT_WOUND, SPEAR_LIGHT_STRUCK + thrust)
	return _phase_pose3(attack, tick, SPEAR_IDLE, SPEAR_HEAVY_WOUND, SPEAR_HEAVY_STRUCK + thrust)


## Perforate: a light thrust in each hit window, drawing back between them.
static func _repeated_thrust_pose(attack: AttackParams, tick: float, struck: Vector3) -> Vector3:
	var since := tick - attack.windup_ticks
	if since < 0.0 or tick >= attack.recovery_start_tick():
		return _phase_pose3(attack, tick, SPEAR_IDLE, SPEAR_LIGHT_WOUND, struck)
	var interval := float(attack.window_interval_ticks)
	var into := since - floorf(since / interval) * interval
	if into <= attack.active_ticks:
		return SPEAR_LIGHT_WOUND.lerp(struck, into / maxf(attack.active_ticks, 1.0))
	return struck.lerp(SPEAR_LIGHT_WOUND,
			(into - attack.active_ticks) / maxf(interval - attack.active_ticks, 1.0))


## _phase_pose for a Vector3 pose.
static func _phase_pose3(attack: AttackParams, tick: float, rest: Vector3, wound: Vector3,
		struck: Vector3) -> Vector3:
	var windup := float(attack.windup_ticks)
	var strike_end := float(attack.recovery_start_tick())
	if tick < windup:
		return rest.lerp(wound, tick / maxf(windup, 1.0))
	if tick < strike_end:
		return wound.lerp(struck, (tick - windup) / maxf(strike_end - windup, 1.0))
	return struck.lerp(rest, (tick - strike_end) / maxf(attack.recovery_ticks, 1.0))


## Axe pivot pitches (x = right axe, y = left axe). Light, Hamstring and
## Boomerang Axe (it throws the right one): the right axe chops;
## heavy and Crashing Leap: both; Frenzy: they take turns.
static func _axe_pitches(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float) -> Vector2:
	if attack == null:
		return Vector2(AXE_IDLE, AXE_IDLE)
	var rest := Vector2(AXE_IDLE, 0.0)
	var chop := _phase_pose(attack, tick, rest, Vector2(AXE_WOUND, 0.0), Vector2(AXE_STRUCK, 0.0)).x
	if ability_id == "frenzy":
		return _frenzy_pitches(attack, tick, chop)
	if ability_id in ["bloodlust", "rampage", "venom_coat"]:
		# Both axes raised high, then lowered.
		var raised := _phase_pose(attack, tick, rest, Vector2(AXE_WOUND, 0.0), Vector2(AXE_WOUND, 0.0)).x
		return Vector2(raised, raised)
	if attack_type == PlayerState.ATTACK_LIGHT or ability_id in ["hamstring", "boomerang_axe"]:
		return Vector2(chop, AXE_IDLE)
	return Vector2(chop, chop)


## Frenzy: each hit window is one axe chopping (right, left, right, left)
## while the other is held up ready.
static func _frenzy_pitches(attack: AttackParams, tick: float, chop: float) -> Vector2:
	var since := tick - attack.windup_ticks
	if since < 0.0 or tick >= attack.recovery_start_tick():
		return Vector2(chop, chop)
	var interval := float(attack.window_interval_ticks)
	var index := floori(since / interval)
	var into := since - index * interval
	var pitch := lerpf(AXE_WOUND, AXE_STRUCK, minf(1.0, into / attack.active_ticks))
	if into > attack.active_ticks:
		pitch = lerpf(AXE_STRUCK, AXE_WOUND,
				(into - attack.active_ticks) / maxf(interval - attack.active_ticks, 1.0))
	return Vector2(pitch, AXE_WOUND) if index % 2 == 0 else Vector2(AXE_WOUND, pitch)


# --- Assassin: Dual Talons and Throwing Knives models (placeholder, client) ---
# Built in code: a claw (three blades) on each fist, or a knife in each hand.
# They swing like the Dual Axes (_axe_pitches: pitch on a pivot at each hand).

const ASSASSIN_MODELS := ["dual_talons", "throwing_knives", "dual_shortstaffs", "longstaff"]
const TALON_RIGHT_PIVOT := Vector3(0.42, 0.2, -0.15)
const TALON_LEFT_PIVOT := Vector3(-0.42, 0.2, -0.15)

var _talon_right: Node3D
var _talon_left: Node3D
var _knife_right: Node3D
var _knife_left: Node3D
## The Paladin's (built and swung the same way): a short staff in each hand, or
## one long staff in the right.
var _shortstaff_right: Node3D
var _shortstaff_left: Node3D
var _longstaff: Node3D


func _build_assassin_models() -> void:
	var claw := _flat_material(Color(0.85, 0.45, 0.18), 0.6, 0.35)
	var wrap := _flat_material(Color(0.22, 0.18, 0.16), 0.0, 0.9)
	var steel := _flat_material(Color(0.75, 0.77, 0.8), 0.7, 0.3)
	for side in [1.0, -1.0]:
		var parts: Array = [[Vector3(0.14, 0.12, 0.14), Vector3.ZERO, wrap]]
		for i in 3:
			parts.append([Vector3(0.025, 0.03, 0.42), Vector3((i - 1) * 0.045, 0.0, -0.27), claw])
		var talon := _weapon_pivot(TALON_RIGHT_PIVOT if side > 0.0 else TALON_LEFT_PIVOT, parts)
		var knife := _weapon_pivot(TALON_RIGHT_PIVOT if side > 0.0 else TALON_LEFT_PIVOT, [
			[Vector3(0.04, 0.04, 0.12), Vector3(0.0, 0.0, -0.02), wrap],
			[Vector3(0.015, 0.06, 0.24), Vector3(0.0, 0.0, -0.2), steel],
		])
		var gold := _flat_material(Color(0.95, 0.8, 0.35), 0.5, 0.4)
		var staff := _weapon_pivot(TALON_RIGHT_PIVOT if side > 0.0 else TALON_LEFT_PIVOT, [
			[Vector3(0.05, 0.05, 0.9), Vector3(0.0, 0.0, -0.3), wrap],
			[Vector3(0.08, 0.08, 0.08), Vector3(0.0, 0.0, -0.75), gold],
		])
		if side > 0.0:
			_talon_right = talon
			_knife_right = knife
			_shortstaff_right = staff
		else:
			_talon_left = talon
			_knife_left = knife
			_shortstaff_left = staff
	_longstaff = _weapon_pivot(TALON_RIGHT_PIVOT, [
		[Vector3(0.06, 0.06, 2.2), Vector3(0.0, 0.0, -0.5), _flat_material(Color(0.55, 0.4, 0.25), 0.0, 0.8)],
		[Vector3(0.12, 0.12, 0.12), Vector3(0.0, 0.0, -1.6), _flat_material(Color(0.95, 0.8, 0.35), 0.5, 0.4)],
	])


## Shows the Talons, Knives or the Paladin's staves (hidden for other models),
## swung like the axes.
func _show_assassin(model: String, attack: AttackParams, attack_type: int, ability_id: String,
		attack_tick: float, lowered: float) -> void:
	var talons := model == "dual_talons"
	var knives := model == "throwing_knives"
	var shortstaffs := model == "dual_shortstaffs"
	_talon_right.visible = talons
	_talon_left.visible = talons
	_knife_right.visible = knives
	_knife_left.visible = knives
	_shortstaff_right.visible = shortstaffs
	_shortstaff_left.visible = shortstaffs
	_longstaff.visible = model == "longstaff"
	if not model in ASSASSIN_MODELS:
		return
	var pitches := _axe_pitches(attack, attack_type, ability_id, attack_tick)
	if model == "longstaff":
		_longstaff.rotation.x = lerpf(pitches.x, WEAPON_LOWERED, lowered)
		return
	var right := _talon_right if talons else (_knife_right if knives else _shortstaff_right)
	var left := _talon_left if talons else (_knife_left if knives else _shortstaff_left)
	right.rotation.x = lerpf(pitches.x, WEAPON_LOWERED, lowered)
	left.rotation.x = lerpf(pitches.y, WEAPON_LOWERED, lowered)


# --- Ranger and Mage: ranged weapon models (placeholder, client) ---
# Built in code. The bow and crossbow are carried pointing down and raised
# level while attacking; the Firebolts' ember wraps glow on both hands and
# swing like the axes.

const RANGER_MODELS := ["longbow", "crossbow", "firebolts", "great_staff", "gauntlet"]
const BOW_PIVOT := Vector3(-0.4, 0.3, -0.25)
const CROSSBOW_PIVOT := Vector3(0.3, 0.3, -0.2)
## Pitch while carried; level (0) while shooting.
const RANGED_CARRY_PITCH := -0.9

var _bow: Node3D
var _crossbow: Node3D
var _wrap_right: Node3D
var _wrap_left: Node3D
## The Mage's: a tall staff with a glowing orb, and a glowing gauntlet.
var _staff: Node3D
var _gauntlet: Node3D


func _build_ranger_models() -> void:
	var wood := _flat_material(Color(0.5, 0.33, 0.18), 0.0, 0.8)
	var string := _flat_material(Color(0.9, 0.88, 0.8), 0.0, 0.9)
	var steel := _flat_material(Color(0.62, 0.65, 0.7), 0.7, 0.35)
	var ember := _flat_material(Color(1.0, 0.45, 0.1), 0.0, 0.6)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.4, 0.05)
	# Longbow: a tall limb bent forward in three pieces, and its string.
	_bow = _weapon_pivot(BOW_PIVOT, [
		[Vector3(0.05, 0.6, 0.05), Vector3(0.0, 0.0, -0.12), wood],
		[Vector3(0.05, 0.5, 0.05), Vector3(0.0, 0.5, -0.02), wood],
		[Vector3(0.05, 0.5, 0.05), Vector3(0.0, -0.5, -0.02), wood],
		[Vector3(0.012, 1.45, 0.012), Vector3(0.0, 0.0, 0.08), string],
	])
	# Crossbow: a stock with a bow across its front.
	_crossbow = _weapon_pivot(CROSSBOW_PIVOT, [
		[Vector3(0.08, 0.08, 0.7), Vector3(0.0, 0.0, -0.25), wood],
		[Vector3(0.7, 0.05, 0.06), Vector3(0.0, 0.03, -0.55), steel],
		[Vector3(0.04, 0.12, 0.08), Vector3(0.0, -0.08, -0.05), steel],
	])
	_wrap_right = _weapon_pivot(TALON_RIGHT_PIVOT, [
		[Vector3(0.14, 0.12, 0.16), Vector3.ZERO, ember],
		[Vector3(0.05, 0.05, 0.2), Vector3(0.0, 0.0, -0.15), ember],
	])
	_wrap_left = _weapon_pivot(TALON_LEFT_PIVOT, [
		[Vector3(0.14, 0.12, 0.16), Vector3.ZERO, ember],
		[Vector3(0.05, 0.05, 0.2), Vector3(0.0, 0.0, -0.15), ember],
	])
	var life := _flat_material(Color(0.4, 1.0, 0.5), 0.0, 0.6)
	life.emission_enabled = true
	life.emission = Color(0.3, 0.9, 0.4)
	_staff = _weapon_pivot(CROSSBOW_PIVOT, [
		[Vector3(0.05, 0.05, 1.8), Vector3(0.0, 0.0, -0.4), wood],
		[Vector3(0.18, 0.18, 0.18), Vector3(0.0, 0.0, -1.35), ember],
	])
	_gauntlet = _weapon_pivot(TALON_RIGHT_PIVOT, [
		[Vector3(0.18, 0.16, 0.22), Vector3.ZERO, life],
		[Vector3(0.12, 0.08, 0.1), Vector3(0.0, 0.0, -0.15), life],
	])


## Shows the Longbow, Crossbow or Firebolts (hidden for other models).
func _show_ranger(model: String, attack: AttackParams, attack_tick: float, lowered: float) -> void:
	if _character.ranger_pose != null and model in ["longbow", "crossbow", "firebolts"]:
		model = ""  # the fitted prop lives under the animated skeleton
	_bow.visible = model == "longbow"
	_crossbow.visible = model == "crossbow"
	_wrap_right.visible = model == "firebolts"
	_wrap_left.visible = model == "firebolts"
	_staff.visible = model == "great_staff"
	_gauntlet.visible = model == "gauntlet"
	var placing := attack is AbilityParams and (attack as AbilityParams).id == "tripwire"
	var aiming := 0.0 if attack != null and attack_tick >= 0.0 and not placing else RANGED_CARRY_PITCH
	_bow.rotation.x = lerpf(aiming, WEAPON_LOWERED, lowered)
	_crossbow.rotation.x = lerpf(aiming, WEAPON_LOWERED, lowered)
	_staff.rotation.x = lerpf(aiming, WEAPON_LOWERED, lowered)
	if model == "gauntlet":
		var pitch := _axe_pitches(attack, PlayerState.ATTACK_LIGHT, "", attack_tick).x
		_gauntlet.rotation.x = lerpf(pitch, WEAPON_LOWERED, lowered)
	if model == "firebolts":
		var pitches := _axe_pitches(attack, PlayerState.ATTACK_LIGHT, "", attack_tick)
		_wrap_right.rotation.x = lerpf(pitches.x, WEAPON_LOWERED, lowered)
		_wrap_left.rotation.x = lerpf(pitches.y, WEAPON_LOWERED, lowered)


# --- Juggernaut: Halberd and Greataxe models (placeholder, client) ---
# Built in code. Poses are Vector3(pitch up, sweep left, meters pulled back;
# negative = thrust forward), like the spear's, on a pivot at the right hand.

const HALBERD_PIVOT := Vector3(0.35, 0.05, 0.0)
const HALBERD_IDLE := Vector3(0.6, 0.0, 0.0)
## Light: the axe head swept right to left at reach.
const HALBERD_SWEEP_WOUND := Vector3(-0.15, -1.3, 0.0)
const HALBERD_SWEEP_STRUCK := Vector3(-0.15, 1.3, 0.0)
## Heavy and Cleaving Arc: raised high, chopped down.
const HALBERD_CHOP_WOUND := Vector3(1.7, 0.0, 0.25)
const HALBERD_CHOP_STRUCK := Vector3(-0.35, 0.0, -0.1)
## Wide Reap: a much wider sweep. Crowd Sweep: low.
const HALBERD_REAP_WOUND := Vector3(-0.25, -2.0, 0.0)
const HALBERD_REAP_STRUCK := Vector3(-0.25, 2.0, 0.0)
const HALBERD_LOW_WOUND := Vector3(-0.6, -1.4, 0.0)
const HALBERD_LOW_STRUCK := Vector3(-0.6, 1.4, 0.0)
## Hooking Pull: thrust out (the recovery draws it back in).
const HALBERD_HOOK_OUT := Vector3(0.05, 0.0, -1.2)
## Pole Vault and Brace: the butt planted on the ground ahead. Block: across.
const HALBERD_PLANTED := Vector3(-0.9, 0.0, -0.2)
const HALBERD_GUARD := Vector3(0.9, 0.9, 0.0)
const GREATAXE_PIVOT := Vector3(0.4, 0.2, -0.1)
const GREATAXE_IDLE := Vector3(1.0, 0.3, 0.0)
## Light: a diagonal cleave.
const GREATAXE_CLEAVE_WOUND := Vector3(0.9, -1.2, 0.0)
const GREATAXE_CLEAVE_STRUCK := Vector3(-0.5, 1.2, 0.0)
## Heavy, Charging Chop, Grounding Blow, Executioner's Swing: overhead chop.
const GREATAXE_CHOP_WOUND := Vector3(2.2, 0.0, 0.1)
const GREATAXE_CHOP_STRUCK := Vector3(-1.2, 0.0, 0.0)
## Vortex: held out to the side while the body spins. Iron Hide / block: across.
const GREATAXE_SPIN := Vector3(0.0, -PI / 2.0, 0.0)
const GREATAXE_GUARD := Vector3(0.5, 0.9, 0.0)
## Hurl: drawn back, thrown forward (it leaves the hands: set_axe_thrown).
const GREATAXE_THROW_WOUND := Vector3(2.3, 0.0, 0.2)
const GREATAXE_THROW_STRUCK := Vector3(0.3, 0.0, -0.3)

var _halberd_pivot: Node3D
var _greataxe_pivot: Node3D


func _build_halberd_greataxe() -> void:
	var wood := _flat_material(Color(0.42, 0.28, 0.16), 0.0, 0.85)
	var steel := _flat_material(Color(0.72, 0.74, 0.78), 0.7, 0.35)
	var dark := _flat_material(Color(0.3, 0.3, 0.34), 0.6, 0.5)
	# Halberd: a long shaft with an axe blade on top, a hook below and a spike.
	_halberd_pivot = _weapon_pivot(HALBERD_PIVOT, [
		[Vector3(0.06, 0.06, 2.8), Vector3(0.0, 0.0, -0.6), wood],
		[Vector3(0.04, 0.42, 0.34), Vector3(0.0, 0.22, -1.82), steel],
		[Vector3(0.03, 0.2, 0.08), Vector3(0.0, -0.13, -1.85), dark],
		[Vector3(0.08, 0.025, 0.36), Vector3(0.0, 0.0, -2.16), steel],
	])
	# Greataxe: a long handle with a big double-bit head.
	_greataxe_pivot = _weapon_pivot(GREATAXE_PIVOT, [
		[Vector3(0.07, 0.07, 1.5), Vector3(0.0, 0.0, -0.55), wood],
		[Vector3(0.05, 0.58, 0.42), Vector3(0.0, 0.3, -1.12), steel],
		[Vector3(0.05, 0.42, 0.32), Vector3(0.0, -0.24, -1.12), steel],
		[Vector3(0.1, 0.1, 0.14), Vector3(0.0, 0.0, -1.12), dark],
	])


func _flat_material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


## A hidden weapon pivot under the body with box parts: [size, position, material].
func _weapon_pivot(at: Vector3, parts: Array) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	pivot.visible = false
	_roll_pivot.add_child(pivot)
	for part: Array in parts:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = part[1]
		instance.material_override = part[2]
		pivot.add_child(instance)
	return pivot


## Shows the Halberd or Greataxe (hidden for other models) in its pose.
func _show_halberd_greataxe(model: String, view: PlayerState, attack: AttackParams,
		ability_id: String, attack_tick: float, lowered: float) -> void:
	_halberd_pivot.visible = model == "halberd"
	_greataxe_pivot.visible = model == "greataxe" and not _axe_thrown
	var pivot := _halberd_pivot if model == "halberd" else _greataxe_pivot
	if model != "halberd" and model != "greataxe":
		return
	var pose: Vector3
	if model == "halberd":
		pose = _halberd_pose(attack, view.attack_type, ability_id, attack_tick, view.blocking)
	else:
		pose = _greataxe_pose(attack, view.attack_type, ability_id, attack_tick, view.blocking)
	var rest := HALBERD_PIVOT if model == "halberd" else GREATAXE_PIVOT
	pivot.rotation = Vector3(lerpf(pose.x, WEAPON_LOWERED, lowered), pose.y, 0.0)
	pivot.position = rest + Vector3(0.0, 0.0, pose.z)


static func _halberd_pose(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float, blocking: bool) -> Vector3:
	if attack == null:
		return HALBERD_GUARD if blocking else HALBERD_IDLE
	match ability_id:
		"hooking_pull":
			return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_IDLE, HALBERD_HOOK_OUT)
		"wide_reap":
			return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_REAP_WOUND, HALBERD_REAP_STRUCK)
		"crowd_sweep":
			return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_LOW_WOUND, HALBERD_LOW_STRUCK)
		"pole_vault", "brace":
			return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_PLANTED, HALBERD_PLANTED)
		"cleaving_arc":
			return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_CHOP_WOUND, HALBERD_CHOP_STRUCK)
	if attack_type == PlayerState.ATTACK_HEAVY:
		return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_CHOP_WOUND, HALBERD_CHOP_STRUCK)
	return _phase_pose3(attack, tick, HALBERD_IDLE, HALBERD_SWEEP_WOUND, HALBERD_SWEEP_STRUCK)


static func _greataxe_pose(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float, blocking: bool) -> Vector3:
	if attack == null:
		return GREATAXE_GUARD if blocking else GREATAXE_IDLE
	match ability_id:
		"vortex":
			return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_SPIN, GREATAXE_SPIN)
		"iron_hide":
			return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_GUARD, GREATAXE_GUARD)
		"hurl":
			return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_THROW_WOUND, GREATAXE_THROW_STRUCK)
		"charging_chop", "grounding_blow", "executioners_swing":
			return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_CHOP_WOUND, GREATAXE_CHOP_STRUCK)
	if attack_type == PlayerState.ATTACK_HEAVY:
		return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_CHOP_WOUND, GREATAXE_CHOP_STRUCK)
	return _phase_pose3(attack, tick, GREATAXE_IDLE, GREATAXE_CLEAVE_WOUND, GREATAXE_CLEAVE_STRUCK)


# --- Phoenix visuals (Wing abilities, Rebirth; placeholder, client) ---

func _build_phoenix_visuals() -> void:
	var wing_material := StandardMaterial3D.new()
	_wing_material = wing_material
	wing_material.albedo_color = WING_COLOR
	wing_material.emission_enabled = true
	wing_material.emission = Color(WING_COLOR, 1.0)
	wing_material.emission_energy_multiplier = WING_GLOW
	wing_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.15 * side, 0.45, 0.28)
		pivot.visible = false
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.95, 0.05, 0.45)
		mesh.mesh = box
		mesh.material_override = wing_material
		mesh.position = Vector3(0.5 * side, 0.0, 0.1)
		pivot.add_child(mesh)
		_roll_pivot.add_child(pivot)
		_wing_pivots.append(pivot)
	var fire_material := StandardMaterial3D.new()
	fire_material.albedo_color = REBIRTH_FIRE_COLOR
	fire_material.emission_enabled = true
	fire_material.emission = Color(REBIRTH_FIRE_COLOR, 1.0)
	fire_material.emission_energy_multiplier = 2.0
	fire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rebirth_mesh = CylinderMesh.new()
	_rebirth_mesh.top_radius = 0.1
	_rebirth_mesh.bottom_radius = 0.7
	_rebirth_fire = MeshInstance3D.new()
	_rebirth_fire.mesh = _rebirth_mesh
	_rebirth_fire.material_override = fire_material
	_rebirth_fire.visible = false
	add_child(_rebirth_fire)


## Wings spread during a Wing ability (out over the windup, folded back over the
## recovery) and while rebirthing; a fire column rises under a rebirthing body.
## An air jump (Second Wind) flaps them once: out and back over
## animations.cfg [jump] air_jump_flap s.
func _show_phoenix(view: PlayerState, attack: AttackParams, attack_tick: float) -> void:
	if _wing_pivots.is_empty():
		return
	if view.air_jumps_used > _drawn_air_jumps:
		_flap_start_msec = Time.get_ticks_msec()
	_drawn_air_jumps = view.air_jumps_used
	var flap := -1.0
	if _flap_start_msec >= 0:
		flap = (Time.get_ticks_msec() - _flap_start_msec) / 1000.0 / maxf(
				Tuning.get_value("animations", "jump", "air_jump_flap"), 0.01)
		if flap >= 1.0:
			_flap_start_msec = -1
	_show_wing_level(view.wing_level)
	var now := Time.get_ticks_msec()
	_glide_spread = move_toward(_glide_spread, 1.0 if view.gliding else 0.0,
			(now - _glide_drawn_msec) / 1000.0 / GLIDE_SPREAD_TIME)
	_glide_drawn_msec = now
	var rebirth := view.rebirth_progress(params)
	var wing_angle := WING_FOLDED
	var wings_out := false
	if rebirth >= 0.0:
		wings_out = true
		wing_angle = lerpf(WING_FOLDED, WING_SPREAD, rebirth)
	elif attack != null and view.attack_type == PlayerState.ATTACK_WING:
		wings_out = true
		wing_angle = _phase_pose(attack, attack_tick, Vector2(WING_FOLDED, 0.0),
				Vector2(WING_SPREAD, 0.0), Vector2(WING_SPREAD, 0.0)).x
	elif flap >= 0.0 and flap < 1.0:
		wings_out = true
		wing_angle = lerpf(WING_FOLDED, WING_SPREAD, sin(flap * PI))
	elif _glide_spread > 0.0:
		wings_out = true
		wing_angle = lerpf(WING_FOLDED, WING_SPREAD, _glide_spread)
	# A body with wings of its own (Astra's Fighter) always shows them, folded
	# at rest and spread as the code's would be; the code's stay hidden.
	var own_wings := _character.has_wings()
	if own_wings:
		_character.show_wings(inverse_lerp(WING_FOLDED, WING_SPREAD, wing_angle) if wings_out else 0.0)
	for i in _wing_pivots.size():
		var side := -1.0 if i == 0 else 1.0
		_wing_pivots[i].visible = wings_out and not own_wings
		_wing_pivots[i].rotation = Vector3(0.0, -0.3 * side, wing_angle * side)
	if rebirth >= 0.0:
		_was_rebirthing = true
	elif _was_rebirthing:
		_was_rebirthing = false
		if not view.dead:
			_rebirth_burst_ring()
	_rebirth_fire.visible = rebirth >= 0.0
	if _rebirth_fire.visible:
		# Grows up to its full height by halfway, flickering a little.
		var height := REBIRTH_FIRE_HEIGHT * minf(1.0, rebirth * 2.0 + 0.1)
		height *= 1.0 + 0.08 * sin(Time.get_ticks_msec() / 70.0)
		_rebirth_mesh.height = height
		_rebirth_fire.position = Vector3(0.0, height / 2.0, 0.0)


## A radial attack with pulse_color (client, cosmetic: Sapping Pulse): a ring
## out to its range as its first hit window starts, once per use (the server
## decides the hits).
func _pulse_ring(attack: AttackParams, tick: float) -> void:
	if attack == null or attack.pulse_color.a <= 0.0 or tick < attack.windup_ticks:
		_pulse_shown = false
		return
	if _pulse_shown or tick > attack.recovery_start_tick():
		return
	_pulse_shown = true
	for i in 2:  # a bright ring and a fainter echo just behind it
		var ring := ShockRingVisual.new()
		ring.top_level = true
		add_child(ring)
		var color := attack.pulse_color if i == 0 else attack.pulse_color.darkened(0.35)
		ring.setup(global_position, attack.hitbox_range / PULSE_RING_TIME, attack.hitbox_range,
				PULSE_RING_BAND, color, 0.08 * i)
	if LaunchArgs.has_flag("verbose"):
		print("[client] %d pulse goes off (frame %d)" % [peer_id, Time.get_ticks_msec() / 250])


## A leap's landing kick-up (client, cosmetic): once per attack serial, as
## the drawn leap of a [landing_dust] ability touches down (LandingDust.fires),
## a LandingDustVisual at the drawn feet, sized by the slam's hit radius and
## tinted by the ground there.
func _landing_dust(view: PlayerState, ability: AbilityParams, tick: float) -> void:
	var s := LandingDust.tuned()
	var serial := view.attack_serial if ability else -1
	var prev := _dust_drawn_tick if serial == _dust_drawn_serial else -1.0
	_dust_drawn_serial = serial
	_dust_drawn_tick = tick if ability else -1.0
	if not LandingDust.fires(ability, tick, prev, view.attack_serial, _dust_serial, s,
			Engine.physics_ticks_per_second):
		return
	_dust_serial = view.attack_serial
	var at := global_position + _draw_offset
	var map := get_node_or_null("/root/Main/World/Map") as GameMap
	var dust := LandingDustVisual.new()
	dust.top_level = true
	add_child(dust)
	dust.setup(at, ability.hitbox_range, LandingDust.ground_color_at(map, at),
			LandingDust.seed_for(peer_id, view.attack_serial), s, ability.id)
	if LaunchArgs.has_flag("verbose"):
		print("[client] %d landing dust %s (frame %d)" % [peer_id, ability.id,
				Time.get_ticks_msec() / 250])


## Rebirth burst (client, cosmetic): a fire ring out to [rebirth] burst_radius
## as the body rises (the server's World._rebirth_burst decides the hits).
func _rebirth_burst_ring() -> void:
	if params.rebirth_burst_radius <= 0.0 or params.rebirth_burst_fraction <= 0.0:
		return
	var ring := ShockRingVisual.new()
	ring.top_level = true
	add_child(ring)
	ring.setup(global_position, params.rebirth_burst_radius / REBIRTH_BURST_RING_TIME,
			params.rebirth_burst_radius, 1.0, REBIRTH_BURST_COLOR, 0.0)


## 0 while lying dead; during the last 30% of a Rebirth, 0..1 as the body
## stands back up.
func _rebirth_rise(view: PlayerState) -> float:
	var progress := view.rebirth_progress(params)
	return clampf((progress - 0.7) / 0.3, 0.0, 1.0) if progress >= 0.0 else 0.0


# --- War Hammer model (Juggernaut; placeholder, client) ---

## Hammer pivot pose: x = pitch (up), y = sweep (left), z = meters pulled back.
const HAMMER_IDLE := Vector3(-0.5, 0.25, 0.0)
## Light: a diagonal swing from the right shoulder.
const HAMMER_LIGHT_WOUND := Vector3(1.0, -1.0, 0.0)
const HAMMER_LIGHT_STRUCK := Vector3(-0.8, 0.8, 0.0)
## Heavy and the slams: raised high overhead, then down onto the ground.
const HAMMER_SLAM_WOUND := Vector3(2.4, 0.0, 0.1)
const HAMMER_SLAM_STRUCK := Vector3(-1.25, 0.0, -0.1)
## Clout: a flat sideways blow.
const HAMMER_CLOUT_WOUND := Vector3(0.2, -1.6, 0.0)
const HAMMER_CLOUT_STRUCK := Vector3(0.0, 1.0, 0.0)
## Steadfast: the head planted on the ground in front.
const HAMMER_PLANTED := Vector3(-1.45, 0.0, 0.0)
## Upheaval: hoisted straight up overhead, then driven head-first into the
## ground just in front (and held there a moment).
const HAMMER_HOISTED := Vector3(1.75, 0.0, 0.15)
const HAMMER_DRIVEN := Vector3(-1.55, 0.0, -0.3)
## Upheaval: fraction of the windup spent hoisting (the rest is the slam
## down), and of the recovery spent holding the head in the ground.
const UPHEAVAL_HOIST := 0.7
const UPHEAVAL_HOLD := 0.45
## Upheaval's impact puff (cosmetic): dust color, seconds to reach the hit
## radius.
const UPHEAVAL_PUFF_COLOR := Color(0.62, 0.52, 0.4, 1.0)
const UPHEAVAL_PUFF_TIME := 0.25
const HAMMER_HANDLE_COLOR := Color(0.42, 0.28, 0.16)
const HAMMER_HEAD_COLOR := Color(0.45, 0.47, 0.52)
## Abilities drawn as an overhead slam.
const HAMMER_SLAMS := ["seismic_slam", "shatter", "shockwave", "meteor_drop"]


## A two-handed hammer: a long handle along -Z with a block head across its end.
func _build_hammer_model() -> void:
	_hammer_pivot = Node3D.new()
	_hammer_pivot.position = Vector3(0.4, 0.3, -0.1)
	_hammer_pivot.visible = false
	for part: Array in [[Vector3(0.07, 0.07, 1.25), Vector3(0.0, 0.0, -0.5), HAMMER_HANDLE_COLOR],
			[Vector3(0.28, 0.5, 0.3), Vector3(0.0, 0.0, -1.1), HAMMER_HEAD_COLOR]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var material := StandardMaterial3D.new()
		material.albedo_color = part[2]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.material_override = material
		mesh.position = part[1]
		_hammer_pivot.add_child(mesh)
	_roll_pivot.add_child(_hammer_pivot)


## Shows the hammer (and hides the Fighter weapons) while the War Hammer is out,
## posed for the current attack; lowered: 0..1 of a swap's lowered weapon.
func _show_hammer(shown: bool, attack: AttackParams, attack_type: int, ability_id: String,
		attack_tick: float, lowered: float) -> void:
	if _hammer_pivot == null:
		return
	_hammer_pivot.visible = shown
	if not shown:
		return
	for pivot in [_sword_pivot, _shield_pivot, _axe_right_pivot, _axe_left_pivot, _spear_pivot]:
		pivot.visible = false
	var pose := _hammer_pose(attack, attack_type, ability_id, attack_tick)
	_hammer_pivot.rotation = Vector3(lerpf(pose.x, WEAPON_LOWERED, lowered), pose.y, 0.0)
	_hammer_pivot.position = Vector3(0.4, 0.3, -0.1 + pose.z)
	_upheaval_puff(attack, ability_id, attack_tick)


## Upheaval (client, cosmetic): a quick dust ring out to the hit radius as the
## head hits the ground (the hit window starts), once per use.
func _upheaval_puff(attack: AttackParams, ability_id: String, tick: float) -> void:
	if ability_id != "upheaval" or attack == null or tick < attack.windup_ticks:
		_upheaval_puffed = false
		return
	if _upheaval_puffed or tick > attack.recovery_start_tick():
		return
	_upheaval_puffed = true
	var puff := ShockRingVisual.new()
	puff.top_level = true
	add_child(puff)
	puff.setup(global_position, attack.hitbox_range / UPHEAVAL_PUFF_TIME, attack.hitbox_range,
			0.8, UPHEAVAL_PUFF_COLOR, 0.0)
	if LaunchArgs.has_flag("verbose"):
		print("[client] %d upheaval lands (frame %d)" % [peer_id, Time.get_ticks_msec() / 250])


static func _hammer_pose(attack: AttackParams, attack_type: int, ability_id: String,
		tick: float) -> Vector3:
	if attack == null:
		return HAMMER_IDLE
	if ability_id == "upheaval":
		return _upheaval_pose(attack, tick)
	if ability_id in HAMMER_SLAMS or attack_type == PlayerState.ATTACK_HEAVY:
		return _phase_pose3(attack, tick, HAMMER_IDLE, HAMMER_SLAM_WOUND, HAMMER_SLAM_STRUCK)
	if ability_id == "clout":
		return _phase_pose3(attack, tick, HAMMER_IDLE, HAMMER_CLOUT_WOUND, HAMMER_CLOUT_STRUCK)
	if ability_id == "steadfast":
		return _phase_pose3(attack, tick, HAMMER_IDLE, HAMMER_PLANTED, HAMMER_PLANTED)
	if attack_type == PlayerState.ATTACK_LIGHT:
		return _phase_pose3(attack, tick, HAMMER_IDLE, HAMMER_LIGHT_WOUND, HAMMER_LIGHT_STRUCK)
	return HAMMER_IDLE  # other Wing abilities: held ready


## Upheaval: hoisted straight up over most of the windup, slammed down
## head-first (eased in, fastest at the end) so it hits the ground as the hit
## window starts, held there through the window and part of the recovery,
## then lifted back to idle.
static func _upheaval_pose(attack: AttackParams, tick: float) -> Vector3:
	var windup := maxf(float(attack.windup_ticks), 1.0)
	var hoist := windup * UPHEAVAL_HOIST
	if tick < hoist:
		var t := tick / hoist
		return HAMMER_IDLE.lerp(HAMMER_HOISTED, 1.0 - (1.0 - t) * (1.0 - t))
	if tick < windup:
		var t := (tick - hoist) / maxf(windup - hoist, 1.0)
		return HAMMER_HOISTED.lerp(HAMMER_DRIVEN, t * t)
	var hold_end := attack.recovery_start_tick() + attack.recovery_ticks * UPHEAVAL_HOLD
	if tick < hold_end:
		return HAMMER_DRIVEN
	var t := (tick - hold_end) / maxf(attack.total_ticks() - hold_end, 1.0)
	return HAMMER_DRIVEN.lerp(HAMMER_IDLE, t)


