extends Node3D
## Options after "--": --game=<folder> --level=<name> [--mod=<folder>] [--sky=generated] [--fog=level] [--body=foot|foot7|mech|mech1|mech4] [--shots=<folder>] [--empty] [--arms=all] [--start=<start point>] [--music=0..100] [--fly]
## Without --level the main menu opens.

## Where the player goes next and with what, kept while levels change.
static var journey := {}
## Set when the player goes back to the main menu.
static var home := false
var _materials: MaterialLibrary ## of the level being played
## The game's own files and its sounds, opened once and kept while levels change
## and start over: "of" says which folder they are, "files" and "sounds" hold
## them. What is made from them and is the same in every level, a model's shape
## or a decoded sound, is kept for as long as these are (see ModelLibrary,
## SoundBox). With a mod nothing is kept: whoever works on one changes its files
## and starts the level again to see them.
static var _shelf := {}

const BACKDROP := ["05_LZ_MINOTAUR", "camera3"] ## level and scene camera behind the main menu

## A built program lies in the game's folder; the project's folder lies inside it.
static func _game_folder() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir()
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()

func _ready() -> void:
	Player.register_actions()
	Settings.open()
	var options := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() > 1 else ""
	var folder: String = options.get("game", _game_folder())
	Player.may_fly = options.has("fly")
	var level: String = journey.get("level", options.get("level", "06_ENTRANCE"))
	if _shelf.get("of", "") != folder or options.has("mod"):
		_shelf = {"of": folder}
	var files: GameFiles = _shelf.get("files")
	if files == null:
		files = GameFiles.new()
		if files.mount_archive(folder.path_join("SHOGO.REZ")) != OK:
			return _stop("The game files were not found. Put this program in the folder where Shogo: Mobile Armor Division is installed, next to the file SHOGO.REZ.\n\nLooked in: " + folder)
		if options.has("mod") and files.mount_folder(options["mod"]) != OK:
			return _stop("Could not open mod folder: " + options["mod"])
		_shelf.files = files
	if home or not (journey.has("level") or options.has("level") or options.has("shots")):
		await _open_menu(files)
		return
	if options.has("music"): # for this run: what the player chose stays in the file
		Settings.lend("music", clampf(options.music.to_float(), 0.0, 100.0))
	var began := Time.get_ticks_msec()
	var world := WorldFile.new()
	if world.parse(files.read("WORLDS/%s.DAT" % level)) != OK:
		return _stop("Could not load %s: %s" % [level, world.error])
	var title := _title_of(world, level)
	if journey.has("story"): # as it was on arrival, also when the level starts again
		Events.story = journey.story.duplicate()
	if journey.get("kept", false):
		# The briefing stays in what is kept: a level started again from the menu
		# shows it. That it was shown already matters only until this level is left.
		var kept := journey.duplicate()
		kept.erase("briefed")
		Progress.keep(kept, title)
	var curtain := await _curtain(title)
	if Enlarger.on(): # the first visit to a level waits here for its large pictures
		await Enlarger.fill(files, Enlarger.wanted(world, files), get_tree(), _tell.bind(curtain))
	var builder := LevelBuilder.new()
	builder.use_original_sky = options.get("sky", "") != "generated"
	builder.level_fog = options.get("fog", "") == "level"
	builder.start_name = journey.get("start", options.get("start", ""))
	add_child(builder)
	builder.build(world, files, level)
	_materials = builder.materials
	Settings.show_picture(builder.air)
	print("%s \"%s\" ready in %d ms %s, unreadable textures: %s" % [level, title,
		Time.get_ticks_msec() - began, builder.stats, builder.materials.missing])
	var player := Player.new()
	var kind: String = builder.spawn_body if journey.has("level") else options.get("body", builder.spawn_body)
	player.setup(builder.spawn, kind if Player.BODIES.has(kind) else builder.spawn_body)
	add_child(player)
	if builder.sky_view:
		builder.sky_view.follow = player.camera
	if not options.has("empty"):
		var sound_files: GameFiles = _shelf.get("sounds")
		if sound_files == null:
			sound_files = GameFiles.new()
			if sound_files.mount_archive(folder.path_join("SOUND.REZ")) != OK:
				push_warning("No sounds found in: " + folder)
			if options.has("mod"):
				sound_files.mount_folder(options["mod"])
			_shelf.sounds = sound_files
		var stage := Stage.new()
		add_child(stage)
		stage.setup(files, builder, world, sound_files)
		var score := MusicPlayer.folder_of(folder, world.objects)
		if score != "" and options.get("music", "") != "0":
			stage.music = MusicPlayer.new()
			stage.music.bus = "Music"
			add_child(stage.music)
			stage.music.setup(score)
		await get_tree().physics_frame # walls answer rays from the first step on
		stage.populate(world)
		player.arm(stage, kind.begins_with("mech"))
		await _enlarge_cast(files, curtain, player)
		player.unpack(journey.get("bag", {}), journey.get("left", {}))
		stage.leaving.connect(_travel.bind(player, files))
		stage.events.send(builder.start.get("TriggerTarget", ""), builder.start.get("TriggerMessage", ""), player)
		if journey.get("briefing", "") != "" and not journey.get("briefed", false):
			stage.story.transmit("", journey.briefing)
			journey.briefed = true # not again when the level starts over after a death
		if options.get("arms", "") == "all":
			player.arsenal.give_all()
		print("filled: ", stage.counts)
	print("spawn ", builder.spawn.origin, " body ", kind)
	if not options.has("shots"):
		_allow_pause(title, files)
	if curtain:
		curtain.queue_free()
	if journey.get("kept", false):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if options.has("shots"):
		await _take_shots(options["shots"], world, player, builder)

