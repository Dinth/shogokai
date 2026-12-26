extends SceneTree
## godot --headless --fixed-fps 60 --path shogokai -s tests/check_menu.gd -- <game folder>
## Walks through every page of the menus, a new game, pause, settings, keys,
## saved progress and the way back, with its own settings and progress files.

const OWN := ["user://test_settings.cfg", "user://test_progress.cfg"]
var _marks := {}

func _init() -> void:
	Settings.place = OWN[0]
	Progress.place = OWN[1]
	Enlarger.root = ProjectSettings.globalize_path("user://test_enlarged") # nothing is installed there
	for path: String in OWN:
		ConfigFile.new().save(path)
	_go.call_deferred()

func _note(kind: String, good: bool, what: String) -> void:
	var mark: Array = _marks.get_or_add(kind, [0, 0])
	mark[0] += int(good)
	mark[1] += 1
	if not good:
		print("WRONG ", kind, ": ", what)

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _menu() -> Menu:
	for one in root.find_children("*", "Menu", true, false):
		if not one.is_queued_for_deletion():
			return one
	return null

func _press(menu: Menu, text: String) -> bool:
	for one: Button in menu.find_children("*", "Button", true, false):
		if one.text == text and not one.is_queued_for_deletion():
			one.pressed.emit()
			return true
	return false

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()

## Waits for a level to be played and returns its player.
func _player(old: Player = null) -> Player:
	for i in 1200:
		await process_frame
		for one in get_nodes_in_group("player"):
			if one is Player and one != old and not one.is_queued_for_deletion() and one.hud and _menu():
				return one
	return null

func _about(menu: Menu) -> void:
	_note("about", _press(menu, "About") and menu.page == "about", "About does not open")
	var words := ""
	for one: Label in menu.find_children("*", "Label", true, false):
		if not one.is_queued_for_deletion():
			words += one.text
	for piece: String in ["Not affiliated", "Source code: https://", "GNU AFFERO GENERAL PUBLIC LICENSE", "END OF TERMS AND CONDITIONS", "Juan Linietsky", "FreeType", "Permission is hereby granted"]:
		_note("about", words.contains(piece), "does not say: " + piece)
	_key(KEY_ESCAPE)
	_note("about", menu.page == "main", "Esc does not go back from About")
	var stuck := Menu.new()
	stuck.trouble = "No files here"
	root.add_child(stuck)
	stuck.back()
	words = ""
	for one: Label in stuck.find_children("*", "Label", true, false):
		if not one.is_queued_for_deletion():
			words += one.text
	_note("about", stuck.page == "trouble" and words.contains("No files here"), "missing files are not explained")
	stuck.free()

func _go() -> void:
	change_scene_to_file("res://main.tscn")
	await _wait(10)
	var menu := _menu()
	_note("main", menu != null and not menu.paused and menu.page == "main", "the main menu does not open")
	_note("main", not _press(menu, "Continue") and not _press(menu, "Levels reached"), "offers progress before there is any")
	_key(KEY_ESCAPE)
	_note("main", menu.page == "main" and menu.visible, "Esc closes the main menu")
	_about(menu)
	await _settings(menu)
	await _keys(menu)
	Events.story = {"left": "OVER"}
	_note("start", _press(menu, "New game"), "no new game")
	var player := await _player()
	_note("start", player != null and Events.story.is_empty(), "a new game keeps the story of the last one")
	menu = _menu()
	_note("start", menu.paused and not menu.visible, "the pause menu is open from the start")
	await _pause(player, menu)
	await _progress(player, menu)
	for kind: String in _marks:
		print("MENU %s %d of %d" % [kind, _marks[kind][0], _marks[kind][1]])
	quit()

