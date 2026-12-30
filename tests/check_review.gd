extends SceneTree
## What a review of the code put right, each thing tried as it shows in play,
## without a screen. Part 0 is the level and the player: a drawbridge that
## closes over its trench, water that keeps its murk, crouching and drowning in
## it, creeping into a trigger, keys during a scene, the weapon carried on.
## Part 1 is people: who is destroyed by a message, who cannot come closer, one
## cry for a load of shot, the unarmed, a script broken off, the glow of a hit,
## the paint of the player's side, light on a gun that is held,
## a rocket after the dead, a mine at one's feet, armour that rings. Part 2 is
## what is drawn: sparks that go, blasts off screen, scorches on walls and on
## what moves or breaks, sun beams past what broke, models that reach out of
## their boxes, motions that blend. Part 3 is the briefing of a kept game, what
## closing the window saves and stops, and the view behind the menu; it starts
## the whole game, so the game folder is given once more as --game=.
## Part 4 is a script and what breaks into it, in the first level, whose squad
## showed it: the number after "Script" is no time, an enemy's shot turns the
## squad on the enemy and it runs on after, whoever is shot from afar comes
## nearer. And what is made once and kept: models, sounds, music, the pictures
## of flames, blood and lamps, the sun's beams only while the sun is near the
## view, and a screen that is laid out the same at any size.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_review.gd -- <game folder> <part 0-4> [--game=<game folder>]

const UNIT := LevelBuilder.UNIT
## Settings and progress of this run alone: the parts are run side by side, and
## one that ends removes its files.
var own: Array[String] = ["user://test_settings_review_%d.cfg" % OS.get_process_id(), "user://test_progress_review_%d.cfg" % OS.get_process_id()]

var stage: Stage
var player: Player
var builder: LevelBuilder
var failed := 0

func _init() -> void:
	Player.register_actions()
	Settings.place = own[0]
	Progress.place = own[1]
	Enlarger.root = ProjectSettings.globalize_path("user://test_enlarged") # nothing is installed there
	Settings.values = Settings.FIRST.duplicate()
	seed(11)
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame

## A level with the player in it; `peopled` puts in all the level's own people and things too.
func _load(level: String, peopled := false) -> void:
	var game := OS.get_cmdline_user_args()[0]
	for old: Node in [player, stage, builder]:
		if old:
			old.queue_free()
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	var sounds := GameFiles.new()
	sounds.mount_archive(game.path_join("SOUND.REZ"))
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % level))
	builder = LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, level)
	stage = Stage.new()
	root.add_child(stage)
	stage.setup(files, builder, world, sounds)
	await _wait(0.05)
	if peopled:
		stage.populate(world)
	player = Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)
	await _wait(0.5)

func _run() -> void:
	var part := int(OS.get_cmdline_user_args()[1])
	match part:
		0: await _level_and_player()
		1: await _people()
		2: await _drawn()
		3: await _briefing()
		4:
			await _scripts()
			await _kept_things()
	for path: String in own:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("REVIEW part %d: %s" % [part, "all good" if failed == 0 else "%d FAILED" % failed])
	quit(1 if failed else 0)

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _spot(ahead: float, aside := 0.0) -> Vector3:
	return stage.floor_below(player.global_position - player.global_basis.z * ahead + player.global_basis.x * aside)

## A closed box as the triangles a region is made of.
func _box_faces(box: AABB) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var c: Array[Vector3] = []
	for i in 8:
		c.append(box.get_endpoint(i))
	for quad: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			faces.append(c[quad[k]])
	return faces

## Water round the player, so deep above the floor they stand on.
func _pool(deep: float) -> Medium:
	var feet := player.global_position + Vector3.DOWN * player.half_height
	var pool := Medium.new()
	pool.setup({"class": "ClearWater"}, _box_faces(AABB(feet + Vector3(-6.0, -0.5, -6.0), Vector3(12.0, deep + 0.5, 12.0))))
	stage.add_child(pool)
	stage.media.append(pool)
	return pool

## Where a door's own box is now, in the level.
func _box_of(door: SlidingDoor) -> AABB:
	var box := AABB()
	for i in 8:
		var p := door.global_transform * door._bounds.get_endpoint(i)
		box = AABB(p, Vector3.ZERO) if i == 0 else box.expand(p)
	return box

# Part 0

