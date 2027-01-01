extends SceneTree
## The gameplay changes, each with its switch on and off, without a screen:
## where a shot lands must decide its harm and the flinch; a blast must throw
## whoever and whatever is near; enemies must not shoot through their friends,
## must duck and use cover and come out again; the weapon keys that are not
## numbers must choose; a shot must be felt, by whoever fires and whoever is hit;
## and a critical hit must strike harder and give health back, as often as its
## dice say. Part 5 also holds what was put right for three of the bosses, and
## part 6 what a mech meets that is a fifth its size: how hard small tanks hit
## and how much they take, how hard the game was chosen to be, and who is
## trodden down. Part 7 is what the levels themselves count on, found by fighting
## through all of them: whose side Shogo's soldiers are on, what the fallen leave
## behind, the man who climbs out of the last mech in both endings, what lies in
## a crate, what a tank's shell does to somebody on foot, and the weapons that
## wait with the mech while the player is on foot. Its last piece starts the
## whole game, so the game folder is given once more as --game=.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_gameplay.gd -- <game folder> <part 0-7> [--game=<game folder>]

var stage: Stage
var player: Player
var builder: LevelBuilder
var world: WorldFile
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
	world = WorldFile.new()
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
		if id == "difficulty":
			_expect("difficulty starts at Normal, where a hit lands as it is", Settings.FIRST.get(id) == Settings.NORMAL and Settings.hits() == 1.0 and Settings.HITS.size() == Settings.DIFFICULTY.size())
			_expect("and an enemy is as strong as its level says", Settings.tough() == 1.0 and Settings.TOUGH.size() == Settings.DIFFICULTY.size())
		else:
			_expect("%s is a switch that starts on" % id, Settings.FIRST.get(id) == true)
	match part:
		0: await _hit_places()
		1: await _blast_force()
		2: await _enemy_ai()
		3: await _keys()
		4: await _weapon_feel()
		5:
			await _criticals()
			await _put_right()
		6: await _among_mechs()
		7:
			await _levels_count_on()
			await _two_bodies()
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

func _streaks() -> int:
	return stage.effects.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh is CylinderMesh).size()

## Turns the player to where the view is open for some metres, and returns how far.
func _open_view() -> float:
	var best := 0.0
	var turn := 0.0
	for i in 16:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var eye := player.camera.global_position
		var hit := stage.ray(eye, eye + way * 40.0, player, Stage.WORLD)
		var far := 40.0 if hit.is_empty() else eye.distance_to(hit.position)
		if far > best:
			best = far
			turn = TAU * i / 16.0
	player.global_rotation.y = turn
	player.camera.rotation.x = 0.0
	return best