## Whoever and whatever the level holds shows its skin only once it is there.
## Those without a large picture get one now, with the level held still.
func _enlarge_cast(files: GameFiles, curtain: CanvasLayer, player: Player) -> void:
	if not _materials.enlarging or _materials.plain.is_empty():
		return
	var skins := PackedStringArray(_materials.plain.keys())
	Enlarger.note(skins)
	get_tree().paused = true
	if await Enlarger.fill(files, skins, get_tree(), _tell.bind(curtain)) > 0:
		_materials.refresh()
		player.arsenal.redress() # the weapon in view draws with a copy
	get_tree().paused = false

## What was first drawn in the middle of play is enlarged when the next level
## loads. A program still enlarging when the game is closed is stopped: it would
## go on by itself and leave its work folder behind.
func _exit_tree() -> void:
	Enlarger.halt()
	if _materials and _materials.enlarging and not _materials.plain.is_empty():
		Enlarger.note(PackedStringArray(_materials.plain.keys()))

## The menu saves the player's choices when a page is left. Closing the window
## leaves none, so they are saved here.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Settings.save()

## Says on the loading screen how far the enlarging is.
func _tell(done: int, all: int, curtain: CanvasLayer) -> void:
	var words: Label = curtain.find_child("Progress", true, false) if curtain else null
	if words:
		words.text = "Enlarging textures  %d / %d" % [done, all]
		if all > 60:
			words.text += "\nOnly the first visit to a level takes this long."

func _title_of(world: WorldFile, level: String) -> String:
	var title := world.setting("WorldName").trim_prefix("\"").trim_suffix("\"")
	return title if title != "" else level

# Menus

func _open_menu(files: GameFiles) -> void:
	home = false
	journey = {}
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Settings.show_window()
	var menu := Menu.new()
	menu.files = files
	add_child(menu)
	menu.chosen.connect(func(to: Dictionary) -> void:
		Settings.save()
		journey = to.duplicate(true)
		get_tree().reload_current_scene.call_deferred())
	for i in 3: # the menu is on the screen before the view behind it is loaded
		await get_tree().process_frame
	var world := WorldFile.new()
	if world.parse(files.read("WORLDS/%s.DAT" % BACKDROP[0])) != OK:
		return
	var builder := LevelBuilder.new()
	builder.small_pictures = true # a view behind the menu is not worth reading hundreds of large pictures for
	add_child(builder)
	builder.build(world, files, BACKDROP[0])
	Settings.show_picture(builder.air)
	var camera := Camera3D.new()
	camera.fov = Player.VIEW
	camera.far = 1000.0
	add_child(camera)
	for o in world.objects:
		if o.get("Name", "").to_lower() == BACKDROP[1]:
			camera.transform = Transform3D(LevelBuilder.to_basis(o["Rotation"]), LevelBuilder.to_godot(o["Pos"]))
	camera.make_current()
	if builder.sky_view:
		builder.sky_view.follow = camera

func _allow_pause(title: String, files: GameFiles) -> void:
	Settings.show_window()
	var menu := Menu.new(true)
	menu.where = title
	menu.files = files
	add_child(menu)
	menu.left.connect(func() -> void:
		home = true
		get_tree().reload_current_scene.call_deferred())

## Shows the level's name while it loads.
func _curtain(title: String) -> CanvasLayer:
	if DisplayServer.get_name() == "headless" or not journey.has("level"):
		return null
	var layer := CanvasLayer.new()
	layer.layer = 9
	var dark := ColorRect.new()
	dark.color = Color(0.01, 0.02, 0.05)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dark)
	var words := Label.new()
	words.text = title + "\n"
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.add_theme_font_size_override("font_size", 40)
	words.add_theme_color_override("font_color", Hud.INK)
	dark.add_child(words)
	var progress := Label.new()
	progress.name = "Progress"
	progress.set_anchors_preset(Control.PRESET_FULL_RECT)
	progress.offset_top = 150.0
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	progress.add_theme_font_size_override("font_size", 20)
	progress.add_theme_color_override("font_color", Hud.EDGE)
	dark.add_child(progress)
	add_child(layer)
	for i in 2:
		await get_tree().process_frame
	return layer

