class_name Tactics
extends RefCounted
## How somebody fights when the player has "Enemy AI" on. The original's
## enemies stand in the open and fire through one another. With this, somebody
## holds fire while a friend is in the way and steps aside for a clear shot;
## between bursts they run behind something within a few seconds' reach, or
## duck where they stand, and come out only as far as the edge of it to shoot
## again, crouched if they can see from there. Cover that served is used again.
## The way to cover is straight, or past the side of what stands in the way:
## there is no map of the level.

enum {OPEN, TO_COVER, IN_COVER, BACK}

const RINGS: Array[float] = [1.6, 3.2, 5.0, 7.0, 9.0] ## metres from where it stands at which it looks for cover
const APART := 1.3 ## metres between two places it tries at one distance: nearer than a crate is wide
const BACK_TO := 6.0 ## metres within which cover it knows is gone back to without looking for other
const ROUND := 6 ## hidden places behind something that it tries to reach round the side of it
const ASIDE: Array[float] = [2.4, -2.4, 3.6, -3.6, 5.0, -5.0] ## how far past the side, in widths of the body

var hiding := false ## out of the enemy's sight on purpose, which is not losing them
var _who: Fighter
var _stage: Stage
var _state := OPEN
var _route: Array[Vector3] = [] ## the places still to pass, the last of them where it is going
var _post := Vector3.ZERO ## where it fired from, and will again
var _left := 0.0
var _in_view := 0.0 ## how long the enemy has been seen on the way back
var _stay := 0.0 ## seconds left behind cover
var _known := Vector3.INF ## cover that served; it serves again while it hides
var _known_by: Array[Vector3] = [] ## the corners on the way to it, if there are any
var _bare := Vector3.INF ## where it looked for cover and found none
var _bare_foe := Vector3.INF ## and where the enemy was then
var _held := 0 ## bursts held back for a friend since the last shot
var _aside := 0 ## the side it steps to for a clear shot: away from the friend, and then the same again

func _init(who: Fighter, stage: Stage) -> void:
	_who = who
	_stage = stage

func busy() -> bool:
	return _state != OPEN

func forget() -> void:
	_state = OPEN
	_held = 0
	hiding = false
	_known = Vector3.INF
	_bare = Vector3.INF

## A burst is over and a pause begins: decides how to spend it.
func rest() -> void:
	_who.crouch(false)
	if _who._floats: # what hovers has no ground to hide on
		return
	var foe := _eye_of(_who.target)
	var here := _who.global_position
	var hurt_badly := _who.health < _who.full * 0.4
	var crouches := _who.can_crouch()
	var route: Array[Vector3] = []
	if _known != Vector3.INF and _known.distance_to(here) < BACK_TO and _hidden(_known, foe, crouches):
		var again: Array[Vector3] = _known_by.duplicate()
		again.append(_known)
		route = _through(here, again)
	if route.is_empty() and randf() < (1.0 if hurt_badly else 0.65) and not (_bare.distance_to(here) < 2.5 and _bare_foe.distance_to(foe) < 2.5):
		route = _cover(foe)
		if route.is_empty(): # nothing here: no looking again until somebody has moved
			_bare = here
			_bare_foe = foe
	if not route.is_empty():
		_known = route[-1]
		_known_by = route.slice(0, -1)
		_post = here
		_route = route
		_left = _time_for(route)
		_stay = randf_range(0.8, 1.8) + (1.0 if hurt_badly else 0.0)
		_state = TO_COVER
		hiding = true
		_who._dodge = 0
		return
	if not crouches:
		return
	if _hidden(here, foe, true): # something low stands in front: down behind it
		_post = here
		_stay = maxf(_who._wait, 0.6)
		_state = IN_COVER
		hiding = true
		_who._dodge = 0
		_who.crouch(true)
	elif randf() < 0.35: # nothing to hide behind: a smaller target for the next burst, at least
		_who._dodge = 0
		_who.crouch(true)

## Seconds allowed to run a way before making do with where it is.
func _time_for(route: Array[Vector3]) -> float:
	return _length(route) / maxf(_who.pace(true), 0.5) + 1.0

## Metres from where it stands along a way.
func _length(route: Array[Vector3]) -> float:
	var far := 0.0
	var from := _who.global_position
	for place in route:
		far += from.distance_to(place)
		from = place
	return far

