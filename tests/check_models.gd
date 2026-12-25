extends SceneTree
## Rebuilds the poses of every model in the user's files and compares them with
## the box sizes stored for each key frame. (The stored boxes leave out the root's
## own place, and a few were never updated after the model was changed.)
## Usage: godot --headless --path shogokai -s tests/check_models.gd -- <game folder> <part> <parts>

const MOTIONS := 6 ## per model, spread over its list

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var paths := files.list("ABC")
	var read := 0
	var poses := 0
	var good := 0
	var off := {}
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var m := ModelFile.new()
		if m.parse(files.read(paths[n])) != OK:
			print("unreadable: ", paths[n], " ", m.error)
			continue
		read += 1
		for i in range(0, m.animations.size(), maxi(1, m.animations.size() / MOTIONS)):
			var a := m.animations[i]
			for key in range(0, a.times.size(), maxi(1, a.times.size() / 2)):
				var places := m.pose(a, key)
				var low := Vector3.INF
				var high := -Vector3.INF
				for p in places:
					low = low.min(p)
					high = high.max(p)
				poses += 1
				var miss := (high - low - a.boxes[key].size).length()
				if miss < a.boxes[key].size.length() * 0.02 + 0.01:
					good += 1
				else:
					off["%s %s" % [paths[n].trim_prefix("MODELS/").get_basename(), a.name]] = snappedf(miss / maxf(a.boxes[key].size.length(), 0.01), 0.01)
	print("%d models, %d of %d poses match; off: %s" % [read, good, poses, off if args.size() > 3 else {}])
	quit()
