class_name Menu
extends CanvasLayer
## The main menu, the pause menu and their pages. Drawn here, no pictures.

signal chosen(journey: Dictionary)
signal left ## back to the main menu

const FIRST_LEVEL := "01_AMBUSH"
const SOURCE := "https://github.com/Dinth/shogokai"
const INK := Hud.INK
const EDGE := Hud.EDGE

var paused := false ## a pause menu over a running level, not the main menu
var where := "" ## name of the level being played
var page := ""
var trouble := "" ## why nothing can be played; then only that is shown
var files: GameFiles ## the game's own files, for the page that looks into them; not always given
var _shade := ColorRect.new()
var _column := VBoxContainer.new()
var _scroll: ScrollContainer
var _asked := "" ## the action waiting for a new key
var _mouse := Input.MOUSE_MODE_VISIBLE

func _init(over_level := false) -> void:
	paused = over_level
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.color = Color(0.0, 0.015, 0.05, 0.62 if paused else 0.0)
	_shade.theme = _look()
	add_child(_shade)
	var side := ColorRect.new()
	side.color = Color(0.02, 0.05, 0.12, 0.8)
	side.anchor_bottom = 1.0
	side.offset_right = 620.0
	_shade.add_child(side)
	var line := ColorRect.new()
	line.color = EDGE
	line.anchor_left = 1.0
	line.anchor_right = 1.0
	line.anchor_bottom = 1.0
	line.offset_left = -3.0
	side.add_child(line)
	_column.anchor_bottom = 1.0
	_column.offset_left = 64.0
	_column.offset_right = 572.0
	_column.offset_top = 56.0
	_column.offset_bottom = -40.0
	_column.add_theme_constant_override("separation", 8)
	side.add_child(_column)
	if paused:
		visible = false
	else:
		go("main")

