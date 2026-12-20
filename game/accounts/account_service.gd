class_name AccountService
extends Node
## /root/Main/Accounts on the server and every client (RPCs match by path):
## logging in, the character list, making a character and choosing one to
## play. Exists before World, which is only made once a character is chosen.
##
## Server: owns the Persistence (the only code that touches the database) and
## one Session per connected peer. It checks every request (AccountRules, the
## account owning the character, one login per account) and hashes passwords
## (PasswordHash) on a worker thread, so a slow hash never holds up a tick;
## the database is only used from the main thread. World._client_ready asks
## character_of(peer) for the class to spawn with.
##
## Client → server, reliable: _request_login(account, password, create),
## _request_create_character(name, class_id), _request_play(character_id),
## _request_delete_character(character_id),
## _request_rename_character(character_id, new_name), _request_leave_world().
## Server → that client: _receive_login(error, account, characters),
## _receive_characters(error, characters), _receive_play(error),
## _receive_left_world(error, characters). A character entry is {id, name,
## class_id, rename_in} (rename_in: seconds until it may be renamed again, 0 =
## now; data/accounts.cfg [rename], stored as renamed_at). Logging out =
## disconnecting.
##
## Character select (_request_leave_world, the Settings panel's button): the
## peer's player leaves the world the way a disconnect takes it out
## (Net.leave_world: saved, then party, trade, crafting, recall, loot and the
## rest forget it, and the other players get _receive_name_removed), but the
## login stays: the session goes back to "no character chosen" (the login
## timeout runs again) and the answer carries the character list, so the
## client frees its World and shows the list; _request_play then enters again
## as on the first join. Refused while defeated, and in combat unless
## [character_select] out_of_combat is false (AccountRules.leave_world_error).
##
## Server → that client, just before the server disconnects it:
## _receive_disconnect_reason(text) (the address screen shows it).
##
## Limits (data/accounts.cfg [login], server): failed logins are counted per
## peer, per account name (ignoring case) and per network address
## (LoginThrottle); past the limit an attempt is refused with "Too many
## attempts. Try again in N s." without spending a hash. A verified peer that
## hasn't chosen a character within [login] timeout s is disconnected.
##
## Names (both sides: `names`, a PlayerNames): once a peer chooses a character
## the server sends it _receive_names({peer: name}) for everyone playing
## (itself included) and every other playing peer _receive_name(peer, name);
## a playing peer leaving sends the rest _receive_name_removed(peer). Sent
## before _receive_play, so a client has them before its World exists. Not in
## snapshots. Nameplates and the party HUD draw player_name(node, peer).
## Each name comes with the player's body key (`bodies`, body_of: its class
## and "male"/"female", e.g. "fighter_female"), which picks the model drawn.
##
## --bot clients log in without typing (start_bot): account --account= (default
## bot_<peer id>), password "botpassword", the account's character named
## --character= (default "Bot" + the peer id in letters), made with --class= if
## missing. --bot-reselect[=S]: S s (4) after entering the world (standing still
## meanwhile, World._bot_input), it goes back to character select once and
## plays the same character again.

## Client: the login screen's result. characters: [{id, name, class_id}].
signal login_finished(error: String, account_name: String, characters: Array)
## Client: the character list after making, deleting or renaming one (or why not).
signal characters_changed(error: String, characters: Array)
## Client: "" = the chosen character is ready, enter the world.
signal play_finished(error: String)
## Client: a player's name arrived, changed or was forgotten.
signal name_changed(peer: int)
## Client: why the server is about to disconnect this client.
signal disconnect_reason(text: String)
## Client: the answer to leave_world(): "" = the player has left the world (free
## it and show `characters`), else why not (still in the world).
signal left_world(error: String, characters: Array)

const BOT_PASSWORD := "botpassword"
const LOGIN_FAILED := "Wrong account name or password."
const LOGIN_TIMED_OUT := "Disconnected: took too long to log in."
const BODIES: Array[String] = ["male", "female"]

## Server: one peer's progress through login.
class Session:
	var account_id := 0
	var account_name := ""
	## 0 until a character is chosen.
	var character_id := 0
	var character_name := ""
	var class_id := ""
	## The body key of the character playing (body_key).
	var body := ""
	## A password hash is running for this peer (further requests are ignored).
	var busy := false

