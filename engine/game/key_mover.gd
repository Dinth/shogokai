class_name KeyMover
extends Node
## Carries a camera, ship, car or level part along a row of numbered places.
## Each place says how long the way to it takes, and may send a message.
## Everything with the wanted name rides along: a forklift, its driver, its lamp
## and its noise are four things with one name.

static var SCENERY := _scenery()

var _o: Dictionary
var _stage: Stage
var _places: Array[Transform3D] = []
var _keys: Array[Dictionary] = []
var _things: Array[Node3D] = []
var _relight := 0
var _leg := -1
var _clock := 0.0

static func _scenery() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://engine/world/scenery.gdshader")
	m.render_priority = -101
	return m

func setup(o: Dictionary, stage: Stage, keys: Dictionary) -> bool:
	_o = o
	_stage = stage
	var base := String(o.get("BaseKeyName", "")).to_lower()
	var i := 0 if keys.has(base + "0") else 1
	while keys.has(base + str(i)):
		var key: Dictionary = keys[base + str(i)]
		_keys.append(key)
		_places.append(Transform3D(LevelBuilder.to_basis(key["Rotation"]), LevelBuilder.to_godot(key["Pos"])))
		i += 1
	return not _keys.is_empty()

## The original draws moving scenery in front of the sky, even behind a sky pane.
func begin_if_active() -> void:
	for thing: Object in _stage.events.all(_o.get("ObjectName", "")):
		if thing is Node3D:
			for part: MeshInstance3D in thing.find_children("*", "MeshInstance3D", true, false):
				if not part is Flare:
					part.material_overlay = SCENERY
	if _o.get("StartActive", false):
		_begin()

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on", "trigger", "start": _begin()
			"off", "stop": _leg = -1

func running() -> bool:
	return _leg >= 0

func _begin() -> void:
	_things.assign(_stage.events.all(_o.get("ObjectName", "")).filter(func(t: Object) -> bool: return t is Node3D))
	if _things.is_empty():
		return
	_leg = 0
	_clock = 0.0
	_put(_places[0])
	_arrive(0)

func _arrive(i: int) -> void:
	var key := _keys[i]
	if key.get("SoundName", "") != "":
		_stage.sounds.play(key["SoundName"], _places[i].origin, 0.0, maxf(key.get("SoundRadius", 1000.0), 100.0) * LevelBuilder.UNIT)
	_stage.events.send(key.get("MessageTarget", ""), key.get("MessageName", ""))

func _put(place: Transform3D) -> void:
	_relight -= 1
	for thing: Variant in _things:
		if not is_instance_valid(thing):
			continue
		if thing.has_method("carry_to"):
			thing.carry_to(place)
			continue
		thing.global_position = place.origin
		thing.global_rotation = place.basis.get_euler()
		if thing is Prop:
			thing.ground()
		if thing is Prop and _relight <= 0: # it takes the light of the floor it passes
			thing.view.set_light(_stage.light_at(place.origin))
	if _relight <= 0:
		_relight = 4

func _physics_process(delta: float) -> void:
	if _leg < 0:
		return
	if not _things.any(func(t: Variant) -> bool: return is_instance_valid(t)):
		_leg = -1
		return
	_clock += delta
	while _leg >= 0:
		if _leg + 1 >= _keys.size():
			if not _o.get("Looping", false) or _keys.size() < 2:
				_leg = -1
				return
			_leg = 0
			_arrive(0)
		var takes: float = maxf(_keys[_leg + 1].get("TimeStamp", 1.0), 0.02)
		if _clock < takes:
			_put(_places[_leg].interpolate_with(_places[_leg + 1], _clock / takes))
			return
		_clock -= takes
		_leg += 1
		_put(_places[_leg])
		_arrive(_leg)
