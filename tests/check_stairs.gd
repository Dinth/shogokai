extends SceneTree
## Finds real staircases in the user's levels and runs a player up each one.
## The view must glide up with them: the eye never jumps up a step and back.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_stairs.gd -- <game folder> <part> <parts> [verbose]

const PER_LEVEL := 6

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

## Chains of narrow, upward-facing treads that rise in small steps.
func _find_stairs(world: WorldFile) -> Array:
	var treads: Array = []
	for m: WorldFile.Model in [world.models[0]]:
		for i in m.polygon_points.size():
			var s := m.surfaces[m.polygon_surface[i]]
			if m.planes[s.plane].normal.y < 0.99 or not s.flags & WorldFile.SURFACE_SOLID:
				continue
			var box := AABB(m.points[m.polygon_points[i][0]], Vector3.ZERO)
			for k in m.polygon_points[i]:
				box = box.expand(m.points[k])
			if minf(box.size.x, box.size.z) >= 8 and minf(box.size.x, box.size.z) <= 64 and maxf(box.size.x, box.size.z) >= 90:
				treads.append(box)
	var chains: Array = []
	for first: AABB in treads:
		var axis := Vector3.RIGHT if first.size.x < first.size.z else Vector3.BACK
		for side in [axis, -axis]:
			var chain: Array = [first]
			var growing := true
			while growing and chain.size() < 40:
				growing = false
				var last: AABB = chain[-1]
				for t: AABB in treads:
					var d := t.get_center() - last.get_center()
					var along: float = d.dot(side)
					if d.y >= 4 and d.y <= 32 and along >= 8 and along <= 64 and (d - side * along).length() - d.y < 1.0:
						chain.append(t)
						growing = true
						break
			if chain.size() >= 5:
				chains.append([chain, side])
	chains.sort_custom(func(a: Array, b: Array) -> bool: return a[0].size() > b[0].size())
	var chosen: Array = []
	for c: Array in chains:
		var top: Vector3 = c[0][-1].get_center()
		if chosen.size() < PER_LEVEL and not chosen.any(func(o: Array) -> bool: return o[0][-1].get_center().distance_to(top) < 200):
			chosen.append(c)
	return chosen

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var worlds := files.list("DAT")
	var climbed := 0
	var total := 0
	var jolts := 0
	for i in range(args[1].to_int(), worlds.size(), args[2].to_int()):
		var world := WorldFile.new()
		if world.parse(files.read(worlds[i])) != OK:
			continue
		var stairs := _find_stairs(world)
		if stairs.is_empty():
			continue
		var level := LevelBuilder.new()
		root.add_child(level)
		level.build(world, files, worlds[i])
		for part in level.parts: # doors that wait for the story would block the way
			if part[0] is SlidingDoor and not part[0].opens_itself():
				part[0].free()
		await physics_frame
		var runs: Array = []
		for c: Array in stairs:
			var bottom: AABB = c[0][0]
			var top: AABB = c[0][-1]
			var side: Vector3 = c[1]
			var player := Player.new()
			var facing := Basis.looking_at(LevelBuilder.to_godot(side), Vector3.UP)
			var half := _setup(player, facing, LevelBuilder.to_godot(bottom.get_center() - side * 24.0), world)
			player.collision_layer = 0
			root.add_child(player)
			runs.append({"player": player, "goal": LevelBuilder.to_godot(top.get_center()).y + half, "best": -INF, "steps": c[0].size(),
				"rise": (c[0][1].position.y - bottom.position.y), "at": bottom.get_center(), "frames": 0})
		for f in 10:
			await physics_frame
		Input.action_press("move_forward")
		for f in 360:
			await physics_frame
			for r: Dictionary in runs:
				if r.best < r.goal - 0.12:
					r.frames = f
				r.best = maxf(r.best, r.player.position.y)
				var eye: float = r.player.camera.global_position.y
				var moved: float = eye - r.get("eye", eye)
				if r.get("moved", 0.0) > 0.1 and moved < -0.05: # up with the body in one step, and back in the next
					r.jolts = r.get("jolts", 0) + 1
				r.eye = eye
				r.moved = moved
		Input.action_release("move_forward")
		for r: Dictionary in runs:
			var good: bool = r.best >= r.goal - 0.12
			total += 1
			climbed += int(good)
			jolts += r.get("jolts", 0)
			if r.get("jolts", 0) > 0:
				print("WRONG %s %d steps of %.0f units at %s: the view jolted %d times" % [worlds[i].get_file(), r.steps, r.rise, r.at, r.jolts])
			if not good or args.size() > 3:
				print("%s %s %d steps of %.0f units at %s, short by %.2f m, %.1f s" % ["ok  " if good else "STUCK", worlds[i].get_file(), r.steps, r.rise, r.at, maxf(0.0, r.goal - r.best), r.frames / 60.0])
			r.player.free()
		level.free()
	print("CLIMBED ", climbed, " OF ", total, ", THE VIEW JOLTED ", jolts, " TIMES")
	quit(0 if climbed == total and jolts == 0 else 1)

func _setup(player: Player, facing: Basis, floor_at: Vector3, world: WorldFile) -> float:
	var kind := "foot"
	for o in world.objects:
		if o["class"] == "GameStartPoint":
			kind = Player.body_for_mode(o.get("PlayerMode", 0.0))
			break
	player.setup(Transform3D(facing, floor_at + Vector3.UP * (Player.BODIES[kind].half * LevelBuilder.UNIT + 0.02)), kind)
	return player.half_height
