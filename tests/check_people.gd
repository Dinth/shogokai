extends SceneTree
## Fills the user's levels and checks that everything finds its model, stands on
## a floor and runs without errors for a moment.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_people.gd -- <game folder> <part> <parts>

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var sounds := GameFiles.new()
	sounds.mount_archive(args[0].path_join("SOUND.REZ"))
	var paths := files.list("DAT")
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, paths[n])
		var stage := Stage.new()
		root.add_child(stage)
		stage.setup(files, builder, world, sounds)
		await physics_frame
		await physics_frame
		var began := Time.get_ticks_msec()
		stage.populate(world)
		var took := Time.get_ticks_msec() - began
		var player := Player.new()
		player.setup(builder.spawn, builder.spawn_body)
		root.add_child(player)
		player.arm(stage, stage.mechs)
		var people := stage.get_children().filter(func(c: Node) -> bool: return c is Fighter)
		var bare := people.filter(func(f: Fighter) -> bool: return f.view.body.material_override.get_shader_parameter("image") == null)
		var from := {}
		for f: Fighter in people:
			from[f] = f.global_position
		for i in 60:
			await physics_frame
		var falling := []
		for f in from:
			if is_instance_valid(f) and f.mood != Fighter.Mood.DEAD and from[f].y - f.global_position.y > 2.0:
				falling.append("%s at %s" % [f.kind, from[f] / LevelBuilder.UNIT])
		print("%s: %d people, %d props, %d pickups in %d ms; no skin %s; falling %s; skipped %s; no model %s" % [paths[n].get_file().get_basename(),
			stage.counts.people, stage.counts.props, stage.counts.pickups, took,
			bare.map(func(f: Fighter) -> String: return f.side + "_" + f.kind), falling, stage.counts.skipped, stage.models.missing])
		for thing: Node in [player, stage, builder]:
			thing.queue_free()
		await process_frame
	quit()
