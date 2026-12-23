class_name AudioDirector
extends Node
## All sound on a client (/root/Main/Audio, made by Main; never on a server).
## Plays sounds by id (SoundDefs, data/audio.cfg) from a fixed pool of players,
## holds loops, and owns the parts that decide what to play: MusicPlayer (music
## and the wind of each region), WorldSounds (players, creatures, the ground) and
## UiSounds (buttons, panels, quests). It only listens to what the client already
## draws: nothing here is sent, and nothing in the simulation reads it.
##
## Buses, made here: Music, Ambience, Effects and Menus, each with a slider in
## the settings panel (PlayerSettings.volume), into Master with a limiter.
## --audio-record=PATH saves everything heard as a .wav at the end of the run.

const LIMIT_DB := -1.0
## Names of data/audio.cfg [volume] and the bus each moves.
const VOLUMES: Dictionary[String, StringName] = {
	"master": &"Master", "music": &"Music", "ambience": &"Ambience",
	"effects": &"Effects", "menus": &"Menus",
}
## Files loaded per frame after the start, so no sound's first use stalls a frame.
const WARM_PER_FRAME := 2


class Voice:
	extends RefCounted
	var player: Node  # AudioStreamPlayer or AudioStreamPlayer3D
	var id := ""
	var priority := 0
	var started := 0


class Loop:
	extends RefCounted
	var player: AudioStreamPlayer3D
	var db := 0.0
	var level := 0.0  # 0..1, eased toward 1 while held
	var held := true


var world_sounds: WorldSounds
var ui_sounds: UiSounds
var music: MusicPlayer

var _defs: SoundDefs
var _flat: Array[Voice] = []
var _world: Array[Voice] = []
var _loops: Dictionary[String, Loop] = {}
var _streams: Dictionary[String, AudioStream] = {}
var _last_file: Dictionary[String, int] = {}
var _last_played: Dictionary[String, int] = {}
## Sounds waiting for their moment: [msec, id, position, db, pitch].
var _later: Array[Array] = []
var _to_warm := PackedStringArray()
var _rng := RandomNumberGenerator.new()
var _recorder: AudioEffectRecord
var _record_path := ""
var _unfocused := false
## --verbose with --audio: every sound is logged with when it played (s since the
## start, the recording's own time).
var _verbose := false
var _started_msec := 0
var _counts: Dictionary[String, int] = {}
var _stolen := 0
var _missing: Dictionary[String, bool] = {}


## Whether this process plays sound: a client with a window, or any client told
## to with --audio (a headless check of the sounds themselves).
static func wanted() -> bool:
	return LaunchArgs.has_flag("audio") or DisplayServer.get_name() != "headless"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_verbose = LaunchArgs.has_flag("verbose") and LaunchArgs.has_flag("audio")
	_started_msec = Time.get_ticks_msec()
	_make_buses()
	_reload()
	Tuning.server_tuning_applied.connect(_reload)
	music = MusicPlayer.new()
	music.name = "Music"
	music.director = self
	add_child(music)
	world_sounds = WorldSounds.new()
	world_sounds.name = "World"
	world_sounds.director = self
	add_child(world_sounds)
	ui_sounds = UiSounds.new()
	ui_sounds.name = "Menus"
	ui_sounds.director = self
	add_child(ui_sounds)
	Sfx.director = self


func _exit_tree() -> void:
	if Sfx.director == self:
		Sfx.director = null
	_save_recording()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_unfocused = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		apply_volumes()


func _make_buses() -> void:
	for bus in SoundDefs.BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")
	if AudioServer.get_bus_effect_count(0) == 0:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = LIMIT_DB
		AudioServer.add_bus_effect(0, limiter)
	_record_path = LaunchArgs.get_value("audio-record")
	if not _record_path.is_empty():
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _recorder)
		_recorder.set_recording_active(true)


## The server's data/audio.cfg arrived (or the first load).
func _reload() -> void:
	_defs = SoundDefs.current()
	apply_volumes()
	_to_warm = PackedStringArray()
	for id: String in _defs.named_sounds().values():
		if not id.begins_with("music/"):
			for path in _defs.get_def(id).files:
				if not _streams.has(path) and path not in _to_warm:
					_to_warm.append(path)


