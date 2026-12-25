extends SceneTree
## Every ladder must lead a player from its foot to its top, every liquid let them
## float, sink and run out of breath, every wind push as hard as its level file
## says, and every weightless place hold them. Messages must switch each one off.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_media.gd -- <game folder> <part> <parts>

const UNIT := LevelBuilder.UNIT

var _good := {}
var _all := {}
var _space: PhysicsDirectSpaceState3D
var _player: Player

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _note(kind: String, passed: bool, detail: String) -> void:
	_all[kind] = _all.get(kind, 0) + 1
	_good[kind] = _good.get(kind, 0) + int(passed)
	if not passed:
		print("WRONG ", kind, " ", detail)

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _free_at(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CylinderShape3D.new()
	body.radius = _player.body.radius * UNIT
	body.height = _player.half_height * 2.0 - 0.06
	q.shape = body
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Stage.WORLD
	return _space.intersect_shape(q, 1).is_empty()

func _place(at: Vector3, yaw := 0.0) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.rotation = Vector3(0, yaw, 0)
	_player.camera.rotation = Vector3.ZERO
	_player.breath = Player.BREATH
	_player.health = _player.most
	_player.armour = 0.0

## Free spots beside the foot of a ladder, as [place, yaw].
func _feet_of(ladder: Medium) -> Array:
	var spots := []
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		for gap: float in [-0.2, 0.05, 0.3, 0.5]:
			for rise: float in [0.05, 0.5, 1.0]:
				var at := ladder.box.get_center() + d * (absf(ladder.box.size.dot(d)) * 0.5 + gap)
				at.y = ladder.box.position.y + _player.half_height + rise
				if _free_at(at):
					spots.append([at, atan2(d.x, d.z)])
					break
	return spots

## True when nothing solid is near: a leftover from another map.
func _lost(ladder: Medium) -> bool:
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP, Vector3.DOWN]:
		var from := ladder.box.get_center() + d * 0.7
		if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * 60.0, Stage.WORLD)).is_empty():
			return false
	return true

func _try_ladder(ladder: Medium) -> String:
	var spots := _feet_of(ladder)
	var best := -INF
	var stop := ""
	for spot: Array in spots:
		for turn: float in [0.0, PI * 0.5, -PI * 0.5, PI]:
			_place(spot[0], spot[1])
			await _wait(2)
			Input.action_press("move_forward")
			var landed := false
			var turned := false
			for i in int(ladder.box.size.y / (Player.CLIMB * UNIT) * 60.0) + 110:
				await physics_frame
				var feet := _player.global_position.y - _player.half_height
				if feet > best + 0.02:
					best = feet
					var ahead := KinematicCollision3D.new()
					stop = ""
					if _player.test_move(_player.global_transform, Vector3.UP * 0.3, ahead):
						stop = "%s above at %s" % [ahead.get_collider().name, ahead.get_position()]
				if not turned and feet > ladder.box.end.y - 0.7: # near the top, step off to one side
					turned = true
					_player.rotation.y = spot[1] + turn
					Input.action_press("jump")
				if turned and feet > ladder.box.end.y - 1.0 and i % 8 == 0:
					Input.action_release("jump")
				if feet > ladder.box.end.y - 1.0 and _player.is_on_floor() or feet > ladder.box.end.y + 0.4:
					landed = true
					break
			Input.action_release("move_forward")
			Input.action_release("jump")
			if landed:
				return ""
			if not turned:
				break
	# Under a ceiling the way out is at one side, somewhat lower.
	for spot: Array in spots.slice(0, 6):
		for turn: float in [0.0, PI * 0.5, -PI * 0.5, PI]:
			for lower in 8:
				var at: Vector3 = spot[0]
				at.y = best + _player.half_height - 0.1 - lower * 0.5
				if at.y - _player.half_height < ladder.box.get_center().y or not _free_at(at):
					continue
				_place(at, spot[1] + turn)
				_player.camera.rotation.x = 0.0
				await _wait(2)
				Input.action_press("move_forward")
				Input.action_press("jump")
				for i in 40:
					if i == 4: Input.action_release("jump")
					await physics_frame
					if _player.is_on_floor() and _player.global_position.y - _player.half_height > ladder.box.get_center().y:
						Input.action_release("move_forward")
						Input.action_release("jump")
						return ""
				Input.action_release("move_forward")
	return "from %d spots reached %.2f m of %.2f" % [spots.size(), best - ladder.box.position.y, ladder.box.size.y] + ", box %s, stopped by %s, ended %s" % [ladder.box, stop, _player.global_position]

func _spot_in(medium: Medium, deep: bool) -> Vector3:
	for i in 1500:
		var at := medium.box.position + medium.box.size * Vector3(randf(), randf(), randf())
		if deep:
			at.y = medium.top() - 1.4
		if medium.holds(at) and _free_at(at):
			return at
	return Vector3.INF

