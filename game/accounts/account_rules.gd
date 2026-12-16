class_name AccountRules
extends RefCounted
## Name and password rules for accounts and characters (data/accounts.cfg).
## Each check returns "" when the value is fine, else why not (shown to the
## player). The server checks everything; clients check first only to explain
## sooner. Pure: tests build one by hand (tests/test_accounts.gd).

var account_name_min := 3
var account_name_max := 20
var account_name_chars := ""
var max_characters := 8
var character_name_min := 3
var character_name_max := 16
var character_name_chars := ""
var password_min := 6
var password_max := 64
## PBKDF2 iterations for new hashes (PasswordHash.make).
var hash_iterations := 310000
## Seconds after a rename before the character may be renamed again
## ([rename] cooldown_days; 0 = no cooldown).
var rename_cooldown := 7 * 86400
## Name filter (data/name_filter.cfg, see blocked_name): words refused anywhere
## in a name, words refused as the whole name, and ordinary words cut out first.
var blocked_contains := PackedStringArray()
var blocked_whole := PackedStringArray()
var allowed_words := PackedStringArray()

## Look-alike characters read as letters before the filter checks a name.
const LOOK_ALIKES := {"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b",
		"9": "g", "@": "a", "$": "s", "!": "i"}
const BLOCKED_NAME := "That name isn't allowed."


## The rules in data/accounts.cfg. Not cached: it's read once per request.
static func from_tuning() -> AccountRules:
	var r := AccountRules.new()
	r.account_name_min = Tuning.get_value("accounts", "account", "name_min")
	r.account_name_max = Tuning.get_value("accounts", "account", "name_max")
	r.account_name_chars = Tuning.get_value("accounts", "account", "name_chars")
	r.max_characters = Tuning.get_value("accounts", "account", "max_characters")
	r.character_name_min = Tuning.get_value("accounts", "character", "name_min")
	r.character_name_max = Tuning.get_value("accounts", "character", "name_max")
	r.character_name_chars = Tuning.get_value("accounts", "character", "name_chars")
	r.password_min = Tuning.get_value("accounts", "password", "min_length")
	r.password_max = Tuning.get_value("accounts", "password", "max_length")
	r.hash_iterations = Tuning.get_value("accounts", "password", "iterations")
	r.rename_cooldown = maxi(0, roundi(float(Tuning.get_value("accounts", "rename",
			"cooldown_days")) * 86400.0))
	r.blocked_contains = PackedStringArray(Tuning.get_optional("name_filter", "filter", "contains", []))
	r.blocked_whole = PackedStringArray(Tuning.get_optional("name_filter", "filter", "whole", []))
	r.allowed_words = PackedStringArray(Tuning.get_optional("name_filter", "filter", "allowed", []))
	return r


func account_name_error(account_name: String) -> String:
	var error := _name_error("Account name", account_name, account_name_min, account_name_max,
			account_name_chars)
	return BLOCKED_NAME if error.is_empty() and blocked_name(account_name) else error


func character_name_error(character_name: String) -> String:
	var error := _name_error("Character name", character_name, character_name_min,
			character_name_max, character_name_chars)
	if error.is_empty() and not _is_letter(character_name[0]):
		return "Character name must start with a letter."
	if error.is_empty() and blocked_name(character_name):
		return BLOCKED_NAME
	return error


func password_error(password: String) -> String:
	if password.length() < password_min:
		return "Password needs at least %d characters." % password_min
	if password.length() > password_max:
		return "Password can have at most %d characters." % password_max
	return ""


## "" if an account with `count` characters may make another.
func character_count_error(count: int) -> String:
	if count >= max_characters:
		return "An account can have at most %d characters." % max_characters
	return ""


## "" if character `character_id` may be renamed to `new_name` (already
## stripped) at `now` (unix seconds, the server's clock): it must be one of
## `characters` (the account's, [{id, name, renamed_at, ...}]; renamed_at = the
## last rename that started the cooldown, missing or 0 = never), the name must
## differ (a change of case is a change), no rename cooldown may be running and
## it must pass the character name rules. Whether another character has the
## name is the database's check.
func rename_error(characters: Array, character_id: int, new_name: String, now := 0) -> String:
	var old_name := ""
	var renamed_at := 0
	for entry: Dictionary in characters:
		if int(entry["id"]) == character_id:
			old_name = str(entry["name"])
			renamed_at = int(entry.get("renamed_at", 0))
			break
	if old_name.is_empty():
		return "That character isn't yours."
	if new_name == old_name:
		return "That's already its name."
	var wait := rename_wait(renamed_at, now)
	if wait > 0:
		return "%s can be renamed again in %s." % [old_name, wait_text(wait)]
	return character_name_error(new_name)


