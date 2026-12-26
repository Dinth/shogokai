extends SceneTree
## Fights in the user's levels, without a screen: every weapon must fire, use
## rounds and hurt; enemies must notice, shoot and hurt back; civilians run;
## pickups give; the dead stay down.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_fight.gd -- <game folder> <part 0-7>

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
	print("part %d: %s" % [part, "all good" if failed == 0 else "%d failed" % failed])
	quit(1 if failed else 0)