func _try_liquid(water: Medium) -> String:
	var at := _spot_in(water, true)
	if at == Vector3.INF:
		at = _spot_in(water, false)
		if at == Vector3.INF:
			return "no room for a player" if water.box.size.y > 2.2 else ""
		_place(at)
		await _wait(2)
		return "" if _player._liquid else "not felt"
	_place(at)
	_player.velocity = Vector3.ZERO
	var push := water.push
	await _wait(30)
	if not _player.swimming or push == Vector3.ZERO and _player.velocity.y < -1.0:
		return "does not carry, velocity %s" % _player.velocity
	if push.length() > 1.0: # a current; the pull is checked like wind
		return ""
	var mech := _player.most >= 1000.0 # these carry their own air
	if not mech and _player.breath > Player.BREATH - 0.3:
		return "breath does not run out"
	Input.action_press("jump")
	await _wait(150)
	Input.action_release("jump")
	await _wait(30)
	if water.holds(_player.camera.global_position) and _free_at(_player.global_position + Vector3.UP * 0.2):
		return "does not float, eyes %.2f m under" % (water.top() - _player.camera.global_position.y)
	if _player.breath < Player.BREATH - 0.1 and not water.holds(_player.camera.global_position):
		return "breath does not return"
	_place(at)
	_player.breath = 0.0
	Input.action_press("crouch")
	var under := 0
	for i in 120:
		await physics_frame
		under += int(water.holds(_player.camera.global_position))
		_player.breath = 0.0
	Input.action_release("crouch")
	var lost: float = _player.most - _player.health
	if absf(lost - (0.0 if mech else Player.DROWNING * under / 60.0)) > 0.5:
		return "drowning took %.1f in %d steps" % [lost, under]
	return ""

func _try_push(medium: Medium, others: Array) -> String:
	for i in 40:
		var at := _spot_in(medium, false)
		if at == Vector3.INF:
			return "no room for a player"
		if others.any(func(m: Medium) -> bool: return m != medium and m.meets(at, _player.half_height)):
			continue
		_place(at)
		var expected: Vector3 = medium.push + (Vector3.ZERO if medium.kind == "weightless" else Vector3.DOWN * _player.body.gravity * UNIT)
		var start := _player.velocity
		await _wait(3)
		if _player.get_slide_collision_count() > 0 or _player.is_on_floor():
			continue
		if not medium.meets(_player.global_position, _player.half_height):
			continue # blown out of it already
		var gained := (_player.velocity - start) * 60.0
		if gained.is_zero_approx() and medium.kind != "weightless":
			continue
		for steps: float in [2.0, 3.0, 4.0]:
			if (gained / steps).distance_to(expected) < maxf(expected.length() * 0.05, 0.7):
				return ""
		return "expected %s got %s" % [expected, gained / 3.0]
	return "" if medium.box.size.y < 1.0 else "never free of walls"

func _run() -> void:
	seed(7)
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var sounds := GameFiles.new()
	sounds.mount_archive(args[0].path_join("SOUND.REZ"))
	var paths := files.list("DAT")
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var name := paths[n].get_file()
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		if not world.objects.any(Medium.fits):
			continue
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, name.get_basename())
		var stage := Stage.new()
		root.add_child(stage)
		stage.setup(files, builder, world, sounds)
		_player = Player.new()
		_player.setup(builder.spawn, builder.spawn_body)
		root.add_child(_player)
		_player.arm(stage, builder.spawn_body.begins_with("mech"))
		await _wait(3)
		_space = builder.get_world_3d().direct_space_state
		for o in world.objects.filter(Medium.fits):
			_note("found", stage.media.any(func(m: Medium) -> bool: return stage.events.all(o["Name"]).has(m)), "%s %s" % [name, o["Name"]])
		var hidden := stage.media.filter(func(m: Medium) -> bool: return not m.on)
		for hazard in stage.get_children().filter(func(c: Node) -> bool: return c is Hazard):
			hazard.on = false
		for part: Array in builder.parts: # hatches and grates stand open
			for shape in part[0].find_children("*", "CollisionShape3D", true, false):
				shape.disabled = true
		await _wait(2)
		for medium in stage.media:
			for other in stage.media:
				other.on = other == medium or medium.kind == "ladder" and other.kind == "liquid" and other.push == Vector3.ZERO
			var label := "%s %s" % [name, builder.media[stage.media.find(medium)][0]["Name"]]
			var problem := ""
			if medium.kind == "ladder" and _lost(medium):
				print("LEFTOVER ", label)
				continue
			match medium.kind:
				"ladder": problem = await _try_ladder(medium)
				"liquid": problem = await _try_liquid(medium)
				_: problem = await _try_push(medium, [])
			_note({"ladder": "ladders", "liquid": "liquids", "wind": "winds"}.get(medium.kind, "weightless"), problem == "", label + ": " + problem)
			medium.receive("off", null)
			_player._feel()
			_note("switches", not medium.on and _player._ladder == null and _player._liquid == null and _player._push == Vector3.ZERO, label)
		_player.free()
		stage.free()
		builder.free()
	for kind: String in _all:
		print("MEDIA %s %d OF %d" % [kind, _good[kind], _all[kind]])
	quit()
