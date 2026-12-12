class_name NetStrings
extends RefCounted
## A string table for snapshots: ids that every entry repeats (a player's two
## weapon ids and Wing set, an enemy's kind) go as a small index instead of
## their letters (NetCodec's TABLE_STRING tags). Pure apart from current();
## unit tested (tests/test_net_codec.gd).
##
## The server and every client build the same table without sending it: it is
## the sorted, de-duplicated ids named by the data files both sides have (the
## server's tuning reaches a client before its World exists, and replaces the
## client's files). A string not in the table still goes as itself, so the
## encoding stays lossless whatever the table holds.

var strings := PackedStringArray()
var _index := {}  # string -> index in strings

static var _current: NetStrings
static var _current_version := -1


## The table for the game's tuning: every weapon id (data/weapon_<id>.cfg),
## class id (class_<id>, wings_<id>: the Wing set) and enemy kind
## (enemy_<kind>). Rebuilt when Tuning.version moves (the server's tuning).
static func current() -> NetStrings:
	if _current == null or _current_version != Tuning.version:
		_current_version = Tuning.version
		var ids := PackedStringArray()
		for prefix: String in ["weapon_", "class_", "wings_", "enemy_"]:
			for file_name in Tuning.files_with_prefix(prefix):
				ids.append(file_name.trim_prefix(prefix))
		_current = from_strings(ids)
	return _current


## A table of these strings, sorted and without repeats, so the same set in
## any order makes the same table. "" is left out (it costs the same either way).
static func from_strings(list: PackedStringArray) -> NetStrings:
	var table := NetStrings.new()
	var sorted := list.duplicate()
	sorted.sort()
	for s in sorted:
		if s != "" and not table._index.has(s):
			table._index[s] = table.strings.size()
			table.strings.append(s)
	return table


## The index of `s`, or -1 if it isn't in the table.
func index_of(s: String) -> int:
	return _index.get(s, -1)


func size() -> int:
	return strings.size()
