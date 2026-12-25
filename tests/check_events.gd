extends SceneTree
## Fires every trigger in the user's levels and counts what answers: doors,
## scenes, arrivals, messages. Lists names that nothing answers to.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_events.gd -- <game folder> <part> <parts>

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
		Events.story.clear()
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, paths[n])
		var stage := Stage.new()
		root.add_child(stage)
		stage.setup(files, builder, world, sounds)
		await physics_frame
		stage.populate(world)
		var player := Player.new()
		player.setup(builder.spawn, builder.spawn_body)
		root.add_child(player)
		player.arm(stage, stage.mechs)
		player.set_physics_process(false)
		player.remove_from_group("hurtable")
		stage.events.send(builder.start.get("TriggerTarget", ""), builder.start.get("TriggerMessage", ""), player)
		var aimed := {}
		for o in world.objects:
			for i in range(1, 11):
				if String(o.get("MessageName%d" % i, "")).to_lower().begins_with("trigger"):
					aimed[String(o.get("TargetName%d" % i, "")).to_lower()] = true
		var doors := builder.parts.filter(func(p: Array) -> bool: return p[0] is SlidingDoor and aimed.has(String(p[1].get("Name", "")).to_lower())).map(func(p: Array) -> Node3D: return p[0])
		var moved := {}
		var boxes := stage.find_children("*", "Node3D", false, false).filter(func(t: Node) -> bool: return t is TriggerBox)
		var spawners := stage.find_children("*", "Node3D", false, false).filter(func(t: Node) -> bool: return t is Spawner)
		var ran := {}
		var movers := stage.find_children("*", "Node", false, false).filter(func(t: Node) -> bool: return t is KeyMover)
		for i in 1830:
			await physics_frame
			if i % 4 == 0 and i / 4 < boxes.size() and boxes[i / 4].kind == "Trigger":
				boxes[i / 4].locked = false
				for touch in 5: # some need several touches
					if is_instance_valid(boxes[i / 4]) and boxes[i / 4].fired == 0:
						boxes[i / 4].again()
						boxes[i / 4].activate(player)
			for door: Variant in doors:
				if not is_instance_valid(door) or door.asked > 0:
					moved[door] = true
			for mover: KeyMover in movers:
				if mover.running():
					ran[mover] = true
			if i % 60 == 0 and stage.story.asking():
				stage.story.answer(1)
		# Some wait for a death, an earlier choice or most of a minute. They get
		# the very message that the level would send them.
		var idle := {"uncalled": [], "aimed at nothing": [], "failed": []}
		for left: Node in movers.filter(func(m: KeyMover) -> bool: return not ran.has(m)) + spawners.filter(func(s: Spawner) -> bool: return s.made == 0):
			var called: String = left._o["Name"]
			var messages := _messages_to(called, world)
			if messages.is_empty():
				idle["uncalled"].append(called)
			elif left is KeyMover and stage.events.find(left._o.get("ObjectName", "")) == null:
				var there := world.objects.any(func(o: Dictionary) -> bool: return String(o.get("Name", "")).nocasecmp_to(left._o["ObjectName"]) == 0)
				if there and await _runs_afresh(files, paths[n], world, sounds, called, messages, player): # its ship had left by now
					ran[left] = true
				else:
					idle["aimed at nothing"].append(called)
			else:
				for message: String in messages:
					left.receive(message, player)
					if left is KeyMover and left.running():
						ran[left] = true
				if left is KeyMover and not ran.has(left) or left is Spawner and left.made == 0:
					idle["failed"].append("%s %s" % [called, messages])
		var arrived := spawners.filter(func(s: Spawner) -> bool: return s.made > 0).size()
		var still := doors.filter(func(d: Variant) -> bool: return not moved.has(d)).map(func(d: Node) -> String: return d.name)
		print("LEVEL %s boxes %d sent %d | doors %d of %d | scenes %d | movers %d of %d | arrivals %d of %d | messages %d | objectives %d | steps %s" % [paths[n].get_file().get_basename(), boxes.size(), stage.events.sent,
			moved.size(), doors.size(), stage.story.scenes, ran.size(), movers.size(), arrived, spawners.size(), stage.story.said.size(), stage.story.objectives.size(), stage.steps])
		if idle.values().any(func(list: Array) -> bool: return not list.is_empty()):
			print("  IDLE ", idle)
		if not still.is_empty():
			print("  STILL ", still)
		if not stage.events.unheard.is_empty():
			var missing := {}
			for o in world.objects: # names that exist but never got a part in the game
				var called := String(o.get("Name", "")).to_lower()
				if stage.events.unheard.has(called) and not stage.events.knows(called):
					missing[o["class"]] = missing.get(o["class"], []) + [called]
			print("  UNHEARD ", stage.events.unheard.size(), " of which not built: ", missing)
		if not stage.counts.skipped.is_empty():
			print("  SKIPPED ", stage.counts.skipped)
		player.free()
		stage.free()
		builder.free()
		await process_frame
	quit()

## Every message that something in the level sends to this name.
func _messages_to(called: String, world: WorldFile) -> Array[String]:
	var found: Array[String] = []
	for o in world.objects:
		for key: String in o:
			if not (o[key] is String and key.contains("Target") and o[key].nocasecmp_to(called) == 0):
				continue
			var message: String = o.get(key.replace("TargetName", "MessageName").replace("TriggerTarget", "TriggerMessage").replace("MessageTarget", "MessageName"), "")
			if message.strip_edges() != "" and not found.has(message):
				found.append(message)
	return found

## Tries one mover in a newly filled level.
func _runs_afresh(files: GameFiles, path: String, world: WorldFile, sounds: GameFiles, called: String, messages: Array[String], player: Player) -> bool:
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, path)
	var stage := Stage.new()
	root.add_child(stage)
	stage.setup(files, builder, world, sounds)
	stage.populate(world)
	var runs := false
	for thing in stage.find_children("*", "Node", false, false):
		if thing is KeyMover and thing._o["Name"] == called:
			thing.receive(messages[0], player)
			runs = runs or thing.running()
	stage.free()
	builder.free()
	await process_frame
	return runs