## Where to go this moment. INF when there is nowhere to go and the fight goes
## on as usual.
func step(delta: float) -> Vector3:
	if _state == OPEN:
		return Vector3.INF
	_left -= delta
	var foe := _who.target.global_position
	match _state:
		TO_COVER:
			var way := _along()
			if way != Vector3.ZERO and _left > 0.0:
				return way
			var short := _known - _who.global_position
			if Vector2(short.x, short.z).length() > 0.6: # something was in the way: that cover is no use
				_known = Vector3.INF
			_state = IN_COVER
			_who.crouch(true)
			_who.stand_ready()
		IN_COVER:
			_stay -= delta
			if _stay > 0.0:
				return Vector3.ZERO
			_who.crouch(false)
			if _stage.can_see(_who.eye(), foe): # it only ducked, or the enemy has come round
				return _out()
			_state = BACK
			var back: Array[Vector3] = []
			if _known != Vector3.INF:
				back = _known_by.duplicate()
				back.reverse()
			back.append(_post)
			_route = _through(_who.global_position, back)
			if _route.is_empty():
				_route = back
			_left = _time_for(_route)
			_in_view = 0.0
		BACK:
			# A little further than the first sight of the enemy, or the gun would point at the corner.
			_in_view = _in_view + delta if _stage.can_see(_who.eye(), foe) else 0.0
			var way := _along()
			if way == Vector3.ZERO or _left <= 0.0 or _in_view > 0.2:
				return _out()
			return way
	return Vector3.ZERO

## Runs along what is left of its way. Zero at the end of it, or when something stands in it.
func _along() -> Vector3:
	while _route.size() > 1 and Vector2(_route[0].x - _who.global_position.x, _route[0].z - _who.global_position.z).length() < 0.35:
		_route.pop_front()
	return Vector3.ZERO if _route.is_empty() else _towards(_route[0])

## Out of cover and into the fight again: at once, and crouched where the enemy
## can be seen from down there, which leaves less of the body to hit.
func _out() -> Vector3:
	_state = OPEN
	hiding = false
	_who._seen_ago = 0.0
	_who._wait = minf(_who._wait, 0.1)
	_who.crouch(_who.can_crouch() and _stage.can_see(_who.eye_at(_who.global_position, true), _who.target.global_position), false)
	_who.stand_ready()
	return Vector3.INF

## Runs straight for a place. Zero when it is there, or something is in the way.
func _towards(goal: Vector3) -> Vector3:
	var flat := Vector3(goal.x - _who.global_position.x, 0.0, goal.z - _who.global_position.z)
	if flat.length() < 0.25:
		return Vector3.ZERO
	var way := flat.normalized()
	if _who.test_move(_who.global_transform.translated(Vector3.UP * 0.1), way * minf(flat.length(), 0.6)):
		return Vector3.ZERO
	_who.face(_who.global_position + way)
	_who._act("rr", true)
	return way * _who.pace(true)

static func _eye_of(foe: Node3D) -> Vector3:
	if foe is Player:
		return foe.camera.global_position
	return foe.eye() if foe is Fighter else foe.global_position

## True when a body standing at a place, or crouching there, cannot be seen
## from where the enemy's eyes are: neither its head nor its middle nor its sides.
func _hidden(place: Vector3, from: Vector3, crouched: bool) -> bool:
	var across := (place - from).cross(Vector3.UP).normalized() * maxf(_who.half.x, _who.half.z) * 0.8
	var low := Vector3.DOWN * _who.half.y * 0.5
	for point: Vector3 in [_who.eye_at(place, crouched), place, place + across + low, place - across + low]:
		if _stage.can_see(from, point):
			return false
	return true

## The way to the nearest place within a short run where the enemy cannot see
## the body, crouched if it can crouch: straight there over even ground, or
## past the side of what stands in the way. Rather not towards the enemy.
## Empty when there is none.
func _cover(from: Vector3) -> Array[Vector3]:
	var here := _who.global_position
	var wide := maxf(_who.half.x, _who.half.z)
	var to_foe := Vector3(from.x - here.x, 0.0, from.z - here.z).normalized()
	var crouches := _who.can_crouch()
	var best: Array[Vector3] = []
	var least := INF
	var behind := [] ## hidden, with something in the straight way there: [place, the steps aside that lead past it]
	var steps: Array[float] = []
	for widths in ASIDE:
		steps.append(widths * maxf(wide, 0.4))
	for ring: float in RINGS:
		var far := maxf(ring, wide * 3.0 * ring / RINGS[0]) # the big take bigger steps
		if far >= least:
			break
		var ways := maxi(8, ceili(TAU * far / APART))
		for i in ways:
			var way := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / ways + 0.2)
			var cost := far * (1.8 if way.dot(to_foe) > 0.6 else 1.0)
			if cost >= least:
				continue
			var spot := _stand_at(here + way * far)
			if absf(spot.y - here.y) > 0.5 or not _hidden(spot, from, crouches):
				continue
			if _walkable(here, spot):
				least = cost
				best = [spot]
			elif behind.size() < ROUND:
				# A wall with another room behind it hides too, and there is no way round that.
				var past := _past(here, spot, steps)
				if not past.is_empty():
					behind.append([spot, past])
	for found: Array in behind:
		var spot: Vector3 = found[0]
		var flat := Vector3(spot.x - here.x, 0.0, spot.z - here.z)
		if flat.length() * 1.1 >= least: # round the side is further than straight
			continue
		var way := flat.normalized()
		var across := way.cross(Vector3.UP)
		var toward := 1.8 if way.dot(to_foe) > 0.6 else 1.0
		var hit := _stage.ray(here, spot, _who, Stage.WORLD)
		var near := flat.length() * 0.5 if hit.is_empty() else Vector3(hit.position.x - here.x, 0.0, hit.position.z - here.z).length()
		for off: float in found[1]:
			# Up to the thing beside its near face, along it, and in behind it.
			var places: Array[Vector3] = [_stand_at(here + way * near + across * off), _stand_at(spot + across * off), spot]
			var route := _through(here, places)
			if route.is_empty():
				continue
			var cost := _length(route) * toward
			if cost < least:
				least = cost
				best = route
		if best.size() > 1: # they are in the order of their distance: the first that can be reached will do
			break
	return best