func _level_and_player() -> void:
	print("turns about the depth axis")
	var quarter := LevelBuilder.to_basis(Vector3(0.0, 0.0, PI * 0.5))
	_expect("a turn about depth takes what points right to what points up", (quarter * Vector3.RIGHT).distance_to(Vector3.UP) < 0.001)
	var round := LevelBuilder.to_basis(Vector3(0.0, PI * 0.5, 0.0))
	_expect("a turn about the upright is as it was", (round * Vector3.RIGHT).distance_to(Vector3.BACK) < 0.001, str(round * Vector3.RIGHT))
	var nod := LevelBuilder.to_basis(Vector3(PI * 0.5, 0.0, 0.0))
	_expect("and so is a nod", (nod * Vector3.UP).distance_to(Vector3.FORWARD) < 0.001, str(nod * Vector3.UP))
	await _load("05_LZ_MINOTAUR")
	var halves: Array[SlidingDoor] = []
	for name_of: String in ["draw1", "draw2"]:
		var half := builder.get_node_or_null(name_of) as SlidingDoor
		if half:
			halves.append(half)
	_expect("the level has its drawbridge", halves.size() == 2)
	if halves.size() == 2:
		var shut: Array[AABB] = [_box_of(halves[0]), _box_of(halves[1])]
		_expect("its halves stand upright on either bank", shut[0].size.y > 2.0 and shut[1].size.y > 2.0 and absf(shut[0].get_center().x - shut[1].get_center().x) > 4.5)
		for half in halves:
			half.receive("trigger", player)
		for i in 600:
			await physics_frame
			if halves[0]._amount >= 1.0 and halves[1]._amount >= 1.0:
				break
		var open: Array[AABB] = [_box_of(halves[0]), _box_of(halves[1])]
		_expect("both lie flat when they are down", open[0].size.y < 0.2 and open[1].size.y < 0.2, "%.2f and %.2f m high" % [open[0].size.y, open[1].size.y])
		var gap := maxf(open[0].position.x, open[1].position.x) - minf(open[0].end.x, open[1].end.x)
		_expect("and meet in the middle of the trench", absf(gap) < 0.05, "%.2f m between them" % gap)
		var deck := open[0].merge(open[1])
		_expect("as one deck from bank to bank, level with the banks", absf(deck.position.x - -2176.0 * UNIT) < 0.05 and absf(deck.end.x - -1920.0 * UNIT) < 0.05 and absf(deck.end.y - -384.0 * UNIT) < 0.05,
				"x %.2f to %.2f, top at %.2f" % [deck.position.x, deck.end.x, deck.end.y])

	print("the level's haze and the water's murk")
	builder.far_haze = true
	builder._ground_mist = 0.3
	Settings.values.haze = true
	await _wait(0.3)
	var hazy := stage.air.fog_density
	var mode := stage.air.fog_mode
	var pool := _pool(30.0)
	await _wait(0.5)
	_expect("with the eyes under water the air holds the water's murk", stage.air.fog_mode == Environment.FOG_MODE_EXPONENTIAL and is_equal_approx(stage.air.fog_density, 2.0 / pool.sight) and stage.air.fog_height_density == 0.0,
			"density %.3f, wanted %.3f; mist %.2f" % [stage.air.fog_density, 2.0 / pool.sight, stage.air.fog_height_density])
	pool.on = false
	await _wait(0.5)
	_expect("out of it the level's own haze and mist are back", stage.air.fog_mode == mode and absf(stage.air.fog_density - LevelBuilder.FAR_HAZE * builder._haze) < 0.0001 and is_equal_approx(stage.air.fog_height_density, 0.3),
			"density %.3f (was %.3f), mist %.2f" % [stage.air.fog_density, hazy, stage.air.fog_height_density])

	print("creeping into a trigger")
	await _load("MULTI/OF_SEC1")
	var still := CharacterBody3D.new()
	var probe := TriggerBox.new()
	for kind: String in Player.BODIES:
		still.velocity = Vector3(Player.BODIES[kind].creep * UNIT, 0.0, 0.0)
		_expect("a %s creeping counts as moving" % kind, probe._moving(still), "%.2f m a second" % still.velocity.length())
	still.velocity = Vector3(0.0, -0.05, 0.0)
	_expect("whoever stands still does not", not probe._moving(still))
	still.free()
	probe.free()
	var box := TriggerBox.new()
	box.setup({"class": "Trigger", "Dims": Vector3(60.0, 60.0, 60.0), "PlayerTriggerable": true}, stage)
	stage.add_child(box)
	box.global_position = player.global_position
	await _wait(0.5)
	_expect("a box round a player who stands still is not set off", box.fired == 0)
	for action: String in ["crouch", "walk", "move_forward"]:
		Input.action_press(action)
	await _wait(1.0)
	var crept := Vector2(player.velocity.x, player.velocity.z).length()
	for action: String in ["crouch", "walk", "move_forward"]:
		Input.action_release(action)
	_expect("it is when they creep in it", box.fired > 0 and crept < 0.55, "at %.2f m a second" % crept)
	box.free()
	await _wait(0.4)

	print("keys while a scene is watched")
	player.arsenal.give_all()
	player.arsenal.choose(14)
	await _wait(2.0)
	var held := player.arsenal.held
	_expect("a weapon is in the hands", held == 14 and player.arsenal._next == -1)
	var scene := CutCamera.new()
	scene.setup({}, stage)
	stage.add_child(scene)
	scene.global_position = player.camera.global_position + Vector3.UP
	stage.story.begin(scene)
	_expect("a scene is watched", stage.story.watching())
	_key(KEY_3, true)
	_key(KEY_3, false)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	for button: MouseButton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_DOWN]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = button
		wheel.pressed = true
		Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	await _wait(1.5)
	_expect("no key and no wheel changes the weapon meanwhile", player.arsenal.held == held and player.arsenal._next == -1, "held %d, next %d" % [player.arsenal.held, player.arsenal._next])
	var floor_y := player.global_position.y
	_key(KEY_SPACE, true) # and held down
	_expect("the jump key ends the scene", not stage.story.watching())
	var rose := 0.0
	for i in 20:
		await physics_frame
		rose = maxf(rose, player.global_position.y - floor_y)
	_expect("and that press is not a jump as well", rose < 0.02, "rose %.2f m" % rose)
	_key(KEY_SPACE, false)
	await _wait(0.1)
	_key(KEY_SPACE, true)
	for i in 20:
		await physics_frame
		rose = maxf(rose, player.global_position.y - floor_y)
	_key(KEY_SPACE, false)
	_expect("the next press is", rose > 0.2, "rose %.2f m" % rose)
	scene.queue_free()
	await _wait(1.0)

	print("the weapon carried on")
	player.arsenal.choose(15)
	await _wait(2.0)
	var bag := player.pack()
	_expect("what was held before goes into the bag too", bag.held == 15 and bag.get("last", -1) == 14, str(bag.get("last", -1)))
	await _load("MULTI/OF_SEC1")
	var first := player.arsenal.held
	player.unpack(bag)
	_expect("in the next level it is in the hands at once", player.arsenal.held == 15 and player.arsenal._state == "raise" and player.arsenal._next == -1 and first != 15,
			"held %d, %s" % [player.arsenal.held, player.arsenal._state])
	_expect("and the swap key still goes back to the one before", player.arsenal.last == 14, str(player.arsenal.last))
	await _load("MULTI/OF_SEC1")
	bag.erase("last")
	player.unpack(bag)
	_expect("a bag packed by an older version is taken as well", player.arsenal.held == 15 and player.arsenal._state == "raise")

	print("shallow water")
	await _wait(0.5)
	var shallow := _pool(1.1)
	await _wait(0.3)
	_expect("in water up to the chest the player stands", not player.swimming and player.is_on_floor())
	var flips := 0
	var was := player.swimming
	Input.action_press("crouch")
	for i in 120:
		await physics_frame
		flips += int(player.swimming != was)
		was = player.swimming
	_expect("crouching there is crouching, not swimming and standing up by turns", flips == 0 and not player.swimming and player.stance < 0.05, "%d changes, stance %.2f" % [flips, player.stance])
	_expect("with the head under water", shallow.holds(player.camera.global_position) and player.breath < Player.BREATH)

	print("drowning")
	player.breath = 0.0
	player.health = player.most
	player.hud._pain = 0.0
	player._hurt_quiet = 0.0
	var reddest := 0.0
	var cried := false
	for i in 150:
		await physics_frame
		reddest = maxf(reddest, player.hud._pain)
		cried = cried or player._hurt_quiet > 0.0
	Input.action_release("crouch")
	_expect("without breath health goes", player.health < player.most - 8.0 and player.health > player.most - 16.0, "%.1f lost in 2.5 s" % (player.most - player.health))
	_expect("the view pulses red and is not held red", reddest < 0.3, "reddest %.2f" % reddest)
	_expect("and there is the choke, not a cry of pain for every step", not cried)
	shallow.on = false
	await _wait(0.2)

