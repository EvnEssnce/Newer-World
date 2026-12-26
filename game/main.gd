extends Node
## Entry point. Decides whether this process is the dedicated server or a client.
##
## The World scene is always added as /root/Main/World on both sides, because
## RPCs are matched by node path. /root/Main/VersionCheck and
## /root/Main/Accounts (AccountService) exist from the start on both sides: a
## client on the server's code (VersionCheck) gets the server's tuning, logs in
## and chooses a character, and only then makes its World.

const WORLD_SCENE := preload("res://game/world/world.tscn")
const CONNECT_MENU_SCENE := preload("res://ui/connect_menu.tscn")
## The server's database file unless --db= says otherwise (":memory:" = a fresh
## one that's gone when the server stops: the smoke test).
const DEFAULT_DB := "user://newer_world.db"

## Frames slower than this are logged with --perf-log (ms).
const PERF_SPIKE_MS := 50.0
## --perf-log: seconds after the World appears before frames count toward the
## average (map build, shader compiles, SDFGI's first fill); --perf-warmup=S.
const PERF_WARMUP_S := 3.0

var _world: World
var _menu: ConnectMenu
var _accounts: AccountService
var _version_check: VersionCheck
## Client with sound (AudioDirector.wanted): everything heard. Never on a server.
var _audio: AudioDirector
## Client: why the server turned this build away or is dropping it (shown when it disconnects).
var _refusal := ""
## Server: the shutdown save ran (_save_before_quitting).
var _saved_on_quit := false
## Client: connected to the server, and its tuning arrived (_enter_world needs both).
var _connected := false
var _server_tuning := false
var _perf_log := false
## --screenshot-dir: the start screens are saved too (menu_<N>.png; World saves
## the game's frames).
var _screenshot_dir := ""
var _last_menu_frame := -1
var _perf_spikes := 0
var _perf_worst_ms := 0.0
var _perf_worst_physics_ms := 0.0
## --perf-log: the counted frames (after the warm-up), and when counting starts
## (msec since launch; -1 = no World yet).
var _perf_stats := PerfStats.new()
var _perf_count_from := -1
var _perf_summary_printed := false
## --perf-log: when the last frame started (usec). Wall time, not `delta`: Godot
## clamps delta to max_physics_steps_per_frame ticks (133 ms) on a slow machine.
var _perf_last_usec := -1


func _ready() -> void:
	# The player's rebound keys (PlayerSettings) only on a client: a server has
	# no keys, and bots never read the InputMap.
	var client := not (LaunchArgs.has_flag("server") or OS.has_feature("dedicated_server"))
	InputActions.register(PlayerSettings.current().key_overrides if client else {})
	_perf_log = LaunchArgs.has_flag("perf-log")
	_screenshot_dir = LaunchArgs.get_value("screenshot-dir")
	set_process(_perf_log or not _screenshot_dir.is_empty())
	var quit_after := float(LaunchArgs.get_value("quit-after", "0"))
	if quit_after > 0.0:
		_quit_after(quit_after)

	_version_check = VersionCheck.new()
	_version_check.name = "VersionCheck"
	add_child(_version_check)
	_accounts = AccountService.new()
	_accounts.name = "Accounts"
	_accounts.version_check = _version_check
	add_child(_accounts)
	if LaunchArgs.has_flag("server") or OS.has_feature("dedicated_server"):
		_start_server()
	else:
		_start_client()


# --- Server ---