## The steps aside by which a straight line to a place misses what stands in the way.
func _past(here: Vector3, spot: Vector3, steps: Array[float]) -> Array[float]:
	var across := Vector3(spot.x - here.x, 0.0, spot.z - here.z).normalized().cross(Vector3.UP)
	var open: Array[float] = []
	for off in steps:
		if _stage.ray(here + across * off, spot + across * off, _who, Stage.WORLD).is_empty():
			open.append(off)
	return open

## Where the body's middle is when it stands on the ground at a place.
func _stand_at(place: Vector3) -> Vector3:
	return _stage.floor_below(place, _who) + Vector3.UP * _who.half.y

## The shortest open way to the last of the places given: straight, by one of
## those before it, or by all of them in their order. Empty when none is open.
func _through(from: Vector3, places: Array[Vector3]) -> Array[Vector3]:
	var goal := places[-1]
	if _walkable(from, goal):
		return [goal]
	for i in places.size() - 1:
		var corner := places[i]
		if absf(corner.y - from.y) < 0.5 and _walkable(from, corner) and _walkable(corner, goal):
			return [corner, goal]
	var at := from
	for place in places:
		if absf(place.y - at.y) > 0.5 or not _walkable(at, place):
			return []
		at = place
	return places.duplicate()

## True when the body can go straight to a place: nothing stands in the way and
## the ground goes on all the way, without a drop or a step too high.
func _walkable(from: Vector3, to: Vector3) -> bool:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var far := flat.length()
	if far < 0.05:
		return true
	if _who.test_move(Transform3D(_who.global_basis, from + Vector3.UP * 0.1), flat):
		return false
	var way := flat / far
	var level := from.y
	var gone := 0.0
	while gone < far:
		gone = minf(gone + 0.8, far)
		var at := from + way * gone
		at.y = level
		var ground := _stage.ray(at, at + Vector3.DOWN * (_who.half.y + 0.6), _who, Stage.WORLD)
		if ground.is_empty() or absf(ground.position.y + _who.half.y - level) > 0.45:
			return false
		level = ground.position.y + _who.half.y
	return true

## True when somebody it has no quarrel with stands where a shot at the enemy
## may go: on the line from the muzzle, or as near it as the weapon scatters.
func friend_between(from: Vector3, foe: Node3D) -> bool:
	var line := foe.global_position - from
	var far := line.length()
	if far < 0.01:
		return false
	var way := line / far
	var loose: float = _who._aim + Arms.of(_who.arm).get("spread", 0.0)
	for group in ["people", "player"]:
		for other: Node3D in _who.get_tree().get_nodes_in_group(group):
			if other == _who or other == foe or other.health <= 0.0 or _who.hates(other):
				continue
			var to := other.global_position - from
			var along := to.dot(way)
			if along <= 0.0 or along >= far:
				continue
			var wide: float = maxf(other.half.x, other.half.z) if other is Fighter else other.body.radius * LevelBuilder.UNIT
			var tall: float = other.half.y if other is Fighter else other.half_height
			var off := to - way * along
			if Vector2(off.x, off.z).length() < wide + 0.1 + along * loose and absf(off.y) < tall + 0.1 + along * loose:
				var right := off.dot(_who.global_basis.x)
				if absf(right) > 0.05:
					_aside = -1 if right > 0.0 else 1
				return true
	return false

## A shot has left: the line of fire is clear.
func fired() -> void:
	_held = 0

## True when stepping aside has not cleared the line of fire: the room is too
## narrow, and the way to a shot is forward, past the friend.
func stuck() -> bool:
	return _held >= 3

## The side to step to for a clear shot: -1, 1, or 0 when there is room on neither.
func clear_side() -> int:
	_held += 1
	if _aside == 0:
		_aside = 1 if randf() < 0.5 else -1
	for side: int in [_aside, -_aside]:
		if _who._open(_who.global_basis.x * side):
			_aside = side
			return side
	return 0