func _weapon_feel() -> void:
	print("weapon feel")
	var kicks := {}
	for id: int in Arms.table:
		kicks[id] = Arms.kick(id)
	_expect("a blade and a toy do not kick", kicks[20] == 0.0 and kicks[10] == 0.0 and kicks[21] == 0.0)
	_expect("a shotgun kicks harder than a pistol, and that harder than a machine gun", kicks[14] > kicks[13] and kicks[13] > kicks[18] and kicks[18] > 0.1, "%.2f, %.2f, %.2f" % [kicks[14], kicks[13], kicks[18]])
	_expect("a mech's cannon kicks hardest, a beam hardly, and what is lobbed is thrown", kicks[5] > 0.9 and kicks[8] == 1.0 and kicks[1] <= 0.1 and kicks[16] <= 0.55, "%.2f, %.2f, %.2f, %.2f" % [kicks[5], kicks[8], kicks[1], kicks[16]])
	Arms.table[13]["kick"] = 0.77
	_expect("a table may give its own", Arms.kick(13) == 0.77)
	Arms.table[13].erase("kick")
	await _load("MULTI/OF_SEC1")
	var open := await _aim_with(15)
	_expect("there is room to shoot into", open > 6.0, "%.0f m" % open)
	var arms := player.arsenal
	var hud := player.hud
	var up := player.camera.rotation.x
	var round := player.global_rotation.y
	var rest := hud.gap()
	var streaks := _streaks()
	var sounds := stage.sounds.get_child_count()
	arms._shoot()
	var kicked := player.camera.rotation.x - up
	_expect("a shot kicks the view up, by what the weapon is worth", kicked > Player.KICK * kicks[15] * 0.8 and kicked < Player.KICK * kicks[15] * 1.2, "%.2f degrees" % rad_to_deg(kicked))
	_expect("and a touch aside at most", absf(angle_difference(round, player.global_rotation.y)) <= Player.KICK * kicks[15] * 0.36)
	_expect("the weapon is thrown back", is_equal_approx(arms.jolt, kicks[15]) and arms.bloom > 0.3, "%.2f" % arms.jolt)
	_expect("the aim point opens", hud.gap() > rest + 2.0, "%.1f from %.1f dots" % [hud.gap(), rest])
	_expect("the bullet leaves a streak that begins before the gun", _streaks() == streaks + 1)
	var heard: Node = stage.sounds.get_child(sounds) if stage.sounds.get_child_count() > sounds else null # the shot comes first, what it struck after
	_expect("and sounds a touch higher or lower", heard != null and heard.pitch_scale >= 0.96 and heard.pitch_scale <= 1.04 and heard.pitch_scale != 1.0, "%.3f" % (heard.pitch_scale if heard else 0.0))
	await _wait(0.1)
	_expect("the weapon in hand sits back and tilts up", arms.position.z > 0.0 and arms.rotation.x > 0.0)
	await _wait(1.5)
	_expect("the view comes back to where it was aimed", absf(player.camera.rotation.x - up) < 0.0002 and absf(angle_difference(round, player.global_rotation.y)) < 0.0002 and player._kick == Vector2.ZERO, "%.4f degrees off" % rad_to_deg(player.camera.rotation.x - up))
	_expect("and so do the weapon and the aim point", arms.jolt < 0.001 and is_equal_approx(arms.position.z, arms.jolt * 0.035) and absf(hud.gap() - rest) < 0.05)
	for i in 30: # held down: it climbs to a height and stays there
		arms._shoot()
		await _wait(0.1)
	var climbed := player.camera.rotation.x - up
	_expect("held down, the view climbs a little and no more", climbed > 0.0 and climbed < Player.KICK * kicks[15] * 4.0, "%.2f degrees" % rad_to_deg(climbed))
	await _wait(1.5)
	player.camera.rotation.x = 1.495
	arms._shoot()
	_expect("it is never kicked past straight up", player.camera.rotation.x <= 1.5)
	await _wait(1.5)
	_expect("and comes back from there as well", absf(player.camera.rotation.x - 1.495) < 0.0002)
	player.camera.rotation.x = 0.0
	_expect("a weapon that scatters has a wider aim point", await _gap_of(14) > await _gap_of(15))
	await _aim_with(5 if stage.mechs else 14)
	player._shake = 0.0
	arms._shoot()
	_expect("a heavy weapon rattles the view as well", player._shake > 0.0 or Arms.kick(arms.held) < 0.6, "%.2f" % player._shake)
	await _wait(1.5)

	print("hit confirmation")
	await _aim_with(15)
	var foe := _place({}, 5.0)
	foe.set_physics_process(false)
	foe.health = 1e6
	await _wait(0.2)
	var eye := player.camera.global_position
	var chest := foe.global_position + Vector3.UP * foe.half.y * 0.2
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	_expect("a hit shows as ticks round the aim point", hud._hit > 0.0 and not hud._killed)
	_expect("with a click", hud._tick != null and hud._tick.stream == Hud.click(false) and hud._tick.playing)
	await _wait(0.5)
	_expect("which go after a moment", hud._hit <= 0.0)
	foe.health = 1.0
	foe.armour = 0.0
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	_expect("the last one shows red and longer, with a click of its own", hud._killed and is_equal_approx(hud._hit, Hud.KILL_SHOWN) and hud._tick.stream == Hud.click(true))
	hud.struck(false)
	_expect("and is not painted over by a hit just after it", hud._killed and hud._hit > Hud.HIT_SHOWN)
	var short := Hud.click(false)
	var long := Hud.click(true)
	_expect("the clicks are short and made here", short.get_length() < 0.06 and long.get_length() > short.get_length() and long.get_length() < 0.15 and short.data != long.data)
	await _wait(0.6)
	var friend := _place({"class": "UCA_Trooper"}, 5.0, 2.0)
	_expect("something that is not hurt by the player shows nothing", hud._hit <= 0.0 and friend != null)

	print("bodies answer")
	Settings.values.critical_hits = false # the dice have their own part
	await _aim_with(15)
	foe = _place({}, 5.0)
	foe.set_physics_process(false)
	foe.health = 1e6
	await _wait(0.2)
	eye = player.camera.global_position
	chest = foe.global_position + Vector3.UP * foe.half.y * 0.2
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	var rocked := foe._reel
	_expect("a hit rocks the body the way the shot flew", rocked.z > 0.2 and absf(rocked.x) < rocked.z * 0.3 and rocked.length() <= 1.0, "%.2f" % rocked.z)
	foe._sway(1.0 / 60.0)
	_expect("it leans and steps back, a little", foe.view.rotation.x > 0.02 and foe.view.rotation.x < Fighter.LEAN and foe.view.position.z > 0.01 and foe.view.position.z < Fighter.STEP * foe.half.y, "%.1f degrees, %.0f cm" % [rad_to_deg(foe.view.rotation.x), foe.view.position.z * 100.0])
	var stood := foe.global_position
	for i in 60:
		foe._sway(1.0 / 60.0)
	_expect("and is upright again within a second, where it stood", foe._reel == Vector3.ZERO and foe.view.rotation == Vector3.ZERO and foe.view.position.x == 0.0 and foe.view.position.z == 0.0 and foe.global_position == stood)
	for i in 12:
		stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	_expect("many hits rock it no further than one hard one", foe._reel.length() <= 1.0001 and foe._reel.length() > 0.9, "%.2f" % foe._reel.length())
	var heavy := _place({"class": "CMC_AVC", "Filename": "Models\\Enemies\\Mca\\AVC_MEV.abc"}, 5.0, 3.0)
	if heavy:
		heavy.set_physics_process(false)
		heavy._rock(Vector3.BACK, heavy.full)
		heavy._sway(1.0 / 60.0)
		foe._reel = Vector3(0.0, 0.0, 1.0)
		foe._sway(1.0 / 60.0)
		_expect("a machine is stiffer", heavy.machine and absf(heavy.view.rotation.x) + absf(heavy.view.rotation.z) < foe.view.rotation.x * 0.6)
		heavy.queue_free()
	await _clear()

	foe = _place({}, 5.0)
	await _wait(0.2)
	foe.health = 1.0
	stood = foe.global_position
	eye = player.camera.global_position
	chest = foe.global_position + Vector3.UP * foe.half.y * 0.2
	var along := Vector3(chest.x - eye.x, 0.0, chest.z - eye.z).normalized()
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	_expect("the shot that kills shoves the body the way it flew", foe.mood == Fighter.Mood.DEAD and foe._slides and Vector3(foe.velocity.x, 0.0, foe.velocity.z).normalized().dot(along) > 0.98 and foe.velocity.y > 0.0, "%.1f m/s" % foe.velocity.length())
	await _wait(1.5)
	var slid := (foe.global_position - stood).dot(along)
	_expect("it slides a little and lies still", slid > 0.12 and slid < 1.6 and not foe._slides, "%.2f m" % slid)
	var lies := foe.global_position
	await _wait(0.5)
	_expect("for good", foe.global_position.distance_to(lies) < 0.01)
	await _clear()
	foe = _place({}, 5.0)
	await _wait(0.2)
	foe.health = 1.0
	stood = foe.global_position
	chest = foe.global_position + Vector3.UP * foe.half.y * 0.2
	stage.fire(14, eye, (chest - eye).normalized(), arms.muzzle(), player)
	await _wait(1.5)
	var far := (foe.global_position - stood).dot(along)
	_expect("a load of shot shoves as one, and further, though its first pellet killed", foe.mood == Fighter.Mood.DEAD and far > slid * 1.5 and far < 2.5, "%.2f m" % far)
	await _clear()

	print("view punch")
	_expect("only a mech's heaviest guns punch the view", kicks[5] >= Player.PUNCH_FROM and kicks[8] >= Player.PUNCH_FROM and Arms.table.keys().filter(func(id: int) -> bool: return Arms.of(id).mech and kicks[id] >= Player.PUNCH_FROM).size() == 2)
	await _aim_with(14)
	await _wait(1.0)
	var wide := player.camera.fov
	arms._shoot()
	_expect("a shotgun on foot does not", player._punch == 0.0 and absf(player.camera.fov - wide) < 0.01)
	await _wait(1.5)
	Arms.table[14]["mech"] = true
	Arms.table[14]["kick"] = 1.0
	arms._shoot()
	_expect("such a gun throws the eye back and opens the view", is_equal_approx(player._punch, Player.PUNCH_BACK) and player.camera.fov > wide + Player.PUNCH_WIDER * 0.5, "%.1f degrees" % (player.camera.fov - wide))
	await _wait(0.05)
	_expect("the eye sits back", player.camera.position.z > 0.01 and player.camera.position.z <= Player.PUNCH_BACK)
	await _wait(0.6)
	_expect("and both are back in a moment", player._punch == 0.0 and player.camera.position.z == 0.0 and absf(player.camera.fov - wide) < 0.05, "%.3f degrees, %.4f m" % [player.camera.fov - wide, player.camera.position.z])
	await _wait(1.0)

	print("switched off")
	Settings.values.weapon_feel = false
	arms._shoot()
	_expect("without weapon feel the heavy gun punches nothing", player._punch == 0.0 and absf(player.camera.fov - wide) < 0.05)
	Arms.table[14]["mech"] = false
	Arms.table[14].erase("kick")
	await _wait(1.0)
	await _aim_with(15)
	up = player.camera.rotation.x
	streaks = _streaks()
	sounds = stage.sounds.get_child_count()
	arms._shoot()
	heard = stage.sounds.get_child(sounds) if stage.sounds.get_child_count() > sounds else null
	_expect("without weapon feel a shot moves neither the view nor the weapon", player.camera.rotation.x == up and arms.jolt < 0.001 and arms.bloom < 0.001 and player._kick == Vector2.ZERO, "%.4f, %.4f, %.4f" % [player.camera.rotation.x - up, arms.jolt, arms.bloom])
	_expect("the aim point stays as it was, the bullet leaves no streak and sounds as recorded", hud.gap() == 5.0 and _streaks() == streaks and heard != null and heard.pitch_scale == 1.0)
	foe = _place({}, 5.0)
	foe.set_physics_process(false)
	foe.health = 1e6
	await _wait(0.2)
	chest = foe.global_position + Vector3.UP * foe.half.y * 0.2
	eye = player.camera.global_position
	var before := foe.health
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	_expect("and a hit hurts and shows nothing", foe.health < before and hud._hit <= 0.0)
	_expect("nor does it rock the body", foe._reel == Vector3.ZERO)
	foe.set_physics_process(true)
	foe.health = 1.0
	stood = foe.global_position
	stage.fire(15, eye, (chest - eye).normalized(), arms.muzzle(), player)
	await _wait(1.0)
	_expect("and the dead fall where they stood", foe.mood == Fighter.Mood.DEAD and not foe._slides and Vector2(foe.global_position.x - stood.x, foe.global_position.z - stood.z).length() < 0.03)
	Settings.values.weapon_feel = true
	Settings.values.critical_hits = true