# Part 1

func _place(what: Dictionary, ahead: float, aside := 0.0) -> Fighter:
	var one := Fighter.new()
	var o := {"class": "CMC_Trooper", "Filename": "models\\enemies\\onfoot\\trooper.abc", "Skin": "", "WeaponId": 15.0, "VisibleRange": 2000.0, "HearingRange": 800.0, "HitPoints": -1.0, "Marksmanship": 3.0}
	o.merge(what, true)
	if not one.setup(o, stage):
		return null
	stage.add_child(one)
	one.global_position = _spot(ahead, aside) + Vector3.UP * one.half.y
	one.global_rotation.y = player.global_rotation.y + PI
	one.settle(stage)
	return one

func _wall(at: Vector3, size: Vector3, turn: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	stage.add_child(wall)
	wall.global_position = at + Vector3.UP * size.y * 0.5
	wall.global_rotation.y = turn
	return wall

func _heat(one: Fighter) -> float:
	var heat: Variant = one.view.body.get_instance_shader_parameter("heat")
	return (heat as Vector3).length() if heat is Vector3 else -1.0

func _people() -> void:
	await _load("MULTI/OF_SEC1")
	player.most = 1e7
	player.health = 1e7

	print("paint and light")
	var was := [stage.mechs, stage.mech]
	stage.mechs = true
	for one: String in ["enforcer", "ordog", "predator", "akuma"]:
		stage.mech = one
		var figure := stage.player_figure(player)
		var paint := stage.make("MODELS/PLAYER/%s.ABC" % one.to_upper(), PackedStringArray(["SKINS/ENEMIES/%s_UCA.DTX" % one.to_upper()]))
		_expect("in a scene the player's %s wears blue and red" % one, figure.body.material_override == paint.body.material_override)
		var friend := _place({"class": "UCA_" + one.capitalize(), "Filename": "models\\player\\%s.abc" % one, "WeaponId": float(Arms.NONE)}, 7.0)
		_expect("and so does a friend's", friend.view.body.material_override == paint.body.material_override)
		var guns := figure.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is ModelView)
		figure.set_light(Color(0.3, 0.4, 0.5))
		_expect("the gun in its hand takes the light it stands in", guns.size() == 1 and guns[0].body.get_instance_shader_parameter("tint") == Color(0.3, 0.4, 0.5))
		for thing: Node in [figure, paint, friend]:
			thing.free()
	stage.mechs = was[0]
	stage.mech = was[1]
	if player.arsenal.view:
		_expect("the weapon in the player's hand takes the light there", (player.arsenal.view.body.get_instance_shader_parameter("tint") as Color).is_equal_approx(stage.light_at(player.global_position)))
	var pistol := stage.make("MODELS/PV_WEAPONS/COLT45_PV.ABC", PackedStringArray(["SKINS/WEAPONS/COLT45_PV_A.DTX"]))
	_expect("and its shiny metal mirrors the original's chrome", (pistol.body.material_override as ShaderMaterial).get_shader_parameter("chrome") is Texture2D)
	pistol.free()
	_expect("a lamp adds nothing where the baked light is full", "* lamp_share * room" in (load("res://engine/world/baked.gdshaderinc") as ShaderInclude).code)

	print("destroyed by a message")
	var told := _place({}, 5.0)
	told.calm = true
	await _wait(0.3)
	told.receive("damage 5", player)
	_expect("whoever a message hurts is hurt", told.health < told.full and told.mood != Fighter.Mood.DEAD)
	_expect("and does not turn on whoever set the message off", not told._angry.has(player) and told.mood == Fighter.Mood.IDLE)
	player.hud._hit = 0.0
	told.receive("destroy", player)
	_expect("a message destroys", told.mood == Fighter.Mood.DEAD)
	_expect("and the player is not shown a kill of their own", player.hud._hit == 0.0)
	told.queue_free()

	print("who cannot come closer")
	Settings.values.tactics = false
	var penned := _place({"VisibleRange": 280.0}, 5.2)
	penned.calm = true
	var at := penned.global_position + Vector3.DOWN * penned.half.y
	var rails: Array[StaticBody3D] = []
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		rails.append(_wall(at + side * 0.85, Vector3(0.12, 0.45, 1.9) if side.x != 0.0 else Vector3(1.9, 0.45, 0.12), 0.0))
	await _wait(0.2)
	var gap := penned.global_position.distance_to(player.global_position)
	_expect("somebody stands further off than they would open fire from, but sees the player", gap > penned._sight * 0.8 and stage.can_see(penned.eye(), player.global_position), "%.1f m, fires from %.1f" % [gap, penned._sight * 0.8])
	_expect("and has no way to come closer", penned._way_to(player.global_position, player) == Vector3.ZERO)
	penned.calm = false
	penned._notice(player)
	await _wait(4.0)
	_expect("they fire from where they stand", penned.shots > 0, "%d shots" % penned.shots)
	penned.queue_free()
	for rail in rails:
		rail.queue_free()
	Settings.values.tactics = true
	await _wait(0.2)

	print("a load of shot")
	var hit := _place({"HitPoints": 500.0}, 5.0, 1.5)
	hit.calm = true
	await _wait(0.3)
	var before := stage.sounds.played
	for i in 10:
		hit.hurt(1.0, hit.global_position, null)
	_expect("ten pellets at once draw one cry at most", stage.sounds.played - before <= 1, "%d sounds" % (stage.sounds.played - before))
	_expect("and the next is held back for a moment", hit._cried > 0.3)
	await _wait(0.6)
	_expect("after that there may be another", hit._cried <= 0.0)

	print("leftovers of a fight")
	hit._rounds = PackedFloat32Array([0.1, 0.2, 0.3])
	hit._idle()
	_expect("a fight that is over leaves no rounds for the next", hit._rounds.is_empty())
	hit.pass_through(true)
	_expect("walking through a crowd is allowed during a script", hit.collision_mask == Stage.WORLD)
	await _wait(0.1)
	_expect("and ends when the script is no longer followed", hit.collision_mask == Stage.WORLD | Stage.PEOPLE | Stage.PLAYERS)
	hit.queue_free()

	print("the unarmed")
	var meek := _place({"class": "CMC_Civilian1", "Filename": "models\\enemies\\onfoot\\civilian1.abc", "WeaponId": float(Arms.NONE)}, 5.0, -1.5)
	_expect("a civilian was made", meek != null and meek.arm == Arms.NONE and not meek.machine)
	if meek:
		meek.calm = true
		await _wait(0.2)
		meek.hurt(1.0, meek.global_position, player)
		_expect("somebody without a weapon runs when hurt", meek.mood == Fighter.Mood.PANIC and meek.hates(player))
		meek.hear(player.global_position, player)
		meek._notice(player)
		_expect("and keeps running, whatever they notice after", meek.mood == Fighter.Mood.PANIC, str(meek.mood))
		meek.queue_free()

	print("the glow of a hit")
	var shot_dead := _place({"HitPoints": 20.0}, 5.0)
	shot_dead.calm = true
	await _wait(0.3)
	shot_dead.struck(1000.0, shot_dead.global_position + Vector3.UP * 0.2, player, -player.global_basis.z)
	_expect("the shot that kills leaves a glowing mark", shot_dead.mood == Fighter.Mood.DEAD and shot_dead._marks.size() == 1 and _heat(shot_dead) > 0.9, "heat %.2f" % _heat(shot_dead))
	await _wait(2.0)
	_expect("on the dead the glow cools", _heat(shot_dead) < 0.01, "heat %.3f" % _heat(shot_dead))
	await _wait(5.0)
	var way: Variant = shot_dead.view.body.get_instance_shader_parameter("way_a")
	_expect("and the mark itself stays", shot_dead._marks.size() == 1 and way is Vector4 and (way as Vector4).w == 1.0 and is_equal_approx(shot_dead._marks[0][3], Fighter.COOLED))
	shot_dead.queue_free()

	print("a rocket after the dead")
	var prey := _place({"HitPoints": 50.0}, 9.0)
	prey.calm = true
	await _wait(0.3)
	var from := player.camera.global_position
	var rocket := Shot.new()
	rocket.launch(stage, 3, from, (prey.global_position - from).normalized().rotated(Vector3.UP, 0.15), player, 1.0)
	_expect("a seeking rocket picks whoever is ahead", rocket._target == prey)
	prey.hurt(1e6, prey.global_position, null)
	await physics_frame
	await physics_frame
	_expect("and lets go of them when they are dead", is_instance_valid(rocket) and rocket._target == null and prey.mood == Fighter.Mood.DEAD)
	if is_instance_valid(rocket):
		rocket.queue_free()
	prey.queue_free()

	print("a mine at one's feet")
	var mine := Shot.new()
	mine.launch(stage, 2, _spot(1.5) + Vector3.UP * 1.0, Vector3.DOWN, player, 1.0)
	_expect("the player's own shot is not shown at once", not mine.visible)
	await _wait(0.3)
	_expect("a mine that sticks a step away is", is_instance_valid(mine) and mine._stuck and mine.visible)
	if is_instance_valid(mine):
		mine.queue_free()

	print("armour that rings")
	var metal: Array[AudioStream] = []
	var stone: Array[AudioStream] = []
	for i in range(1, 6):
		metal.append(stage.sounds.stream("SOUNDS/WEAPONS/IMPACTS/METAL/IMPACT%d.WAV" % i))
		stone.append(stage.sounds.stream("SOUNDS/WEAPONS/IMPACTS/STONE/IMPACT%d.WAV" % i))
	var tin := _place({"class": "CMC_Enforcer", "Filename": "models\\enemies\\mca\\enforcer.abc", "WeaponId": float(Arms.NONE)}, 7.0)
	_expect("a machine was made", tin != null and tin.machine)
	if tin:
		tin.calm = true
		await _wait(0.5)
		var known := {}
		for one in stage.sounds.get_children():
			known[one] = true
		var eye := player.camera.global_position
		var struck := stage.fire(13, eye, (tin.global_position - eye).normalized(), eye, player)
		var rang := false
		var thudded := false
		for one in stage.sounds.get_children():
			if not known.has(one) and one is AudioStreamPlayer3D:
				rang = rang or one.stream in metal
				thudded = thudded or one.stream in stone
		_expect("a bullet lands on it", struck.has(tin))
		_expect("and rings as on metal, not as on stone", rang and not thudded)
		tin.queue_free()

