extends SceneTree
## Checks crouching, headroom and stairs on simple test geometry.
## Usage: godot --headless --path shogokai -s tests/check_player.gd

var _failed := 0

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	root.add_child(body)

func _expect(label: String, passed: bool, detail: Variant) -> void:
	print("ok   " if passed else "FAIL ", label, " (", detail, ")")
	_failed += int(not passed)

func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame

func _spawn(at: Vector3) -> Player:
	var player := Player.new()
	player.setup(Transform3D(Basis.IDENTITY, at), "foot")
	root.add_child(player)
	return player

func _run() -> void:
	_box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	_box(Vector3(4, 1, 6), Vector3(0, 2.2, -7)) # tunnel with 1.7 m of headroom
	for i in 8:
		_box(Vector3(4, 0.32, 0.6), Vector3(10, 0.16 + i * 0.32, -4 - i * 0.6))
	var p := _spawn(Vector3(0, 1.3, 0))
	await _wait(30)
	var feet := p.global_position.y
	Input.action_press("move_forward")
	await _wait(120)
	_expect("standing player is stopped by low tunnel", p.position.z > -4.0, p.position.z)
	Input.action_press("crouch")
	await _wait(90)
	_expect("crouched player enters tunnel", p.position.z < -5.0 and p.position.z > -9.5, p.position.z)
	Input.action_release("move_forward")
	Input.action_release("crouch")
	await _wait(40)
	_expect("cannot stand up inside tunnel", p.stance < 0.9, p.stance)
	_expect("feet stay on the floor", absf(p.global_position.y - feet) < 0.05, p.global_position.y - feet)
	Input.action_press("move_forward")
	await _wait(240)
	_expect("stands up again after leaving", p.position.z < -10.0 and p.stance == 1.0, [p.position.z, p.stance])
	Input.action_release("move_forward")
	p.queue_free()
	var q := _spawn(Vector3(10, 1.3, 0))
	await _wait(30)
	Input.action_press("move_forward")
	var top := 0.0
	for i in 150:
		await physics_frame
		top = maxf(top, q.position.y)
	Input.action_release("move_forward")
	_expect("climbs 0.32 m stairs", top - feet > 2.3, top - feet)
	quit(1 if _failed else 0)