func _start_server() -> void:
	if not _accounts.server_open(LaunchArgs.get_value("db", DEFAULT_DB)):
		get_tree().quit(1)
		return
	var default_port: int = Tuning.get_value("network", "server", "port")
	var port := int(LaunchArgs.get_value("port", str(default_port)))
	var max_players: int = Tuning.get_value("network", "server", "max_players")
	var err := Net.start_server(port, max_players)
	if err != OK:
		printerr("[server] could not listen on port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return
	# Nothing to render, so don't spin the CPU between physics ticks.
	Engine.max_fps = Engine.physics_ticks_per_second
	print("[server] listening on UDP port %d (max %d players)" % [port, max_players])
	# Every client on the server's code plays with the server's tuning
	# (Tuning.send_to_peer); one on other code is refused first.
	_version_check.server_start()
	_version_check.peer_verified.connect(Tuning.send_to_peer)
	_spawn_world()


# --- Client ---

func _start_client() -> void:
	_apply_ui_scale()
	_solid_tooltips()
	if AudioDirector.wanted():
		_audio = AudioDirector.new()
		_audio.name = "Audio"
		add_child(_audio)
	Net.connected_to_server.connect(_on_connected)
	Tuning.server_tuning_applied.connect(_on_server_tuning)
	Net.connection_failed.connect(_on_connection_failed)
	Net.server_disconnected.connect(_on_server_disconnected)
	_version_check.refused.connect(_on_version_refused)
	_accounts.disconnect_reason.connect(_on_disconnect_reason)
	_accounts.login_finished.connect(_on_login_finished)
	_accounts.characters_changed.connect(_on_characters_changed)
	_accounts.play_finished.connect(_on_play_finished)
	_accounts.left_world.connect(_on_left_world)
	_show_menu("")
	var preview := LaunchArgs.get_value("menu-preview")
	if not preview.is_empty():
		_preview_menu(preview)
	elif LaunchArgs.has_flag("connect") or LaunchArgs.has_flag("bot"):
		_connect(_menu.get_address())


## Godot's own tooltip background is see-through: what's behind it (the bag, the
## trade window) made item stats hard to read.
func _solid_tooltips() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.035, 0.045)
	style.border_color = Color(0.55, 0.75, 0.9, 0.8)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	ThemeDB.get_default_theme().set_stylebox(&"panel", &"TooltipPanel", style)