## Seconds from `now` until a character last renamed at `renamed_at` (unix
## seconds, 0 = never) may be renamed again (0 = now).
func rename_wait(renamed_at: int, now: int) -> int:
	if renamed_at <= 0 or rename_cooldown <= 0:
		return 0
	return maxi(0, renamed_at + rename_cooldown - now)


## Whether renaming `old_name` to `new_name` starts the cooldown: a change of
## case only doesn't (a typo fix, not a new identity). Neither does the name a
## character is made with.
static func starts_rename_cooldown(old_name: String, new_name: String) -> bool:
	return old_name.to_lower() != new_name.to_lower()


## A wait in words, rounded up: "3 days", "5 h", "12 min", "40 s".
static func wait_text(seconds: int) -> String:
	if seconds >= 2 * 86400:
		return "%d days" % ceili(seconds / 86400.0)
	if seconds >= 3600:
		return "%d h" % ceili(seconds / 3600.0)
	if seconds >= 60:
		return "%d min" % ceili(seconds / 60.0)
	return "%d s" % maxi(1, seconds)


const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep",
		"Oct", "Nov", "Dec"]


## When a rename is allowed again, for the character list's greyed Rename
## button: the time ("2:05 PM") if that's later today, else the date ("Dec 23").
## Both arguments are local unix seconds (unix time + the time zone's offset),
## so the client shows its own time whatever the server's zone.
static func available_text(ready_local: int, now_local: int) -> String:
	var ready := Time.get_datetime_dict_from_unix_time(ready_local)
	if floori(ready_local / 86400.0) == floori(now_local / 86400.0):
		var hour: int = ready["hour"]
		return "%d:%02d %s" % [(hour + 11) % 12 + 1, ready["minute"], "AM" if hour < 12 else "PM"]
	return "%s %d" % [MONTHS[int(ready["month"]) - 1], ready["day"]]


## "" if a player may leave the world for the character list now: never while
## defeated (a Rebirth included), and with `out_of_combat` ([character_select]
## in data/accounts.cfg) not while in combat (`combat_ticks` > 0), so it can't
## be used to escape a fight.
static func leave_world_error(dead: bool, combat_ticks: int, ticks_per_second: int,
		out_of_combat: bool) -> String:
	if dead:
		return "You can't go to character select while defeated."
	if out_of_combat and combat_ticks > 0:
		return "You can't go to character select in combat (%d s)." % ceili(
				combat_ticks / float(maxi(1, ticks_per_second)))
	return ""


## True if the name holds a blocked word (data/name_filter.cfg): lower-cased,
## look-alikes read as letters, everything else dropped, allowed words cut out;
## then any `contains` word in it (or in it with repeated letters squeezed, for
## words of 4+ letters once squeezed: "fuuuck"), or the whole of it a `whole` word.
func blocked_name(value: String) -> bool:
	var letters := _without_allowed(letters_of(value))
	var squeezed := _without_allowed(squeeze(letters))
	for word in blocked_contains:
		if letters.contains(word):
			return true
		var short := squeeze(word)
		if short.length() >= 4 and squeezed.contains(short):
			return true
	return letters in blocked_whole or squeezed in blocked_whole


## Lower case, look-alikes as letters, nothing but a-z left.
static func letters_of(value: String) -> String:
	var result := ""
	for c in value.to_lower():
		var letter: String = LOOK_ALIKES.get(c, c)
		if letter >= "a" and letter <= "z":
			result += letter
	return result


## Runs of one letter as one ("fuuuck" -> "fuck").
static func squeeze(value: String) -> String:
	var result := ""
	for c in value:
		if not result.ends_with(c):
			result += c
	return result


func _without_allowed(value: String) -> String:
	for word in allowed_words:
		value = value.replace(word, "")
	return value


func _name_error(what: String, value: String, min_length: int, max_length: int,
		allowed: String) -> String:
	if value.length() < min_length:
		return "%s needs at least %d characters." % [what, min_length]
	if value.length() > max_length:
		return "%s can have at most %d characters." % [what, max_length]
	for c in value:
		if not allowed.contains(c):
			return "%s can't contain \"%s\"." % [what, c]
	return ""


static func _is_letter(c: String) -> bool:
	return c.to_lower() != c.to_upper()
