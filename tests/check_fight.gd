extends SceneTree
## Fights in the user's levels, without a screen: every weapon must fire, use
## rounds and hurt; enemies must notice, shoot and hurt back; civilians run;
## pickups give; the dead stay down. The last three parts try what went wrong in
## fights of the original and must not here.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_fight.gd -- <game folder> <part 0-10>

var stage: Stage
var player: Player
var builder: LevelBuilder
var failed := 0

func _init() -> void:
	Player.register_actions()
	seed(7)
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame

func _load(level: String, filled := true) -> void:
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
	if filled:
		stage.populate(world)
	player = Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)
	await _wait(0.5)

func _people() -> Array:
	return stage.get_children().filter(func(c: Node) -> bool: return c is Fighter and not c.is_queued_for_deletion())

## Puts one character on open ground in front of the player.
func _place(what: Dictionary, ahead: float) -> Fighter:
	var one := Fighter.new()
	var o := {"class": "CMC_Trooper", "Filename": "models\\enemies\\onfoot\\trooper.abc", "Skin": "", "WeaponId": 15.0, "VisibleRange": 2000.0, "HearingRange": 800.0, "HitPoints": -1.0, "Marksmanship": 3.0}
	o.merge(what, true)
	if not one.setup(o, stage):
		return null
	stage.add_child(one)
	one.global_position = stage.floor_below(player.global_position - player.global_basis.z * ahead) + Vector3.UP * one.half.y
	one.global_rotation.y = player.global_rotation.y + PI
	one.settle(stage)
	return one

func _aim(at: Vector3) -> void:
	var way := at - player.camera.global_position
	player.rotation.y = atan2(-way.x, -way.z)
	player.camera.rotation.x = atan2(way.y, Vector2(way.x, way.z).length())

func _weapons(level: String, ids: Array, target: Dictionary) -> void:
	await _load(level, false)
	player.arsenal.give_all()
	for id: int in ids:
		var blade: bool = Arms.of(id).kind == "blade"
		var foe := _place(target, 1.6 if blade or Arms.of(id).get("reach", 999.0) < 200.0 else 7.0)
		foe.health = 100000.0
		foe.armour = 0.0
		foe.set_physics_process(false) # stands still
		await _wait(0.1)
		player.arsenal.choose(id)
		await _wait(1.6)
		var before := player.arsenal.rounds()
		var shots := player.arsenal.shots
		_aim(foe.global_position)
		Input.action_press("fire")
		await _wait(1.0)
		Input.action_release("fire")
		await _wait(3.2)
		var fired := player.arsenal.shots - shots
		var used := before - player.arsenal.rounds()
		_expect(Arms.of(id).name, player.arsenal.held == id and fired > 0 and foe.health < 100000.0 and (used == fired or before < 0),
			"%d shots in a second, %d rounds used, %.0f damage, own health %.0f" % [fired, used, 100000.0 - foe.health, player.health])
		foe.free()
		player.health = player.most
		await _wait(0.1)

