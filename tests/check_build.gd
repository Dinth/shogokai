extends SceneTree
## Builds every level without drawing. Split the work with <part>/<parts>.
## Usage: godot --headless --path shogokai -s tests/check_build.gd -- <game folder> <part> <parts>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var worlds := files.list("DAT")
	var failed := 0
	for i in range(args[1].to_int(), worlds.size(), args[2].to_int()):
		var world := WorldFile.new()
		if world.parse(files.read(worlds[i])) != OK:
			failed += 1
			print("FAILED ", worlds[i], " ", world.error)
			continue
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, worlds[i])
		builder.materials.advance(1.5)
		print(worlds[i].get_file(), " ", builder.stats, " unreadable ", builder.materials.missing.size())
		builder.free()
	quit(1 if failed else 0)
