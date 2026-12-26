extends SceneTree
## The gameplay changes, each with its switch on and off, without a screen:
## where a shot lands must decide its harm and the flinch; a blast must throw
## whoever and whatever is near; enemies must not shoot through their friends,
## must duck and use cover and come out again; and the weapon keys that are not
## numbers must choose.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_gameplay.gd -- <game folder> <part 0-3>

var stage: Stage
var player: Player
var builder: LevelBuilder
var failed := 0

func _init() -> void:
	Player.register_actions()
	Settings.place = "user://test_settings.cfg"
	Settings.values = Settings.FIRST.duplicate()
	seed(7)
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame

func _load(level: String) -> void:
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
	player = Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)
	player.most = 1e7
	player.health = 1e7
	await _wait(0.5)

func _spot(ahead: float, aside := 0.0) -> Vector3:
	return stage.floor_below(player.global_position - player.global_basis.z * ahead + player.global_basis.x * aside)

## Puts one character on open ground in front of the player, facing the player.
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

func _clear() -> void:
	for one: Node in stage.get_children():
		if one is Fighter or one is Pickup:
			one.queue_free()
	await _wait(0.2)

func _run() -> void:
	var part := int(OS.get_cmdline_user_args()[1])
	for id in Settings.GAMEPLAY:
		_expect("%s is a switch that starts on" % id, Settings.FIRST.get(id) == true)
	match part:
		0: await _hit_places()
		1: await _blast_force()
		2: await _enemy_ai()
		3: await _keys()
	print("GAMEPLAY part %d: %s" % [part, "all good" if failed == 0 else "%d FAILED" % failed])
	quit(1 if failed else 0)

## Where on a body a height lies, as a place on its front.
func _at(one: Fighter, share: float, aside := 0.0) -> Vector3:
	return one.global_position + Vector3.UP * one.half.y * (share * 2.0 - 1.0) - one.global_basis.z * 0.2 + one.global_basis.x * aside