func _show_menu(status: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = CONNECT_MENU_SCENE.instantiate()
	add_child(_menu)
	var default_address: String = Tuning.get_value("network", "client", "default_address")
	_menu.set_address(LaunchArgs.get_value("address", default_address))
	_menu.set_status(status)
	_menu.connect_requested.connect(_connect)
	_menu.login_requested.connect(_accounts.login)
	_menu.create_requested.connect(_accounts.create_character)
	_menu.play_requested.connect(_accounts.play)
	_menu.delete_requested.connect(_accounts.delete_character)
	_menu.rename_requested.connect(_accounts.rename_character)
	_menu.logout_requested.connect(_log_out)


func _connect(address: String) -> void:
	var default_port: int = Tuning.get_value("network", "server", "port")
	var host := address
	var port := default_port
	# "host:port". More than one ":" means a bare IPv6 address with no port.
	if address.count(":") == 1:
		host = address.get_slice(":", 0)
		port = int(address.get_slice(":", 1))
	if host.is_empty() or port <= 0:
		_menu.set_status("Enter an address like 127.0.0.1 or 127.0.0.1:%d" % default_port)
		return
	_connected = false
	_server_tuning = false
	_refusal = ""
	var err := Net.connect_to_server(host, port)
	if err != OK:
		_menu.set_status("Could not start connecting: %s" % error_string(err))
		return
	_menu.set_status("Connecting to %s:%d..." % [host, port], true)
	print("[client] connecting to %s:%d" % [host, port])


func _on_connected() -> void:
	print("[client] connected as peer %d" % multiplayer.get_unique_id())
	_connected = true
	_version_check.client_connected()
	if _server_tuning:
		_start_login()
	else:
		_menu.set_status("Loading the server's settings...", true)


## The server's tuning arrives right after connecting (usually just after
## _on_connected); logging in (and so the World) only starts once both have
## happened, so every params cache, and the name rules, use the server's values.
func _on_server_tuning() -> void:
	if not _refusal.is_empty():
		return
	_server_tuning = true
	_apply_ui_scale()  # the server's data/settings.cfg limits and default
	GraphicsQuality.apply_in(get_tree())  # the server's data/graphics.cfg (a World made before it)
	if _connected:
		_start_login()


## This machine's UI scale (PlayerSettings) on the whole window's 2D: the
## start screens, HUD and panels. --ui-scale=F forces one for this run (screenshot
## checks; not saved).
func _apply_ui_scale() -> void:
	var forced := LaunchArgs.get_value("ui-scale")
	var factor := PlayerSettings.current().tuned_ui_scale() if forced.is_empty() \
			else clampf(float(forced), 0.25, 4.0)
	PlayerSettings.apply_ui_scale(get_window(), factor)


## The server runs other code: it disconnects this client next, and the
## address screen then says why (_on_server_disconnected).
func _on_version_refused(server_version: String) -> void:
	_refusal = ("This game (version %s) doesn't match the server's (version %s). "
			+ "Get the latest NewerWorld.zip from the host.") % [CodeVersion.current(), server_version]
	print("[client] refused by the server: version %s, the server runs %s" % [
			CodeVersion.current(), server_version])
	if _menu:
		_menu.set_status(_refusal)


## The server is about to disconnect this client (e.g. it took too long to
## log in): the address screen says why (_on_server_disconnected).
func _on_disconnect_reason(text: String) -> void:
	_refusal = text
	if _menu:
		_menu.set_status(text)


## --bot logs in and picks its character by itself (AccountService.start_bot).
func _start_login() -> void:
	if _menu == null:
		return
	if LaunchArgs.has_flag("bot"):
		_menu.set_status("Logging in...", true)
		_accounts.start_bot()
	else:
		_menu.show_login()


func _on_login_finished(error: String, account_name: String, characters: Array) -> void:
	if _menu == null:
		return
	var creating := _menu.is_on_new_account_page()
	if error.is_empty() and creating:
		_menu.show_account_created(account_name, characters)
	elif error.is_empty():
		_menu.show_characters(account_name, characters)
	elif creating:
		_menu.set_status(error)
	else:
		_menu.show_login(error)


func _on_characters_changed(error: String, characters: Array) -> void:
	if _menu == null:
		return
	if error.is_empty():
		_menu.show_characters("", characters, _menu.success_text())
	elif _menu.is_on_create_page() or _menu.is_renaming():
		_menu.set_status(error)
	else:
		_menu.show_characters("", characters, error)


func _on_play_finished(error: String) -> void:
	if not error.is_empty():
		if _menu:
			_menu.set_status(error)
		return
	_enter_world()


## --menu-preview=login|new-account|account-created|characters|create|rename: shows that start screen with sample
## data and never connects, to check it from --screenshot-dir frames.
func _preview_menu(page: String) -> void:
	var characters := [{"id": 1, "name": "Ashwyn", "class_id": "fighter"},
			{"id": 2, "name": "Corvane", "class_id": "mage"}]
	match page:
		"login":
			_menu.show_login()
		"new-account":
			_menu.show_new_account("The two passwords don't match.")
		"account-created":
			_menu.show_account_created("preview", [])
		"characters":
			# The first renamed 3 days ago: Rename greyed with the date.
			characters[0]["rename_in"] = 4 * 86400
			_menu.show_characters("preview", characters)
		"create":
			_menu.show_characters("preview", characters)
			_menu.show_create("Character name can't contain \"7\".")
		"rename":
			_menu.show_characters("preview", characters)
			_menu.open_rename("Corvane")
			_menu.set_status("The name Corvane is taken.")


## Back to the address screen (the server forgets the login with the connection).
func _log_out() -> void:
	Net.disconnect_from_server()
	_connected = false
	_server_tuning = false
	if _menu:
		_menu.show_connect("Logged out.")


func _enter_world() -> void:
	if _world or _menu == null:
		return
	_menu.queue_free()
	_menu = null
	_spawn_world()


## Character select (the Settings panel's button): the server took the player
## out of the world and kept the login, so the World goes (as on a disconnect)
## and the character list shows; choosing one makes a fresh World. A refusal
## ("in combat") is shown by the Settings panel.
func _on_left_world(error: String, characters: Array) -> void:
	if not error.is_empty() or _world == null:
		return
	_free_world()
	_show_menu("")
	_menu.show_characters(_accounts.account_name, characters)


## Removes the World now, not at end of frame, so the next one can be named
## "World" again (RPCs match by path).
func _free_world() -> void:
	remove_child(_world)
	_world.queue_free()
	_world = null


func _on_connection_failed(reason: String) -> void:
	print("[client] connection failed: %s" % reason)
	_menu.set_status("Could not connect. %s" % reason)


func _on_server_disconnected() -> void:
	print("[client] disconnected from server")
	_connected = false
	_server_tuning = false
	if _menu:  # dropped while loading the server's settings
		_menu.queue_free()
		_menu = null
	if _world:
		_free_world()
	_show_menu(_refusal if not _refusal.is_empty() else "Disconnected from server.")


# --- Shared ---

func _spawn_world() -> void:
	_world = WORLD_SCENE.instantiate()
	_world.name = "World"
	add_child(_world)


## --perf-log: prints every slow frame (a hitch the player would feel), with how
## long since launch, so startup lag can be told apart from steady-state lag.
func _process(delta: float) -> void:
	if not _screenshot_dir.is_empty() and _menu and Time.get_ticks_msec() / 250 != _last_menu_frame:
		_last_menu_frame = Time.get_ticks_msec() / 250
		get_viewport().get_texture().get_image().save_png(
				_screenshot_dir.path_join("menu_%04d.png" % _last_menu_frame))
	if not _perf_log:
		return
	# Time spent in the last physics step(s): the sim, hit checks, snapshots.
	_perf_worst_physics_ms = maxf(_perf_worst_physics_ms,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var now := Time.get_ticks_usec()
	var ms := delta * 1000.0 if _perf_last_usec < 0 else (now - _perf_last_usec) / 1000.0
	_perf_last_usec = now
	if _world and _perf_count_from < 0:
		_perf_count_from = Time.get_ticks_msec() + int(1000.0
				* float(LaunchArgs.get_value("perf-warmup", str(PERF_WARMUP_S))))
	if _perf_count_from >= 0 and Time.get_ticks_msec() >= _perf_count_from:
		_perf_stats.add(ms)
	if ms < PERF_SPIKE_MS:
		return
	_perf_spikes += 1
	_perf_worst_ms = maxf(_perf_worst_ms, ms)
	print("[perf] t=%.2fs frame=%.0fms fps=%d world=%s" % [
			Time.get_ticks_msec() / 1000.0, ms, Engine.get_frames_per_second(), _world != null])


## --quit-from-join (a client): --quit-after counts from when its player
## appears in the world, so a slow start doesn't shorten a bot's run. One that
## never gets there counts from JOIN_WAIT s after launch.
const JOIN_WAIT := 20.0


func _wait_for_join() -> void:
	while (_world == null or not _world.has_joined()) and Time.get_ticks_msec() < JOIN_WAIT * 1000.0:
		await get_tree().process_frame


func _quit_after(seconds: float) -> void:
	if LaunchArgs.has_flag("quit-from-join"):
		await _wait_for_join()
	# The party size for the summary is taken a second early: bots quitting at the
	# same instant dissolve each other's party before the later one prints.
	var early := minf(1.0, seconds * 0.5)
	await get_tree().create_timer(seconds - early).timeout
	if _world:
		_world.sample_summary_party()
	await get_tree().create_timer(early).timeout
	await _wait_for_players_to_leave()
	_save_before_quitting()
	if _world:
		_world.print_summary()
	if Net.is_server:  # (multiplayer.is_server() is true on a disconnected client too)
		_version_check.print_summary()
		_accounts.print_summary()
	_print_perf_summary()
	if _audio:
		_audio.print_summary()
	_quit()


## Server with --quit-grace=S: at --quit-after, waits up to S more seconds
## while players are still connected, so a client that started late (several
## bots on a busy machine) still quits on its own time and prints its summary,
## and is saved as it leaves. Without the flag (or with nobody left) at once.
func _wait_for_players_to_leave() -> void:
	var grace := float(LaunchArgs.get_value("quit-grace", "0"))
	if not Net.is_server or grace <= 0.0:
		return
	var until := Time.get_ticks_msec() + int(grace * 1000.0)
	var waited := false
	while not multiplayer.get_peers().is_empty() and Time.get_ticks_msec() < until:
		waited = true
		await get_tree().process_frame
	if waited:
		print("[server] quit waited for players to leave: %d still connected" % [
				multiplayer.get_peers().size()])


## Bottom-up: every node under Main has left by now, so the caches can go.
func _exit_tree() -> void:
	StaticCaches.clear_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_print_perf_summary()
		_quit()


## --perf-log: the run's frame times (PerfStats: average over the frames after
## the warm-up) and, on a client, what it drew with, so runs compare.
func _print_perf_summary() -> void:
	if not _perf_log or _perf_summary_printed:
		return
	_perf_summary_printed = true
	var line := "SUMMARY perf spikes=%d worst_ms=%.0f worst_physics_ms=%.1f %s" % [
			_perf_spikes, _perf_worst_ms, _perf_worst_physics_ms, _perf_stats.summary()]
	if not Net.is_server:
		var values := GraphicsQuality.current_values()
		line += " preset=%s sdfgi=%s renderer=%s resolution=%dx%d vsync=%s" % [
				GraphicsQuality.current_preset(), "on" if values["sdfgi"] else "off",
				GraphicsQuality.renderer(), get_window().size.x, get_window().size.y,
				DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED]
	print(line)


## Disconnects cleanly first, so the server drops this player immediately.
func _quit() -> void:
	_save_before_quitting()
	Net.disconnect_from_server()
	get_tree().quit()


## Server: everyone online is written to the database before the process ends
## (--quit-after or closing the window; a killed process loses what changed
## since the last save, at most [save] interval in data/saving.cfg).
func _save_before_quitting() -> void:
	if _world and multiplayer.is_server() and not _saved_on_quit:
		_saved_on_quit = true
		_world.save_everyone()