## A seed for the dice of critical hits whose first throw is under "chance", or
## is not: with it a test knows what the next pull brings.
func _seed_for(chance: float, lucky: bool) -> int:
	var dice := RandomNumberGenerator.new()
	for one in range(1, 5000):
		dice.seed = one
		if (dice.randf() < chance) == lucky:
			return one
	return 0

func _luck(chance: float, lucky: bool) -> void:
	stage._luck_ready = true
	stage.luck.seed = _seed_for(chance, lucky)

func _criticals() -> void:
	print("critical hits")
	await _load("MULTI/OF_SEC1")
	Settings.values.hit_places = false # plain harm, to count with
	await _aim_with(15)
	var arms := player.arsenal
	var hud := player.hud
	_expect("the original's own sound and line are there", stage.sounds.has(Stage.CRITICAL_SOUND) and stage.texts.line(Stage.CRITICAL_LINE) == "CRITICAL HIT!", stage.texts.line(Stage.CRITICAL_LINE))
	_expect("the dice can be set for a test", _seed_for(Stage.LUCK, true) > 0 and _seed_for(Stage.LUCK, false) > 0 and _seed_for(Stage.ENEMY_LUCK, true) > 0)
	var foe := _place({}, 5.0)
	foe.set_physics_process(false)
	foe.health = 1e6
	await _wait(0.2)
	var eye := player.camera.global_position
	var chest := foe.global_position + Vector3.UP * foe.half.y * 0.2
	var aim := (chest - eye).normalized()
	var usual: float = Arms.of(15).damage
	player.most = 100.0
	player.health = 50.0
	_luck(Stage.LUCK, false)
	var before := foe.health
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("most hits are as they were", is_equal_approx(before - foe.health, usual) and stage.criticals == 0 and player.health == 50.0, "%.0f" % (before - foe.health))
	_luck(Stage.LUCK, true)
	before = foe.health
	var sounds := stage.sounds.played
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("a lucky one strikes three times as hard", is_equal_approx(before - foe.health, usual * Stage.CRITICAL) and stage.criticals == 1, "%.0f" % (before - foe.health))
	_expect("and gives a tenth of full health back", is_equal_approx(player.health, 60.0), "%.0f" % player.health)
	_expect("with the original's line on the screen and one more sound", hud._message == "CRITICAL HIT!" and hud._message_left > 1.0 and stage.sounds.played >= sounds + 2)
	_expect("and large violet ticks round the aim point", hud._lucky and hud._killed and is_equal_approx(hud._hit, Hud.KILL_SHOWN))
	await _wait(0.6)
	_luck(Stage.LUCK, false)
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("which the next plain hit does not have", not hud._lucky and not hud._killed and hud._hit > 0.0)
	player.health = 96.0
	_luck(Stage.LUCK, true)
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("never more health than full", player.health == 100.0 and stage.criticals == 2)
	player.health = 250.0
	_luck(Stage.LUCK, true)
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("and none taken from who has more", player.health == 250.0)
	player.health = 50.0

	var dice := RandomNumberGenerator.new()
	dice.seed = _seed_for(Stage.LUCK, true)
	dice.randf()
	var second := dice.randf()
	_luck(Stage.LUCK, true)
	before = foe.health
	var crowned := stage.criticals
	player.global_position += (foe.global_position - player.global_position) * 0.5 # close, so that most pellets land
	await _wait(0.1)
	eye = player.camera.global_position
	aim = (chest - eye).normalized()
	stage.fire(14, eye, aim, arms.muzzle(), player)
	var pellets: float = (before - foe.health) / (Arms.of(14).damage * Stage.CRITICAL)
	_expect("a load of shot is lucky as a whole: every pellet, one roll, one reward", pellets >= 3.0 and is_equal_approx(pellets, roundf(pellets)) and stage.criticals == crowned + 1 and is_equal_approx(player.health, 60.0) and is_equal_approx(stage.luck.randf(), second), "%.1f pellets" % pellets)

	before = foe.health
	crowned = stage.criticals
	player.health = 1e6 # the blasts of the next two reach the player too
	_luck(Stage.LUCK, true)
	Shot.go_off(stage, 19, chest, 1.0, player, foe, aim)
	_expect("a rocket that strikes somebody can be lucky too, once", is_equal_approx(before - foe.health, Arms.of(19).damage * Stage.CRITICAL) and stage.criticals == crowned + 1, "%.0f" % (before - foe.health))
	before = foe.health
	crowned = stage.criticals
	_luck(Stage.LUCK, true)
	Shot.go_off(stage, 19, chest + Vector3.UP * 0.3, 1.0, player, null, aim)
	_expect("its blast alone never is", before - foe.health < Arms.of(19).damage and stage.criticals == crowned)
	_expect("the player is still standing", player.health > 0.0 and player.is_in_group("hurtable"))
	player.health = 50.0

	var friend := _place({"class": "UCA_Trooper"}, 2.5, 1.5)
	friend.set_physics_process(false)
	friend.health = 1e6
	await _wait(0.2)
	var breast := friend.global_position + Vector3.UP * friend.half.y * 0.2
	_luck(Stage.LUCK, true)
	stage.fire(15, eye, (breast - eye).normalized(), arms.muzzle(), player)
	_expect("a friend is never hit that way", is_equal_approx(1e6 - friend.health, usual) and stage.criticals == crowned)
	friend.queue_free()
	_luck(Stage.LUCK, true)
	stage.fire(21, eye, aim, arms.muzzle(), player)
	_expect("nor anybody with the toy", stage.criticals == crowned)
	await _wait(0.2)

	print("against the player")
	player.health = 80.0
	player.armour = 0.0
	foe.health = 40.0
	foe.full = 80.0
	hud._message_left = 0.0
	player._shake = 0.0
	var from := foe.eye()
	var back := (player.global_position - from).normalized()
	_luck(Stage.ENEMY_LUCK, false)
	stage.fire(15, from, back, from, foe, 0.5)
	_expect("an enemy's shot is mostly as it was", is_equal_approx(player.health, 80.0 - usual * 0.5) and stage.criticals == crowned and foe.health == 40.0, "%.0f" % player.health)
	player.health = 80.0
	_luck(Stage.ENEMY_LUCK, true)
	stage.fire(15, from, back, from, foe, 0.5)
	_expect("a lucky one hurts twice as much", is_equal_approx(player.health, 80.0 - usual * 0.5 * Stage.ENEMY_CRITICAL) and stage.criticals == crowned + 1, "%.0f" % player.health)
	_expect("heals the enemy by a tenth", is_equal_approx(foe.health, 48.0), "%.0f" % foe.health)
	_expect("and jolts the view, with no line", player._shake > 0.0 and hud._message_left <= 0.0)
	_expect("an enemy is lucky less often, and less hard", Stage.ENEMY_LUCK < Stage.LUCK * 0.5 and Stage.ENEMY_CRITICAL < Stage.CRITICAL)
	var worst := 0.0
	for id: int in Arms.table:
		if not Arms.of(id).mech:
			worst = maxf(worst, Arms.of(id).damage * Arms.of(id).get("pellets", 1) * 0.5 * Stage.ENEMY_CRITICAL)
	_expect("no lucky hit kills who is whole and armoured, on foot", worst < 150.0, "%.0f at the worst" % worst)

	print("how often")
	var hits := 0
	stage.luck.seed = 99
	for i in 20000:
		hits += int(stage.critical(player, 15))
	_expect("about one pull in twenty-five of the player's", absf(hits / 20000.0 - Stage.LUCK) < 0.006, "%.1f in a hundred" % (hits / 200.0))
	hits = 0
	for i in 20000:
		hits += int(stage.critical(foe, 15))
	_expect("and three in two hundred of an enemy's", absf(hits / 20000.0 - Stage.ENEMY_LUCK) < 0.004, "%.1f in a hundred" % (hits / 200.0))

	print("switched off")
	Settings.values.critical_hits = false
	foe.health = 1e6
	player.health = 50.0
	crowned = stage.criticals
	_luck(Stage.LUCK, true)
	dice.seed = stage.luck.seed
	stage.fire(15, eye, aim, arms.muzzle(), player)
	_expect("without the switch no hit is lucky and no dice are thrown", is_equal_approx(1e6 - foe.health, usual) and stage.criticals == crowned and player.health == 50.0 and is_equal_approx(stage.luck.randf(), dice.randf()))
	Settings.values.critical_hits = true
	Settings.values.hit_places = true
	await _clear()