func _look() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 24
	for kind: String in ["normal", "hover", "focus", "pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		var lit := kind in ["hover", "focus", "pressed"]
		box.bg_color = Color(EDGE, 0.22 if lit else 0.0)
		box.border_color = EDGE
		box.border_width_left = 3 if lit else 0
		box.content_margin_left = 14.0
		box.content_margin_right = 14.0
		box.content_margin_top = 5.0
		box.content_margin_bottom = 5.0
		theme.set_stylebox(kind, "Button", box)
	for tint: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		theme.set_color(tint, "Button", INK if tint == "font_color" else Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(INK, 0.35))
	theme.set_color("font_color", "Label", INK)
	return theme

# Opening and closing

func open_pause() -> void:
	if not paused or visible:
		return
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	visible = true
	go("main")

func close_pause() -> void:
	if not paused or not visible:
		return
	Settings.save()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse

func _leave() -> void:
	Settings.save()
	get_tree().paused = false

func _notification(what: int) -> void:
	# Another window came to the front in the middle of a fight.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and paused and is_inside_tree() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		open_pause()

func _input(event: InputEvent) -> void:
	if _asked != "":
		if event is InputEventKey and event.pressed and not event.echo or event is InputEventMouseButton and event.pressed:
			get_viewport().set_input_as_handled()
			if event is InputEventKey and event.physical_keycode == KEY_ESCAPE or Settings.rebind(_asked, event):
				_asked = ""
				go("keys")
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if not visible:
			open_pause()
		elif page != "main":
			back()
		elif paused:
			close_pause()
		else:
			return
		get_viewport().set_input_as_handled()

func back() -> void:
	Settings.save()
	if page in ["fetching", "kept"]:
		Enlarger.stop()
	go({"keys": "settings", "graphics": "settings", "gameplay": "settings",
		"enlarge": "graphics", "fetching": "graphics", "unenlarge": "graphics",
		"kept": "graphics", "partly": "graphics"}.get(page, "main"))

# Pages

func go(name_of: String) -> void:
	page = name_of if trouble == "" else "trouble"
	_asked = ""
	_scroll = null
	for old in _column.get_children():
		_column.remove_child(old)
		old.queue_free()
	match page:
		"main": _pause_page() if paused else _main_page()
		"levels": _levels_page()
		"settings": _settings_page()
		"keys": _keys_page()
		"graphics": _graphics_page()
		"gameplay": _gameplay_page()
		"enlarge": _enlarge_page()
		"kept": _kept_page()
		"partly": _partly_page()
		"fetching": _fetching_page()
		"unenlarge": _unenlarge_page()
		"leave": _leave_page()
		"about": _about_page()
		"trouble": _trouble_page()
	_focus.call_deferred()

## Puts the keyboard on the first thing that can be chosen.
func _focus() -> void:
	for one: Control in _column.find_children("*", "Control", true, false):
		if one.focus_mode == Control.FOCUS_ALL and not (one is BaseButton and one.disabled):
			one.grab_focus()
			return

func _title(text: String, below := "") -> void:
	_words(text, 46, Color.WHITE)
	if below != "":
		_words(below, 18, EDGE)
	_gap(26.0)

func _words(text: String, size: int, color := INK) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	_home().add_child(label)

func _gap(tall: float) -> void:
	var empty := Control.new()
	empty.custom_minimum_size.y = tall
	_home().add_child(empty)

## Where new things go: the list when there is one, else the column.
func _home() -> Container:
	return _scroll.get_child(0) if _scroll else _column

func _button(text: String, does: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(does)
	_home().add_child(button)
	return button

func _begin_list() -> void:
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(rows)
	_column.add_child(_scroll)

func _main_page() -> void:
	_title(ProjectSettings.get_setting("application/config/name"), "Unofficial. Plays the game files you own")
	var reached := Progress.reached()
	if not reached.is_empty():
		_button("Continue", _start.bind(reached[0][0]))
		_words("     " + reached[0][1], 16, EDGE)
	_button("New game", func() -> void: chosen.emit({"level": FIRST_LEVEL, "start": "", "briefing": "", "story": {}, "kept": true}))
	if not reached.is_empty():
		_button("Levels reached", go.bind("levels"))
	_button("Settings", go.bind("settings"))
	_button("About", go.bind("about"))
	_button("Quit", func() -> void: get_tree().quit())

func _trouble_page() -> void:
	_title("CANNOT START")
	_words(trouble, 22)
	_gap(20.0)
	_button("Quit", func() -> void: get_tree().quit(1))

## Who made what. The engine's licences have to travel with the program.
func _about_page() -> void:
	_title("ABOUT")
	_button("Back", back)
	_begin_list()
	_words("A free fan project, generated with an AI in a clean-room environment. It holds no files of the original game and needs a copy you own.", 18)
	_words("Not affiliated with, endorsed by or supported by Warner Bros., Interplay, Monolith Productions, GOG or any other holder of rights or trademarks in the game. All names belong to their owners.", 18)
	_gap(12.0)
	_words("Licence", 24, Color.WHITE)
	_words("Copyright (C) 2026 Dinth", 18)
	_words("ShogoKai is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It comes without any warranty. This covers ShogoKai's own code only, not the original game.", 18)
	_words("Source code: " + SOURCE, 18)
	_gap(12.0)
	_words("Made with Godot Engine", 24, Color.WHITE)
	_words(Engine.get_license_text(), 14)
	_gap(12.0)
	_words("Parts used by Godot Engine", 24, Color.WHITE)
	for part: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([part.name])
		for piece: Dictionary in part.parts:
			for holder: String in piece.copyright:
				lines.append("© " + holder)
			lines.append("Licence: " + piece.license)
		_words("\n".join(lines), 14)
	var texts := Engine.get_license_info()
	for one: String in texts:
		_words(one, 18, Color.WHITE)
		_words(texts[one], 14)
	_gap(12.0)
	_words("ShogoKai's licence in full", 24, Color.WHITE)
	_words(FileAccess.get_file_as_string("res://LICENSE"), 14)

func _pause_page() -> void:
	_title("PAUSED", where)
	_button("Resume", close_pause)
	_button("Start the level again", func() -> void:
		_leave()
		get_tree().reload_current_scene.call_deferred())
	_button("Settings", go.bind("settings"))
	_button("Main menu", go.bind("leave"))

func _leave_page() -> void:
	_title("LEAVE?", "The game is saved at the start of each level. What you did since then in this one is lost.")
	_button("Stay", go.bind("main"))
	_button("Leave for the main menu", func() -> void:
		_leave()
		left.emit())
	_button("Quit the game", func() -> void:
		_leave()
		get_tree().quit())

func _levels_page() -> void:
	_title("LEVELS REACHED", "Each starts with the weapons and health you came with.")
	_button("Back", back)
	_begin_list()
	for one in Progress.reached():
		_button(one[1], _start.bind(one[0]))

func _start(level: String) -> void:
	var journey := Progress.journey(level)
	if not journey.is_empty():
		chosen.emit(journey)

func _settings_page() -> void:
	_title("SETTINGS")
	_button("Back", back)
	_button("Keys and buttons", go.bind("keys"))
	_button("Graphical improvements", go.bind("graphics"))
	_button("Gameplay changes", go.bind("gameplay"))
	_begin_list()
	_slider("All sound", "sound", 0, 100, 5, "%d %%")
	_slider("Effects and voices", "effects", 0, 100, 5, "%d %%")
	_slider("Music", "music", 0, 100, 5, "%d %%")
	_slider("Mouse speed", "mouse", 20, 300, 5, "%d %%")
	_switch("Mouse up looks down", "invert")
	_slider("Width of view", "view", 70, 110, 1, "%d°")
	_slider("Brightness", "bright", 70, 150, 5, "%d %%")
	_pick("Picture quality", "quality", Settings.QUALITY)
	_pick("Smoothing of edges (antialiasing)", "smoothing", Settings.SMOOTHING)
	_words("TAA is steady and soft, and can smear behind what moves fast. FXAA and SMAA are quick and smear nothing, SMAA the sharper. MSAA smooths the outlines of things alone and leaves the rest as it is. The 1.5x picture is the finest and by far the costliest.", 15, EDGE)
	_switch("Full screen", "fullscreen")
	_switch("Wait for the screen (no tearing)", "vsync")
	_switch("Original game bugfixes", "bugfixes")
	_words("Puts right what went wrong in the original: broken lifts and switches, lamps without their glow, enemies held still by steady fire or blown up by their own rockets. In a level's own parts it counts from the next start of the level.", 15, EDGE)

## What the original never showed. Each can be switched off for the plain picture.
func _graphics_page() -> void:
	_title("GRAPHICAL IMPROVEMENTS")
	_button("Back", back)
	_begin_list()
	_switch("Sharper surfaces", "sharp")
	_words("Walls, floors and weapons stay firm close to: their small pictures are enlarged with harder edges, a finer grain lies over them, and the whole view is sharpened a little.", 15, EDGE)
	_switch("Explosion aftermath", "aftermath")
	_words("A blast scorches the ground, throws rubble, leaves smoke hanging and shakes the view of anyone near. Rockets draw a trail of smoke.", 15, EDGE)
	_switch("Water splashes", "splashes")
	_words("Water throws up spray and rings where someone steps in or a shot strikes it.", 15, EDGE)
	_switch("Truer model shading", "smooth")
	_words("Light falls on crates, wreckage, trees and pickups as their shapes ask, flat sides flat and round ones round; the game's files shade many of them wrongly. People, mechs and weapons in hand are round already and hardly change. Counts from the next start of a level.", 15, EDGE)
	_switch("Light and shadow on characters", "grounded")
	_words("People, mechs and things take the light of the room they stand in smoothly, without jumping from patch to patch, and have a soft shadow under them where no lamp or sun gives one; it reaches away from the lamps near them. The shadows count from the next start of a level.", 15, EDGE)
	_switch("Models shaped by light", "formed")
	_words("People, mechs, weapons and things get a light of their own that shows their shape. It stands where the lamps of the room are and has their colour, comes from above where there is none, and is the sun under a sun. The side turned to it is bright and the other keeps the dimmer light of the place, metal glints, and a thin bright edge parts a body from what lies behind it. The light on them keeps to the colour of the room as well: in a room with red walls a body is lit red. Without it a body is shaded as the original does it, alike in every level as if from above, and may be lit white in a red room. Counts from the next start of a level.", 15, EDGE)
	_switch("Hits and breakage", "impacts")
	_words("A body that is hit lights up for an instant and keeps the mark for a moment; mechs throw more sparks, people leave blood on the wall behind them. Bullet marks show in levels without a sun, where they can hardly be seen. Crates, glass and whatever else breaks falls to pieces.", 15, EDGE)
	_switch("Rounded level geometry", "round")
	_words("Pipes, columns, arches and domes of the levels are lit as the round things they stand for, not as the flat sides they are built from. Counts from the next start of a level.", 15, EDGE)
	_switch("Softer baked shadows", "soft_light")
	_words("The light stored in the levels is read with a soft curve between its dots, so the edge of a shadow runs less in steps. A small change.", 15, EDGE)
	_switch("Shadows from gunfire and blasts", "flash_shadows")
	_words("The light of a shot or a blast throws shadows: people and crates stand out dark on the floor and the wall behind them for as long as it lasts. It shows in dark rooms. Not at the lowest picture quality.", 15, EDGE)
	_switch("Light shafts and smoke", "shafts")
	_words("Lamps light the haze in the air: a cone under a ceiling lamp, a faint glow round a bulb. Smoke is a cloud that dims what lies behind it and takes the light of lamps, shots and blasts. The lamps count from the next start of a level. Not at the lowest picture quality.", 15, EDGE)
	_switch("Dust, wrecks and heat", "dust")
	_words("Dust rises where somebody lands from a jump and under a mech's every step. A machine that is badly hit smokes and sparks, its wreck burns for a while, and the air wavers over fire and fresh blasts.", 15, EDGE)
	_switch("Lamp glow", "glow")
	_words("Lamps, lit windows, flames and the flash of a shot shine a little beyond their own edges.", 15, EDGE)
	_switch("Distance haze and mist", "haze")
	_words("Under an open sky, what lies far off fades into the colour of the sky. Mist lies over pools, and the pits one can fall into have no bottom to see. The mist not at the lowest picture quality.", 15, EDGE)
	_switch("Sun beams", "sun_beams")
	_words("Where the level has a sun or a moon, its light streams past roofs and through gaps when one looks towards it.", 15, EDGE)
	_enlarged_row()

## "Enlarged textures" needs a program of its own, so switching it on asks
## first: unless large pictures lie in the folder already, made on another
## computer or before the program was taken away. Those need nothing fetched.
func _enlarged_row() -> void:
	var button := Button.new()
	button.name = "enlarged"
	button.custom_minimum_size.x = 130.0
	button.add_theme_font_size_override("font_size", 19)
	# The switch shows what is so, not what was once chosen: with the program
	# and its pictures gone from the folder it reads "Off", and switching it on
	# asks as it did the first time.
	button.text = "On" if Enlarger.on() else "Off"
	button.pressed.connect(func() -> void:
		var now := Enlarger.on()
		if not now and not Enlarger.installed():
			if Enlarger.kept() == 0:
				go("enlarge")
				return
			if not Enlarger.complete(): # as far as is known: the page looks, and comes back here if all is there
				go("partly" if files == null or Enlarger.found.get("folder", "") == Enlarger.folder() else "kept")
				return
		Settings.put("enlarged", not now)
		button.text = "On" if Enlarger.on() else "Off")
	_row("Enlarged textures").add_child(button)
	_words("A neural network draws the pictures on walls, floors, people, mechs and weapons four times as large, with detail the small ones only hint at. It needs a separate program, fetched once if you agree; pictures that are in its folder already are used without it. Every level loads longer the first time it is visited, while its pictures are enlarged; after that they are kept. Counts from the next start of a level.", 15, EDGE)
	if Enlarger.installed():
		_words("The program is in place, with %d enlarged pictures, in %s" % [Enlarger.kept(), Enlarger.folder()], 15, EDGE)
		if Enlarger.out_of_order:
			_words("The program stopped before it was done, so it is left alone for now: pictures still missing stay small. It is tried again when the game is next started.", 15, Color.WHITE)
		_button("Remove the program and its pictures", go.bind("unenlarge")).add_theme_font_size_override("font_size", 19)
	elif Enlarger.kept() > 0:
		var rest := "Every picture the levels are built from is among them." if Enlarger.complete() else "A picture that has none stays small."
		_words("No program is in place: the %d enlarged pictures in %s are used as they are. %s" % [Enlarger.kept(), Enlarger.folder(), rest], 15, EDGE)
		_button("Download the program", go.bind("enlarge")).add_theme_font_size_override("font_size", 19)
		_button("Remove the pictures", go.bind("unenlarge")).add_theme_font_size_override("font_size", 19)
	elif Settings.values.enlarged:
		_words("It was switched on, but neither the program nor any of its pictures is in %s now." % Enlarger.folder(), 15, Color.WHITE)

## Large pictures lie in the folder and no program does. They may be all the
## levels need: this looks, and switches on at once if so.
func _kept_page() -> void:
	_title("ENLARGED TEXTURES")
	_words("Looking through the levels...", 22)
	var words: Label = _column.get_child(_column.get_child_count() - 1)
	_gap(14.0)
	_button("Stop", back)
	_look_through(words)

func _look_through(words: Label) -> void:
	if files:
		await Enlarger.survey(files, get_tree(), func(done: int, all: int) -> void:
			if is_instance_valid(words):
				words.text = "Looking through the levels  %d / %d" % [done, all])
	if page != "kept" or not is_instance_valid(words): # left while it ran
		return
	if files and Enlarger.complete():
		Settings.put("enlarged", true)
		Settings.save()
		go("graphics")
	else:
		go("partly")

## Some of the pictures are there, or nobody can tell how many: the player chooses.
func _partly_page() -> void:
	_title("ENLARGED TEXTURES", "Some of the pictures are here already.")
	if Enlarger.found.get("folder", "") == Enlarger.folder():
		_words("%d of the %d pictures the levels are built from have a large one in this folder:" % [Enlarger.found.kept, Enlarger.found.wanted], 19, Color.WHITE)
	else:
		_words("%d large pictures lie in this folder:" % Enlarger.kept(), 19, Color.WHITE)
	_words(Enlarger.folder(), 16, EDGE)
	_words("They can be used as they are, and nothing is downloaded. Every other picture then stays as small as it is in the game. The program that makes the missing ones can be fetched now or later.", 19)
	_gap(14.0)
	_button("Not now", back)
	_button("Switch on with what is here", func() -> void:
		Settings.put("enlarged", true)
		Settings.save()
		go("graphics"))
	if not Enlarger.package().is_empty():
		_button("Download the program", go.bind("enlarge"))

## Asks before anything is fetched, and says what it will cost.
func _enlarge_page() -> void:
	_title("ENLARGED TEXTURES", "This installs additional software.")
	var pack := Enlarger.package()
	if pack.is_empty():
		_words("No ready-made program exists for this kind of computer (%s)." % OS.get_name(), 20)
		_gap(14.0)
		_button("Back", back)
		return
	var into := Enlarger.destination() # found by trying, so that it is where things then go
	if into == "":
		_words(Enlarger.CANNOT_WRITE, 20)
		_words(Enlarger.folder(), 16, EDGE)
		_gap(14.0)
		_button("Back", back)
		return
	_words("Real-ESRGAN, a free program by Xintao Wang and others, is not part of ShogoKai. It will be downloaded from its makers' page, %d MB:" % roundi(pack.bytes / 1e6), 19)
	_words(Enlarger.ABOUT, 16, EDGE)
	_words("It goes into this folder, with the pictures it makes (in time about 500 MB):", 19)
	_words(into, 16, EDGE)
	_gap(8.0)
	_words("Loading screens will be longer. The first time a level loads, its pictures are enlarged: about a minute with a fast graphics card, several with a slow one. Later visits load almost as before.", 19, Color.WHITE)
	_words("It needs a graphics card with Vulkan and plenty of memory. You can switch it off or remove it here at any time.", 19)
	_gap(14.0)
	_button("Not now", back)
	_button("Download it and switch on", go.bind("fetching"))

func _fetching_page() -> void:
	_title("ENLARGED TEXTURES")
	_words("Downloading...", 22)
	var words: Label = _column.get_child(_column.get_child_count() - 1)
	_gap(14.0)
	_button("Stop", back)
	_fetch(words)

func _fetch(words: Label) -> void:
	var problem: String = await Enlarger.install(self, func(got: int, all: int) -> void:
		if is_instance_valid(words):
			words.text = "Downloading  %.0f / %.0f MB" % [got / 1e6, all / 1e6] if all > 0 else "Trying it out...")
	if page != "fetching" or not is_instance_valid(words): # left while it ran
		return
	if problem == "":
		Settings.put("enlarged", true)
		Settings.save()
		go("graphics")
		return
	words.text = problem
	words.add_theme_color_override("font_color", Color.WHITE)
	for one in _column.get_children():
		if one is Button:
			one.text = "Back"

func _unenlarge_page() -> void:
	if Enlarger.installed():
		_title("REMOVE?", "The program and the %d pictures it made are deleted. The game's own files are not touched." % Enlarger.kept())
	else:
		_title("REMOVE?", "The %d enlarged pictures are deleted. The game's own files are not touched." % Enlarger.kept())
	_button("Keep them", back)
	_button("Remove", func() -> void:
		Settings.put("enlarged", false)
		Settings.save()
		Enlarger.remove()
		go("graphics"))

## What the original never did in a fight. Each changes how the game plays.
func _gameplay_page() -> void:
	_title("GAMEPLAY CHANGES", "What the original never did in a fight, and three things it did.")
	_button("Back", back)
	_begin_list()
	_pick("Difficulty", "difficulty", Settings.DIFFICULTY)
	_words("As in the original, which asked before a new game. It decides how hard an enemy's hit lands on you and how much an enemy takes before it falls: on Easy seven tenths of Normal's harm and under half its strength, on Hard a third more harm and over one and a half times the strength, on Madness nearly twice the harm and almost two and a half times the strength. Measured in the original on its troopers.", 15, EDGE)
	_switch("Hit location", "hit_places")
	_words("A shot to the head hurts twice as much and one to an arm or a leg less, and the body gives way where it was hit. Mechs take half as much again to the head. A blast hurts as before.", 15, EDGE)
	_switch("Explosion force", "blast_force")
	_words("A blast throws the player, enemies, the dead, dropped weapons and loose rubble away from it.", 15, EDGE)
	_switch("Enemy AI", "tactics")
	_words("Enemies hold their fire while a friend stands in the way and step aside for a clear shot. Between bursts they duck, or run behind a wall or a crate within a short run, and come out as far as its edge to shoot again, crouched if they can.", 15, EDGE)
	_switch("Better weapon feel", "weapon_feel")
	_words("A shot kicks the view up a little and the weapon back, heavy weapons more, and the view settles where it was. Your own bullets leave a streak, the aim point opens while you fire, and no two shots sound quite alike. Four ticks round the aim point and a soft click tell that a shot of yours hurt somebody, red and louder when it was the last one. A body rocks back from a hit, the shot that kills shoves it along the ground, and a mech's heaviest guns throw the view back for a moment.", 15, EDGE)
	_switch("Critical hits", "critical_hits")
	_words("As in the original: now and then a hit of yours on an enemy strikes three times as hard, with a violet burst, and gives back a tenth of your health. Enemies can do it to you, less often and only twice as hard. How often and how hard are ShogoKai's own numbers.", 15, EDGE)
	_switch("Mechs tread down infantry", "trample")
	_words("As in the original: in a mech you walk over soldiers and anybody else on foot, and they do not live through it. Off, your mech climbs over them as over a stone and they live. Tanks and trucks are never trodden down.", 15, EDGE)

func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 19)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	_home().add_child(row)
	return row

func _slider(text: String, id: String, low: float, high: float, step: float, shown: String) -> void:
	var row := _row(text)
	var slider := HSlider.new()
	slider.name = id
	slider.custom_minimum_size = Vector2(170, 30)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = Settings.values[id]
	var number := Label.new()
	number.custom_minimum_size.x = 74.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_font_size_override("font_size", 19)
	number.text = shown % slider.value
	slider.value_changed.connect(func(value: float) -> void:
		number.text = shown % value
		Settings.put(id, value))
	slider.focus_entered.connect(func() -> void: number.add_theme_color_override("font_color", Color.WHITE))
	slider.focus_exited.connect(func() -> void: number.remove_theme_color_override("font_color"))
	row.add_child(slider)
	row.add_child(number)

func _switch(text: String, id: String) -> void:
	_pick(text, id, ["Off", "On"])

## A button that steps through a few words.
func _pick(text: String, id: String, words: PackedStringArray) -> void:
	var button := Button.new()
	button.name = id
	button.custom_minimum_size.x = 130.0
	button.add_theme_font_size_override("font_size", 19)
	button.text = words[int(Settings.values[id])]
	button.pressed.connect(func() -> void:
		var next := posmod(int(Settings.values[id]) + 1, words.size())
		if Settings.values[id] is bool:
			Settings.put(id, next == 1)
		else:
			Settings.put(id, next)
		button.text = words[next])
	_row(text).add_child(button)

func _keys_page() -> void:
	_title("KEYS AND BUTTONS", "Choose one, then press the new key. Esc leaves it as it is.")
	_button("Back", back)
	_begin_list()
	for action: String in Settings.ACTIONS:
		var button := Button.new()
		button.name = action
		button.text = Settings.key_name(action)
		button.custom_minimum_size.x = 220.0
		button.add_theme_font_size_override("font_size", 19)
		button.pressed.connect(func() -> void:
			_asked = action
			button.text = "Press a key")
		_row(Settings.ACTIONS[action]).add_child(button)
	_button("Put all back", func() -> void:
		Settings.reset_keys()
		go("keys"))
	_gap(8.0)
	_words("Weapons are also on 1 to 0 and the mouse wheel.", 17, EDGE)
