class_name Spawner
extends Node3D
## A place where people and things arrive when a message asks for them.

var made := 0
var _o: Dictionary
var _stage: Stage

func setup(o: Dictionary, stage: Stage) -> bool:
	_o = o
	_stage = stage
	return true

func receive(message: String, _from: Node3D) -> void:
	var wanted := message.strip_edges()
	if wanted.to_lower() in ["default", "trigger"]:
		wanted = _o.get("DefaultSpawn", "")
	if wanted != "" and _stage.make_thing(wanted, global_position, global_basis):
		made += 1
		_stage.sounds.play(_o.get("SpawnSound", ""), global_position)
