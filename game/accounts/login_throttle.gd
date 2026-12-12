class_name LoginThrottle
extends RefCounted
## Failed logins per key (a peer, an account name, an address): `max_failures`
## within `window` s lock the key for `lockout` s. Pure: the time (seconds,
## any clock that only goes forward) is always passed in. AccountService keeps
## one per kind of key (data/accounts.cfg [login]) and refuses an attempt while
## any of its keys is locked, before spending a password hash on it.

const TOO_MANY := "Too many attempts. Try again in %d s."

## Failures within `window` that lock the key (0 or less = never locks).
var max_failures := 5
## Seconds a failure counts toward the limit.
var window := 60.0
## Seconds a locked key stays locked.
var lockout := 60.0

## key → times of its recent failures (oldest first).
var _failures: Dictionary[String, PackedFloat64Array] = {}
## key → when its lockout ends.
var _locked_until: Dictionary[String, float] = {}


static func create(failures: int, window_s: float, lockout_s: float) -> LoginThrottle:
	var t := LoginThrottle.new()
	t.max_failures = failures
	t.window = window_s
	t.lockout = lockout_s
	return t


## An account name as a key: names are unique ignoring case.
static func account_key(account_name: String) -> String:
	return account_name.strip_edges().to_lower()


## The refusal shown for a lock with `seconds` left (rounded up, at least 1).
static func message(seconds: float) -> String:
	return TOO_MANY % maxi(1, ceili(seconds))


## Seconds until `key` may try again (0 = it may now).
func locked_for(key: String, now: float) -> float:
	if not _locked_until.has(key):
		return 0.0
	var left := _locked_until[key] - now
	if left <= 0.0:
		_locked_until.erase(key)
		return 0.0
	return left


## Counts a failed attempt; true if it locked `key`. Failures older than the
## window are forgotten; a lock starts the count again from nothing.
func record_failure(key: String, now: float) -> bool:
	if max_failures <= 0 or key.is_empty():
		return false
	var times: PackedFloat64Array = _failures.get(key, PackedFloat64Array())
	times = _recent(times, now)
	times.append(now)
	if times.size() >= max_failures:
		_failures.erase(key)
		_locked_until[key] = now + lockout
		return true
	_failures[key] = times
	return false


## Forgets `key`'s failures and any lock (a successful login, a peer leaving).
func clear(key: String) -> void:
	_failures.erase(key)
	_locked_until.erase(key)


## Failures `key` has within the window.
func failures(key: String, now: float) -> int:
	return _recent(_failures.get(key, PackedFloat64Array()), now).size()


## Drops keys with no recent failure and no lock left (keeps memory bounded).
func prune(now: float) -> void:
	for key: String in _failures.keys():
		var times := _recent(_failures[key], now)
		if times.is_empty():
			_failures.erase(key)
		else:
			_failures[key] = times
	for key: String in _locked_until.keys():
		if _locked_until[key] <= now:
			_locked_until.erase(key)


## How many keys it remembers (for tests).
func size() -> int:
	var keys := {}
	for key in _failures:
		keys[key] = true
	for key in _locked_until:
		keys[key] = true
	return keys.size()


func _recent(times: PackedFloat64Array, now: float) -> PackedFloat64Array:
	var result := PackedFloat64Array()
	for t in times:
		if now - t < window:
			result.append(t)
	return result
