class_name Orders
extends RefCounted
## A script given to one person: where to walk, whom to face, what to do then.

const STUCK := 2.5 ## seconds without progress before other people are ignored
const LOST := 6.0 ## and before the person is put at the next place

var over := false
var gives_way := false ## the person may break off to fight
var _who: Fighter
var _stage: Stage
var _list: Array[PackedStringArray]
var _fast := false
var _aim: Node3D
var _after := ""
var _route := PackedVector3Array()
var _follow: Node3D
var _wait := 0.0
var _set_off := false
var _endless := false
var _nearest := INF
var _stuck := 0.0

func _init(who: Fighter, stage: Stage, message: String) -> void:
	_who = who
	_stage = stage
	_list = Events.orders(message)
	var first: PackedStringArray = _list.pop_front()
	# "Script" is followed by a word or a number. The number is no time after
	# which the script would end: scripts that wait five seconds on their way
	# carry a 3, and the squad that is to run the length of 01_AMBUSH carries a
	# 24. The numbers the levels use (1 2 3 4 8 9 10 11 16 18 24 25 26 40 42) are
	# sums of a few switches, and what those are the levels do not tell. Only the
	# word is understood.
	gives_way = first[1].to_lower().begins_with("inter")
	_endless = _list.any(func(o: PackedStringArray) -> bool: return o[0] == "animationstate" and o[1].to_lower() == "loop")

func step(delta: float) -> Vector3:
	if _wait > 0.0:
		_wait -= delta
		return Vector3.ZERO
	if not _route.is_empty():
		return _walk(delta)
	if is_instance_valid(_follow):
		var gap := _follow.global_position - _who.global_position
		if gap.length() < 2.5:
			_who.stand()
			_who.face(_follow.global_position)
			return Vector3.ZERO
		return _towards(_follow.global_position)
	while not _list.is_empty():
		var order: PackedStringArray = _list.pop_front()
		match order[0]:
			"target": _aim = _stage.events.find(order[1])
			"setmovement", "setmovment": _fast = order[1].to_lower() == "run"
			"setstate", "setsate": _after = order[1].to_lower()
			"followobject":
				_follow = _stage.events.find(order[1])
				return Vector3.ZERO
			"wait":
				_wait = order[1].to_float()
				_who.stand()
				if is_instance_valid(_aim):
					_who.face(_aim.global_position)
				return Vector3.ZERO
			"followpath":
				_route = _stage.events.path(order[1]).duplicate()
				_nearest = INF
				_stuck = 0.0
				if not _route.is_empty():
					if not _set_off:
						_set_off = true
						_wait = _who.set_off()
					return Vector3.ZERO
			"playanimation":
				_wait = _who.perform(order[1].to_lower(), _endless)
				if _wait > 0.0:
					return Vector3.ZERO
			"script", "animationstate", "": pass
			_: _who.obey(order, null)
		if _who.is_queued_for_deletion():
			over = true
			return Vector3.ZERO
	return _finish()

func _walk(delta: float) -> Vector3:
	var flat := _route[0] - _who.global_position
	flat.y = 0.0
	var gap := flat.length()
	if gap < maxf(_who.half.x * 0.8, 0.35):
		_route.remove_at(0)
		_nearest = INF
		_stuck = 0.0
		_who.pass_through(false)
		if _route.is_empty():
			_who.stand()
		return Vector3.ZERO
	if gap < _nearest - 0.05:
		_nearest = gap
		_stuck = 0.0
	else:
		_stuck += delta
		_who.pass_through(_stuck > STUCK)
		if _stuck > LOST:
			_who.global_position = _stage.floor_below(_route[0]) + Vector3.UP * _who.half.y
			_who.reset_physics_interpolation()
			return Vector3.ZERO
	return _towards(_route[0])

func _towards(place: Vector3) -> Vector3:
	_who.face(place)
	_who.stride(_fast)
	var flat := place - _who.global_position
	flat.y = 0.0
	return flat.normalized() * _who.pace(_fast)

func _finish() -> Vector3:
	over = true
	_who.pass_through(false)
	_who.released(_aim if is_instance_valid(_aim) else null, _after)
	return Vector3.ZERO

## True when no more walking is ahead: the way is done and only waiting is left.
func arrived() -> bool:
	return over or _route.is_empty() and not _list.any(func(o: PackedStringArray) -> bool: return o[0] == "followpath")

## What is still to do, in words, for tests.
func about() -> String:
	return "%d places left, next %s, stuck for %.1f s" % [_route.size(), _route[0].snappedf(0.1) if not _route.is_empty() else "-", _stuck]
