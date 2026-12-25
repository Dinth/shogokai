class_name CutCamera
extends Camera3D
## A camera that shows a scene of the story.

const LINGER := 0.2 ## a camera waits this long for the next one, so the player's view does not flash up between them

var seconds := 0.0
var _stage: Stage
var _once := true
var _used := false
var _starts := false
var _left := 0.0

func setup(o: Dictionary, stage: Stage) -> bool:
	_stage = stage
	seconds = o.get("ActiveTime", 5.0)
	_once = o.get("OneTime", true)
	_starts = o.get("StartActive", false)
	fov = Player.VIEW
	near = 0.05
	far = 1000.0
	return true

func begin_if_active() -> void:
	if _starts:
		receive("on", null)

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on", "trigger":
				if not (_once and _used):
					_used = true
					_left = seconds + LINGER
					_stage.story.begin(self)
			"off", "stop": _stage.story.finish(self)

func _physics_process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_stage.story.finish(self)