## Both sides: the character names of the peers playing (see the top).
var names := PlayerNames.new()
## Both sides: peer → body key (body_key) of the peers playing, sent with names.
var bodies: Dictionary[int, String] = {}

## Server: the database (opened by server_open).
var persistence: Persistence
## Server: only a peer on the server's code may log in (set by Main).
var version_check: VersionCheck
var _sessions: Dictionary[int, Session] = {}
## Password hashes running on worker threads: {task, out, done}.
var _hash_jobs: Array[Dictionary] = []
var _logins := 0
var _accounts_created := 0
var _characters_created := 0
var _characters_deleted := 0
var _characters_renamed := 0
var _plays := 0
var _refused := 0
var _throttled := 0
var _lockouts := 0
var _login_timeouts := 0
var _world_leaves := 0
## Server: failed logins per peer, per account name and per address.
var _peer_throttle: LoginThrottle
var _account_throttle: LoginThrottle
var _address_throttle: LoginThrottle
## Server: verified peers that haven't chosen a character yet → when they
## must have (msec, Time.get_ticks_msec).
var _login_deadlines: Dictionary[int, int] = {}

## Client: the account logged in as ("" before a login).
var account_name := ""

# Client --bot state.
var _bot := false
var _bot_tried_create := false
var _bot_account := ""
var _bot_character := ""
## --bot-reselect[=S]: once in the world, the bot goes back to character
## select after S s (default BOT_RESELECT_MS) and plays the same character
## again (once a run; a refusal, in combat, is tried again every
## BOT_RESELECT_RETRY_MS up to BOT_RESELECT_TRIES times).
## 0 = not yet, 1 = waiting to leave, 2 = asked, 3 = done.
var _bot_reselect := 0
var _bot_reselect_at := 0
var _bot_reselect_tries := 0
## --bot-reselect: default ms in the world before leaving, and between refused tries.
const BOT_RESELECT_MS := 4000
const BOT_RESELECT_RETRY_MS := 1000
const BOT_RESELECT_TRIES := 15


## Server: opens the database at `path` (user://, absolute, or ":memory:").
## False with the reason printed.
func server_open(path: String) -> bool:
	persistence = Persistence.new()
	if not persistence.open(path):
		printerr("[server] database: %s" % persistence.last_error)
		return false
	print("[server] database %s (schema %d)" % [path, persistence.schema_version()])
	Net.player_left.connect(_on_player_left)
	Net.peer_left.connect(_on_peer_left)
	var failures: int = Tuning.get_value("accounts", "login", "max_failures")
	var window: float = Tuning.get_value("accounts", "login", "failure_window")
	var lockout: float = Tuning.get_value("accounts", "login", "lockout")
	_peer_throttle = LoginThrottle.create(failures, window, lockout)
	_account_throttle = LoginThrottle.create(failures, window, lockout)
	_address_throttle = LoginThrottle.create(
			Tuning.get_value("accounts", "login", "address_max_failures"), window, lockout)
	if version_check:
		version_check.peer_verified.connect(_on_peer_verified)
	return true


## Server: the character a peer chose ({id, name, class_id}), or {} if it
## hasn't logged in and chosen one.
func character_of(peer: int) -> Dictionary:
	var session: Session = _sessions.get(peer)
	if session == null or session.character_id == 0:
		return {}
	return {"id": session.character_id, "name": session.character_name, "class_id": session.class_id}


func _on_peer_verified(peer: int) -> void:
	var timeout: float = Tuning.get_value("accounts", "login", "timeout")
	_login_deadlines[peer] = Time.get_ticks_msec() + int(timeout * 1000.0)


func _on_peer_left(peer: int) -> void:
	_sessions.erase(peer)
	_login_deadlines.erase(peer)
	if _peer_throttle:
		_peer_throttle.clear(_peer_key(peer))


## Server: a player left the world (a disconnect or character select): the
## others forget its name.
func _on_player_left(peer: int) -> void:
	bodies.erase(peer)
	if names.forget(peer):
		for other in names.peers():
			if Net.is_peer_connected(other):
				_receive_name_removed.rpc_id(other, peer)