func _put_right() -> void:
	print("put right")
	Settings.values.critical_hits = false
	player.most = 100.0
	player.health = 100.0
	player.armour = 0.0
	var sam := _place({"class": "Samantha", "Filename": "Models\\Characters\\Samantha.abc", "WeaponId": 1.0}, 6.0)
	_expect("Samantha is as strong on foot as in her mech", sam != null and sam.full == 700.0 and not sam.machine, "%.0f" % (sam.full if sam else 0.0))
	if sam:
		sam.queue_free()
	await _wait(0.2)

	# Who may see all round, and who may not.
	var open := _open_view()
	var gap := minf(open - 1.5, 8.0)
	var keen := _place({"VisibleRange": Fighter.WATCHFUL}, gap, -0.8)
	var usual := _place({"VisibleRange": 2000.0, "HearingRange": 100.0}, gap, 0.8)
	keen._o["HearingRange"] = 100.0
	keen._hearing = 100.0 * Fighter.UNIT
	for one: Fighter in [keen, usual]:
		one.global_rotation.y = player.global_rotation.y # its back to the player
		one._yaw = one.global_rotation.y
	_expect("both stand with their backs to the player, in plain view", gap > 4.0 and stage.can_see(keen.eye(), player.global_position) and stage.can_see(usual.eye(), player.global_position) and (-keen.global_basis.z).dot((player.global_position - keen.global_position).normalized()) < -0.9, "%.0f m" % gap)
	await _wait(1.0)
	_expect("who was given the whole place to watch notices the player behind", keen.mood == Fighter.Mood.FIGHT and keen.target == player)
	_expect("anybody else does not", usual.mood == Fighter.Mood.IDLE)
	await _clear()

	# A full-size mech among people on foot.
	var foe := _place({}, 5.0)
	foe.set_physics_process(false)
	foe._aim = 0.0
	foe.target = player
	await _wait(0.2)
	var whole: float = Arms.of(15).damage * 0.5
	foe._shoot()
	_expect("an enemy's shot does half the weapon's harm", is_equal_approx(100.0 - player.health, whole), "%.1f" % (100.0 - player.health))
	player.health = 100.0
	foe._size = 5.0
	foe._shoot()
	_expect("a giant's does a good third of that to the player on foot", not stage.mechs and is_equal_approx(100.0 - player.health, whole * Fighter.GIANT_HARM), "%.1f" % (100.0 - player.health))
	player.health = 100.0
	stage.mechs = true
	foe._shoot()
	_expect("and all of it among mechs", is_equal_approx(100.0 - player.health, whole))
	stage.mechs = false
	player.health = 100.0
	await _clear()

	print("the F key")
	Player.may_fly = false
	_key(KEY_F)
	await _wait(0.1)
	_expect("F does nothing in a game", not player.flying)
	Player.may_fly = true
	_key(KEY_F)
	await _wait(0.1)
	_expect("it lets go of the ground when the game was started with --fly", player.flying)
	_key(KEY_F)
	await _wait(0.1)
	_expect("and takes it again", not player.flying)
	Player.may_fly = false
	Settings.values.critical_hits = true

## One of the level's own characters as its file describes it, set on open
## ground before the player and facing the player, with none of its scenes.
func _cast(called: String, ahead: float, aside := 0.0) -> Fighter:
	for found: Dictionary in world.objects:
		if str(found.get("Name", "")) == called and found.has("VisibleRange"):
			return _stand(found, ahead, aside)
	return null

## The same for a character whose description is at hand.
func _stand(found: Dictionary, ahead: float, aside := 0.0) -> Fighter:
	var o := found.duplicate()
	for key: String in o.keys():
		if (key.contains("Trigger") or key.contains("Message")) and o[key] is String:
			o[key] = ""
	o["Name"] = "one of the cast"
	var one := Fighter.new()
	if not one.setup(o, stage):
		return null
	stage.add_child(one)
	one.global_position = _spot(ahead, aside) + Vector3.UP * one.half.y
	one.global_rotation.y = player.global_rotation.y + PI
	one.settle(stage)
	one.set_physics_process(false) # it stands where it was put and does only what it is told
	return one

## What the player has lost of health and armour since the last look. Both are made whole again.
func _lost() -> float:
	var lost := (player.most - player.health) + (1000.0 - player.armour)
	player.health = player.most
	player.armour = 1000.0
	return lost