# Part 2

func _sets() -> Array:
	return stage.effects.get_children().filter(func(n: Node) -> bool: return n is GPUParticles3D and not n.is_queued_for_deletion())

func _drawn() -> void:
	await _load("MULTI/OF_SEC1")
	player.most = 1e7
	player.health = 1e7
	await _wait(8.0) # what the effects showed once to be ready is gone by then
	var sunless: bool = stage._materials.outdoor.is_empty()
	_expect("this level has no sun, so marks on it are flat pieces", sunless)

	print("sparks that go")
	var before := _sets().size()
	var spot := _spot(4.0) + Vector3.UP
	for i in 10:
		stage.effects.sparks(spot, Vector3.UP, Color(1.0, 0.8, 0.4))
	stage.effects.blood(spot, Vector3.UP)
	_expect("every hit throws its sparks and dust", _sets().size() == before + 21, "%d more" % (_sets().size() - before))
	await _wait(2.5)
	_expect("and none of them is left when they are gone", _sets().size() == before, "%d left" % (_sets().size() - before))
	stage.effects.smoke(spot, 1.0, 1.0, false)
	await _wait(3.0)
	_expect("smoke goes as well", _sets().size() == before, "%d left" % (_sets().size() - before))

	print("a large blast seen from the side")
	var known := _sets()
	stage.effects.explosion(spot + Vector3.UP * 2.0, 5.0, Color(1.0, 0.6, 0.25))
	var widest := 0.0
	var all_fit := true
	for one: GPUParticles3D in _sets():
		if not known.has(one):
			widest = maxf(widest, one.visibility_aabb.size.x)
			var how := one.process_material as ParticleProcessMaterial
			all_fit = all_fit and one.visibility_aabb.size.x * 0.5 >= how.initial_velocity_max * one.lifetime * 0.5
	_expect("its sparks are drawn as far as they fly", widest > 40.0 and all_fit, "the widest box is %.0f m" % widest)
	await _wait(4.0)

	print("scorches")
	stage.effects._warming = true # so that one is laid wherever it is asked for
	var wall := spot + Vector3.UP * 0.5
	stage.effects._burn(wall, Vector3.RIGHT, 3.0)
	var patch: Node3D = stage.effects._scorches[-1]
	var across := patch.global_basis
	_expect("on a wall a scorch is as tall as it is wide", patch is MeshInstance3D and absf(across.x.length() - across.z.length()) < 0.001 and across.x.length() > 0.5 and absf(across.y.length() - 1.0) < 0.001,
			"%.2f by %.2f m" % [across.x.length(), across.z.length()])
	_expect("and lies in the wall", absf(across.x.normalized().dot(Vector3.RIGHT)) < 0.001 and absf(across.z.normalized().dot(Vector3.RIGHT)) < 0.001)
	var door: SlidingDoor
	for body in builder.get_children():
		if body is SlidingDoor and door == null:
			door = body
	_expect("the level has a door", door != null)
	if door:
		stage.effects._burn(door.global_position, Vector3.UP, 1.0, door)
		_expect("a scorch on a door belongs to the door", stage.effects._scorches[-1].get_parent() == door)
	var shell := builder.get_node_or_null("Shell") as StaticBody3D
	stage.effects._burn(spot + Vector3.DOWN, Vector3.UP, 1.0, shell)
	_expect("one on the level itself to the level's effects", shell != null and stage.effects._scorches[-1].get_parent() == stage.effects)
	var crate := Breakable.new()
	stage.add_child(crate)
	crate.global_position = spot
	stage.effects._burn(spot, Vector3.UP, 1.0, crate)
	var on_crate: Node3D = stage.effects._scorches[-1]
	_expect("one on what can break to that", on_crate.get_parent() == crate)
	for i in 3:
		stage.effects.mark(spot + Vector3.RIGHT * 0.1 * i, Vector3.UP, 0.2, "STONE1", crate)
	_expect("bullet marks on it too", stage.effects._marks[-1].get_parent() == crate)
	crate.free()
	_expect("they go with it", not is_instance_valid(on_crate))
	for i in Effects.MAX_SCORCHES + 3:
		stage.effects._burn(spot + Vector3.DOWN + Vector3.RIGHT * 0.05 * i, Vector3.UP, 1.0)
	_expect("later scorches take the place of those that are gone", stage.effects._scorches.size() == Effects.MAX_SCORCHES and stage.effects._scorches.all(func(m: Variant) -> bool: return is_instance_valid(m)))
	for i in Effects.MAX_MARKS + 3:
		stage.effects.mark(spot + Vector3.DOWN + Vector3.RIGHT * 0.02 * i, Vector3.UP, 0.2)
	_expect("and so do later bullet marks", stage.effects._marks.size() == Effects.MAX_MARKS and stage.effects._marks.all(func(m: Variant) -> bool: return is_instance_valid(m)))
	stage.effects._warming = false

	print("models that reach out of their boxes")
	for path: String in ["MODELS/PROPS/HOWITZER.ABC", "MODELS/GIBS/ANDRA5/ANDRA5_UBODY.ABC", "MODELS/PV_WEAPONS/KATOGRENADE_PV.ABC"]:
		var kit := stage.models.kit(path)
		if kit == null:
			_expect("%s is there" % path.get_file(), false)
			continue
		var far := 0.0
		for a in kit.file.animations:
			for key in a.times.size():
				for p in kit.file.pose(a, key):
					far = maxf(far, maxf(absf(p.x), maxf(absf(p.y), absf(p.z))))
		var box := maxf(kit.file.high.length(), kit.file.low.length())
		_expect("%s is drawn as far as its motions carry it" % path.get_file(), kit.reach >= far * UNIT and far > box, "file box %.1f, goes to %.1f, drawn to %.1f units" % [box, far, kit.reach / UNIT])
	var trooper := stage.models.kit("MODELS/ENEMIES/ONFOOT/TROOPER.ABC")
	_expect("a model that stays in its box keeps about that box", trooper != null and trooper.reach < maxf(trooper.file.high.length(), trooper.file.low.length()) * UNIT * 1.35)

	print("motions that blend")
	var pair: Array[ModelView] = []
	for i in 2:
		var view := stage.models.make("MODELS/ENEMIES/ONFOOT/TROOPER.ABC", "SKINS/ENEMIES/TROOPER_CMC.DTX")
		stage.add_child(view)
		view.global_position = spot + Vector3.RIGHT * i
		view.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		pair.append(view)
	_expect("two models with the motions needed", pair[0].has("rr") and pair[0].has("sr"))
	pair[0].play("rr", true)
	pair[0].player.advance(0.3)
	pair[0].play("sr", false, 0.15)
	pair[0].player.advance(0.03)
	pair[1].play("sr", false, 0.0)
	pair[1].player.advance(0.03)
	var apart := 0.0
	for i in pair[0].bones.get_bone_count():
		apart += pair[0].bones.get_bone_pose_position(i).distance_to(pair[1].bones.get_bone_pose_position(i))
		apart += pair[0].bones.get_bone_pose_rotation(i).angle_to(pair[1].bones.get_bone_pose_rotation(i))
	_expect("a motion played once starts out of the pose it finds", apart > 0.2, "the poses are %.2f apart" % apart)
	pair[0].player.advance(0.4)
	pair[1].player.advance(0.4)
	apart = 0.0
	for i in pair[0].bones.get_bone_count():
		apart += pair[0].bones.get_bone_pose_position(i).distance_to(pair[1].bones.get_bone_pose_position(i))
		apart += pair[0].bones.get_bone_pose_rotation(i).angle_to(pair[1].bones.get_bone_pose_rotation(i))
	_expect("and is all its own a moment later", apart < 0.01, "%.3f apart" % apart)
	pair[1].play("sr", false, 0.15)
	pair[1].player.advance(0.0)
	_expect("the same motion asked for again starts over", pair[1].player.current_animation == "sr" and pair[1].player.current_animation_position < 0.02, "at %.2f s" % pair[1].player.current_animation_position)
	for view in pair:
		view.queue_free()

	print("sun beams past what broke")
	await _load("06_ENTRANCE")
	Settings.values.sun_beams = true
	await _wait(0.5)
	var beams: SunBeams = builder.beams
	_expect("the level has sun beams, and parts that can break or move", beams != null and beams._loose.size() >= 2, str(beams._loose.size() if beams else 0))
	if beams and beams._loose.size() >= 2:
		var many := beams._loose.size()
		var gone: Array = beams._loose[0]
		var moved: Array = beams._loose[1]
		var copy: MeshInstance3D = gone[2]
		(gone[0] as Node3D).queue_free()
		(moved[0] as Node3D).position += Vector3(0.0, 3.0, 0.0)
		for i in 6:
			await process_frame
		_expect("what was shot to pieces no longer stops the light", not is_instance_valid(copy) and beams._loose.size() == many - 1)
		_expect("what was carried off stops it where it is now", (moved[2] as MeshInstance3D).transform.is_equal_approx((moved[0] as Node3D).transform * (moved[1] as Node3D).transform))

