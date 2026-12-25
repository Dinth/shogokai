extends SceneTree
## Lava, acid, live rails and pits: each one must be open to walk into, know its
## inside from its outside, and take the health per second its level file says.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_hazards.gd -- <game folder> <part> <parts>

class Victim extends Player:
	var lost := 0.0
	func hurt(amount: float, _at: Vector3, _by: Node3D) -> void:
		lost += amount

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var paths := files.list("DAT")
	var total := 0
	var good := 0
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, paths[n])
		await physics_frame
		for place: Array in builder.hazards:
			total += 1
			var hazard := Hazard.new()
			hazard.setup(place[0], place[1])
			var starts_right: bool = hazard.on != place[0].get("Hidden", false) # hidden ones wait for a message, as in the original
			hazard.on = true
			root.add_child(hazard)
			var box := AABB(place[1][0], Vector3.ZERO)
			for p: Vector3 in place[1]:
				box = box.expand(p)
			var inside := Vector3.INF
			for i in 4000: # thin and hollow shapes need many tries
				var spot := box.position + box.size * Vector3(randf(), randf(), randf())
				if hazard.holds(spot):
					inside = spot
					break
			var lost := -1.0
			if inside != Vector3.INF:
				var player := Victim.new()
				player.setup(Transform3D(Basis.IDENTITY, inside), "foot")
				root.add_child(player)
				player.set_physics_process(false)
				for i in 120:
					await physics_frame
				lost = player.lost / 2.0
				player.free()
			var outside := not hazard.holds(box.end + Vector3.ONE) and not hazard.holds(box.position - Vector3.ONE)
			if starts_right and outside and absf(lost - hazard.damage) <= hazard.damage * 0.15:
				good += 1
			else:
				print("HAZARD ", paths[n].get_file(), " ", place[0]["Name"], " says ", hazard.damage, " lost ", lost, " outside ", outside)
			hazard.free()
		builder.free()
	print("HAZARDS ", good, " OF ", total)
	quit()
