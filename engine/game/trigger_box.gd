class_name TriggerBox
extends Node3D
## A box that sends messages when somebody walks into it, or when told to.
## Switches, messages from friends, objectives, choices and exits are all boxes.

const SPOTS := 10

var kind := ""
var locked := false
var fired := 0
var _o: Dictionary
var _stage: Stage
var _half: Vector3
var _touches := 0
var _rest := 0.0
var _spent := false
var _moment := 0.0
var _by_people := false
var _denied := 0.0

func setup(o: Dictionary, stage: Stage) -> bool:
	_o = o
	_stage = stage
	kind = o["class"]
	locked = o.get("Locked", false)
	_half = (o.get("Dims", Vector3.ONE) as Vector3).abs() * LevelBuilder.UNIT
	_by_people = o.get("AITriggerable", false)
	if o.get("TimedTrigger", false):
		_moment = _pause()
	return true

func _pause() -> float:
	return maxf(randf_range(_o.get("MinTriggerTime", 0.0), _o.get("MaxTriggerTime", 10.0)), 0.1)

func _physics_process(delta: float) -> void:
	_denied -= delta
	if _rest > 0.0:
		_rest -= delta
	if _moment > 0.0:
		_moment -= delta
		if _moment <= 0.0:
			_moment = _pause()
			activate(null)
	if _spent or _rest > 0.0:
		return
	if _o.get("PlayerTriggerable", kind == "ExitTrigger"):
		for player: Node3D in get_tree().get_nodes_in_group("player"):
			if player is Player and player.health > 0.0 and _moving(player) and _holds(player, player.body.radius * LevelBuilder.UNIT, player.half_height):
				activate(player)
				return
	if _by_people and Engine.get_physics_frames() % 4 == get_index() % 4:
		for person: Fighter in get_tree().get_nodes_in_group("people"):
			var wanted: String = _o.get("AITriggerName", "")
			if person.health > 0.0 and (wanted == "" or person.called.nocasecmp_to(wanted) == 0) and _moving(person) and _holds(person, person.half.x, person.half.y):
				activate(person)
				return

## Whoever stands still in a box does not set it off again. Creeping does: the
## slowest of the bodies creeps at a fifth of a metre a second.
func _moving(body: CharacterBody3D) -> bool:
	return body.velocity.length_squared() > 0.01

func _holds(body: Node3D, wide: float, tall: float) -> bool:
	var away := (body.global_position - global_position).abs()
	return away.x < _half.x + wide and away.z < _half.z + wide and away.y < _half.y + tall

func receive(message: String, from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"trigger", "on": activate(from)
			"lock": locked = true
			"unlock": locked = false
			"destroy", "remove": queue_free()

func activate(by: Node3D) -> void:
	if _spent or _rest > 0.0 or not Events.holds(_o.get("ActivateCondition", "")):
		return
	if locked and not _unlock(by):
		return
	# The delay is the time until the box works again. Without one it works once.
	var delay: float = _o.get("TriggerDelay", 0.0)
	_touches += 1
	# In the original the first touch uses such a box up, even if it asks for more
	# touches than one. A few walls in the last levels stay shut because of it.
	_rest = delay
	_spent = _o.has("TriggerDelay") and delay <= 0.0
	if _touches < int(_o.get("ActivationCount", 1.0)):
		return
	_touches = 0
	fired += 1
	var wait: float = _o.get("SendDelay", 0.0)
	if _o.get("ActivationSound", "") != "":
		_stage.sounds.play(_o["ActivationSound"], global_position)
	if _o.get("TriggerTouch", false) and by:
		if by is Player:
			_stage.events.send("Sanjuro", _o.get("MessageTouch", ""), self)
		elif by.has_method("receive"):
			by.receive(_o.get("MessageTouch", ""), self)
	var left_out := 0
	if _o.get("WeightedTrigger", false): # one of the first two, by chance, and all the others
		left_out = 2 if randf() < _o.get("Message1Weight", 0.5) else 1
	for i in range(1, SPOTS + 1):
		if i == left_out:
			continue
		_stage.events.send(_o.get("TargetName%d" % i, ""), _o.get("MessageName%d" % i, ""), by, wait)
	match kind:
		"TransmissionTrigger":
			_stage.story.transmit(_o.get("ImageFilename", ""), _stage.texts.line(_o.get("StringID", 0.0)))
		"ObjectiveTrigger":
			_stage.story.change(_o.get("AddObjectives", ""), _o.get("CompleteObjectives", ""), _o.get("RemoveObjectives", ""))
		"DialogTrigger":
			get_tree().create_timer(maxf(wait, 0.01), false, true).timeout.connect(_ask)
		"ExitTrigger":
			get_tree().create_timer(maxf(wait, 0.01), false, true).timeout.connect(func() -> void:
				_stage.leaving.emit(_o.get("DestinationWorld", ""), _o.get("StartPointName", ""), _stage.texts.line(_o.get("BumperTextID", 0.0))))

## Makes it ready at once, for tests.
func again() -> void:
	_rest = 0.0

func _unlock(by: Node3D) -> bool:
	var key: String = _o.get("UnlockKey", "")
	if key != "" and by is Player and by.keys.has(key.to_lower()):
		locked = false
		_say("AccessGranted")
		return true
	if by is Player and _denied <= 0.0:
		_denied = 1.0
		_say("AccessDenied")
	return false

func _say(what: String) -> void:
	if _o.get(what + "Msg", 0.0) > 0.0:
		_stage.story.note(_stage.texts.line(_o[what + "Msg"]))
	if _o.get(what + "Sound", "") != "":
		_stage.sounds.play(_o[what + "Sound"], global_position)

func _ask() -> void:
	var choices := []
	for i in range(1, 4):
		var text: String = _stage.texts.line(_o.get("String%dID" % i, 0.0))
		if text != "":
			choices.append([text, _o.get("Target%d" % i, ""), _o.get("Message%d" % i, "")])
	_stage.story.ask(choices)
