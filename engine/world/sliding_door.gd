class_name SlidingDoor
extends AnimatableBody3D
## Doors and lifts. The level file says how each one works, in a number whose
## parts were worked out by changing it and watching the original:
##   1 opens when touched, 2 starts open, 4 and 8 stay open, 16 is a lift.
## Without the 1, only a message opens it.

const TOUCH := 0.35 ## how close counts as touching, past the body's own width
const CALL_REACH := 2.5

var home := Transform3D.IDENTITY ## where the level file puts its object
var fragile: Fragile
var asked := 0 ## messages answered, for tests
var _stage: Stage
var _o := {}
var _travel: Vector3
var _turn: Vector3 # degrees, in level axes
var _pivot: Vector3
var _open_seconds: float
var _close_seconds: float
var _delay: float
var _wait: float
var _bounds: AABB
var _amount := 0.0
var _home := 0.0
var _itself := true
var _stays := false
var _for_people := false
var _lift := false
var _always_lift := false
var _spot := Vector3.ZERO ## where it was last put; the engine shows it there one step later
var _solid := true
var _ticks := 0
var _goal := 0.0 ## the end it is heading for
var _rest := 0.0
var _empty := 0.0
var _armed := true
var _pending := 0.0 ## time left before it starts to move
var _carrier := Transform3D.IDENTITY
var _busy: AudioStreamPlayer3D
var _moving := false

func setup(model: WorldFile.Model, object: Dictionary) -> void:
	_o = object
	_travel = LevelBuilder.to_godot(object["MoveDir"].normalized() * object["MoveDist"])
	_turn = object.get("RotationAngles", Vector3.ZERO)
	_pivot = LevelBuilder.to_godot(object.get("RotationPoint", Vector3.ZERO))
	var distance := maxf(absf(object["MoveDist"]), _turn.length()) # units or degrees
	var speed: float = maxf(object.get("Speed", 100.0), 1.0)
	var closing: float = object.get("ClosingSpeed", 0.0)
	_open_seconds = clampf(distance / speed, 0.05, 30.0)
	_close_seconds = clampf(distance / closing, 0.05, 30.0) if closing > 0.0 else _open_seconds
	_delay = object.get("MoveDelay", 0.0)
	_wait = object.get("OpenWaitTime", 0.0)
	_always_lift = object["class"] == "Lift"
	_solid = object.get("Solid", true)
	_for_people = object.get("AITriggerable", false)
	var flags := int(object.get("StateFlags", 0.0))
	_itself = flags & 1 != 0
	_stays = flags & 12 != 0
	_home = 1.0 if flags & 2 else 0.0
	_goal = _home
	_amount = _home
	for i in model.points.size():
		var p := LevelBuilder.to_godot(model.points[i])
		_bounds = AABB(p, Vector3.ZERO) if i == 0 else _bounds.expand(p)
	_place()

func bind(o: Dictionary, stage: Stage, at: Vector3) -> void:
	_stage = stage
	if o.has("HitPoints"):
		fragile = Fragile.new(o, stage, self, at)

func hurt(amount: float, _at: Vector3, by: Node3D) -> void:
	if fragile:
		fragile.hurt(amount, by)

func middle() -> Vector3:
	return global_transform * _bounds.get_center()

func carry_to(place: Transform3D) -> void:
	_carrier = place * home.affine_inverse()

func receive(message: String, from: Node3D) -> void:
	for order in Events.orders(message):
		if order[0] == "trigger" or order[0] == "on":
			operate()
		elif fragile:
			fragile.receive(order, from)
		elif order[0] in ["destroy", "remove"]:
			queue_free()

## Opens a door, or closes one that starts open. A lift goes to its other end.
func operate() -> void:
	asked += 1
	var next := 1.0 - _goal if _lift else 1.0 - _home
	if next != _goal:
		_goal = next
		_pending = _delay
		_rest = 0.0

func _place() -> void:
	var eased := smoothstep(0.0, 1.0, _amount)
	var turned := LevelBuilder.to_basis(_turn * (PI / 180.0) * eased)
	var place := _carrier * Transform3D(turned, _travel * eased + _pivot - turned * _pivot)
	_spot = place.origin
	transform = place

func _physics_process(delta: float) -> void:
	_ticks += 1
	if _ticks == 3: # the level's collision can be searched from now on
		_lift = _find_lift()
	if _lift and _itself:
		_run_lift(delta)
	else:
		_run_door(delta)
	if _pending > 0.0:
		_pending -= delta
	else:
		_amount = move_toward(_amount, _goal, delta / (_open_seconds if _goal > _amount else _close_seconds))
	var before := _spot.y
	_place()
	if absf(_spot.y - before) > 0.00001:
		_take_along(before, _spot.y - before)
	if _turn != Vector3.ZERO: # a swinging door must not pin the player to a wall
		collision_layer = 0 if _amount > 0.0 and _amount < 1.0 else 1
	_make_noise()

## Moves the people who stand on top along with a part that goes up or down. On its
## way up it also picks up whoever hangs in the air above it, like the last boss.
func _take_along(from: float, rise: float) -> void:
	var here := AABB(_bounds.position + Vector3(_spot.x, from, _spot.z), _bounds.size)
	for person: Fighter in get_tree().get_nodes_in_group("people"):
		var at := person.global_position
		if at.x > here.position.x and at.x < here.end.x and at.z > here.position.z and at.z < here.end.z:
			var gap := at.y - person.half.y - here.end.y
			if rise > 0.0 and gap > -0.3 and gap < rise:
				person.lift_by(rise - gap)
			elif rise < 0.0 and absf(gap) < 0.1:
				person.lift_by(rise)

