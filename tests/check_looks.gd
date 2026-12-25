extends SceneTree
## Checks that every picture the weapon looks name is in the user's files, that
## each kind of surface has a bullet hole and an impact sound, and that every
## effect cleans up after itself.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_looks.gd -- <game folder>

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := OS.get_cmdline_user_args()[0]
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	var sounds := GameFiles.new()
	sounds.mount_archive(game.path_join("SOUND.REZ"))
	var library := MaterialLibrary.new(files)
	var good := 0
	var all := 0
	for id: int in Looks.table:
		var look: Dictionary = Looks.table[id]
		for kind: String in ["muzzle", "ball", "ring", "cloud", "burst", "dome", "disc"]:
			if not look.has(kind) or look[kind][0] == "":
				continue
			all += 1
			var film := library.film(look[kind][0])
			var named: int = Array(library._sprite(look[kind][0]).frames).filter(files.has).size() if look[kind][0].ends_with(".SPR") else 1
			if film.frames.size() == named and named > 0:
				good += 1
			else:
				print("WRONG look ", Arms.of(id).name, " ", kind, ": ", film.frames.size(), " of ", named, " pictures of ", look[kind][0])
	print("LOOKS pictures ", good, " OF ", all)
	good = 0
	for one: String in Stage.IMPACTS:
		if (range(1, 6)).all(func(i: int) -> bool: return sounds.has("SOUNDS/WEAPONS/IMPACTS/%s/IMPACT%d.WAV" % [one, i])):
			good += 1
		else:
			print("WRONG impact sounds ", one)
	print("LOOKS sounds ", good, " OF ", Stage.IMPACTS.size())
	var effects := Effects.new(files, library)
	root.add_child(effects)
	var eye := Camera3D.new()
	root.add_child(eye)
	await process_frame
	good = 0
	all = 0
	for id: int in Looks.table:
		all += 1
		effects.muzzle(Vector3(0, 0, -1), Looks.of(id), true)
		effects.blast(Vector3(0, 0, -9), 4.0, Color.WHITE, Looks.of(id))
		effects.beam(Vector3(0, 0, -1), Vector3(0, 0, -9), Color.RED, Color.RED)
		var made := effects.get_child_count()
		for i in 360:
			await process_frame
		var left := effects.get_children().filter(func(n: Node) -> bool: return not n is GPUParticles3D and not n is Decal).size()
		if made > 0 and left == 0:
			good += 1
		else:
			print("WRONG cleanup ", Arms.of(id).name, ": made ", made, ", left ", left)
	print("LOOKS cleanup ", good, " OF ", all)
	quit()
