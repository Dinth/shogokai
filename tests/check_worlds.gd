extends SceneTree
## Usage: godot --headless --path shogokai -s tests/check_worlds.gd -- <game folder> [world to describe]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var worlds := files.list("DAT")
	var models := 0
	var polygons := 0
	var off_plane := 0
	var failed := 0
	var flag_textures := {}
	var missing := {}
	var effects := {}
	for path in worlds:
		var world := WorldFile.new()
		if world.parse(files.read(path)) != OK:
			failed += 1
			print("FAILED ", path, ": ", world.error)
			continue
		for m in world.models:
			models += 1
			for t in m.textures:
				if files.read(t).is_empty():
					missing[t] = true
			for s in m.surfaces:
				if s.effect != "":
					effects[s.effect] = effects.get(s.effect, 0) + 1
				for bit in 16:
					if s.flags >> bit & 1:
						var tally: Dictionary = flag_textures.get_or_add(bit, {})
						var file := m.textures[s.texture].get_file()
						tally[file] = tally.get(file, 0) + 1
			for i in m.polygon_points.size():
				polygons += 1
				var plane := m.planes[m.surfaces[m.polygon_surface[i]].plane]
				for index in m.polygon_points[i]:
					if absf(plane.distance_to(m.points[index])) > 1.0:
						off_plane += 1
						break
		if args.size() > 1 and path.get_basename().ends_with(args[1]):
			_describe(path, world)
	print("worlds parsed ", worlds.size() - failed, "/", worlds.size(), ", models ", models)
	print("polygons ", polygons, ", off their plane ", off_plane)
	print("effects ", effects, "  missing textures ", missing.size())
	for bit: int in flag_textures:
		var tally: Dictionary = flag_textures[bit]
		var names := tally.keys()
		names.sort_custom(func(a: String, b: String) -> bool: return tally[a] > tally[b])
		print("flag 0x%x: " % (1 << bit), names.slice(0, 5).map(func(k: String) -> String: return "%s=%d" % [k, tally[k]]))
	quit(1 if failed else 0)

func _describe(path: String, world: WorldFile) -> void:
	print("== ", path, " | ", world.info)
	var classes := {}
	for o in world.objects:
		if not classes.has(o["class"]):
			classes[o["class"]] = [0, o]
		classes[o["class"]][0] += 1
	for c: String in classes:
		var verbose := c.contains("Door") or c.contains("Sky") or c in ["WorldProperties", "GameStartPoint", "OutsideDef", "GlobalDirLight", "Lift"]
		print("  ", c, " x", classes[c][0], " ", classes[c][1] if verbose else "")
	print("  models: ", world.models.slice(0, 60).map(func(m: WorldFile.Model) -> String: return m.name))