## The name to draw for a player: its character's, or "Player N" until the
## server has sent it. `from` is any node in the tree.
static func player_name(from: Node, peer: int) -> String:
	var accounts := from.get_node_or_null("/root/Main/Accounts") as AccountService
	return accounts.names.name_of(peer) if accounts else PlayerNames.fallback(peer)


func print_summary() -> void:
	print(("SUMMARY accounts logins=%d accounts_created=%d characters_created=%d plays=%d refused=%d"
			+ " characters_deleted=%d throttled=%d lockouts=%d login_timeouts=%d characters_renamed=%d"
			+ " world_leaves=%d") % [
			_logins, _accounts_created, _characters_created, _plays, _refused, _characters_deleted,
			_throttled, _lockouts, _login_timeouts, _characters_renamed, _world_leaves])


# --- Server: requests ---

@rpc("any_peer", "call_remote", "reliable")
func _request_login(account_name: String, password: String, create: bool) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	if version_check and not version_check.is_verified(peer):
		return
	var session: Session = _sessions.get(peer)
	if session and (session.busy or session.account_id != 0):
		return
	if session == null:
		session = Session.new()
		_sessions[peer] = session
	var rules := AccountRules.from_tuning()
	account_name = account_name.strip_edges()
	var locked := _locked_for(peer, account_name)
	if locked > 0.0:
		_throttled += 1
		_refuse_login(peer, LoginThrottle.message(locked))
		return
	var error := rules.account_name_error(account_name)
	if create:
		if error.is_empty():
			error = rules.password_error(password)
		if error.is_empty() and not persistence.find_account(account_name).is_empty():
			error = "The account name %s is taken." % account_name
		if not error.is_empty():
			_refuse_login(peer, error)
			return
		var iterations := rules.hash_iterations
		_start_hash(peer, func() -> Variant: return PasswordHash.make(password, iterations),
				func(password_hash: Variant) -> void: _finish_create(peer, account_name, password_hash))
		return
	# A bad name or an overlong password can't match: don't spend a hash on it.
	var account := persistence.find_account(account_name) if error.is_empty() else {}
	if account.is_empty() or password.length() > rules.password_max:
		_login_failed(peer, account_name)
		return
	var stored: String = account["password_hash"]
	_start_hash(peer, func() -> Variant: return PasswordHash.verify(password, stored),
			func(ok: Variant) -> void: _finish_login(peer, account, ok))


## Runs `work` (a password hash) on a worker thread; `done` gets its result on
## the main thread (_process), where the database is used.
func _start_hash(peer: int, work: Callable, done: Callable) -> void:
	_sessions[peer].busy = true
	var out := {}
	var task := WorkerThreadPool.add_task(func() -> void: out["value"] = work.call())
	_hash_jobs.append({"task": task, "out": out, "done": done})


func _process(_delta: float) -> void:
	if _bot_reselect == 1 and Time.get_ticks_msec() >= _bot_reselect_at:
		_bot_reselect = 2
		_bot_reselect_tries += 1
		print("[client] bot goes back to character select")
		leave_world()
	if not _login_deadlines.is_empty():
		_check_login_deadlines()
	for i in range(_hash_jobs.size() - 1, -1, -1):
		var job: Dictionary = _hash_jobs[i]
		if WorkerThreadPool.is_task_completed(job["task"]):
			WorkerThreadPool.wait_for_task_completion(job["task"])
			_hash_jobs.remove_at(i)
			job["done"].call(job["out"]["value"])


func _exit_tree() -> void:
	for job: Dictionary in _hash_jobs:
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_hash_jobs.clear()


func _finish_create(peer: int, account_name: String, password_hash: String) -> void:
	var session := _waiting_session(peer)
	if session == null:
		return
	var account_id := persistence.create_account(account_name, password_hash)
	if account_id == 0:
		_refuse_login(peer, persistence.last_error)
		return
	_accounts_created += 1
	print("[server] peer %d created account %s" % [peer, account_name])
	_finish_login(peer, persistence.find_account(account_name), true)


