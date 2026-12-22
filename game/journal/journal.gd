class_name Journal
extends RefCounted
## What one character has found (JournalDefs' categories): the places they've
## been, the pages they've read, and the enemy kinds, node kinds and recipes
## they've done once. The server holds it (JournalSystem); it is saved inside
## the character's progression (CharacterSave), and the owner gets a copy.
## Pure logic, unit tested (tests/test_journal.gd).

## Category -> {id: true}.
var _found: Dictionary = {}


func _init() -> void:
	for category in JournalDefs.CATEGORIES:
		_found[category] = {}


## Marks `id` as found. True the first time only.
func add(category: String, id: String) -> bool:
	if id.is_empty() or not _found.has(category) or _found[category].has(id):
		return false
	_found[category][id] = true
	return true


func has(category: String, id: String) -> bool:
	return _found.has(category) and _found[category].has(id)


func count(category: String) -> int:
	return _found[category].size() if _found.has(category) else 0


## The places of `entries` standing at `point` that aren't found yet.
func new_places_at(entries: Array[JournalDefs.Entry], point: Vector2) -> Array[JournalDefs.Entry]:
	return entries.filter(func(e: JournalDefs.Entry) -> bool:
		return e.has(point) and not has(JournalDefs.PLACES, e.id))


## The ids of the pages of `entries` not read yet.
func unread(entries: Array[JournalDefs.Entry]) -> PackedStringArray:
	var out := PackedStringArray()
	for entry in entries:
		if not has(JournalDefs.PAGES, entry.id):
			out.append(entry.id)
	return out


## {category: sorted ids}, without empty categories.
func to_dict() -> Dictionary:
	var out := {}
	for category in JournalDefs.CATEGORIES:
		if not _found[category].is_empty():
			var ids: Array = _found[category].keys()
			ids.sort()
			out[category] = ids
	return out


## The reverse. Malformed parts are skipped; ids data/journal.cfg doesn't know
## are kept (harmless, and an entry put back later doesn't pay twice).
static func from_dict(data: Variant) -> Journal:
	var journal := Journal.new()
	if data is Dictionary:
		for category in JournalDefs.CATEGORIES:
			var ids: Variant = data.get(category)
			if ids is Array:
				for id: Variant in ids:
					if id is String:
						journal.add(category, id)
	return journal