## Walks the mech straight on for a while. Returns how far it rose on the way.
func _walk_on(seconds: float) -> float:
	var level := player.global_position.y
	var rose := 0.0
	Input.action_press("move_forward")
	for i in roundi(seconds * 60.0):
		await physics_frame
		rose = maxf(rose, player.global_position.y - level)
	Input.action_release("move_forward")
	await _wait(0.3)
	return rose

## True for whoever has fallen. A machine that is destroyed is gone at once.
func _dead(one: Variant) -> bool: # not a Fighter by type: what is gone cannot be handed over as one
	return not is_instance_valid(one) or one.mood == Fighter.Mood.DEAD

func _among_mechs() -> void:
	print("small things beside a mech")
	await _load("01_AMBUSH")
	Settings.values.critical_hits = false
	Settings.values.blast_force = false # nobody is thrown about between two looks
	_expect("the first level is fought in a mech", stage.mechs)
	_expect("which sets out with 200 pulse rounds, twice what comes with a rifle", player.arsenal.owned.get(0) == Arsenal.MECH_ROUNDS and Arsenal.MECH_ROUNDS == 200 and Arms.of(0).ammo == 100, str(player.arsenal.owned.get(0)))
	_expect("a Juggernaut's shell bursts small, about as far as a pulse round", Arms.of(5).blast <= 100.0 and Arms.of(5).blast < Arms.of(3).blast and Arms.of(5).blast >= Arms.of(0).blast)
	_expect("the level holds nothing to pick up, so that is all there is", world.objects.all(func(o: Dictionary) -> bool: return not str(o.get("class", "")).contains("Powerup")))
	_lost()

	# What a small tank does to the mech, by how hard the game was chosen to be.
	var tank := _cast("cspar2", 8.0)
	_expect("the level's tank is a small machine with a Juggernaut", tank != null and tank._size < 1.0 and tank.machine and tank.arm == 5 and tank.full == 500.0)
	tank._aim = 0.0
	tank.target = player
	var whole: float = Arms.of(5).damage * 0.5
	for step: int in [Settings.NORMAL, 0, 2, 3]:
		Settings.values.difficulty = step
		_lost()
		tank._shoot()
		await _wait(0.6)
		var lost := _lost()
		var due: float = whole * Fighter.SMALL_COUNTS * Settings.HITS[step]
		_expect("on %s its shell takes %.0f from the mech" % [Settings.DIFFICULTY[step], due], is_equal_approx(lost, due), "%.1f" % lost)
	_expect("which is half a mech's own on Normal, less on Easy and more above", Fighter.SMALL_COUNTS == 0.5 and Settings.HITS[0] < 1.0 and Settings.HITS[2] > 1.0 and Settings.HITS[3] > Settings.HITS[2])
	Settings.values.difficulty = 7
	_expect("a number from a damaged settings file counts as the hardest there is", Settings.hits() == Settings.HITS[3] and Settings.tough() == Settings.TOUGH[3])
	Settings.values.difficulty = Settings.NORMAL

	# What an enemy takes, by how hard the game was chosen to be: the pistol's 18 in the chest of a trooper
	# with 80, counted as it was in the original.
	var shots := []
	for step: int in [0, Settings.NORMAL, 2, 3]:
		Settings.values.difficulty = step
		var shot_at := _place({}, 6.0, 3.0)
		shot_at.set_physics_process(false)
		var count := 0
		while not _dead(shot_at) and count < 30:
			shot_at.struck(Arms.of(13).damage, _at(shot_at, 0.6), player)
			count += 1
		shots.append(count)
		shot_at.queue_free()
		await _wait(0.1)
	_expect("a trooper falls to 2 pistol shots in the chest on Easy, 5 on Normal, 8 on Hard and 11 on Madness", shots == [2, 5, 8, 11], str(shots))
	_expect("which is less than Normal's strength on Easy and more above", Settings.TOUGH[0] < 1.0 and Settings.TOUGH[2] > 1.0 and Settings.TOUGH[3] > Settings.TOUGH[2])
	var enemy := _place({}, 6.0, 3.0) # the hardest step is still chosen
	enemy.set_physics_process(false)
	var friend := _place({"class": "UCA_Trooper"}, 6.0, -3.0)
	friend.set_physics_process(false)
	enemy.hurt(24.0, enemy.global_position, player)
	_expect("on Madness a hit of the player's takes 2.4 times less from an enemy", is_equal_approx(enemy.full - enemy.health, 10.0), "%.1f" % (enemy.full - enemy.health))
	enemy.health = enemy.full
	enemy.hurt(24.0, enemy.global_position, friend)
	_expect("and so does a hit of anybody else's", is_equal_approx(enemy.full - enemy.health, 10.0), "%.1f" % (enemy.full - enemy.health))
	enemy.health = enemy.full
	enemy.hurt(24.0, enemy.global_position, null)
	_expect("what a script or a hazard does stays what the level says", is_equal_approx(enemy.full - enemy.health, 24.0), "%.1f" % (enemy.full - enemy.health))
	friend.hurt(24.0, friend.global_position, player)
	_expect("and one of the player's own side takes a hit as it is", is_equal_approx(friend.full - friend.health, 24.0), "%.1f" % (friend.full - friend.health))
	tank.hurt(60.0, tank.global_position, player)
	_expect("a small tank takes twice a pulse round's 60, and 2.4 times less of that", is_equal_approx(tank.full - tank.health, 50.0), "%.1f" % (tank.full - tank.health))
	tank.health = tank.full
	var trodden := _cast("ctroop1", 6.0, 6.0)
	trodden.crushed(player)
	_expect("whoever a mech treads down still dies of it", _dead(trodden))
	for one: Variant in [enemy, friend, trodden]:
		if is_instance_valid(one):
			one.queue_free()
	await _wait(0.2)
	Settings.values.difficulty = Settings.NORMAL

	# What it takes.
	var big := _place({}, 6.0, 3.0) # a full-size body: nothing says "Small"
	big.set_physics_process(false)
	var small := _cast("ctroop1", 6.0, -3.0)
	_expect("the level's trooper is a person a fifth the size", small != null and small._size < 1.0 and not small.machine and small.full == 80.0)
	tank.hurt(60.0, tank.global_position, player)
	_expect("a pulse round of the mech's takes twice its 60 from the tank", is_equal_approx(tank.full - tank.health, 120.0), "%.0f" % (tank.full - tank.health))
	tank.health = tank.full
	tank.hurt(60.0, tank.global_position, big)
	_expect("so does any full-size body's", is_equal_approx(tank.full - tank.health, 120.0))
	tank.health = tank.full
	tank.hurt(60.0, tank.global_position, small)
	_expect("another small body's takes the 60", is_equal_approx(tank.full - tank.health, 60.0))
	tank.health = tank.full
	tank.hurt(60.0, tank.global_position, null)
	_expect("and so does harm that comes from nobody", is_equal_approx(tank.full - tank.health, 60.0))
	tank.health = tank.full
	var before: float = big.health
	big.hurt(20.0, big.global_position, player)
	_expect("a full-size body takes what it took before", is_equal_approx(before - big.health, 20.0))
	small.target = big
	small._aim = 0.0
	before = big.health + big.armour
	small._shoot()
	await _wait(0.8)
	_expect("a small body's shot does half to a full-size one that is not the player, too", big.health + big.armour < before and before - (big.health + big.armour) <= Arms.of(small.arm).damage * 0.5 * Fighter.SMALL_COUNTS + 0.01, "%.1f" % (before - (big.health + big.armour)))
	big.queue_free()
	small.queue_free()
	await _wait(0.2)

	# The pulse rifle on the tank.
	_lost()
	var fired: int = player.arsenal.shots
	var to: Vector3 = tank.global_position - player.camera.global_position
	player.rotation.y = atan2(-to.x, -to.z)
	player.camera.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	Input.action_press("fire")
	var took := 0.0
	while took < 6.0 and not _dead(tank):
		await physics_frame
		took += 1.0 / 60.0
	Input.action_release("fire")
	_expect("the pulse rifle destroys the tank with five or six rounds", _dead(tank) and player.arsenal.shots - fired >= 5 and player.arsenal.shots - fired <= 6, "%d rounds, %.1f s" % [player.arsenal.shots - fired, took])
	player.rotation.y = atan2(-to.x, -to.z)
	player.camera.rotation.x = 0.0
	await _clear()

	# A full-size mech is what it was.
	var mech := _cast("judy", 8.0)
	_expect("the level's enemy mech is full size", mech != null and mech._size == 1.0 and mech.machine)
	mech._aim = 0.0
	mech.target = player
	_lost()
	mech._shoot()
	await _wait(0.6)
	var by_mech := _lost()
	_expect("its shot does half the weapon's harm, as before", is_equal_approx(by_mech, Arms.of(mech.arm).damage * 0.5), "%.1f" % by_mech)
	mech.hurt(60.0, mech.global_position, player)
	_expect("and it takes a pulse round's 60 and no more", is_equal_approx(mech.full + maxf(mech._o.get("ArmorPoints", 0.0), 0.0) - mech.health - mech.armour, 60.0))
	_expect("neither it nor a small tank is trodden down", not mech.underfoot())
	await _clear()

	# Under a mech's feet.
	print("trodden down")
	var from := player.global_position
	for on: bool in [false, true]:
		Settings.values.trample = on
		player.global_position = from
		player.velocity = Vector3.ZERO
		await _wait(0.2)
		var man := _cast("ctroop1", 3.0)
		var rose: float = await _walk_on(0.7)
		var past := player.global_position.distance_to(from) > 3.6
		if on:
			_expect("with the switch on, the mech treads the trooper in its way down", past and _dead(man), "%.1f m" % player.global_position.distance_to(from))
			_expect("before it meets him: it climbs nothing", rose < 0.05, "%.2f m" % rose)
		else:
			_expect("with the switch off, the mech climbs over him as over a stone", past and rose > 0.2, "%.2f m" % rose)
			_expect("and he lives", not _dead(man) and is_equal_approx(man.health, man.full))
		man.queue_free()
		await _wait(0.1)
	player.global_position = from
	player.velocity = Vector3.ZERO
	await _wait(0.2)
	var near := _cast("ctroop1", 0.6)
	await _wait(0.6)
	_expect("a mech that stands still treads on nobody at its feet", not _dead(near) and player.global_position.distance_to(from) < 0.3)
	near.queue_free()
	var behind := _cast("ctroop1", -0.62)
	var aside := _cast("ctroop1", 1.5, 1.6)
	await _walk_on(0.5)
	_expect("nor on who is left behind or stands beside its way", not _dead(behind) and not _dead(aside))
	await _clear()
	player.global_position = from
	player.velocity = Vector3.ZERO
	await _wait(0.2)
	var fence := _wall(_spot(0.7), Vector3(3.0, 1.0, 0.1), player.global_rotation.y) # a thin wall the mech walks into
	var beyond := _cast("ctroop1", 0.87)
	var moved: float = player.global_position.distance_to(from)
	await _walk_on(0.5)
	moved = player.global_position.distance_to(from)
	_expect("nor on who stands behind a wall it walks into", not _dead(beyond) and moved < 0.6, "%.2f m" % moved)
	fence.queue_free()
	await _clear()
	player.global_position = from
	player.velocity = Vector3.ZERO
	await _wait(0.2)
	var machine := _cast("cspar2", 3.0)
	_expect("a small tank is not somebody to tread down", machine != null and not machine.underfoot())
	await _walk_on(0.7)
	_expect("and it lives when the mech comes its way", not _dead(machine) and is_equal_approx(machine.health, machine.full))
	await _clear()
	player.global_position = from
	player.velocity = Vector3.ZERO
	stage.mechs = false # as on foot: nobody is a fifth the player's size there
	await _wait(0.2)
	var equal := _cast("ctroop1", 3.0)
	await _walk_on(0.7)
	_expect("on foot nobody is trodden down", not _dead(equal))
	stage.mechs = true
	Settings.values.trample = true
	Settings.values.blast_force = true
	Settings.values.critical_hits = true