func _finish_login(peer: int, account: Dictionary, ok: bool) -> void:
	var session := _waiting_session(peer)
	if session == null:
		return
	if not ok:
		_login_failed(peer, account["name"])
		return
	for other: Session in _sessions.values():
		if other.account_id == account["id"]:
			_refuse_login(peer, "That account is already logged in.")
			return
	session.account_id = account["id"]
	session.account_name = account["name"]
	_peer_throttle.clear(_peer_key(peer))
	_account_throttle.clear(LoginThrottle.account_key(session.account_name))
	_logins += 1
	_receive_login.rpc_id(peer, "", session.account_name, _characters(session))


## The session of a peer whose hash just finished (null if it left meanwhile).
func _waiting_session(peer: int) -> Session:
	var session: Session = _sessions.get(peer)
	if session == null or peer not in multiplayer.get_peers():
		return null
	session.busy = false
	return session


## Seconds until `peer` may try `account_name` again (0 = now): the longest
## lock among the peer, the account name and the peer's address.
func _locked_for(peer: int, account_name: String) -> float:
	var now := _now()
	return maxf(maxf(_peer_throttle.locked_for(_peer_key(peer), now),
			_account_throttle.locked_for(LoginThrottle.account_key(account_name), now)),
			_address_throttle.locked_for(_address_of(peer), now))


## A wrong password or unknown account: counted toward every limit, and
## refused with the one message that doesn't say which was wrong.
func _login_failed(peer: int, account_name: String) -> void:
	var now := _now()
	var locked := 0
	if _peer_throttle.record_failure(_peer_key(peer), now):
		locked += 1
	if _account_throttle.record_failure(LoginThrottle.account_key(account_name), now):
		locked += 1
	if _address_throttle.record_failure(_address_of(peer), now):
		locked += 1
	if locked > 0:
		_lockouts += locked
		print("[server] peer %d (%s) hit the failed login limit: locked out" % [peer, _address_of(peer)])
	_peer_throttle.prune(now)
	_account_throttle.prune(now)
	_address_throttle.prune(now)
	_refuse_login(peer, LOGIN_FAILED)


static func _peer_key(peer: int) -> String:
	return str(peer)


## The peer's remote IP address ("" if unknown: then it isn't limited by address).
func _address_of(peer: int) -> String:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var packet_peer := enet.get_peer(peer) if enet else null
	return packet_peer.get_remote_address() if packet_peer else ""


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Server: disconnects verified peers that haven't chosen a character in time,
## telling them why first.
func _check_login_deadlines() -> void:
	var now := Time.get_ticks_msec()
	for peer: int in _login_deadlines.keys():
		if now < _login_deadlines[peer]:
			continue
		_login_deadlines.erase(peer)
		if not Net.is_peer_connected(peer):
			continue
		_login_timeouts += 1
		print("[server] peer %d didn't log in within the time limit: disconnected" % peer)
		_receive_disconnect_reason.rpc_id(peer, LOGIN_TIMED_OUT)
		# After the reason has been sent.
		var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		var packet_peer := enet.get_peer(peer) if enet else null
		if packet_peer:
			packet_peer.peer_disconnect_later()
		elif multiplayer.multiplayer_peer:
			multiplayer.multiplayer_peer.disconnect_peer(peer)


func _refuse_login(peer: int, error: String) -> void:
	_refused += 1
	_receive_login.rpc_id(peer, error, "", [])