# Part 3

## Waits for a level to be played and returns its player.
func _playing() -> Player:
	for i in 2400:
		await process_frame
		for one in get_nodes_in_group("player"):
			if one is Player and not one.is_queued_for_deletion() and one.hud and one.stage:
				return one
	return null

func _briefing() -> void:
	print("the briefing of a kept game")
	ConfigFile.new().save(own[0])
	ConfigFile.new().save(own[1])
	var main_script: GDScript = load("res://main.gd")
	var line := "Find the way out."
	main_script.journey = {"level": "MULTI/OF_SEC1", "start": "", "briefing": line, "bag": {}, "story": {}, "kept": true}
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	var first := await _playing()
	_expect("the level starts", first != null)
	if first == null:
		return
	await _wait(0.3)
	_expect("its briefing is shown", line in first.stage.story.said, str(first.stage.story.said))
	_expect("and is in what was kept", Progress.journey("MULTI/OF_SEC1").get("briefing", "") == line)
	main.free()
	await _wait(0.2)
	main = load("res://main.tscn").instantiate() # as after a death: the same journey once more
	root.add_child(main)
	var second := await _playing()
	_expect("the level starts again", second != null)
	if second == null:
		return
	await _wait(0.3)
	_expect("the briefing is not shown a second time", not line in second.stage.story.said, str(second.stage.story.said))
	_expect("and is still in what was kept, for starting the level from the menu", Progress.journey("MULTI/OF_SEC1").get("briefing", "") == line, str(Progress.journey("MULTI/OF_SEC1").get("briefing", "?")))
	main_script.journey = Progress.journey("MULTI/OF_SEC1")
	main.free()
	await _wait(0.2)
	main = load("res://main.tscn").instantiate() # as from the menu
	root.add_child(main)
	var third := await _playing()
	_expect("started from the menu, the level shows it again", third != null and line in third.stage.story.said)

	# Closing the window, and leaving the game.
	Settings.values.mouse = 135.0 # as a slider leaves it until its page is left
	var saved := ConfigFile.new()
	saved.load(own[0])
	_expect("a choice is not in the file while its page is open", saved.get_value("settings", "mouse", 100.0) != 135.0)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	saved = ConfigFile.new()
	saved.load(own[0])
	_expect("closing the window saves the player's choices", saved.get_value("settings", "mouse", 100.0) == 135.0)
	var stops := Enlarger._stops
	main_script.journey = {}
	main.free()
	_expect("leaving the game tells the program that enlarges textures to stop", Enlarger._stops == stops + 1)

	# The view behind the menu.
	Settings.values.mouse = 100.0
	Settings.values.enlarged = true
	Settings.save()
	Enlarger.runner = func(_from: String, _to: String) -> bool: return true # as if the program were in place
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	var behind: LevelBuilder = null
	for i in 2400:
		await process_frame
		for one in main.get_children():
			if one is LevelBuilder and one.materials != null:
				behind = one
		if behind and get_nodes_in_group("player").is_empty() and main.find_children("*", "Camera3D", true, false).size() > 0:
			break
	_expect("with no level asked for, the menu opens over a view of one", behind != null)
	_expect("which is built with the game's small pictures though enlarging is on", behind != null and Enlarger.on() and behind.small_pictures and not behind.materials.enlarging and behind.materials.plain.is_empty())
	Enlarger.runner = Callable()
	Settings.values.enlarged = false
	Settings.save()
	main.free()