## Takes a weapon in hand and looks where the view is open. Returns how far.
func _aim_with(id: int) -> float:
	player.arsenal.give_all()
	if player.arsenal.held != id:
		player.arsenal.choose(id)
		await _wait(2.5)
	var open := _open_view()
	await _wait(0.2)
	return open

func _gap_of(id: int) -> float:
	await _aim_with(id)
	return player.hud.gap()

## Everybody of that name who is in the level now and alive.
func _named(called: String) -> Array[Fighter]:
	var found: Array[Fighter] = []
	for one: Node in stage.get_children():
		if one is Fighter and not one.is_queued_for_deletion() and one.called == called and one.mood != Fighter.Mood.DEAD:
			found.append(one)
	return found

## What lies there to be picked up and is not a gun somebody dropped in falling.
func _left_behind() -> Array[Pickup]:
	var found: Array[Pickup] = []
	for one: Node in stage.get_children():
		if one is Pickup and not one.is_queued_for_deletion() and not one.dropped:
			found.append(one)
	return found

func _skin(path: String) -> Material:
	return stage.models._materials.model_material(path) if stage.has_file(path) else null

func _levels_count_on() -> void:
	print("whose side Shogo's soldiers are on")
	await _load("26_TRAM")
	Settings.values.critical_hits = false
	Settings.values.blast_force = false
	_expect("the level is walked on foot", not stage.mechs)
	var shogo := _cast("craig", 6.0)
	var theirs := world.objects.filter(func(o: Dictionary) -> bool: return str(o["class"]).begins_with("SHOGO_")).size()
	_expect("its soldiers are Shogo's, two dozen of them", shogo != null and shogo.side == "SHOGO" and shogo.kind == "Trooper" and theirs >= 24, str(theirs))
	_expect("and Shogo is the player's enemy", "SHOGO" in Fighter.BAD and not "SHOGO" in Fighter.GOOD and shogo._opposed(player))
	var uca := _place({"class": "UCA_Trooper"}, 6.0, 3.0)
	uca.set_physics_process(false)
	_expect("the UCA's own are friends still, and Shogo's are their enemies", not uca._opposed(player) and uca._opposed(shogo) and shogo._opposed(uca))
	_expect("a soldier of Shogo's wears Shogo's colours", _skin("SKINS/ENEMIES/TROOPER_SHOGO.DTX") != null and shogo.view.body.material_override == _skin("SKINS/ENEMIES/TROOPER_SHOGO.DTX"))
	uca.queue_free()

	print("what the fallen leave")
	_expect("the level gives this one first aid to leave", str(shogo._o.get("SpawnItem", "")) == "FirstAid_50")
	var where := shogo.global_position
	shogo.hurt(1e5, where, player)
	await _wait(0.3)
	var left := _left_behind()
	_expect("he falls and it lies where he stood", _dead(shogo) and left.size() == 1 and left[0].kind == "FirstAid_50" and left[0].value == "health" and left[0].amount == 50.0 and left[0].global_position.distance_to(where) < 1.5, str(left.map(func(p: Pickup) -> String: return p.kind)))
	_expect("once: it does not come back when taken", left.size() == 1 and left[0].respawn == 0.0)
	_expect("beside the rifle he dropped", stage.get_children().any(func(n: Node) -> bool: return n is Pickup and n.dropped and n.arm == 15))
	player.most = 100.0
	player.health = 30.0
	_expect("and gives the player its 50", left.size() == 1 and player.take(left[0]) and is_equal_approx(player.health, 80.0), "%.0f" % player.health)
	player.most = 1e7
	player.health = 1e7
	await _clear()
	var plain := _cast("wes", 6.0)
	_expect("another is given nothing to leave", plain != null and str(plain._o.get("SpawnItem", "")) == "")
	plain.hurt(1e5, plain.global_position, player)
	await _wait(0.3)
	_expect("and leaves his rifle and no more", _dead(plain) and _left_behind().is_empty() and stage.get_children().any(func(n: Node) -> bool: return n is Pickup and n.dropped))
	_expect("a gift a level's file misspells, \"First_Aid50\", is nothing", stage.make_thing("First_Aid50", _spot(4.0)) == null)
	await _clear()

	print("what lies in a crate")
	var crate := stage.make_thing("WeaponPowerup Ammo 10; WeaponType 14", _spot(4.0)) as Pickup
	_expect("a crate that names its weapon by number holds that weapon", crate != null and crate.arm == 14)
	_expect("with the rounds it says", crate != null and crate.ammo == 10)
	var few := stage.make_thing("MachineGunPowerup Ammo 5;", _spot(4.0, 1.0)) as Pickup
	_expect("a weapon named by its name comes with the rounds its crate says, too", few != null and few.arm == 18 and few.ammo == 5)
	var silent := stage.make_thing("MachineGunPowerup", _spot(4.0, 2.0)) as Pickup
	_expect("and with a fifth of what can be carried where the crate says nothing", silent != null and silent.arm == 18 and silent.ammo == int(Arms.of(18).most * 0.2))
	await _clear()
	var files := GameFiles.new()
	files.mount_archive(OS.get_cmdline_user_args()[0].path_join("SHOGO.REZ"))
	var depot := WorldFile.new()
	depot.parse(files.read("WORLDS/15_DEPOT.DAT"))
	var crates := 0
	var right := 0
	for o: Dictionary in depot.objects:
		for key: String in o:
			if not (o[key] is String and str(o[key]).begins_with("WeaponPowerup ")):
				continue
			crates += 1
			var said := {}
			for order in Events.orders(str(o[key]).split(" ", false, 1)[1]):
				said[order[0]] = int(order[1])
			var gift := stage.make_thing(o[key], _spot(4.0)) as Pickup
			if gift and gift.arm == said.get("weapontype", -1) and gift.ammo == said.get("ammo", -1):
				right += 1
			if gift:
				gift.free()
	_expect("each of the depot's crates of that kind holds its weapon and its rounds", crates >= 20 and right == crates, "%d of %d" % [right, crates])

	print("a tank's shell and somebody on foot")
	await _load("12_COMM3")
	var tank: Fighter = null
	for o: Dictionary in world.objects:
		if str(o["class"]) == "FALLEN_Ruin150":
			tank = _stand(o, 10.0)
			break
	_expect("the tank in the yard is full size and fires a Juggernaut, at somebody on foot", tank != null and tank._size == 1.0 and tank.machine and tank.arm == 5 and not stage.mechs)
	tank._aim = 0.0
	tank.target = player
	player.armour = 0.0
	var before := player.health
	tank._shoot()
	await _wait(0.8)
	var due: float = Arms.of(5).damage * 0.5 * Fighter.GIANT_HARM
	_expect("its shell takes %.0f, what a mech's weapon does to a body on foot" % due, is_equal_approx(before - player.health, due), "%.1f" % (before - player.health))
	_expect("which whoever is whole lives through; at full strength it killed through health and armour", due < 100.0 and Arms.of(5).damage * 0.5 > 150.0)
	tank.queue_free()
	var man := _place({}, 8.0)
	man.set_physics_process(false)
	man._aim = 0.0
	man.target = player
	before = player.health
	man._shoot()
	await _wait(0.6)
	_expect("a soldier's rifle does what it did", is_equal_approx(before - player.health, Arms.of(15).damage * 0.5), "%.1f" % (before - player.health))

	print("the man in the last mech")
	await _load("36_KATO_CENTER", true)
	var gone: Array[String] = []
	stage.leaving.connect(func(level: String, _start: String, _briefing: String) -> void: gone.append(level))
	var found := _named("ryo")
	var mech: Fighter = found[0] if found.size() == 1 else null
	_expect("Ryo waits in an Enforcer five times a man's size, with 10000 and 10000", mech != null and mech.kind == "Enforcer" and mech._size == 5.0 and mech.full == 10000.0 and mech.armour == 10000.0)
	if mech == null:
		return
	_expect("in Shogo's colours, not the player's", _skin("SKINS/ENEMIES/ENFORCER_SHOGO.DTX") != null and mech.view.body.material_override == _skin("SKINS/ENEMIES/ENFORCER_SHOGO.DTX"))
	where = mech.global_position
	mech.hurt(1e6, where, player)
	await _wait(0.5)
	found = _named("ryo")
	var pilot: Fighter = found[0] if found.size() == 1 else null
	_expect("when it falls he stands there himself", pilot != null and pilot != mech and pilot.kind == "Ryo" and pilot._size == 1.0 and pilot.global_position.distance_to(where) < 8.0)
	if pilot == null:
		return
	_expect("with the 2000 and 1000 the level gives him", pilot.full == 2000.0 and pilot.armour == 1000.0, "%.0f %.0f" % [pilot.full, pilot.armour])
	_expect("the level is not over yet", gone.is_empty())
	pilot.hurt(1e6, pilot.global_position, player)
	await _wait(17.0)
	_expect("his death ends it: the way to the last scene opens", gone == ["end"], str(gone))

	await _load("37_GABRIEL", true)
	found = _named("tenma3")
	mech = found[0] if found.size() == 1 else null
	_expect("in the other ending he sits in a Tenma with 10000 and 10000, among mechs", mech != null and mech.kind == "Tenma" and mech.full == 10000.0 and mech.armour == 10000.0 and stage.mechs)
	if mech == null:
		return
	where = mech.global_position
	mech.hurt(1e6, where, player)
	await _wait(0.5)
	found = _named("ryo")
	pilot = found[0] if found.size() == 1 else null
	_expect("and climbs out a fifth the size of the mechs, with 1000 and 2000", pilot != null and pilot.kind == "Ryo" and pilot._size == Stage.SMALL and pilot.full == 1000.0 and pilot.armour == 2000.0)
	if pilot == null:
		return
	_expect("without a weapon, as the level says", pilot.arm == Arms.NONE)
	await _wait(1.5)
	_expect("the level tells him to retreat, and he runs", pilot.mood == Fighter.Mood.PANIC)
	# He climbed out against the wall of the place. Another like him, in the open, shows which way that is.
	var item := ""
	for o: Dictionary in world.objects:
		if str(o.get("Name", "")) == "tenma3":
			item = str(o.get("SpawnItem", ""))
	var other := stage.make_thing(item.replace("Name ryo", "Name another").replace("ryodead", ""), _spot(5.0) + Vector3.UP * 0.3) as Fighter
	_expect("another like him can be made from the level's own words", other != null and other.kind == "Ryo" and other._size == Stage.SMALL)
	if other:
		other.receive("Script;SetState RETREATING;", null)
		await _wait(0.3)
		var apart := other.global_position.distance_to(player.global_position)
		await _wait(4.0)
		_expect("away from the player", other.mood == Fighter.Mood.PANIC and other.global_position.distance_to(player.global_position) > apart + 1.0, "%.1f m to %.1f m" % [apart, other.global_position.distance_to(player.global_position)])
		other.queue_free()
	_expect("who is told to stomp on him", stage.story.objectives.get(1151) == false and stage.texts.line(1151.0).begins_with("Stomp on that little maggot"), str(stage.story.objectives))
	_expect("nobody else has come yet", _named("toshiro").is_empty())
	pilot.hurt(1e6, pilot.global_position, player)
	await _wait(5.0)
	_expect("his death starts the last scene, in which Toshiro arrives", _named("toshiro").size() == 1)
	Settings.values.blast_force = true
	Settings.values.critical_hits = true