@rpc("any_peer", "call_remote", "reliable")
func _request_create_character(character_name: String, class_id: String, body: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var session: Session = _sessions.get(peer)
	if session == null or session.account_id == 0 or session.character_id != 0:
		return
	var rules := AccountRules.from_tuning()
	character_name = character_name.strip_edges()
	var class_def := ClassDef.for_id(class_id)
	var characters := _characters(session)
	var error := rules.character_name_error(character_name)
	if error.is_empty() and class_def == null:
		error = "There's no class %s." % class_id
	if error.is_empty():
		error = rules.character_count_error(characters.size())
	if error.is_empty():
		# A new character starts with its class's default build and nothing
		# else; World/Saves loads and saves it from then on.
		var save := CharacterSave.capture(character_name, CharacterBuild.create_default(class_def),
				null, null, null)
		save.body = body if body in BODIES else BODIES[0]
		if persistence.create_character(session.account_id, save) == 0:
			error = persistence.last_error
		else:
			_characters_created += 1
			characters = _characters(session)
			print("[server] account %s made %s (%s)" % [session.account_name, character_name, class_id])
	if not error.is_empty():
		_refused += 1
	_receive_characters.rpc_id(peer, error, characters)


## Client → server: delete one of the account's characters, for good (its
## save goes with it). Only from the character list (not while playing one).
## Answered with _receive_characters (the list without it, or why not).
@rpc("any_peer", "call_remote", "reliable")
func _request_delete_character(character_id: int) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var session: Session = _sessions.get(peer)
	if session == null or session.account_id == 0 or session.character_id != 0:
		return
	var characters := _characters(session)
	var error := "That character isn't yours."
	for entry in characters:
		if entry["id"] != character_id:
			continue
		if persistence.delete_character(character_id):
			error = ""
			_characters_deleted += 1
			characters = _characters(session)
			print("[server] account %s deleted %s" % [session.account_name, entry["name"]])
		else:
			error = persistence.last_error
		break
	if not error.is_empty():
		_refused += 1
	_receive_characters.rpc_id(peer, error, characters)


## Client → server: give one of the account's characters a new name (free;
## AccountRules.rename_error: the name rules and the rename cooldown, then
## unique ignoring case). A rename other than a change of case stores the
## server's time as the character's renamed_at, which starts the cooldown. Only
## from the character list (not while playing one). Answered with
## _receive_characters (the list with the new name, or why not).
@rpc("any_peer", "call_remote", "reliable")
func _request_rename_character(character_id: int, new_name: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var session: Session = _sessions.get(peer)
	if session == null or session.account_id == 0 or session.character_id != 0:
		return
	new_name = new_name.strip_edges()
	var rows := persistence.list_characters(session.account_id)
	var now := _unix_now()
	var error := AccountRules.from_tuning().rename_error(rows, character_id, new_name, now)
	if error.is_empty():
		var old_name := ""
		for entry in rows:
			if entry["id"] == character_id:
				old_name = entry["name"]
		var renamed_at := now if AccountRules.starts_rename_cooldown(old_name, new_name) else -1
		if persistence.rename_character(character_id, new_name, renamed_at):
			_characters_renamed += 1
			print("[server] account %s renamed %s to %s%s" % [session.account_name, old_name,
					new_name, "" if renamed_at >= 0 else " (a change of case: no cooldown)"])
		else:
			error = persistence.last_error
	if not error.is_empty():
		_refused += 1
	_receive_characters.rpc_id(peer, error, _characters(session))


@rpc("any_peer", "call_remote", "reliable")
func _request_play(character_id: int) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var session: Session = _sessions.get(peer)
	if session == null or session.account_id == 0 or session.character_id != 0:
		return
	for entry in _characters(session):
		if entry["id"] == character_id and ClassDef.for_id(entry["class_id"]) != null:
			session.character_id = character_id
			session.character_name = entry["name"]
			session.class_id = entry["class_id"]
			session.body = body_key(entry["class_id"], str(entry.get("body", "")))
			_plays += 1
			_login_deadlines.erase(peer)
			_send_names(peer, session.character_name)
			_receive_play.rpc_id(peer, "")
			return
	_refused += 1
	_receive_play.rpc_id(peer, "That character can't be played.")


## Server: the new player gets everyone's name, everyone else gets its.
func _send_names(peer: int, character_name: String) -> void:
	names.put(peer, character_name)
	var session: Session = _sessions.get(peer)
	bodies[peer] = session.body if session else ""
	for other in names.peers():
		if other != peer and Net.is_peer_connected(other):
			_receive_name.rpc_id(other, peer, character_name, bodies[peer])
	_receive_names.rpc_id(peer, names.to_dict(), bodies.duplicate())


## A character's body key: its class and body ("male" or "female"; anything
## else is "male"), e.g. "fighter_female" (CharacterModel.body). Pure.
static func body_key(class_id: String, body: String) -> String:
	return "%s_%s" % [class_id, body if body in BODIES else BODIES[0]]


## Both sides: the body key a peer plays with, "" if unknown (the default body).
func body_of(peer: int) -> String:
	return bodies.get(peer, "")


## Client → server: leave the world for the character list, staying logged in
## (see the top). Answered with _receive_left_world.
@rpc("any_peer", "call_remote", "reliable")
func _request_leave_world() -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var session: Session = _sessions.get(peer)
	if session == null or session.character_id == 0:
		return
	var error := ""
	var world := get_node_or_null("../World") as World
	var player := world.player_of(peer) if world else null
	if player:
		error = AccountRules.leave_world_error(player.state.dead, player.state.combat_ticks,
				Engine.physics_ticks_per_second,
				Tuning.get_value("accounts", "character_select", "out_of_combat"))
	if not error.is_empty():
		_refused += 1
		_receive_left_world.rpc_id(peer, error, [])
		return
	# Saved, then forgotten by the world: the same path as a disconnect.
	Net.leave_world(peer)
	print("[server] peer %d left the world for character select (%s)" % [peer, session.character_name])
	session.character_id = 0
	session.character_name = ""
	session.class_id = ""
	_world_leaves += 1
	_on_peer_verified(peer)  # the login timeout again: choose a character in time
	_receive_left_world.rpc_id(peer, "", _characters(session))


## The account's characters as the client gets them (see the top).
func _characters(session: Session) -> Array:
	var rules := AccountRules.from_tuning()
	var now := _unix_now()
	var result := []
	for entry in persistence.list_characters(session.account_id):
		result.append({"id": entry["id"], "name": entry["name"], "class_id": entry["class_id"],
				"rename_in": rules.rename_wait(int(entry["renamed_at"]), now),
				"body": entry.get("body", "")})
	return result


## The server's clock for stored times (unix seconds).
static func _unix_now() -> int:
	return int(Time.get_unix_time_from_system())


# --- Client ---

func login(account_name: String, password: String, create: bool) -> void:
	_request_login.rpc_id(1, account_name, password, create)


## body: "male" or "female" (BODIES).
func create_character(character_name: String, class_id: String, body := "male") -> void:
	_request_create_character.rpc_id(1, character_name, class_id, body)


func play(character_id: int) -> void:
	_request_play.rpc_id(1, character_id)


func delete_character(character_id: int) -> void:
	_request_delete_character.rpc_id(1, character_id)


func rename_character(character_id: int, new_name: String) -> void:
	_request_rename_character.rpc_id(1, character_id, new_name)


## Back to the character list, staying logged in (answered by left_world).
func leave_world() -> void:
	_request_leave_world.rpc_id(1)


@rpc("authority", "call_remote", "reliable")
func _receive_login(error: String, account: String, characters: Array) -> void:
	if error.is_empty():
		account_name = account
	if _bot:
		_bot_after_login(error, characters)
	else:
		login_finished.emit(error, account, characters)


@rpc("authority", "call_remote", "reliable")
func _receive_characters(error: String, characters: Array) -> void:
	if _bot:
		if not error.is_empty():
			printerr("[client] bot couldn't make its character: %s" % error)
			return
		_bot_choose(characters)
	else:
		characters_changed.emit(error, characters)


@rpc("authority", "call_remote", "reliable")
func _receive_play(error: String) -> void:
	if _bot and not error.is_empty():
		printerr("[client] bot couldn't play: %s" % error)
	var reselect_after := LaunchArgs.get_value("bot-reselect",
			str(BOT_RESELECT_MS / 1000.0) if LaunchArgs.has_flag("bot-reselect") else "")
	if _bot and error.is_empty() and _bot_reselect == 0 and not reselect_after.is_empty():
		_bot_reselect = 1
		_bot_reselect_at = Time.get_ticks_msec() + int(float(reselect_after) * 1000.0)
	play_finished.emit(error)


@rpc("authority", "call_remote", "reliable")
func _receive_left_world(error: String, characters: Array) -> void:
	if error.is_empty():
		print("[client] left the world for character select")
		# The players' names come again (all of them) on the next play.
		names.clear()
	left_world.emit(error, characters)
	if _bot and _bot_reselect == 2:
		if error.is_empty():
			_bot_reselect = 3
			_bot_choose(characters)
		else:
			print("[client] bot couldn't go to character select yet: %s" % error)
			_bot_reselect = 1 if _bot_reselect_tries < BOT_RESELECT_TRIES else 3
			_bot_reselect_at = Time.get_ticks_msec() + BOT_RESELECT_RETRY_MS


@rpc("authority", "call_remote", "reliable")
func _receive_disconnect_reason(text: String) -> void:
	print("[client] the server disconnects us: %s" % text)
	disconnect_reason.emit(text)


@rpc("authority", "call_remote", "reliable")
func _receive_names(entries: Dictionary, body_entries: Dictionary) -> void:
	for peer: Variant in body_entries:
		if peer is int and body_entries[peer] is String:
			bodies[peer] = body_entries[peer]
	for peer in names.put_all(entries):
		name_changed.emit(peer)


@rpc("authority", "call_remote", "reliable")
func _receive_name(peer: int, character_name: String, body: String) -> void:
	bodies[peer] = body
	if names.put(peer, character_name):
		name_changed.emit(peer)


@rpc("authority", "call_remote", "reliable")
func _receive_name_removed(peer: int) -> void:
	bodies.erase(peer)
	if names.forget(peer):
		name_changed.emit(peer)


# --- Client: --bot ---

## --bot-reselect: the bot stands still in the world until it has been back to
## character select (so it's out of combat when it asks).
func bot_holds_still() -> bool:
	return _bot_reselect in [1, 2]


## Logs in (or makes the account), then plays its character (made if missing).
func start_bot() -> void:
	_bot = true
	_bot_tried_create = false
	var peer := multiplayer.get_unique_id()
	var rules := AccountRules.from_tuning()
	_bot_account = LaunchArgs.get_value("account", bot_account_name(peer, rules))
	_bot_character = LaunchArgs.get_value("character", bot_character_name(peer, rules))
	login(_bot_account, BOT_PASSWORD, false)


func _bot_after_login(error: String, characters: Array) -> void:
	if error.is_empty():
		print("[client] bot logged in as %s" % _bot_account)
		_bot_choose(characters)
	elif not _bot_tried_create:
		_bot_tried_create = true
		login(_bot_account, BOT_PASSWORD, true)
	else:
		printerr("[client] bot couldn't log in: %s" % error)


func _bot_choose(characters: Array) -> void:
	for entry: Dictionary in characters:
		if str(entry["name"]).to_lower() == _bot_character.to_lower():
			print("[client] bot plays %s (%s)" % [entry["name"], entry["class_id"]])
			play(entry["id"])
			return
	var class_id := LaunchArgs.get_value("class", ClassDef.DEFAULT_CLASS)
	if ClassDef.for_id(class_id) == null:
		class_id = ClassDef.DEFAULT_CLASS
	create_character(_bot_character, class_id, LaunchArgs.get_value("body", BODIES[0]))


## A letters-only character name for a bot: "Bot" + the peer id's digits as
## letters (0 = a ... 9 = j), so it passes the character name rules. With
## `rules`, one the name filter refuses (the letters can spell a word) takes
## the next of BOT_LETTER_STARTS instead.
static func bot_character_name(peer: int, rules: AccountRules = null) -> String:
	for start: String in BOT_LETTER_STARTS:
		var candidate := "Bot" + _digits_as_letters(peer, start)
		if rules == null or not rules.blocked_name(candidate):
			return candidate
	return "Bot" + _digits_as_letters(peer, BOT_LETTER_STARTS[0])


## A bot's account name: "bot_" + its peer id, or, when the name filter
## refuses that (the filter reads digits as letters: 8 = b, 0 = o, so a random
## id can spell a word), "bot_" + the id as letters, as for its character.
static func bot_account_name(peer: int, rules: AccountRules = null) -> String:
	var plain := "bot_%d" % peer
	if rules == null or not rules.blocked_name(plain):
		return plain
	for start: String in BOT_LETTER_STARTS:
		var candidate := "bot_" + _digits_as_letters(peer, start)
		if not rules.blocked_name(candidate):
			return candidate
	return plain


## The first letter of each run of ten letters a bot's peer id's digits are
## spelled with (0 = that letter, 9 = nine after it), in the order tried.
const BOT_LETTER_STARTS: Array[String] = ["a", "k", "q"]


static func _digits_as_letters(peer: int, start: String) -> String:
	var result := ""
	for digit in str(absi(peer)):
		result += char(start.unicode_at(0) + digit.to_int())
	return result