# Part 4

func _near(who: Fighter, ahead: float, aside: float, what := {}) -> Fighter:
	var one := _place(what, 3.0)
	var way := -who.global_basis.z
	one.global_position = stage.floor_below(who.global_position + way * ahead + way.cross(Vector3.UP) * aside) + Vector3.UP * one.half.y
	one.calm = true # it starts nothing by itself
	return one

func _scripts() -> void:
	print("the number after Script")
	await _load("01_AMBUSH", true)
	stage.story.skip()
	player.most = 1e7
	player.health = 1e7
	var squad: Array[Fighter] = []
	for called: String in ["dudley", "lonny", "fahid"]:
		squad.append(stage.events.find(called) as Fighter)
	_expect("the first level's squad is there", not squad.has(null))
	if squad.has(null):
		return
	for one: Node in get_nodes_in_group("people"): # nobody but the squad, and whoever is put there below
		if not one in squad:
			one.free()
	var dudley := squad[0]
	var lonny := squad[1]
	var fahid := squad[2]
	_expect("two of them fight and the third does not", dudley.arm != Arms.NONE and lonny.arm != Arms.NONE and fahid.calm)
	dudley.receive("Script 1;SetMovement RUN;FollowPath f;", null)
	var began := dudley.global_position
	await _wait(3.2)
	_expect("a script with a 1 is not over after a second", dudley.mood == Fighter.Mood.ORDERS and not dudley.orders.over and not dudley.orders.gives_way, dudley.orders.about())
	_expect("and its mech is well on its way", dudley.global_position.distance_to(began) > 4.0, "%.1f m" % dudley.global_position.distance_to(began))

	print("a shot at a squad that follows a script")
	# The level's own words to the three.
	dudley.receive("Script 24;SetMovement RUN;FollowPath f;", null)
	lonny.receive("Script 24;SetMovement RUN;FollowPath f;", null)
	fahid.receive("Script 16;SetMovement RUN;FollowPath b;", null)
	var script := dudley.orders
	await _wait(0.2)
	var foe := _near(dudley, 9.0, 0.0)
	var second := _near(dudley, 9.0, 2.5)
	await _wait(0.2)
	_expect("enemies stand before it, in its sight", foe != null and second != null and dudley._opposed(foe) and stage.can_see(dudley.eye(), foe.global_position)
		and dudley.global_position.distance_to(lonny.global_position) < lonny._hearing * 2.0)
	_expect("it runs on all the same: a script is followed", dudley.mood == Fighter.Mood.ORDERS and lonny.mood == Fighter.Mood.ORDERS)
	dudley.hurt(5.0, dudley.global_position, lonny)
	_expect("a friend's stray shot breaks into no script", dudley.mood == Fighter.Mood.ORDERS and not dudley._held)
	stage.story._cameras.append(null) # as if a scene were watched
	dudley.hurt(5.0, dudley.global_position, foe)
	_expect("nor does an enemy's while a scene is watched", dudley.mood == Fighter.Mood.ORDERS and not dudley._held and lonny.mood == Fighter.Mood.ORDERS)
	stage.story._cameras.clear()
	dudley.hurt(5.0, dudley.global_position, foe)
	_expect("an enemy's shot does: whoever is hit turns on the enemy", dudley.mood == Fighter.Mood.FIGHT and dudley.target == foe and dudley._held and dudley.orders == script and not script.over)
	_expect("and so does the friend beside it", lonny.mood == Fighter.Mood.FIGHT and lonny.target == foe and lonny._held)
	_expect("but not the one who fights nobody", fahid.mood == Fighter.Mood.ORDERS and not fahid._held)
	foe.hurt(1e6, foe.global_position, null)
	await _wait(0.4)
	_expect("with that enemy dead it turns to the next one in its sight", dudley.mood == Fighter.Mood.FIGHT and dudley.target == second and dudley._held,
		"%s on %s" % [dudley.mood, "the second" if dudley.target == second else str(dudley.target)])
	dudley.hurt(5.0, dudley.global_position, second)
	_expect("and that one's shot brings the friend back, had it run on", lonny.mood == Fighter.Mood.FIGHT and lonny.target == second and lonny._held)
	second.hurt(1e6, second.global_position, null)
	await _wait(0.4)
	_expect("and with nobody left they take their script up where they left it", dudley.mood == Fighter.Mood.ORDERS and lonny.mood == Fighter.Mood.ORDERS and not dudley._held
		and dudley.orders == script and not script.over, "%s %s" % [dudley.mood, lonny.mood])
	var from := dudley.global_position
	await _wait(2.0)
	_expect("and run on", dudley.global_position.distance_to(from) > 5.0 and dudley.mood == Fighter.Mood.ORDERS, "%.1f m" % dudley.global_position.distance_to(from))
	var meek := _near(dudley, 6.0, -3.0, {"class": "CMC_Civilian1", "Filename": "models\\enemies\\onfoot\\civilian1.abc", "WeaponId": float(Arms.NONE)})
	meek.receive("Script 2;SetMovement WALK;FollowPath f;", null)
	meek.hurt(1.0, meek.global_position, dudley)
	_expect("whoever has no weapon keeps to the script when shot", meek.mood == Fighter.Mood.ORDERS)
	var bad := _near(dudley, 12.0, 3.0)
	bad.calm = false
	bad.receive("Script 10;SetMovement RUN;FollowPath f;", null)
	bad.hurt(1.0, bad.global_position, player)
	_expect("an enemy on a script turns on the player who shoots it", bad.mood == Fighter.Mood.FIGHT and bad.target == player and bad._held)
	bad.receive("Script 10;SetMovement RUN;FollowPath f;", null)
	_expect("a new script is a new beginning", bad.mood == Fighter.Mood.ORDERS and not bad._held)
	for one: Node in get_nodes_in_group("people"):
		one.free()

	print("shot from afar")
	Settings.values.tactics = false
	for repaired: bool in [true, false]:
		Settings.values.bugfixes = repaired
		var far := _place({"VisibleRange": 1000.0}, 34.0)
		far.calm = true
		await _wait(0.3)
		var gap := far.global_position.distance_to(player.global_position)
		var seen := stage.can_see(far.eye(), player.global_position)
		far.hurt(1.0, far.global_position, player)
		await _wait(0.9)
		var early := far.shots
		var early_gap := far.global_position.distance_to(player.global_position)
		await _wait(5.0)
		var now := far.global_position.distance_to(player.global_position)
		if repaired:
			_expect("whoever is shot from further than it would fire shoots back from where it stands", seen and gap > far._sight * 0.8 and far.shots > 0 and far.mood == Fighter.Mood.FIGHT,
				"%.0f m away, fires from %.0f m, %d shots" % [gap, far._sight * 0.8, far.shots])
			_expect("and comes nearer between its bursts", now < gap - 3.0, "from %.1f m to %.1f m" % [gap, now])
		else:
			_expect("without the repairs it runs up first and fires then, as it always did", early == 0 and early_gap < gap - 1.0 and now < gap - 8.0, "%d shots at once, from %.1f m to %.1f m" % [early, gap, now])
		far.free()
	Settings.values.bugfixes = true
	Settings.values.tactics = true