func _travel(level: String, start: String, briefing: String, player: Player, files: GameFiles) -> void:
	if level == "" or not files.has("WORLDS/%s.DAT" % level):
		player.stage.story.note("To be continued")
		return
	var bag := player.pack()
	var left: Dictionary = journey.get("left", {}).duplicate()
	left["mech" if bag.mech else "foot"] = bag
	journey = {"level": level, "start": start, "briefing": briefing, "bag": bag, "left": left,
		"story": Events.story.duplicate(), "kept": journey.get("kept", false)}
	get_tree().reload_current_scene.call_deferred()

func _take_shots(folder: String, world: WorldFile, player: Player, builder: LevelBuilder) -> void:
	# Godot skips drawing while its window is hidden, so capture off-screen and
	# draw explicitly instead of waiting for the window.
	var target := SubViewport.new()
	target.size = Vector2i(1600, 900)
	target.world_3d = get_world_3d()
	target.use_debanding = true
	target.use_taa = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(target)
	if Settings.values.sharp:
		target.add_child(Settings.sharpening())
	get_tree().create_timer(40.0).timeout.connect(_stop.bind("Capture took too long"))
	for i in 60:
		await get_tree().physics_frame
	print("after 1 s: position ", player.global_position, " on floor ", player.is_on_floor())
	var start := player.global_position
	Input.action_press("move_forward")
	for i in 90:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	print("walked ", start.distance_to(player.global_position), " m, on floor ", player.is_on_floor())
	var views: Array[Transform3D] = [player.camera.global_transform]
	var stops := world.objects.filter(func(o: Dictionary) -> bool: return o["class"] == "AIKey")
	for i in range(0, stops.size(), maxi(1, stops.size() / 3 + 1)):
		var o: Dictionary = stops[i]
		views.append(Transform3D(LevelBuilder.to_basis(o["Rotation"]), LevelBuilder.to_godot(o["Pos"]) + Vector3.UP * player.half_height * 0.5))
	# One view tilted up at the sky, then the largest animated surfaces.
	views.append(player.camera.global_transform.rotated_local(Vector3.RIGHT, 0.45))
	var first_moving := views.size()
	builder.moving_spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for spot: Array in builder.moving_spots:
		if views.size() - first_moving >= 4:
			break
		var away: Vector3 = spot[2]
		var from: Vector3 = spot[1] + away * clampf(spot[0] * 0.8, 0.8, 8.0)
		if views.slice(first_moving).any(func(v: Transform3D) -> bool: return v.origin.distance_to(from) < 6.0):
			continue
		views.append(Transform3D(Basis.looking_at(-away, Vector3.FORWARD if absf(away.y) > 0.9 else Vector3.UP), from))
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 1000.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	target.add_child(camera)
	camera.make_current()
	if builder.sky_view:
		builder.sky_view.follow = camera
	# Draw each frame once: without this the hidden main window is drawn as well.
	RenderingServer.render_loop_enabled = false
	get_viewport().disable_3d = true
	for i in views.size():
		camera.global_transform = views[i]
		var began := Time.get_ticks_usec()
		var frames := 0
		while frames < 60 or (frames < 240 and Time.get_ticks_usec() - began < 1500000):
			await get_tree().process_frame
			RenderingServer.force_draw(false, 1.0 / 60.0)
			frames += 1
		var ms := (Time.get_ticks_usec() - began) / 1000.0 / frames
		print("view ", i, ": ", frames, " frames")
		var path := folder.path_join("view_%d.png" % i)
		var image := target.get_texture().get_image()
		print(path, " ", error_string(image.save_png(path)), " %.1f ms/frame" % ms)
		if i >= first_moving - 1: # the camera is still, so any change is animation
			for f in 25:
				await get_tree().create_timer(0.02).timeout
				RenderingServer.force_draw(false, 1.0 / 60.0)
			var later := target.get_texture().get_image()
			print("  half a second later: ", image.compute_image_metrics(later, true))
	get_tree().quit()

func _stop(message: String) -> void:
	push_error(message)
	if DisplayServer.get_name() == "headless":
		get_tree().quit(1)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	RenderingServer.set_default_clear_color(Color(0.01, 0.02, 0.05))
	var menu := Menu.new()
	menu.trouble = message
	add_child(menu)
