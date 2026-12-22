class_name MusicPlayer
extends Node
## Plays what MusicRules picks: crossfades between the piece of the place you're
## in, the battle and boss music, dips under fanfares, and holds the region's
## wind and birds. Child of AudioDirector.

const SILENT_DB := -60.0

var director: AudioDirector

var _rules := MusicRules.new()
var _playing: AudioStreamPlayer
## Pieces fading out: [player, dB per second].
var _fading: Array[Array] = []
var _fade_in_step := 0.0
var _sting: AudioStreamPlayer
var _duck := 0.0
var _finished := false
var _now := ""

var _winds: Dictionary[String, AudioStreamPlayer] = {}


func _ready() -> void:
	_sting = AudioStreamPlayer.new()
	_sting.bus = &"Music"
	add_child(_sting)
	_load_rules()
	Tuning.server_tuning_applied.connect(_load_rules)


func _load_rules() -> void:
	var defs := SoundDefs.current()
	for key: String in ["battle_after", "battle_linger", "after_battle", "settle", "arrive",
			"gap_min", "gap_max"]:
		_rules.set(key, defs.number("music", key, _rules.get(key)))


func sting(stream: AudioStream, db: float) -> void:
	_sting.stream = stream
	_sting.volume_db = db
	_sting.play()


func _process(delta: float) -> void:
	var sounds := director.world_sounds
	if sounds == null:
		return
	var defs := SoundDefs.current()
	var wanted := _rules.step(delta, sounds.place(), sounds.in_combat(), sounds.near_boss(),
			_finished, randf())
	_finished = false
	if wanted != _now:
		_change(wanted, defs)
	_duck = move_toward(_duck, defs.number("mix", "duck", -9.0) if _sting.playing else 0.0,
			delta * 24.0)
	if _playing:
		var level: float = move_toward(_playing.get_meta(&"level"), 0.0, _fade_in_step * delta)
		_playing.set_meta(&"level", level)
		_playing.volume_db = level + _duck
	for i in range(_fading.size() - 1, -1, -1):
		var player: AudioStreamPlayer = _fading[i][0]
		player.volume_db -= float(_fading[i][1]) * delta
		if player.volume_db <= SILENT_DB or not player.playing:
			player.queue_free()
			_fading.remove_at(i)
	_blow(delta, defs, sounds.region_id())


func _change(wanted: String, defs: SoundDefs) -> void:
	var fight := wanted in ["battle", "boss"]
	if _playing:
		var seconds := defs.number("music", "fight_fade" if fight else "fade_out", 3.0)
		_fading.append([_playing, -SILENT_DB / maxf(seconds, 0.05)])
		_playing = null
	_now = wanted
	if wanted.is_empty():
		return
	var stream := director.stream_of("music/" + defs.place("music", wanted), fight)
	if stream == null:
		return
	_playing = AudioStreamPlayer.new()
	_playing.bus = &"Music"
	_playing.stream = stream
	add_child(_playing)
	# A fight's first beat is heard at once; a place's music comes in gently.
	var from := -6.0 if fight else -24.0
	_fade_in_step = -from / maxf(0.2 if fight else defs.number("music", "fade_in", 2.0), 0.05)
	_playing.set_meta(&"level", from)
	_playing.volume_db = from
	_playing.finished.connect(_on_finished.bind(_playing))
	_playing.play()


func _on_finished(player: AudioStreamPlayer) -> void:
	if player == _playing:
		_finished = true


## The region's ambience loop, crossfaded at a border. "" = none (the menus).
func _blow(delta: float, defs: SoundDefs, region: String) -> void:
	var wanted := "" if region.is_empty() else defs.place("ambience", region)
	var top := defs.number("ambience", "db", 0.0)
	if not wanted.is_empty() and not _winds.has(wanted):
		var stream := director.stream_of(wanted, true)
		if stream:
			var player := AudioStreamPlayer.new()
			player.bus = &"Ambience"
			player.stream = stream
			player.set_meta(&"level", 0.0)
			player.volume_db = SILENT_DB
			add_child(player)
			player.play(randf() * stream.get_length())
			_winds[wanted] = player
	var step := delta / maxf(defs.number("ambience", "fade", 6.0), 0.1)
	for id: String in _winds.keys():
		var player := _winds[id]
		var level := move_toward(player.get_meta(&"level"), 1.0 if id == wanted else 0.0, step)
		if level <= 0.0 and id != wanted:
			player.queue_free()
			_winds.erase(id)
			continue
		player.set_meta(&"level", level)
		# Equal-power, so the middle of a crossfade isn't quieter.
		player.volume_db = top + linear_to_db(maxf(sin(level * PI * 0.5), 0.001))
