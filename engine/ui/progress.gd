class_name Progress
extends RefCounted
## Remembers how the player reached each level, so any of them can be started again.

static var place := "user://progress.cfg" ## tests use their own file

## Keeps the state at the start of a level and marks it as the newest.
static func keep(journey: Dictionary, title: String) -> void:
	var file := ConfigFile.new()
	file.load(place)
	var id: String = journey.level
	file.set_value("game", "newest", id)
	file.set_value(id, "journey", journey)
	file.set_value(id, "title", title)
	file.set_value(id, "when", int(Time.get_unix_time_from_system()))
	if file.save(place) != OK:
		push_warning("Progress could not be saved")

## Levels reached so far, as [level, title, time], newest first.
static func reached() -> Array[Array]:
	var file := ConfigFile.new()
	var found: Array[Array] = []
	if file.load(place) == OK:
		for id in file.get_sections():
			if file.get_value(id, "journey", 0) is Dictionary:
				found.append([id, str(file.get_value(id, "title", id)), int(file.get_value(id, "when", 0))])
	var newest: String = str(file.get_value("game", "newest", ""))
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] if a[2] != b[2] else a[0] == newest)
	return found

static func journey(level: String) -> Dictionary:
	var file := ConfigFile.new()
	if file.load(place) != OK:
		return {}
	var found: Variant = file.get_value(level, "journey", {})
	return found if found is Dictionary else {}