func _run() -> void:
	var part := int(OS.get_cmdline_user_args()[1])
	match part:
		0: await _weapons("MULTI/OF_SEC1", [20, 13, 14, 18, 15], {})
		1: await _weapons("MULTI/OF_SEC1", [16, 17, 19, 21], {})
		2: await _weapons("06_ENTRANCE", [10, 0, 1, 2, 3], {"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 0.0})
		3: await _weapons("06_ENTRANCE", [4, 5, 6, 8], {"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 0.0})
		4:
			await _load("MULTI/OF_SEC1", false)
			var hits := []
			for i in 6:
				var foe := _place({}, 5.0)
				foe.set_physics_process(false)
				var n := 0
				while foe.health > 0.0 and n < 20:
					foe.hurt(Arms.of(13).damage, foe.global_position, player)
					n += 1
				hits.append(n)
				foe.free()
			_expect("a trooper falls to 4 or 5 pistol hits", hits.all(func(n: int) -> bool: return n in [4, 5]), str(hits))
			var foe := _place({}, 8.0)
			var full := player.health + player.armour
			await _wait(8.0)
			_expect("a trooper notices, shoots and hurts", foe.shots > 0 and player.health + player.armour < full, "%d shots, health %.0f, armour %.0f" % [foe.shots, player.health, player.armour])
			var from := foe.global_position
			player.health = 0.0
			var shots := foe.shots
			await _wait(3.0)
			_expect("nobody shoots the dead for long", foe.shots - shots <= 3, "%d shots" % (foe.shots - shots))
			player.health = 100.0
			foe.hurt(500.0, player.global_position, player)
			await _wait(3.0)
			_expect("the dead lie down", foe.mood == Fighter.Mood.DEAD and foe.view.player.current_animation == "" or not foe.view.player.is_playing(), "moved %.1f m" % from.distance_to(foe.global_position))
			var low := INF
			for i in foe.view.bones.get_bone_count():
				low = minf(low, (foe.view.bones.global_transform * foe.view.bones.get_bone_global_pose(i)).origin.y)
			var ground := stage.floor_below(foe.global_position).y
			_expect("on the floor", low - ground < 0.35 and low - ground > -0.35, "%.2f m above it" % (low - ground))
		5:
			await _load("MULTI/OF_SEC1", false)
			var one := _place({"class": "BYSTANDER_Civilian1", "Filename": "models\\enemies\\onfoot\\civilian1a.abc", "WeaponId": 50.0}, 5.0)
			await _wait(0.5)
			var from := one.global_position
			player.arsenal.choose(13)
			_aim(one.global_position + Vector3(3, 2, 0))
			Input.action_press("fire")
			await _wait(0.3)
			Input.action_release("fire")
			await _wait(3.0)
			_expect("a civilian runs from shots", one.mood == Fighter.Mood.PANIC and from.distance_to(one.global_position) > 2.0, "%.1f m" % from.distance_to(one.global_position))
			one._idle() # calm again, then meets whoever hurt them
			one._angry[player] = true
			one._notice(player)
			_expect("an unarmed person never fights", one.mood == Fighter.Mood.PANIC)
			await _wait(1.0)
			var odd := _place({"class": "FALLEN_Assassin", "Filename": "models\\enemies\\mca\\assassin.abc", "WeaponId": 7.0}, 9.0)
			_expect("an unknown weapon number gives the usual weapon", odd != null and odd.arm == 3, str(odd.arm) if odd else "not built")
			_expect("and does not shoot", one.shots == 0)
			player.health = 40.0
			player.armour = 0.0
			for gift: Dictionary in [{"class": "FirstAid_25"}, {"class": "BodyArmor_50"}, {"class": "ShotgunPowerup", "WeaponType": 14.0, "Ammo": 10.0}]:
				var g := Pickup.new()
				_expect("a pickup is made", g.setup(gift, stage), gift["class"])
				stage.add_child(g)
				g.global_position = player.global_position
				g.settle(stage)
				await _wait(0.4)
			_expect("health, armour and shotgun are given", player.health > 40.0 and player.armour > 0.0 and player.arsenal.owned.has(14), "%.0f, %.0f, %s" % [player.health, player.armour, player.arsenal.owned])
			var gone := _place({"class": "CMC_Trooper", "WeaponId": 19.0}, 8.0)
			gone.set_physics_process(false)
			gone.target = player
			var before := player.health
			gone._shoot()
			gone.free()
			await _wait(1.5)
			_expect("a shot still lands when its shooter is gone", player.health < before, "%.0f of %.0f" % [player.health, before])
			for other: Fighter in _people(): # whoever is left from the checks above would shoot first, and settle it by luck
				other.queue_free()
			await _wait(0.2)
			player.health = player.most
			var friend := _place({"class": "UCA_Trooper"}, 4.0)
			var foe := _place({"class": "CMC_Trooper"}, 9.0)
			await _wait(8.0)
			_expect("the two sides fight each other", friend.shots > 0 or foe.shots > 0, "%d and %d shots" % [friend.shots, foe.shots])
		6, 7:
			for level: String in [["24_CMC_SEC1", "34_ENERGY_PLANT"], ["06_ENTRANCE", "01_AMBUSH"]][part - 6]:
				await _load(level)
				var began := Time.get_ticks_msec()
				var foes := _people().filter(func(f: Fighter) -> bool: return f.hates(player))
				foes.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
				var spot := player.global_position
				for foe: Fighter in foes: # the nearest one with room to stand before it
					var way := -foe.global_basis.z * (12.0 if stage.mechs else 6.0)
					var ground := stage.floor_below(foe.global_position + way)
					if stage.ray(foe.eye(), foe.eye() + way * 1.2, foe).is_empty() and absf(ground.y - foe.global_position.y + foe.half.y) < 0.8:
						spot = foe.global_position + way
						break
				player.global_position = stage.floor_below(spot + Vector3.UP * 0.5) + Vector3.UP * (player.half_height + 0.05)
				player.reset_physics_interpolation()
				var full := player.health + player.armour
				await _wait(12.0)
				var shots := 0
				for f: Fighter in _people():
					shots += f.shots
				_expect("%s: enemies attack" % level, shots > 0 and player.health + player.armour < full, "%d shots, health %.0f, armour %.0f; 12 s took %.1f s" % [shots, player.health, player.armour, (Time.get_ticks_msec() - began) / 1000.0])
		8: # faults of the original that are put right
			await _load("MULTI/OF_SEC1", false)
			# 1. nobody is hurt by their own blast, except the player
			var foe := _place({"WeaponId": 19.0}, 6.0)
			foe.set_physics_process(false)
			foe.health = 1000.0
			stage.blast(foe.global_position + Vector3.UP * 0.1, 5.0, 100.0, foe, null)
			_expect("a fighter's own blast spares it", foe.health == 1000.0, str(foe.health))
			stage.blast(foe.global_position + Vector3.UP * 0.1, 5.0, 100.0, player, null)
			_expect("the player's blast does not", foe.health < 1000.0, str(foe.health))
			var other := _place({"WeaponId": 19.0}, 4.0)
			other.set_physics_process(false)
			other.health = 1000.0
			stage.blast(other.global_position + Vector3.UP * 0.1, 5.0, 100.0, foe, null)
			_expect("nor does another fighter's", other.health < 1000.0, str(other.health))
			# 3. a stray shot from a comrade starts no fight
			_expect("a comrade's stray shot is forgiven", not other.hates(foe) and other.mood != Fighter.Mood.FIGHT and other.health < 1000.0, "mood %d" % other.mood)
			foe._angry[other] = true
			other.hurt(5.0, other.global_position, foe)
			_expect("a shot fired on purpose is not", other.hates(foe) and other.target == foe)
			var friend := _place({"class": "UCA_Trooper"}, 5.0)
			friend.set_physics_process(false)
			friend.hurt(5.0, friend.global_position, player)
			_expect("a friend hit by the player still turns on the player", friend.hates(player))
			var enemy := _place({}, 7.0)
			enemy.set_physics_process(false)
			friend.hurt(5.0, friend.global_position, enemy)
			_expect("and one hit by an enemy on that enemy", friend.hates(enemy))
			for one: Fighter in [foe, other, friend, enemy]:
				one.free()
			await _wait(0.1)
			# all of it can be turned off in the settings
			Settings.values.bugfixes = false
			var as_it_was := _place({"WeaponId": 19.0}, 6.0)
			var beside := _place({"WeaponId": 19.0}, 4.0)
			for one: Fighter in [as_it_was, beside]:
				one.set_physics_process(false)
				one.health = 1000.0
			stage.blast(as_it_was.global_position + Vector3.UP * 0.1, 5.0, 100.0, as_it_was, null)
			_expect("without the bugfixes a fighter's own blast hurts it", as_it_was.health < 1000.0, str(as_it_was.health))
			_expect("and a comrade hit by it turns on the one who fired", beside.health < 1000.0 and beside.hates(as_it_was))
			var levels := [{"Name": "wall1", "CanDamage": true}] as Array[Dictionary]
			_expect("and no level is repaired", Repairs.apply("07_AVERNUS1", levels) == 0 and levels[0].CanDamage and Repairs.picture("SPRITES/GLOW.DTX") == "SPRITES/GLOW.DTX" and Repairs.music("informant") == "informant")
			Settings.values.bugfixes = true
			_expect("with them it is", Repairs.apply("07_AVERNUS1", levels) == 1 and not levels[0].CanDamage and Repairs.picture("SPRITES/GLOW.DTX") == "SPRITES/GLOW.SPR" and Repairs.music("informant") == "inform")
			as_it_was.free()
			beside.free()
			await _wait(0.1)
			var before := player.health + player.armour
			stage.blast(player.global_position, 5.0, 50.0, player, null)
			_expect("the player's own blast still hurts the player", player.health + player.armour < before, "%.0f of %.0f" % [player.health + player.armour, before])
			player.health = player.most
			await _wait(0.2)
			# 2. steady fire does not hold somebody still for good
			var held := _place({}, 6.0)
			held.health = 1000000.0
			player.most = 1000000.0
			player.health = 1000000.0
			var still := 0
			var flinches := 0
			var was := false
			for i in 600:
				await physics_frame
				if i % 6 == 0: # ten hits a second
					held.hurt(1.0, held.global_position, player)
				var now := held._stagger > 0.0
				still += int(now)
				flinches += int(now and not was)
				was = now
			_expect("under ten hits a second for ten seconds somebody flinches", flinches > 0, "%d times" % flinches)
			_expect("but is free for more than half of the time", still < 300, "held still for %.1f of 10 s" % (still / 60.0))
			_expect("and shoots back meanwhile", held.shots > 0, "%d shots" % held.shots)
			held.free()
		9:
			await _load("06_ENTRANCE", false)
			player.most = 1000000.0
			player.health = 1000000.0
			# 4. shot from beyond its range, it shoots back from where it stands, and then comes nearer
			var far := _place({"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 0.0, "VisibleRange": 1000.0, "HearingRange": 500.0}, 34.0)
			await _wait(1.0)
			var from := far.global_position
			_expect("an enemy 34 m away with 20 m of sight has not noticed", far.mood == Fighter.Mood.IDLE and stage.can_see(far.eye(), player.global_position), "mood %d, in view %s" % [far.mood, stage.can_see(far.eye(), player.global_position)])
			far.hurt(5.0, far.global_position, player)
			var away := from.distance_to(player.global_position)
			var fired_at := -1.0
			for i in 180:
				await physics_frame
				if fired_at < 0.0 and far.shots > 0:
					fired_at = far.global_position.distance_to(player.global_position)
			_expect("hit from there, it shoots back within three seconds", far.shots > 0, "%d shots" % far.shots)
			# It may step aside before it fires, as in any fight; it does not run up first.
			_expect("the first time from as far away as it stood", fired_at > away - 1.5, "%.1f m away when hit, %.1f m when it fired" % [away, fired_at])
			await _wait(6.0)
			var gap := far.global_position.distance_to(player.global_position)
			_expect("and then comes nearer between its bursts, but not up to the player", gap < 28.0 and gap > 6.0 and far.mood == Fighter.Mood.FIGHT, "%.1f m away after nine seconds, fires from %.1f m" % [gap, far._sight * 0.8])
			far.free()
			await _wait(0.2)
			# 5. a giant with a blade can reach
			var full := player.health
			var giant := _place({"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 9.0, "Large": true}, 14.0)
			await _wait(15.0)
			_expect("a giant with a blade comes and hits", giant.shots > 0 and player.health < full, "half %s, %d swings, the player lost %.0f, %.1f m apart" % [giant.half, giant.shots, full - player.health, giant.global_position.distance_to(player.global_position)])
			giant.free()
			await _wait(0.2)
			full = player.health
			var usual := _place({"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 9.0}, 8.0)
			await _wait(10.0)
			_expect("one of the usual size still does", usual.shots > 0 and player.health < full, "half %s, %d swings, the player lost %.0f, %.1f m apart" % [usual.half, usual.shots, full - player.health, usual.global_position.distance_to(player.global_position)])
		10:
			# whoever lost the player once must be able to fight again
			await _load("MULTI/OF_SEC1", false)
			player.most = 1000000.0
			player.health = 1000000.0
			var foe := _place({}, 8.0)
			var post := foe.global_position
			await _wait(6.0)
			_expect("a trooper fights the player in front of it", foe.shots > 0, "%d shots" % foe.shots)
			var home := player.global_position
			player.set_physics_process(false)
			player.global_position = home + Vector3.DOWN * 400.0 # out of sight, under the level
			await _wait(30.0)
			_expect("gives up when the player is gone for half a minute", foe.mood == Fighter.Mood.IDLE, "mood %d, %.1f m from its place" % [foe.mood, foe.global_position.distance_to(home)])
			var shots := foe.shots
			foe._seen_ago = 16.0 # as after a hunt that ran out of time, like Samantha's in 05_LZ_MINOTAUR
			# The trooper has come to where the player stood. The player comes back to where the trooper stood.
			player.global_position = stage.floor_below(post + Vector3.UP * 0.5) + Vector3.UP * (player.half_height + 0.05)
			player.velocity = Vector3.ZERO
			player.set_physics_process(true)
			var way := player.global_position - foe.global_position
			foe.face(player.global_position)
			foe.global_rotation.y = atan2(-way.x, -way.z)
			await _wait(0.2)
			var in_view := stage.can_see(foe.eye(), player.global_position)
			await _wait(8.0)
			_expect("and fights again when the player is back in front of it", foe.shots > shots, "%d more shots, in view %s, mood %d" % [foe.shots - shots, in_view, foe.mood])
	print("part %d: %s" % [part, "all good" if failed == 0 else "%d failed" % failed])
	quit(1 if failed else 0)
