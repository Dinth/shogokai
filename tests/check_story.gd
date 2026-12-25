extends SceneTree
## Tries the story parts of the game one by one: boxes that react to touch,
## locks, choices, exits, scripts, footsteps and models that change shape.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_story.gd -- <game folder> <part 0-5>

var files := GameFiles.new()
var sounds := GameFiles.new()
var failed := 0
var reached_end := false ## a script error stops a part without a word; this shows it
var builder: LevelBuilder
var stage: Stage
var player: Player
var world: WorldFile

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _expect(what: String, good: bool, more := "") -> void:
	print("  ok   " if good else "  FAIL ", what, " ", more)
	failed += int(not good)

func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame

func _load(level: String) -> void:
	if builder:
		player.free()
		stage.free()
		builder.free()
	Events.story.clear()
	world = WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % level))
	builder = LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, level)
	stage = Stage.new()
	root.add_child(stage)
	stage.setup(files, builder, world, sounds)
	await physics_frame
	stage.populate(world)
	player = Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)

func _put(at: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()

func _box(o: Dictionary) -> TriggerBox:
	var all := {"class": "Trigger", "Name": "test", "Dims": Vector3.ONE * 50.0, "PlayerTriggerable": true, "TriggerDelay": 0.5, "ActivationCount": 1.0}
	all.merge(o, true)
	var box := TriggerBox.new()
	box.setup(all, stage)
	stage.add_child(box)
	box.global_position = player.global_position
	return box

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	sounds.mount_archive(args[0].path_join("SOUND.REZ"))
	var part := int(args[1])
	match part:
		0: await _touch()
		1: await _walkers()
		2: _exits()
		3: await _shapes()
		4: await _scene()
		5: await _openings()
	_expect("every check was reached", reached_end)
	print("part %d: %s" % [part, "all good" if failed == 0 else "%d failed" % failed])
	quit(1 if failed else 0)

func _touch() -> void:
	await _load("24_CMC_SEC1")
	for person: Node in get_nodes_in_group("people"):
		person.free()
	stage.story.skip()
	await _wait(0.5)
	var box := _box({})
	await _wait(0.5)
	_expect("standing still does not count as a touch", box.fired == 0)
	Input.action_press("move_forward")
	await _wait(0.2)
	Input.action_release("move_forward")
	_expect("walking does", box.fired == 1, str(box.fired))
	box.free()
	await _wait(0.5)
	var locked := _box({"Locked": true, "UnlockKey": "Badge", "AccessDeniedMsg": 1025.0, "AccessGrantedMsg": 1024.0})
	locked.activate(player)
	_expect("a lock says no", locked.fired == 0 and not stage.story.said.is_empty(), stage.story.said[-1] if not stage.story.said.is_empty() else "")
	player.keys["badge"] = true
	locked.activate(player)
	_expect("and yes to the right key", locked.fired == 1, stage.story.said[-1])
	locked.free()
	var once := _box({"TriggerDelay": 0.0})
	for i in 3:
		once.again()
		once.activate(player)
	_expect("a box without a delay works once", once.fired == 1)
	once.free()
	var heard := _box({"Name": "answer", "PlayerTriggerable": false})
	stage.events.add("answer", heard)
	var ask := _box({"class": "DialogTrigger", "PlayerTriggerable": false, "String1ID": 1024.0, "Target1": "answer", "Message1": "Trigger", "String2ID": 1025.0})
	ask.activate(player)
	await _wait(0.2)
	_expect("a choice is offered", stage.story.asking())
	stage.story.answer(1)
	await _wait(0.2)
	_expect("and its message sent", heard.fired == 1 and not stage.story.asking())
	var before: int = stage.steps.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	Input.action_press("move_forward")
	await _wait(1.5)
	Input.action_release("move_forward")
	var after: int = stage.steps.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	_expect("footsteps are heard", after - before >= 3, "%d steps in 1.5 s on %s" % [after - before, stage.steps])

## Everybody who gets a route must reach its end.
	reached_end = true

func _walkers() -> void:
	for level: String in ["02_QUARTERS", "24_CMC_SEC1", "16_SLUMS", "03_MCA_DOCK"]:
		await _load(level)
		player.set_physics_process(false)
		player.remove_from_group("hurtable")
		player.remove_from_group("player")
		var sent := {}
		for o in world.objects:
			for i in range(1, 11):
				var message := String(o.get("MessageName%d" % i, ""))
				var who := stage.events.find(o.get("TargetName%d" % i, ""))
				if who is Fighter and who.arm == Arms.NONE and not sent.has(who) and message.to_lower().contains("followpath"):
					sent[who] = who.called
					who.receive("Script;" + message.get_slice(";", 1) + ";" + message.split(";", true, 2)[2] if message.count(";") > 1 else message, null)
		var over := 0
		for i in 80:
			await _wait(1.0)
			if sent.keys().all(func(w: Variant) -> bool: return not is_instance_valid(w) or w.orders == null or w.orders.arrived()):
				break
		for who: Variant in sent:
			over += int(not is_instance_valid(who) or who.orders == null or who.orders.arrived())
		for who: Variant in sent:
			if is_instance_valid(who) and who.orders and not who.orders.arrived():
				print("  note ", sent[who], " still walking: ", who.orders.about(), " at ", who.global_position.snappedf(0.1))
		_expect("%s: walkers arrive" % level, over == sent.size(), "%d of %d" % [over, sent.size()])
	reached_end = true

func _exits() -> void:
	var exits := 0
	for path in files.list("DAT"):
		var here := WorldFile.new()
		here.parse(files.read(path))
		for o in here.objects:
			if o["class"] != "ExitTrigger":
				continue
			exits += 1
			var to: String = o.get("DestinationWorld", "")
			if not files.has("WORLDS/%s.DAT" % to):
				if path.get_file().begins_with("OF_"): # spare maps outside the story
					print("  note %s leads to '%s', which does not exist" % [path.get_file(), to])
				else:
					_expect("%s leads somewhere" % path.get_file(), false, "'%s'" % to)
				continue
			var there := WorldFile.new()
			there.parse(files.read("WORLDS/%s.DAT" % to))
			var start: String = o.get("StartPointName", "")
			if start != "" and not there.objects.any(func(s: Dictionary) -> bool: return s["class"] == "GameStartPoint" and s.get("Name", "").nocasecmp_to(start) == 0):
				print("  note %s -> %s has no start called '%s'; the first is used" % [path.get_file(), to, start])
	_expect("exits checked", exits > 20, str(exits))
	reached_end = true

func _shapes() -> void:
	await _load("24_CMC_SEC1")
	for path in files.list("ABC"):
		for wanted in ["SQUEAKYTOY_PV", "/CAT.", "COTHINEAL", "KATO_MAP", "JUGGERNAUTEXPLOSION", "ENERGYGRENADEEXPLOSIONCORE"]:
			if not path.to_upper().contains(wanted):
				continue
			var view := stage.make(path, PackedStringArray())
			if view == null or view.kit.soft.is_empty():
				continue
			root.add_child(view)
			var most := 0.0
			for motion: String in view.player.get_animation_list():
				view.play(motion, true, 0.0)
				await process_frame
				await process_frame
				var from := view._places.duplicate()
				for i in 20:
					await process_frame
					for k in range(0, from.size(), 7):
						most = maxf(most, from[k].distance_to(view._places[k]))
			_expect(path.get_file() + " changes shape", most > 0.001, "by %.2f" % most)
			view.free()
	reached_end = true

func _scene() -> void:
	await _load("02_QUARTERS")
	await _wait(1.0)
	_expect("the first scene runs", stage.story.watching() and not player.arsenal.visible and not player.hud.visible)
	var at := player.global_position
	var full := player.health
	Input.action_press("move_forward")
	player.hurt(50.0, player.global_position, null)
	await _wait(0.5)
	Input.action_release("move_forward")
	_expect("the player waits unharmed", player.global_position.distance_to(at) < 0.3 and player.health == full)
	stage.story.skip()
	await _wait(0.2)
	_expect("skipping gives control back", not stage.story.watching() and player.arsenal.visible and player.hud.visible and root.get_camera_3d() == player.camera)
	await _load("24_CMC_SEC1")
	stage.events.send(builder.start.get("TriggerTarget", ""), builder.start.get("TriggerMessage", ""), player)
	await _wait(1.0)
	var began := stage.story.watching()
	await _wait(14.0)
	_expect("a scene ends by itself", began and not stage.story.watching())
	var calm := stage.make_thing("CMC_Trooper State 0;WeaponId 13", player.global_position - player.global_basis.z * 4.0) as Fighter
	calm.face(player.global_position)
	await _wait(3.0)
	_expect("a calm guard leaves the player alone", calm.shots == 0)
	calm.hurt(5.0, calm.global_position, player)
	await _wait(4.0)
	_expect("until hurt", calm.shots > 0, "%d shots" % calm.shots)

## Openings that once differed from films of the original.
	reached_end = true

func _enter(level: String) -> void:
	await _load(level)
	stage.events.send(builder.start.get("TriggerTarget", ""), builder.start.get("TriggerMessage", ""), player)

func _openings() -> void:
	await _enter("10_COMM2") # its start trigger picks one of two messages by chance and sends the rest too
	var camera: CutCamera = stage.events.find("camera1")
	var from := camera.global_position
	await _wait(3.0)
	_expect("the first camera of 10_COMM2 moves", camera.global_position.distance_to(from) > 2.0, "%.1f m" % camera.global_position.distance_to(from))
	var picked := {}
	for i in 40:
		var chance := _box({"PlayerTriggerable": false, "TriggerDelay": 0.5, "WeightedTrigger": true, "Message1Weight": 0.5,
			"TargetName1": "story", "MessageName1": "pick one", "TargetName2": "story", "MessageName2": "pick two", "TargetName3": "story", "MessageName3": "rest sent"})
		Events.story.clear()
		chance.activate(player)
		await _wait(0.05)
		picked[Events.story.get("pick", "")] = Events.story.get("rest", "")
		chance.free()
	_expect("chance picks either of two and sends the others", picked == {"ONE": "SENT", "TWO": "SENT"}, str(picked))
	await _enter("26_TRAM") # two sets of places share their names
	await _wait(1.0)
	camera = stage.events.find("camera1")
	_expect("the first camera of 26_TRAM is inside the tram", absf(camera.global_position.x / LevelBuilder.UNIT - 3104.0) < 40.0, "x %d" % (camera.global_position.x / LevelBuilder.UNIT))
	for level: String in ["01_AMBUSH", "09_COMM1"]:
		await _enter(level)
		var dark := 0
		for i in 9 * 60: # both change cameras within this time
			await physics_frame
			dark += int(i > 5 and not stage.story.watching())
		_expect("no flash of the player's view between the cameras of " + level, dark == 0, "%d frames" % dark)
	# the last boss waits under the lava and comes up with a lift, unhurt
	await _enter("37_GABRIEL")
	await _wait(14.0)
	var boss: Fighter = stage.events.find("Gabriel")
	_expect("Gabriel is alive", boss != null and boss.health == 20000.0, str(boss.health) if boss else "gone")
	_expect("and stands on the arena floor", boss != null and absf(boss.global_position.y - boss.half.y) < 0.1, "feet at %.2f m" % (boss.global_position.y - boss.half.y) if boss else "")
	# a mech sets off a moment after its order, then runs as fast as in the original
	await _enter("01_AMBUSH")
	var runner: Fighter = stage.events.find("judy")
	var began := runner.global_position
	await _wait(1.2)
	_expect("a mech does not start at once", runner.global_position.distance_to(began) < 0.2)
	await _wait(1.0)
	began = runner.global_position
	await _wait(1.0)
	_expect("then runs 288 units a second", absf(runner.global_position.distance_to(began) / LevelBuilder.UNIT - 288.0) < 12.0, "%d" % (runner.global_position.distance_to(began) / LevelBuilder.UNIT))
	# tanks and trucks neither sidestep in a fight nor slide sideways on their way
	var vehicles := stage.get_children().filter(func(c: Node) -> bool: return c is Fighter and c.drives)
	_expect("the level has vehicles", vehicles.size() == 5, str(vehicles.size()))
	var worst := 0.0
	var driven := 0.0
	var last := {}
	for one: Fighter in vehicles:
		last[one] = one.global_position
	for i in 60 * 25:
		await physics_frame
		for one: Variant in vehicles: # some are shot to pieces on the way
			if not is_instance_valid(one) or one.mood == Fighter.Mood.DEAD:
				continue
			var moved: Vector3 = one.global_position - last[one]
			last[one] = one.global_position
			moved.y = 0.0
			if moved.length() > 0.3: # put somewhere by the level
				continue
			driven += moved.length()
			worst += absf(moved.dot(one.global_basis.x))
	_expect("they drive about", driven > 5.0, "%.1f m" % driven)
	_expect("and never go sideways", worst < driven * 0.05, "%.2f m of it sideways" % worst)
	# the original's tanks stand still and fire at whoever is in front of them
	var tank: Fighter = stage.events.find("cspar2")
	player.global_position = Vector3(-900, 110, 4288) * LevelBuilder.UNIT
	await _wait(1.0)
	began = tank.global_position
	var fired := tank.shots
	for i in 60 * 8:
		player.health = 1000.0
		await physics_frame
	_expect("a tank fires at the player", tank.shots > fired, "%d shots" % (tank.shots - fired))
	_expect("without strafing", tank.global_position.distance_to(began) < 0.2, "%.2f m" % tank.global_position.distance_to(began))
	# people on foot react faster and run slower than mechs
	await _enter("13_NEW_MCA")
	runner = stage.events.find("hank")
	await _wait(6.8)
	_expect("a mark shows who is talking", is_instance_valid(runner._talking) and runner._talking.position.y > runner.half.y)
	await _wait(0.4)
	_expect("until the line is over", not is_instance_valid(runner._talking))
	began = runner.global_position
	await _wait(0.4)
	_expect("a man waits before he runs", runner.global_position.distance_to(began) < 0.2)
	await _wait(0.8)
	began = runner.global_position
	await _wait(1.0)
	_expect("then runs 187 units a second", absf(runner.global_position.distance_to(began) / LevelBuilder.UNIT - 187.0) < 10.0, "%d" % (runner.global_position.distance_to(began) / LevelBuilder.UNIT))
	# two friends come out of a low tunnel up a ramp, talking
	await _enter("14_MARITROPA1")
	await _wait(23.0)
	for one in ["maurice", "toshi"]:
		runner = stage.events.find(one)
		_expect("%s leaves the tunnel" % one, runner.global_position.x > -1300.0 * LevelBuilder.UNIT, "x %d" % (runner.global_position.x / LevelBuilder.UNIT))
	# hidden explosives and guns: eight blasts as the first level ends, a rocket at the bar
	await _enter("01_AMBUSH")
	var charges := stage.get_children().filter(func(c: Node) -> bool: return c is Charge).size()
	_expect("the first level hides 16 explosives", charges == 16, str(charges))
	stage.events.send("bailing", "Trigger")
	await _wait(9.0)
	charges -= stage.get_children().filter(func(c: Node) -> bool: return c is Charge).size()
	_expect("eight go off on the way out", charges == 8, str(charges))
	await _enter("END")
	var barmaid: Fighter = stage.events.find("carla")
	await _wait(21.0)
	_expect("Sanjuro's rocket ends the talk at the bar", not is_instance_valid(barmaid) or barmaid.health <= 0.0)
	# who the player is
	for one: Array in [[1.0, "predator", "mech1"], [2.0, "enforcer", "mech"], [3.0, "ordog", "mech"], [4.0, "akuma", "mech4"], [0.0, "", "foot"], [7.0, "", "foot7"]]:
		Events.story = {"predator": "TRUE"}
		_expect("start mode %d" % one[0], Player.mech_for_mode(one[0]) == one[1] and Player.body_for_mode(one[0]) == one[2], Player.mech_for_mode(one[0]))
	_expect("later levels keep the mech that was chosen", Player.mech_for_mode(6.0) == "predator" and Player.body_for_mode(6.0) == "mech1")
	Events.story.clear()
	_expect("without a choice it is the Enforcer", Player.mech_for_mode(6.0) == "enforcer")
	_expect("and no mech waits in the bay", not Events.holds("Ordog TRUE") and Events.holds("Ordog FALSE"))
	reached_end = true
