class_name StaticCaches
## Frees what scripts keep in static variables (meshes, materials, scenes,
## parsed data) when the game closes. Godot keeps static variables alive until
## after its leak check, so without this every cache shows up as "leaked at
## exit" (RID, ObjectDB and "resources still in use" errors), which hides real
## leaks. Only scripts that are already loaded are touched. Object values become
## null, dictionaries and arrays are emptied, numbers and strings stay.
##
## Reads each script's source for its "static var" names, so in an exported
## build without source it does nothing (the errors are then only noise).

const ROOTS: Array[String] = ["res://game", "res://core", "res://assets"]


static func clear_all() -> int:
	var cleared := 0
	for root in ROOTS:
		cleared += _clear_folder(root)
	return cleared


static func _clear_folder(path: String) -> int:
	var cleared := 0
	var dir := DirAccess.open(path)
	if dir == null:
		return 0
	for sub in dir.get_directories():
		cleared += _clear_folder(path.path_join(sub))
	for file in dir.get_files():
		if file.get_extension() != "gd":
			continue
		var script_path := path.path_join(file)
		if not ResourceLoader.has_cached(script_path):
			continue
		var script := load(script_path) as GDScript
		if script != null:
			cleared += clear_script(script)
	return cleared


## Clears one script's static variables; returns how many held something.
static func clear_script(script: GDScript) -> int:
	var cleared := 0
	for name in static_names(script.source_code):
		var value: Variant = script.get(name)
		if value is Object:
			script.set(name, null)
			cleared += 1
		elif value is Dictionary:
			if not (value as Dictionary).is_empty():
				(value as Dictionary).clear()
				cleared += 1
		elif value is Array:
			if not (value as Array).is_empty():
				(value as Array).clear()
				cleared += 1
	return cleared


static func static_names(source: String) -> PackedStringArray:
	var names := PackedStringArray()
	for line in source.split("\n"):
		if not line.begins_with("static var "):
			continue
		var rest := line.substr(11).strip_edges()
		var end := 0
		while end < rest.length() and (rest[end] == "_" or rest[end].is_valid_identifier() \
				or rest[end].is_valid_int()):
			end += 1
		if end > 0:
			names.append(rest.substr(0, end))
	return names