## Waits for a level of the whole game to be played and returns its player, who is not the one that left.
func _playing(not_this: int) -> Player:
	for i in 6000:
		await process_frame
		for one in get_nodes_in_group("player"):
			if one is Player and one.get_instance_id() != not_this and not one.is_queued_for_deletion() and one.hud and one.stage:
				await _wait(0.3)
				return one
	return null

## Leaves the level as through its exit. Returns the player of the next.
func _go(from: Player, level: String) -> Player:
	var id := from.get_instance_id()
	from.stage.leaving.emit(level, "", "")
	return await _playing(id)

func _two_bodies() -> void:
	print("weapons wait with their body")
	for old: Node in [player, stage, builder]:
		if old:
			old.queue_free()
	player = null
	stage = null
	builder = null
	await _wait(0.2)
	# Settings and progress of this run alone, and no program that enlarges textures.
	var own: Array[String] = ["user://test_settings_game_%d.cfg" % OS.get_process_id(), "user://test_progress_game_%d.cfg" % OS.get_process_id()]
	Settings.place = own[0]
	Progress.place = own[1]
	Enlarger.root = ProjectSettings.globalize_path("user://test_enlarged")
	var main_script: GDScript = load("res://main.gd")
	main_script.journey = {"level": "08_AIRSHAFTS", "start": "", "briefing": "", "bag": {}, "story": {}}
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main # leaving a level loads the next, as in the game
	var mech := await _playing(0)
	_expect("the way starts in a mech with its pulse rifle", mech != null and mech.most >= 1000.0 and mech.arsenal.owned == {10: -1, 0: Arsenal.MECH_ROUNDS})
	if mech == null:
		return
	mech.arsenal.add(3, 7) # a Bullgut found on the way
	await _wait(3.0)
	mech.arsenal.owned[0] = 3 # the rifle all but empty
	mech.health = 400.0
	mech.armour = 100.0
	var foot := await _go(mech, "09_COMM1")
	_expect("on foot in the next level the player is whole", foot != null and foot.most < 1000.0 and foot.health == 100.0 and foot.armour == 50.0)
	if foot == null:
		return
	_expect("and has what somebody on foot starts with, nothing of the mech's", foot.arsenal.owned == {20: -1, 13: 50}, str(foot.arsenal.owned))
	foot.arsenal.add(14, 7)
	await _wait(3.0)
	foot.health = 40.0
	foot.armour = 20.0
	foot = await _go(foot, "10_COMM2")
	_expect("from one level on foot to the next, health and armour go along", foot != null and foot.health == 40.0 and foot.armour == 20.0)
	if foot == null:
		return
	_expect("and so does the shotgun, in hand", foot.arsenal.owned.get(14) == 7 and foot.arsenal.held == 14, str(foot.arsenal.owned))
	foot.health = 10.0
	mech = await _go(foot, "14_MARITROPA1")
	_expect("back in the mech, the mech is whole", mech != null and mech.most >= 1000.0 and mech.health == 1000.0 and mech.armour == 1000.0)
	if mech == null:
		return
	_expect("the Bullgut is the mech's still, with its seven missiles, and in hand", mech.arsenal.owned.get(3) == 7 and mech.arsenal.held == 3, str(mech.arsenal.owned))
	_expect("the rifle is not handed back emptier than a fresh mech's", mech.arsenal.owned.get(0) == Arsenal.MECH_ROUNDS)
	_expect("and nothing carried on foot came along", not mech.arsenal.owned.has(14) and not mech.arsenal.owned.has(13))
	foot = await _go(mech, "15_DEPOT")
	_expect("on foot again, and whole again", foot != null and foot.most < 1000.0 and foot.health == 100.0 and foot.armour == 50.0)
	if foot == null:
		return
	_expect("with the shotgun and its seven shells, and nothing of the mech's", foot.arsenal.owned.get(14) == 7 and not foot.arsenal.owned.has(3), str(foot.arsenal.owned))
	var left: Dictionary = main_script.journey.get("left", {})
	_expect("what each body was left with goes along from level to level", left.has("mech") and left.has("foot") and left.get("mech", {}).get("owned", {}).get(3) == 7)
	Progress.keep(main_script.journey.duplicate(true), "Depot")
	var back := Progress.journey("15_DEPOT")
	_expect("and a kept game brings it back from its file", back.get("left", {}).get("mech", {}).get("owned", {}).get(3, 0) == 7 and back.get("left", {}).get("foot", {}).get("owned", {}).get(14, 0) == 7, str(back.get("left", {})))
	var as_it_was: Dictionary = foot.arsenal.owned.duplicate()
	foot.unpack({"mech": true, "health": 5.0, "armour": 5.0, "owned": {3: 1}, "held": 3, "last": -1})
	_expect("a game kept before this one, which knows of nothing left behind, starts its level as it did", foot.arsenal.owned == as_it_was and foot.health == 100.0 and foot.armour == 50.0)
	main_script.journey = {}
	if current_scene:
		current_scene.queue_free()
	await _wait(0.2)
	for path in own:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
