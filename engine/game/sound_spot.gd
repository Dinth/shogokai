class_name SoundSpot
extends AudioStreamPlayer3D
## A place in the level that makes a sound: fans, water, alarms.

var _stage: Stage
var _o: Dictionary

func setup(o: Dictionary, stage: Stage) -> bool:
	_o = o
	_stage = stage
	bus = "Effects"
	unit_size = maxf(o.get("InnerRadius", 100.0), 20.0) * LevelBuilder.UNIT
	max_distance = maxf(o.get("OuterRadius", 1000.0), 50.0) * LevelBuilder.UNIT
	volume_db = linear_to_db(clampf(o.get("Volume", 100.0) / 100.0, 0.01, 1.5)) - 6.0
	var path: String = o.get("LoopSound", o.get("Filename", ""))
	stream = stage.sounds.loop(path) if path != "" else null
	return stream != null or o["class"] == "TriggerSound"

func begin_if_active() -> void:
	if _o.get("On", _o["class"] == "Sound"):
		play()

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"start", "on", "trigger":
				_stage.sounds.play(_o.get("StartSound", ""), global_position)
				if stream and not playing:
					play()
			"stop", "off":
				if playing:
					_stage.sounds.play(_o.get("StopSound", ""), global_position)
				stop()