func _settings(menu: Menu) -> void:
	_note("pages", _press(menu, "Settings") and menu.page == "settings", "settings do not open")
	await _wait(2)
	for id: String in Settings.FIRST:
		var before: Variant = Settings.values[id]
		var home := "graphics" if id in Settings.GRAPHICS else "gameplay" if id in Settings.GAMEPLAY else "settings"
		if menu.page != home: # the graphical improvements and the gameplay changes have pages of their own
			menu.go("settings")
			await _wait(1)
			if home != "settings":
				var door: String = {"graphics": "Graphical improvements", "gameplay": "Gameplay changes"}[home]
				_note("pages", _press(menu, door) and menu.page == home, door + " does not open")
				await _wait(2)
		var found := menu.find_children(id, "Control", true, false).filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
		if found.is_empty():
			_note("settings", false, id + " is not on the page")
			continue
		if id == "enlarged": # needs a program, so it asks first and changes nothing yet
			found[0].pressed.emit()
			_note("settings", menu.page == "enlarge" and not Settings.values.enlarged, "enlarged textures do not ask before they fetch")
			_note("settings", _press(menu, "Not now") and menu.page == "graphics" and not Settings.values.enlarged, "enlarged textures cannot be declined")
			await _wait(1)
			continue
		var turn := Settings.turn()
		var view := Settings.view()
		if found[0] is HSlider:
			found[0].value -= found[0].step * 2.0
		else:
			found[0].pressed.emit()
		var after: Variant = Settings.values[id]
		_note("settings", after != before, id + " does not change")
		if Settings.BUSES.has(id):
			var bus := AudioServer.get_bus_index(Settings.BUSES[id])
			_note("settings", bus >= 0 and absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(after / 100.0)) < 0.01, id + " is not heard")
		_note("settings", id != "mouse" and id != "invert" or Settings.turn() != turn, id + " has no effect")
		_note("settings", id != "view" or Settings.view() < view, "view has no effect")
	var chosen := Settings.values.duplicate()
	if menu.page in ["graphics", "gameplay"]:
		_key(KEY_ESCAPE)
		_note("pages", menu.page == "settings", "Esc does not go back from a page of switches")
	menu.back()
	Settings.open()
	_note("saved", Settings.values == chosen, "settings come back as %s" % Settings.values)
	Settings.values = Settings.FIRST.duplicate()
	_note("settings", absf(Settings.view() - Player.VIEW) < 0.01, "the usual view is not the original's")
	# each quality is a different picture
	var seen := {}
	var air := Environment.new()
	for level in Settings.QUALITY.size():
		Settings.values.quality = level
		Settings.show_picture(air)
		seen[[air.sdfgi_enabled, air.ssr_enabled, air.volumetric_fog_enabled]] = true
	_note("settings", seen.size() == Settings.QUALITY.size() and air.sdfgi_enabled, "qualities are alike")
	# and so is each way of smoothing the edges
	var ways := {}
	var view := SubViewport.new()
	root.add_child(view)
	for way in Settings.SMOOTHING.size():
		Settings.values.smoothing = way
		Settings.show_smoothing(view)
		ways[[view.use_taa, view.screen_space_aa, view.msaa_3d, view.scaling_3d_scale]] = true
	_note("settings", ways.size() == Settings.SMOOTHING.size(), "ways of smoothing are alike")
	Settings.values.smoothing = Settings.FIRST.smoothing
	Settings.show_smoothing(view)
	_note("settings", view.use_taa and view.msaa_3d == Viewport.MSAA_DISABLED and view.screen_space_aa == Viewport.SCREEN_SPACE_AA_DISABLED and view.scaling_3d_scale == 1.0, "the usual smoothing is not what it was")
	view.free()

func _keys(menu: Menu) -> void:
	menu.go("settings")
	_note("pages", _press(menu, "Keys and buttons") and menu.page == "keys", "keys do not open")
	for action: String in Settings.ACTIONS:
		await _wait(1)
		var found := menu.find_children(action, "Button", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())
		_note("keys", found.size() == 1, action + " is not on the page")
		found[0].pressed.emit()
		_key(KEY_P)
		_note("keys", _on(action, KEY_P), action + " does not take a new key")
		for other: String in Settings.ACTIONS:
			_note("keys", not InputMap.action_get_events(other).is_empty() and (other == action or not _on(other, KEY_P)), "%s after %s was changed" % [other, action])
	Settings.save()
	var was := Settings.key_name("fire")
	Settings.open()
	_note("saved", Settings.key_name("fire") == was and _on(Settings.ACTIONS.keys()[-1], KEY_P), "keys are not kept") # the last one changed has the key
	menu.go("keys")
	_press(menu, "Put all back")
	_note("keys", _on("jump", KEY_SPACE) and _on("move_forward", KEY_UP) and InputMap.action_get_events("fire")[0] is InputEventMouseButton, "keys do not go back")
	for code: Key in [KEY_1, KEY_ENTER]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		_note("keys", not Settings.rebind("jump", event), "takes a key the game needs")
	_key(KEY_ESCAPE)
	_note("pages", menu.page == "settings", "Esc does not go back from keys")
	_key(KEY_ESCAPE)
	_note("pages", menu.page == "main", "Esc does not go back from settings")