func _hit_places() -> void:
	print("hit location")
	await _load("MULTI/OF_SEC1")
	var foe := _place({}, 4.0)
	foe.set_physics_process(false)
	foe.health = 1e6
	foe.armour = 0.0
	var found := {}
	for place: Array in [["head", 0.93, 0.0], ["l_leg", 0.2, -0.1], ["r_leg", 0.2, 0.1], ["l_arm", 0.7, -0.4], ["r_arm", 0.7, 0.4], ["body_front", 0.6, 0.0]]:
		found[place[0]] = foe.part_at(_at(foe, place[1], place[2]))
	_expect("each part of the body is told from where the shot lands", found.keys().all(func(k: String) -> bool: return found[k] == k), str(found))
	_expect("and the back from the front", foe.part_at(foe.global_position + foe.global_basis.z * 0.2) == "body_back")
	var lost := {}
	for place: Array in [["head", 0.93], ["body", 0.6], ["legs", 0.2]]:
		var before := foe.health
		foe.struck(20.0, _at(foe, place[1]), player)
		lost[place[0]] = before - foe.health
	_expect("a shot to the head hurts twice as much, one to the legs less", is_equal_approx(lost.head, 40.0) and is_equal_approx(lost.body, 20.0) and is_equal_approx(lost.legs, 14.0), str(lost))
	var before := foe.health
	foe.hurt(20.0, _at(foe, 0.93), player)
	_expect("a blast at the height of the head hurts as ever", is_equal_approx(before - foe.health, 20.0), "%.1f" % (before - foe.health))
	# the body gives way where it was hit
	var gave := {}
	for place: Array in [["head", 0.93, 0.0, ["head_back", "head_side", "head_forward"]], ["left leg", 0.2, -0.1, ["l_foot"]], ["right arm", 0.7, 0.4, ["r_shoulder"]]]:
		gave[place[0]] = ""
		for i in 40:
			foe._stagger = -10.0
			foe.view.play("ir1", true)
			foe.struck(1.0, _at(foe, place[1], place[2]), player)
			if foe._stagger > 0.0:
				gave[place[0]] = foe.view.player.current_animation
				_expect("hit in the %s, the body gives way there" % place[0], gave[place[0]] in place[3], gave[place[0]])
				break
		if gave[place[0]] == "":
			_expect("hit in the %s, the body gives way at all" % place[0], false)
	# a real shot, aimed at the head
	await _wait(0.1)
	foe._stagger = -10.0
	before = foe.health
	var from: Vector3 = player.camera.global_position
	var head := foe.global_position + Vector3.UP * foe.half.y * 0.84
	stage.fire(4, from, (head - from).normalized(), from, player) # the mechs' sniper rifle: one ray, no spread
	_expect("a shot fired at the head counts as one", is_equal_approx(before - foe.health, Arms.of(4).damage * 2.0), "%.0f lost, the weapon does %.0f" % [before - foe.health, Arms.of(4).damage])
	Settings.values.hit_places = false
	lost = {}
	for place: Array in [["head", 0.93], ["body", 0.6], ["legs", 0.2]]:
		before = foe.health
		foe.struck(20.0, _at(foe, place[1]), player)
		lost[place[0]] = before - foe.health
	_expect("switched off, a shot hurts the same everywhere", lost.values().all(func(v: float) -> bool: return is_equal_approx(v, 20.0)), str(lost))
	Settings.values.hit_places = true
	foe.free()
	var mech := _place({"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 0.0}, 6.0)
	mech.set_physics_process(false)
	mech.health = 1e6
	mech.armour = 0.0
	before = mech.health
	mech.struck(20.0, _at(mech, 0.93), player)
	_expect("a mech takes half as much again to the head", mech.machine and is_equal_approx(before - mech.health, 30.0), "%.1f" % (before - mech.health))

## How far a blast beside a thing moves it.
func _thrown_by(thing: Node3D, at: Vector3, radius: float) -> float:
	var was := thing.global_position
	stage.blast(at, radius, 1.0, null, null)
	await _wait(1.5)
	return thing.global_position.distance_to(was) if is_instance_valid(thing) else -1.0

func _blast_force() -> void:
	print("explosion force")
	await _load("MULTI/OF_SEC1")
	var beside := _spot(7.0, 1.2) + Vector3.UP * 0.3
	for on: bool in [false, true]:
		Settings.values.blast_force = on
		var moved := {}
		# somebody alive
		await _clear()
		var foe := _place({}, 7.0)
		foe.health = 1e6
		foe.armour = 0.0
		foe.calm = true
		await _wait(0.5)
		var was := foe.global_position
		var stood: Vector3 = player.global_position
		stage.blast(beside, 6.0, 50.0, null, null)
		var high := 0.0
		for i in 90:
			await physics_frame
			high = maxf(high, foe.global_position.y - was.y)
		var away: Vector3 = foe.global_position - was
		moved.alive = away.length()
		moved.player = player.global_position.distance_to(stood)
		if on:
			_expect("a blast throws somebody away from it", moved.alive > 1.0 and away.dot(was - beside) > 0.0, "%.1f m" % moved.alive)
			_expect("off the ground", high > 0.05, "%.2f m up" % high)
			_expect("and hurts as it did", is_equal_approx(1e6 - foe.health, 50.0 * (1.0 - was.distance_to(beside) / 6.0)), "%.1f lost" % (1e6 - foe.health))
			_expect("who was thrown is on the ground again", foe.is_on_floor() and foe._thrown == Vector3.ZERO)
			_expect("the player far from it stays put", moved.player < 0.05, "%.2f m" % moved.player)
			foe.push(Vector3.RIGHT, 4.0)
			foe.push(Vector3.RIGHT, 4.0)
			_expect("two blasts at once throw further than one", foe._thrown.x > 7.0, "%.1f m a second" % foe._thrown.x)
		# the dead
		await _clear()
		var dead := _place({}, 7.0)
		dead.hurt(1e7, dead.global_position, null)
		await _wait(2.5)
		for dropped: Node in get_nodes_in_group("loose"): # its weapon is looked at on its own
			dropped.queue_free()
		moved.dead = await _thrown_by(dead, beside, 6.0)
		# a weapon somebody dropped, and one the level put there
		await _clear()
		stage.drop(14, _spot(7.0) + Vector3.UP * 0.4)
		var gift: Pickup = get_nodes_in_group("loose")[-1]
		var kept := Pickup.new()
		kept.setup({"class": "ShotgunPowerup", "WeaponType": 14.0, "Ammo": 10.0}, stage)
		stage.add_child(kept)
		kept.global_position = _spot(8.5)
		kept.settle(stage)
		await _wait(0.5)
		var rests := gift.global_position
		var stays := kept.global_position
		moved.gift = await _thrown_by(gift, beside, 6.0)
		moved.kept = kept.global_position.distance_to(stays)
		var landed := absf(gift.global_position.y - rests.y)
		# rubble
		await _clear()
		stage.effects._throw_rubble(_spot(7.0) + Vector3.UP * 0.2, Vector3.UP, 0.3)
		await _wait(2.0)
		var rubble: Array = stage.effects.get_children().filter(func(c: Node) -> bool: return c is RigidBody3D)
		moved.rubble = await _thrown_by(rubble[0], rubble[0].global_position + player.global_basis.x * 0.6, 3.0)
		if on:
			_expect("it throws the dead too", moved.dead > 0.5, "%.1f m" % moved.dead)
			_expect("and a dropped weapon, which lands on the ground", moved.gift > 0.3 and landed < 0.05, "%.1f m" % moved.gift)
			_expect("but nothing the level put there", moved.kept < 0.01, "%.2f m" % moved.kept)
			_expect("and loose rubble", moved.rubble > 0.3, "%.1f m" % moved.rubble)
		else:
			_expect("switched off, a blast moves nobody and nothing", moved.values().all(func(v: float) -> bool: return v >= 0.0 and v < 0.05), str(moved))
	# the player, in a mech and on foot
	await _clear()
	var flew := {}
	for on: bool in [false, true, true]:
		Settings.values.blast_force = on
		var mech: bool = flew.size() < 2
		player.most = 1e7 if mech else 100.0
		var was: Vector3 = player.global_position
		stage.blast(was + player.global_basis.x * 1.2 + Vector3.DOWN * 0.6, 5.0, 1.0, player, null)
		var high := 0.0
		for i in 60:
			await physics_frame
			high = maxf(high, player.global_position.y - was.y)
		var went: Vector3 = player.global_position - was
		flew["off" if not on else "mech" if mech else "foot"] = [went.dot(-player.global_basis.x), high]
		if on:
			_expect("who lands and stands", player.is_on_floor() and Vector2(player.velocity.x, player.velocity.z).length() < 0.1)
		else:
			_expect("switched off, the player's own blast does not throw the player", went.length() < 0.05, "%.2f m" % went.length())
	_expect("the player's own blast throws the player", flew.mech[0] > 0.3 and flew.mech[1] > 0.05, "in a mech %.1f m aside, %.2f m up" % flew.mech)
	_expect("further on foot than in a mech", flew.foot[0] > flew.mech[0] * 1.5 and flew.foot[1] > flew.mech[1] * 1.5, "on foot %.1f m aside, %.2f m up" % flew.foot)
	player.most = 1e7
	var own := _place({"WeaponId": 19.0}, 6.0)
	own.set_physics_process(false)
	own.health = 1000.0
	stage.blast(own.global_position + Vector3(0.5, -0.5, 0.0), 5.0, 100.0, own, null)
	_expect("a fighter's own blast neither hurts nor throws it", own.health == 1000.0 and own._thrown == Vector3.ZERO)
	stage.blast(own.global_position + Vector3(0.5, -0.5, 0.0), 5.0, 100.0, player, own)
	_expect("whatever a shot struck is thrown by its blast and not hurt twice", own.health == 1000.0 and own._thrown != Vector3.ZERO)

## A wall of the given size, standing on the ground at a place.
func _wall(at: Vector3, size: Vector3, turn: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at + Vector3.UP * size.y * 0.5
	body.global_rotation.y = turn
	return body

func _enemy_ai() -> void:
	print("enemy AI")
	await _load("MULTI/OF_SEC1")
	# a friend in the line of fire
	var results := {}
	for on: bool in [true, false]:
		Settings.values.tactics = on
		await _clear()
		var friend := _place({}, 4.5)
		friend.set_physics_process(false)
		friend.health = 1e6
		friend.armour = 0.0
		var shooter := _place({}, 8.5)
		shooter.health = 1e6
		var from := shooter.global_position
		if on:
			shooter._notice(player)
			shooter._wait = 0.0
			await physics_frame
			_expect("it knows a friend stands between it and the enemy", shooter._wise() != null and shooter._wise().friend_between(shooter.eye(), player))
		await _wait(10.0)
		results[on] = [shooter.shots, 1e6 - friend.health, shooter.global_position.distance_to(from)]
		if on:
			_expect("it does not shoot the friend in its way", results[on][1] == 0.0, "the friend lost %.0f" % results[on][1])
			_expect("it steps aside and shoots from there", results[on][0] > 0 and results[on][2] > 0.5, "%d shots, %.1f m from where it stood" % [results[on][0], results[on][2]])
		else:
			_expect("switched off, it shoots through the friend, as in the original", results[on][1] > 0.0, "the friend lost %.0f" % results[on][1])
	# cover
	Settings.values.tactics = true
	await _clear()
	var foe := _place({}, 8.0)
	foe.health = 1e6
	foe.set_physics_process(false)
	var to_player: Vector3 = (player.global_position - foe.global_position)
	to_player = Vector3(to_player.x, 0.0, to_player.z).normalized()
	var aside := to_player.cross(Vector3.UP)
	var ground := stage.floor_below(foe.global_position)
	var wall := _wall(ground + aside * 1.9 + to_player * 0.9, Vector3(2.4, 3.0, 0.3), atan2(to_player.x, to_player.z))
	await _wait(0.1)
	var eye: Vector3 = player.camera.global_position
	_expect("in the open it can be seen", not foe._wise()._hidden(foe.global_position, eye, true))
	var found: Array[Vector3] = foe._wise()._cover(eye)
	var spot: Vector3 = found[-1] if found.size() > 0 else Vector3.INF
	_expect("it finds the place behind the wall beside it", found.size() == 1 and foe._wise()._hidden(spot, eye, true) and spot.distance_to(foe.global_position) < 3.5, str(spot - foe.global_position))
	foe.set_physics_process(true)
	var seen := {"hid": false, "hunted": false, "after": 0, "shots_then": -1}
	for i in 60 * 25:
		await physics_frame
		var tactics: Tactics = foe._tactics
		if tactics and tactics.hiding and not stage.can_see(eye, foe.eye()) and not stage.can_see(eye, foe.global_position):
			if not seen.hid:
				seen.shots_then = foe.shots
			seen.hid = true
		seen.hunted = seen.hunted or foe.mood == Fighter.Mood.HUNT
		if seen.hid and foe.shots > seen.shots_then + 3:
			break
	_expect("it shoots, then goes out of sight behind the wall", seen.hid and seen.shots_then > 0, "%d shots before" % seen.shots_then)
	_expect("it has not lost its enemy by hiding", not seen.hunted)
	_expect("and comes out to shoot again", foe.shots > seen.shots_then + 3, "%d shots after" % (foe.shots - seen.shots_then))
	# the same cover again, and no further out of it than it must
	var goals: Array[Vector3] = []
	var was_state := -1
	var low_shots := 0
	var last_shots := foe.shots
	var out_far := 0.0
	var stood: Vector3 = foe.global_position
	for i in 60 * 40:
		await physics_frame
		var tactics: Tactics = foe._tactics
		if tactics._state == Tactics.TO_COVER and was_state != Tactics.TO_COVER:
			goals.append(tactics._known)
		was_state = tactics._state
		if foe.shots > last_shots:
			low_shots += int(foe.low)
			last_shots = foe.shots
			if goals.size() > 0:
				out_far = maxf(out_far, foe.global_position.distance_to(goals[-1]))
		if goals.size() >= 3:
			break
	_expect("cover that served is gone back to", goals.size() >= 3 and goals[1].distance_to(goals[0]) < 0.3 and goals[2].distance_to(goals[0]) < 0.3, "%d times to cover" % goals.size())
	_expect("it comes out only as far as it sees its enemy from", out_far > 0.3 and out_far < 3.0, "%.1f m from its cover" % out_far)
	_expect("and fires from down there when it can see from down there", low_shots > 0, "%d shots fired crouched" % low_shots)
	wall.queue_free()
	# cover further off
	await _clear()
	foe = _place({}, 8.0)
	foe.health = 1e6
	foe.set_physics_process(false)
	ground = stage.floor_below(foe.global_position)
	var far_wall := _wall(ground - to_player * 6.0 + aside * 0.2, Vector3(2.0, 3.0, 0.3), atan2(to_player.x, to_player.z))
	await _wait(0.1)
	eye = player.camera.global_position
	found = foe._wise()._cover(eye)
	spot = found[-1] if found.size() > 0 else Vector3.INF
	var run: float = spot.distance_to(foe.global_position)
	_expect("it finds cover a short run away when there is none beside it", found.size() > 0 and run > 4.0 and run < 9.5 and foe._wise()._hidden(spot, eye, true), "%.1f m off" % run)
	var open_way := found.size() >= 2 and not foe._wise()._walkable(foe.global_position, spot)
	var leg := foe.global_position
	for place in found:
		open_way = open_way and foe._wise()._walkable(leg, place)
		leg = place
	_expect("behind something, past the side of it", open_way, "%d legs" % found.size())
	var fence := _wall(ground - to_player * 3.0, Vector3(8.0, 0.7, 0.2), atan2(to_player.x, to_player.z))
	await _wait(0.1)
	var fenced: Array[Vector3] = foe._wise()._cover(eye)
	_expect("with a fence across the way it is no cover", found.size() >= 2 and not foe._wise()._walkable(foe.global_position, found[0]) and (fenced.is_empty() or fenced[-1].distance_to(spot) > 1.0), str(fenced))
	fence.queue_free()
	await _wait(0.1)
	foe.set_physics_process(true)
	var reached := false
	var fired := 0
	var lost := false
	for i in 60 * 30:
		await physics_frame
		var tactics: Tactics = foe._tactics
		lost = lost or foe.mood == Fighter.Mood.HUNT
		if tactics and tactics._state == Tactics.IN_COVER and not stage.can_see(eye, foe.eye()) and foe.global_position.distance_to(spot) < 2.5:
			reached = true
			fired = foe.shots
		if reached and foe.shots > fired:
			break
	_expect("it runs there after firing, and comes out to fire again", reached and fired > 0 and foe.shots > fired and not lost, "%d shots, then %d more" % [fired, foe.shots - fired])
	far_wall.queue_free()
	# switched off
	Settings.values.tactics = false
	await _clear()
	foe = _place({}, 8.0)
	foe.health = 1e6
	wall = _wall(stage.floor_below(foe.global_position) + aside * 1.9 + to_player * 0.9, Vector3(2.4, 3.0, 0.3), atan2(to_player.x, to_player.z))
	var hid := false
	for i in 60 * 10:
		await physics_frame
		hid = hid or foe.low or foe._tactics != null and foe._tactics.hiding
	_expect("switched off, it stands and fights where it is", not hid and foe.shots > 0, "%d shots" % foe.shots)
	wall.queue_free()
	Settings.values.tactics = true
	# ducking
	await _clear()
	foe = _place({}, 8.0)
	foe.set_physics_process(false)
	var tall: float = foe._hull.shape.points[-1].y
	var eyes := foe.eye().y
	_expect("a trooper has a pose to crouch in", foe.can_crouch())
	foe.crouch(true)
	_expect("crouched, the eyes and the body that can be hit are lower", foe.low and foe.eye().y < eyes - 0.1 and foe._hull.shape.points[-1].y < tall - 0.1 and foe.view.player.current_animation == "cr",
			"eyes %.2f m lower, body %.2f m" % [eyes - foe.eye().y, tall - foe._hull.shape.points[-1].y])
	_expect("with the feet where they were", is_equal_approx(foe._hull.shape.points[0].y, -foe.half.y))
	foe.set_physics_process(true)
	await _wait(0.2)
	_expect("out of a fight nobody stays crouched", not foe.low and is_equal_approx(foe._hull.shape.points[-1].y, tall))
	foe.set_physics_process(false)
	var low_wall := _wall(stage.floor_below(foe.global_position) + to_player * 1.0, Vector3(1.2, 1.38, 0.3), atan2(to_player.x, to_player.z))
	await _wait(0.1)
	_expect("behind a low wall it is seen standing and hidden crouched", stage.can_see(foe.eye_at(foe.global_position, false), eye) and foe._wise()._hidden(foe.global_position, eye, true))
	foe.set_physics_process(true)
	foe.health = 1e6
	var ducked := false
	var shots := 0
	for i in 60 * 20:
		await physics_frame
		if foe.low and not stage.can_see(eye, foe.eye()):
			ducked = true
			shots = foe.shots
		if ducked and not foe.low and foe.shots > shots:
			break
	_expect("it fires over the wall, ducks behind it and stands up to fire again", ducked and shots > 0 and foe.shots > shots, "%d shots, then %d more" % [shots, foe.shots - shots])
	low_wall.queue_free()
	var tank := _place({"class": "CMC_Rascal", "Filename": "models\\enemies\\mca\\rascal.abc", "WeaponId": 18.0}, 12.0)
	if tank:
		_expect("what drives does none of this", tank._wise() == null or not tank.drives, "drives %s" % tank.drives)
	var blade := _place({"WeaponId": 20.0}, 6.0, 2.0)
	_expect("nor does whoever fights with a blade", blade._wise() == null)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	Input.flush_buffered_events()

func _keys() -> void:
	print("weapon keys")
	for action: String in ["last_weapon", "weapon_11", "weapon_12"]:
		_expect("%s has a key of its own and a name in the menu" % action, InputMap.has_action(action) and InputMap.action_get_events(action).size() == 1 and Settings.ACTIONS.has(action))
	var taken := {}
	for action: String in Player.KEYS:
		for code: Key in Player.KEYS[action]:
			taken[code] = taken.get(code, 0) + 1
	_expect("no key starts on two things", taken.values().all(func(n: int) -> bool: return n == 1) and not taken.has(KEY_F))
	await _load("MULTI/OF_SEC1")
	player.arsenal.give_all()
	player.arsenal.choose(14)
	await _wait(2.5)
	player.arsenal.choose(15)
	await _wait(2.5)
	_expect("two weapons were held in turn", player.arsenal.held == 15 and player.arsenal.last == 14)
	_key(KEY_Q)
	await _wait(2.5)
	_expect("Q brings back the weapon held before", player.arsenal.held == 14 and player.arsenal.last == 15, "holds %d" % player.arsenal.held)
	_key(KEY_Q)
	await _wait(2.5)
	_expect("and again swaps the two", player.arsenal.held == 15)
	_key(KEY_MINUS)
	await _wait(2.5)
	_expect("on foot there is no eleventh weapon to choose", player.arsenal.held == 15)
	await _load("06_ENTRANCE")
	player.arsenal.give_all()
	_expect("a mech carries twelve", player.arsenal.order.size() == 12)
	_key(KEY_MINUS)
	await _wait(3.0)
	_expect("- chooses a mech's eleventh weapon", player.arsenal.held == player.arsenal.order[10], Arms.of(player.arsenal.held).name)
	_key(KEY_EQUAL)
	await _wait(3.0)
	_expect("= its twelfth", player.arsenal.held == player.arsenal.order[11], Arms.of(player.arsenal.held).name)
	_key(KEY_Q)
	await _wait(3.0)
	_expect("and Q the one before", player.arsenal.held == player.arsenal.order[10], Arms.of(player.arsenal.held).name)
