class_name WingLightSystem
extends Node
## Wing lights over the network (rules: WingLights, data/wing_lights.cfg).
## World adds one at World/WingLights on the server and every client (RPCs by
## path). The lights are the Marker3D children of World/Map/WingLights
## (metadata/id, name, camp, look), the same list on every machine.
##
## Server: World._on_wing_started calls server_wing_used for every Wing ability
## a player starts; the lights it lights go to everyone reliably, as one byte
## per light (_receive_lights; also as a player joins). `lit` tells other
## systems (a quest's objective, later). Clients only draw them
## (WingLightVisual). Nothing is in snapshots or predicted.

## Server: `peer` lit the light `light_id`.
signal lit(peer: int, light_id: String)

## World/Map/WingLights, or null, World/Players and World/Loot (feed lines).
## Set by World before adding this node.
var markers: Node
var players: Node3D
var loot: LootSystem

var rules := WingLights.new()
var _visuals: Array[WingLightVisual] = []
var _lit_count := 0
var _went_out := 0


func _ready() -> void:
	rules.reach = Tuning.get_value("wing_lights", "rules", "reach")
	rules.height = Tuning.get_value("wing_lights", "rules", "height")
	rules.wing_level = Tuning.get_value("wing_lights", "rules", "wing_level")
	rules.burn_ticks = roundi(float(Tuning.get_value("wing_lights", "rules", "burn_time"))
			* Engine.physics_ticks_per_second)
	var is_server := multiplayer.is_server()
	if markers:
		for marker in markers.get_children():
			if not marker is Marker3D:
				continue
			var problem := rules.add(str(marker.get_meta("id", "")), str(marker.get_meta("name", "Brazier")),
					str(marker.get_meta("camp", "")), (marker as Marker3D).global_position)
			if not problem.is_empty():
				push_error(problem)
			elif not is_server:
				var visual := WingLightVisual.new()
				add_child(visual)
				visual.setup(rules.lights[-1].name, str(marker.get_meta("look", "brazier")),
						Tuning.get_value("wing_lights", "look", "label_distance"))
				visual.global_transform = (marker as Marker3D).global_transform
				_visuals.append(visual)
	set_physics_process(is_server and not rules.lights.is_empty())


func _physics_process(_delta: float) -> void:
	if rules.step():
		_went_out += 1
		_send_all()


## Server: player started a Wing ability.
func server_wing_used(player: Player) -> void:
	var now_lit := rules.use(player.global_position, player.state.wing_level)
	if now_lit.is_empty():
		return
	_lit_count += now_lit.size()
	for index in now_lit:
		var light := rules.lights[index]
		var count := rules.lit_count(light.camp)
		loot.notify(player.peer_id, "%s lit (%d of %d)." % [light.name, count.x, count.y])
		lit.emit(player.peer_id, light.id)
	_send_all()


## Server: the lights of `camp` keep burning until put_out.
func hold(camp: String) -> void:
	rules.held[camp] = true


## Server: the lights of `camp` go out.
func put_out(camp: String) -> void:
	if rules.put_out(camp):
		_send_all()


## Server: which lights burn, to a player who just joined.
func send_to(peer: int) -> void:
	if not rules.lights.is_empty():
		_receive_lights.rpc_id(peer, rules.to_bytes())


func _send_all() -> void:
	for player in players.get_children():
		send_to((player as Player).peer_id)


@rpc("authority", "call_remote", "reliable")
func _receive_lights(burning: PackedByteArray) -> void:
	for i in mini(burning.size(), _visuals.size()):
		_visuals[i].set_lit(burning[i] != 0)


func print_summary() -> void:
	print("SUMMARY wing_lights lights=%d lit=%d went_out=%d" % [rules.lights.size(), _lit_count, _went_out])