func _on(action: String, code: Key) -> bool:
	return InputMap.action_get_events(action).any(func(e: InputEvent) -> bool: return e is InputEventKey and e.physical_keycode == code)

func _state() -> Array:
	var state := []
	for one in current_scene.find_children("*", "Node3D", true, false):
		state.append(one.global_transform)
	return state

func _pause(player: Player, menu: Menu) -> void:
	await _wait(30)
	var before := _state()
	await _wait(20)
	_note("pause", _state() != before, "nothing moves in the level even before the pause")
	_key(KEY_ESCAPE)
	await _wait(2)
	_note("pause", paused and menu.visible and menu.page == "main", "Esc does not pause")
	before = _state()
	var health := player.health
	var sent := player.stage.events.sent
	await _wait(120)
	_note("pause", _state() == before and player.health == health and player.stage.events.sent == sent, "the level goes on during the pause")
	for one in current_scene.find_children("*", "", true, false):
		if one is AudioStreamPlayer or one is AudioStreamPlayer3D:
			_note("pause", not one.can_process(), "%s plays on" % one)
	_key(KEY_ESCAPE)
	await _wait(20)
	_note("pause", not paused and not menu.visible and _state() != before, "Esc does not go on")
	menu.open_pause()
	_press(menu, "Settings")
	var air := player.stage.air
	menu.find_children("quality", "Button", true, false)[0].pressed.emit()
	_note("pause", not air.sdfgi_enabled, "quality does not reach the level")
	Settings.put("quality", 2)
	menu.go("main")
	_press(menu, "Resume")
	_note("pause", not paused, "Resume does not go on")
	player.camera.fov = 20.0
	Settings.put("view", 100.0)
	await _wait(120)
	_note("pause", absf(player.camera.fov - Settings.view()) < 0.1, "width of view does not reach the player")
	Settings.put("view", 90.0)

func _progress(player: Player, menu: Menu) -> void:
	var reached := Progress.reached()
	_note("progress", reached.size() == 1 and reached[0][0] == Menu.FIRST_LEVEL, "after a new game: %s" % [reached])
	player.health = 640.0
	Events.story = {"ally": "TRUE"}
	player.stage.leaving.emit("02_QUARTERS", "start1", "")
	player = await _player(player)
	_note("progress", player != null and Progress.reached().size() == 2 and Progress.reached()[0][0] == "02_QUARTERS", "the next level is not kept")
	menu = _menu()
	# what happens now belongs to this visit and is undone by starting again
	Events.story["ally"] = "FALSE"
	menu.open_pause()
	_press(menu, "Start the level again")
	player = await _player(player)
	_note("progress", player != null and not paused and Events.story.get("ally") == "TRUE", "starting again: story %s" % Events.story)
	menu = _menu()
	menu.open_pause()
	_press(menu, "Main menu")
	_note("pages", menu.page == "leave", "leaves without asking")
	_press(menu, "Stay")
	_note("pages", menu.page == "main" and paused, "Stay does not stay")
	_press(menu, "Main menu")
	_press(menu, "Leave for the main menu")
	await _wait(20)
	menu = _menu()
	_note("pages", menu != null and not menu.paused and not paused, "does not get back to the main menu")
	_press(menu, "Levels reached")
	_note("pages", menu.page == "levels", "levels do not open")
	_note("progress", _press(menu, Progress.reached()[1][1]), "the first level is not listed")
	player = await _player()
	_note("progress", player != null and player.most == 1000.0 and player.health == 1000.0 and Events.story.is_empty(), "the first level does not start as it did")
	_menu().open_pause()
	_menu().go("leave")
	_press(_menu(), "Leave for the main menu")
	await _wait(20)
	_note("progress", _press(_menu(), "Continue"), "no Continue")
	player = await _player()
	_note("progress", player != null and load("res://main.gd").journey.level == Menu.FIRST_LEVEL, "Continue goes to another level than the newest")
	player.health = 640.0
	player.arsenal.give_all()
	player.stage.leaving.emit("05_LZ_MINOTAUR", "start1", "")
	player = await _player(player)
	_note("progress", player != null and player.health == 640.0, "health is lost on the way")
	_menu().open_pause()
	_menu().go("leave")
	_press(_menu(), "Leave for the main menu")
	await _wait(20)
	_press(_menu(), "Continue")
	player = await _player()
	_note("progress", player != null and player.health == 640.0 and player.arsenal.owned.size() > 3, "Continue loses health or weapons")