func _run_door(delta: float) -> void:
	var open := _goal != _home
	_rest = _rest + delta if _amount == _goal else 0.0
	if _itself and not open and _touched(TOUCH, _for_people):
		operate()
	elif open and not _stays and _rest >= _wait and _rest > 0.0 and not _touched(TOUCH if _itself else 0.0, true):
		_goal = _home
		_pending = 0.0
		_rest = 0.0

## Somebody is at the door, or in the doorway that it leaves free.
func _touched(near: float, people_too: bool) -> bool:
	var here := _carrier * _bounds
	for body: Node3D in get_tree().get_nodes_in_group("player"):
		if here.grow(near + _wide(body)).has_point(body.global_position):
			return true
	if people_too:
		for person: Fighter in get_tree().get_nodes_in_group("people"):
			if person.health > 0.0 and here.grow(near + person.half.x).has_point(person.global_position):
				return true
	return false

func _wide(body: Node3D) -> float:
	return body.body.radius * LevelBuilder.UNIT if body is Player else 0.4

func _make_noise() -> void:
	var moving := _amount != _goal and _pending <= 0.0
	if moving == _moving or _stage == null:
		return
	_moving = moving
	var way := "Open" if (_goal != _home) else "Close"
	var at := middle()
	var far: float = maxf(_o.get("SoundRadius", 1000.0), 100.0) * LevelBuilder.UNIT
	if moving:
		_stage.sounds.play(_o.get(way + "StartSound", ""), at, 0.0, far)
		var hum: String = _o.get(way + "BusySound", "")
		if hum != "" and _stage.sounds.has(hum):
			if _busy == null:
				_busy = AudioStreamPlayer3D.new()
				_busy.max_distance = far
				_busy.bus = "Effects"
				_busy.unit_size = SoundBox.NEAR
				add_child(_busy)
			_busy.position = _bounds.get_center()
			_busy.stream = _stage.sounds.loop(hum)
			_busy.play()
	else:
		if _busy:
			_busy.stop()
		_stage.sounds.play(_o.get(way + "StopSound", ""), at, 0.0, far)

## A lift has a floor level with its top at one end of its travel. A door has
## the floor at its bottom.
func _find_lift() -> bool:
	if not _solid or absf(_travel.y) < 0.9 * _travel.length() or _travel.length() < 1.0 or minf(_bounds.size.x, _bounds.size.z) < 1.1:
		return false
	if _always_lift:
		return true
	var space := get_world_3d().direct_space_state
	var middle_of := _bounds.get_center()
	for top: float in [_bounds.end.y, _bounds.end.y + _travel.y]:
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var spot: Vector3 = middle_of + side * (_bounds.size * 0.5 + Vector3.ONE * 0.6)
			spot.y = top + 0.8
			var ray := PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 1.2, 1, [get_rid()])
			var hit := space.intersect_ray(ray)
			if hit and hit.normal.y > 0.7 and absf(hit.position.y - top) < 0.3:
				return true
	return false

func _run_lift(delta: float) -> void:
	var top := _bounds.end.y + position.y
	var bottom := _bounds.position.y + position.y
	var idle := _amount == _goal
	_rest = _rest + delta if idle else 0.0
	var ridden := false
	var beneath := false
	var around := false
	var called := _goal
	for player: Node3D in get_tree().get_nodes_in_group("player"):
		var at := player.global_position
		var outside := maxf(absf(at.x - _bounds.get_center().x) - _bounds.size.x * 0.5, absf(at.z - _bounds.get_center().z) - _bounds.size.z * 0.5)
		if outside < 0.1 and at.y > bottom and at.y < top + 1.8: # on top or in the cabin
			ridden = true
		elif outside < 0.4 and at.y <= bottom and at.y > bottom - 60.0:
			beneath = true
		elif outside < CALL_REACH:
			var nearest := 1.0
			for end: float in [0.0, 1.0]: # its floor is its top, or a cabin's bottom
				for level: float in [_bounds.end.y, _bounds.position.y]:
					var miss := absf(at.y - 0.9 - level - _travel.y * end)
					if miss < nearest:
						nearest = miss
						around = true
						called = end
	_empty = _empty + delta if idle and not ridden else 0.0
	if _empty > 0.3:
		_armed = true
	var next := _goal
	if ridden:
		if idle and _armed and _rest >= maxf(_delay, 0.5):
			next = 1.0 - _goal
			_armed = false
	elif beneath: # never come down on somebody
		if not idle and (_goal * 2.0 - 1.0) * _travel.y < 0.0:
			next = 1.0 - _goal
	elif idle and _empty > 0.3:
		if around:
			next = called
		elif _goal != _home and not _stays and _rest >= maxf(_wait, 2.0):
			next = _home
	if next != _goal:
		_goal = next
		_rest = 0.0

## The space the closed door fills.
func bounds() -> AABB:
	return _bounds

func travel() -> Vector3:
	return _travel

func is_lift() -> bool:
	return _lift

## True for doors that open when touched, false for those that need a message.
func opens_itself() -> bool:
	return _itself

func is_open() -> bool:
	return _amount >= 1.0

func is_shut() -> bool:
	return _amount <= 0.0

func at_home() -> bool:
	return _amount == _home

## True once it has reached the end it does not start at.
func away() -> bool:
	return _amount == _goal and _goal != _home

## The end it rests at or is heading for: 0 or 1.
func end() -> float:
	return _goal

func resting() -> bool:
	return _amount == _goal

func starts_open() -> bool:
	return _home > 0.0

## Seconds it stays open for.
func open_for() -> float:
	return _wait

## True for doors that never go back by themselves.
func stays() -> bool:
	return _stays