func _flares(under: Node, into: Array) -> void:
	for child in under.get_children():
		if child is Flare:
			into.append(child)
		_flares(child, into)

func _kept_things() -> void:
	print("flames and blood")
	var small: Array = stage.effects._flame_kind(0.31)
	var large: Array = stage.effects._flame_kind(2.7)
	var one: Texture2D = ((small[1] as QuadMesh).material as BaseMaterial3D).albedo_texture
	var other: Texture2D = ((large[1] as QuadMesh).material as BaseMaterial3D).albedo_texture
	_expect("fires of every size burn with one picture, cleaned once", one != null and one == other and stage.effects._tongue.size() == 1 and small != large)
	var blood: Dictionary = Effects._spatters.duplicate()
	_expect("blood is drawn while the level loads", blood.size() == Effects.SPATTERS and not blood.values().has(null))

	print("the sun's beams")
	Settings.values.sun_beams = true
	await _wait(0.2)
	var beams: SunBeams = builder.beams
	var eye := player.camera
	_expect("the level has a sun", beams != null and eye != null)
	if beams and eye:
		var sun := beams._toward
		var room := eye.get_viewport().get_visible_rect().size
		var edge := atan(tan(deg_to_rad(eye.fov) * 0.5) * room.x / room.y) # from the middle of the view to its side
		var said := []
		for angle: float in [0.0, edge + deg_to_rad(8.0), deg_to_rad(80.0), deg_to_rad(95.0), PI]:
			beams._toward = eye.global_basis.orthonormalized() * Vector3(sin(angle), 0.0, -cos(angle))
			said.append(beams._lights(eye))
		beams._toward = sun
		_expect("the sun lights the view when it is in it or just beside it, and not from further off or behind", said == [true, true, false, false, false], str(said))
		player.global_rotation.y = atan2(-sun.x, -sun.z)
		eye.rotation.x = clampf(asin(clampf(sun.y, -1.0, 1.0)), -1.5, 1.5)
		for i in 4:
			await process_frame
		_expect("looking at the sun, its beams are drawn", beams.shining and beams.sheet.visible and beams.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
		player.global_rotation.y += PI
		eye.rotation.x = -eye.rotation.x
		for i in 4:
			await process_frame
		_expect("looking away, neither the beams nor the view they are made from", not beams.shining and not beams.sheet.visible and beams.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		player.global_rotation.y += PI
		eye.rotation.x = -eye.rotation.x
		Settings.values.sun_beams = false
		for i in 4:
			await process_frame
		_expect("nor with the beams switched off", not beams.shining and not beams.sheet.visible)
		Settings.values.sun_beams = true

	print("one picture for all that show it")
	await _load("02_QUARTERS", true)
	stage.story.skip()
	await _wait(0.3)
	_expect("in the next level blood is the same pictures, not drawn again", Effects._spatters.size() == Effects.SPATTERS
		and blood.keys().all(func(k: String) -> bool: return Effects._spatters[k] == blood[k] and stage.effects._mark_pictures.get(k) == blood[k]))
	var lamps := []
	_flares(root, lamps)
	var pictures := {}
	for lamp: Flare in lamps:
		pictures[lamp._frames[0]] = true
	_expect("the level's lamps share the pictures of their glow", lamps.size() > 10 and pictures.size() * 3 < lamps.size(), "%d lamps, %d pictures" % [lamps.size(), pictures.size()])
	var game := OS.get_cmdline_user_args()[0]
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	var library := MaterialLibrary.new(files)
	var mark := "SPRITETEXTURES/EXCLMCH.DTX"
	_expect("a picture asked for twice is made once", library.picture(mark) != null and library.picture(mark) == library.picture(mark.to_lower()))
	_expect("and one that is not there is nothing, each time", library.picture("SPRITETEXTURES/NOT_THERE.DTX") == null and library.picture("SPRITETEXTURES/NOT_THERE.DTX") == null)

	print("models, sounds and music from level to level")
	var model := "MODELS/ENEMIES/ONFOOT/TROOPER.ABC"
	var first := ModelLibrary.new(files, library)
	var kit := first.kit(model)
	var again := ModelLibrary.new(files, MaterialLibrary.new(files))
	_expect("a model is built once for every level played from the same files", kit != null and again.kit(model.to_lower()) == kit)
	_expect("a model that is not there is told to every level that asks", first.kit("MODELS/NOT_THERE.ABC") == null and again.kit("MODELS/NOT_THERE.ABC") == null
		and first.missing.size() == 1 and again.missing.size() == 1 and first.kit("MODELS/NOT_THERE.ABC") == null and first.missing.size() == 1)
	Settings.values.smooth = false
	var flat := ModelLibrary.new(files, library)
	_expect("with other shading it is built anew", flat.kit(model) != null and flat.kit(model) != kit)
	Settings.values.smooth = true
	var other_files := GameFiles.new()
	other_files.mount_archive(game.path_join("SHOGO.REZ"))
	var rebuilt := ModelLibrary.new(files, library).kit(model)
	_expect("and from other files too", rebuilt != kit and ModelLibrary.new(other_files, library).kit(model) != rebuilt)
	var sounds := GameFiles.new()
	sounds.mount_archive(game.path_join("SOUND.REZ"))
	var wav := sounds.list("WAV")[0]
	var boxes: Array[SoundBox] = [SoundBox.new(sounds), SoundBox.new(sounds)]
	var heard := boxes[0].stream(wav)
	_expect("a sound is read once for every level", heard != null and boxes[1].stream(wav.to_lower()) == heard and boxes[1].loop(wav) != null and boxes[1].loop(wav) == boxes[0].loop(wav), wav)
	_expect("a sound that is not there is told to every level that asks", boxes[0].stream("SOUNDS/NOT_THERE.WAV") == null and boxes[1].stream("SOUNDS/NOT_THERE.WAV") == null
		and boxes[0].stream("SOUNDS/NOT_THERE.WAV") == null and boxes[0].missing.size() == 1 and boxes[1].missing.size() == 1)
	var other_sounds := GameFiles.new()
	other_sounds.mount_archive(game.path_join("SOUND.REZ"))
	boxes.append(SoundBox.new(other_sounds))
	_expect("from other files it is read anew", boxes[2].stream(wav) != null and boxes[2].stream(wav) != heard)
	for box in boxes:
		box.free()
	var tunes := ""
	for top in DirAccess.get_directories_at(game):
		if top.to_lower() == "music":
			for folder in DirAccess.get_directories_at(game.path_join(top)):
				if tunes == "":
					tunes = game.path_join(top).path_join(folder)
	_expect("the game has music", tunes != "", tunes)
	if tunes != "":
		var players: Array[MusicPlayer] = []
		for i in 2:
			var band := MusicPlayer.new()
			root.add_child(band)
			band.setup(tunes)
			WorkerThreadPool.wait_for_task_completion(band._task)
			band._task = -1
			players.append(band)
		_expect("a score is read once and played in every level that has it", players[0]._score != null and players[0]._score == players[1]._score and MusicPlayer._read.has(tunes))
		for band in players:
			band.free()

	print("a screen of any size")
	_expect("menus and the display are stretched with the window", ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items"
		and ProjectSettings.get_setting("display/window/stretch/aspect") == "expand" and root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS)
	var was := root.size
	root.size = Vector2i(3200, 1800)
	for i in 3:
		await process_frame
	var laid := root.get_visible_rect().size
	_expect("laid out on 1600 by 900 dots whatever the window", laid.is_equal_approx(Vector2(1600.0, 900.0)) and root.size == Vector2i(3200, 1800), "%s in a window of %s" % [laid, root.size])
	_expect("while a view is still counted in the screen's own dots", Settings.dots(root) == Vector2i(3200, 1800), str(Settings.dots(root)))
	root.size = Vector2i(2400, 900)
	for i in 3:
		await process_frame
	_expect("and a wide window shows more to the sides, not a stretched picture", Settings.dots(root) == Vector2i(2400, 900) and is_equal_approx(root.get_visible_rect().size.x, 2400.0), str(root.get_visible_rect().size))
	root.size = Vector2i(1200, 900)
	for i in 3:
		await process_frame
	_expect("and a tall one more above and below", Settings.dots(root) == Vector2i(1200, 900) and root.get_visible_rect().size.is_equal_approx(Vector2(1600.0, 1200.0)), str(root.get_visible_rect().size))
	root.size = was
	await process_frame
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(10.0, 0.0)
	move.screen_relative = Vector2(40.0, 0.0)
	var mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var facing := player.rotation.y
		player._unhandled_input(move)
		_expect("the view turns by how far the mouse itself moved", is_equal_approx(angle_difference(facing, player.rotation.y), -40.0 * Settings.turn().x), "%.4f" % angle_difference(facing, player.rotation.y))
	else:
		print("  note: no mouse to capture here, turning by the mouse is not tried")
	Input.mouse_mode = mode