## Puts the sliders' values (PlayerSettings, else [volume]) on the buses.
func apply_volumes() -> void:
	var settings := PlayerSettings.current()
	var muted := _unfocused and settings.tuned_mute_unfocused()
	for key in VOLUMES:
		var index := AudioServer.get_bus_index(VOLUMES[key])
		var amount := settings.tuned_volume(key)
		AudioServer.set_bus_volume_db(index, slider_db(amount))
		AudioServer.set_bus_mute(index, amount <= 0.0 or (muted and key == "master"))


## A slider's 0..1 as dB: squared, so half way sounds about half as loud.
static func slider_db(amount: float) -> float:
	return linear_to_db(maxf(amount * amount, 0.00001))


func has_sound(id: String) -> bool:
	return not _defs.get_def(id).files.is_empty()


func play(id: String, db := 0.0) -> void:
	var def := _allowed(id)
	if def == null:
		return
	var voice := _voice(_flat, def, int(_defs.number("mix", "flat_voices", 12)), false)
	if voice == null:
		return
	var player: AudioStreamPlayer = voice.player
	player.stream = _pick(def)
	player.bus = def.bus
	player.volume_db = def.db + db
	player.pitch_scale = _vary(def.pitch)
	player.play()


func play_at(id: String, at: Vector3, db := 0.0, delay := 0.0, pitch := 1.0) -> void:
	if id.is_empty():
		return
	if delay > 0.0:
		_later.append([Time.get_ticks_msec() + int(delay * 1000.0), id, at, db, pitch])
		return
	var camera := get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > _defs.get_def(id).reach:
		return
	var def := _allowed(id)
	if def == null:
		return
	var voice := _voice(_world, def, int(_defs.number("mix", "world_voices", 36)), true)
	if voice == null:
		return
	var player: AudioStreamPlayer3D = voice.player
	player.stream = _pick(def)
	player.bus = def.bus
	player.volume_db = def.db + db
	player.pitch_scale = _vary(def.pitch) * pitch
	_place(player, at, def.reach)
	player.play()


## Keeps loop `key` sounding this frame, starting it if need be; call it every
## frame. A loop nobody held fades out ([mix] loop_fade) and stops.
func hold_loop(key: String, id: String, at: Vector3, db := 0.0, reach := 0.0) -> void:
	if id.is_empty():
		return
	var def := _defs.get_def(id)
	if def.files.is_empty():
		return
	var loop: Loop = _loops.get(key)
	if loop == null:
		loop = Loop.new()
		loop.player = AudioStreamPlayer3D.new()
		add_child(loop.player)
		loop.player.stream = _stream(def.files[0], true)
		loop.player.bus = "Ambience" if key.begins_with("ambience") else def.bus
		loop.player.volume_db = -80.0
		_loops[key] = loop
		loop.player.global_position = at
		loop.player.play(_rng.randf() * loop.player.stream.get_length())
		_count(id)
	loop.held = true
	loop.db = def.db + db
	_place(loop.player, at, reach if reach > 0.0 else def.reach)


## A fanfare or a character's motif: the music dips under it.
func sting(id: String) -> void:
	var def := _defs.get_def(id)
	if def.files.is_empty():
		_note_missing(id)
		return
	_count(id)
	music.sting(_stream(def.files[0], false), def.db)


## A piece of music or an ambience loop as a stream, or null.
func stream_of(id: String, loops: bool) -> AudioStream:
	var def := _defs.get_def(id)
	if def.files.is_empty():
		_note_missing(id)
		return null
	_count(id)
	return _stream(def.files[0], loops)


func _process(delta: float) -> void:
	for i in mini(WARM_PER_FRAME, _to_warm.size()):
		_stream(_to_warm[_to_warm.size() - 1], false)
		_to_warm.remove_at(_to_warm.size() - 1)
	var now := Time.get_ticks_msec()
	for i in range(_later.size() - 1, -1, -1):
		if now >= _later[i][0]:
			var due: Array = _later.pop_at(i)
			play_at(due[1], due[2], due[3], 0.0, due[4])
	var step := delta / maxf(_defs.number("mix", "loop_fade", 0.25), 0.01)
	for key: String in _loops.keys():
		var loop := _loops[key]
		loop.level = move_toward(loop.level, 1.0 if loop.held else 0.0, step)
		if loop.level <= 0.0 and not loop.held:
			loop.player.queue_free()
			_loops.erase(key)
			continue
		loop.player.volume_db = loop.db + linear_to_db(maxf(loop.level, 0.0001))
		loop.held = false


