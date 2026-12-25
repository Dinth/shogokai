class_name Prop
extends StaticBody3D
## Furniture, crates, cars and other objects. Breakable ones burst.

var view: ModelView
var fragile: Fragile
var _o: Dictionary
var _stage: Stage

func setup(o: Dictionary, stage: Stage) -> bool:
	_o = o
	_stage = stage
	view = stage.make(o.get("Filename", ""), PackedStringArray([o.get("Skin", "")]))
	if view == null:
		return false
	var size: Vector3 = o.get("Scale", Vector3.ONE)
	view.scale = size
	add_child(view)
	fragile = Fragile.new(o, stage, self, Vector3.ZERO)
	var dims := (view.dims() / view.scale.x * size).abs() * LevelBuilder.UNIT
	if o.get("Solid", true) and dims.x > 0.01 and dims.y > 0.01:
		var shape := BoxShape3D.new()
		shape.size = dims * 2.0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		add_child(collider)
	else:
		collision_layer = 0
	return true

func half_height() -> float:
	return view.dims().y / view.scale.x * view.scale.y * LevelBuilder.UNIT

func hurt(amount: float, _at: Vector3, by: Node3D) -> void:
	fragile.hurt(amount, by)

func receive(message: String, from: Node3D) -> void:
	for order in Events.orders(message):
		if fragile.receive(order, from):
			continue
		match order[0]:
			"playanimation": view.play(order[1].to_lower())
			"fire": Charge.shoot(_o, _stage, self, self)
