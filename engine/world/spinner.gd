class_name Spinner
extends Breakable
## Fans and other level parts that turn, until a message stops them.

var _rate: Vector3 # radians per second, in level axes
var _pivot: Vector3
var _angle := Vector3.ZERO
var _on := true
var _force := 1.0
var _up := 0.0
var _down := 0.0

func setup(object: Dictionary) -> void:
	_pivot = LevelBuilder.to_godot(object["Pos"])
	_on = object.get("StartOn", true)
	_force = 1.0 if _on else 0.0
	for axis in 3:
		var name_of: String = ["X", "Y", "Z"][axis]
		var seconds: float = object.get(name_of + "AxisRevTime", 0.0)
		if seconds > 0.0:
			_rate[axis] = TAU / seconds * (1.0 if object.get(name_of + "RotateForward", true) else -1.0)
			_up = maxf(_up, object.get(name_of + "AxisSpinUpTime", 0.0))
			_down = maxf(_down, object.get(name_of + "AxisSpinDownTime", 0.0))

func receive(message: String, from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on": _on = true
			"off": _on = false
			"trigger": _on = not _on
			_: super.receive(message, from)

func _physics_process(delta: float) -> void:
	_force = move_toward(_force, 1.0 if _on else 0.0, delta / maxf(_up if _on else _down, 0.01))
	if _force <= 0.0:
		return
	_angle = (_angle + _rate * delta * _force).posmod(TAU)
	var turned := LevelBuilder.to_basis(_angle)
	transform = Transform3D(turned, _pivot - turned * _pivot)