## The sound's definition if it may play now: it exists, and not again too soon.
func _allowed(id: String) -> SoundDefs.Def:
	if id.is_empty():
		return null
	var def := _defs.get_def(id)
	if def.files.is_empty():
		_note_missing(id)
		return null
	var now := Time.get_ticks_msec()
	if now - _last_played.get(id, -100000) < int(def.gap * 1000.0):
		return null
	return def


## A free voice for `def`: over its own limit its oldest is reused, over the
## pool's the least important, oldest one, never one more important than it.
func _voice(pool: Array[Voice], def: SoundDefs.Def, limit: int, in_world: bool) -> Voice:
	var free: Voice = null
	var same: Voice = null
	var weakest: Voice = null
	var same_count := 0
	for voice in pool:
		if not voice.player.playing:
			free = voice
			continue
		if voice.id == def.id:
			same_count += 1
			if same == null or voice.started < same.started:
				same = voice
		if weakest == null or voice.priority < weakest.priority \
				or (voice.priority == weakest.priority and voice.started < weakest.started):
			weakest = voice
	var chosen := free
	if same_count >= def.voices:
		chosen = same
	elif chosen == null and pool.size() < limit:
		chosen = Voice.new()
		chosen.player = AudioStreamPlayer3D.new() if in_world else AudioStreamPlayer.new()
		add_child(chosen.player)
		pool.append(chosen)
	elif chosen == null:
		if weakest == null or weakest.priority > def.priority:
			return null
		chosen = weakest
		_stolen += 1
	chosen.id = def.id
	chosen.priority = def.priority
	chosen.started = Time.get_ticks_msec()
	_last_played[def.id] = chosen.started
	_count(def.id)
	return chosen


func _place(player: AudioStreamPlayer3D, at: Vector3, reach: float) -> void:
	player.global_position = at
	player.unit_size = _defs.number("mix", "near", 9.0)
	player.max_distance = reach


## One of the sound's versions, never the same twice in a row.
func _pick(def: SoundDefs.Def) -> AudioStream:
	var index := next_version(_last_file.get(def.id, -1), def.files.size(), _rng.randf())
	_last_file[def.id] = index
	return _stream(def.files[index], false)


## Which of `count` versions plays after `last`; `roll` 0..1.
static func next_version(last: int, count: int, roll: float) -> int:
	if count <= 1:
		return 0
	if last < 0:
		return mini(int(roll * count), count - 1)
	return (last + 1 + mini(int(roll * (count - 1)), count - 2)) % count


func _vary(amount: float) -> float:
	return 1.0 + _rng.randf_range(-amount, amount)


func _stream(path: String, loops: bool) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path)
	var stream := _streams[path] as AudioStreamOggVorbis
	if stream and loops:
		stream.loop = true
	return stream


func _count(id: String) -> void:
	if _verbose:
		print("[audio] %.2f %s" % [(Time.get_ticks_msec() - _started_msec) / 1000.0, id])
	_counts[id] = _counts.get(id, 0) + 1


func _note_missing(id: String) -> void:
	if not _missing.has(id):
		_missing[id] = true
		push_warning("[audio] no sound called \"%s\"" % id)


func print_summary() -> void:
	var total := 0
	var heard := PackedStringArray()
	for id in _counts:
		total += _counts[id]
		heard.append("%s:%d" % [id, _counts[id]])
	heard.sort()
	print("SUMMARY client=%d audio played=%d kinds=%d stolen=%d missing=%s" % [
			multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0,
			total, _counts.size(), _stolen,
			",".join(_missing.keys()) if not _missing.is_empty() else "none"])
	if LaunchArgs.has_flag("verbose") or LaunchArgs.has_flag("audio"):
		print("[audio] heard %s" % " ".join(heard))


func _save_recording() -> void:
	if _recorder == null:
		return
	_recorder.set_recording_active(false)
	var recording := _recorder.get_recording()
	if recording:
		print("[audio] recorded to %s: %s" % [_record_path,
				error_string(recording.save_to_wav(_record_path))])
	_recorder = null
