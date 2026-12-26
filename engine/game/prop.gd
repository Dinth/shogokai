class_name Prop
extends StaticBody3D
## Furniture, crates, cars and other objects. Breakable ones burst.

var view: ModelView
var fragile: Fragile
var _o: Dictionary
var _stage: Stage
var _shadow: GroundShadow
var _half := Vector3.ZERO ## half its size as it stands, in metres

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
	_half = dims
	if o.get("Solid", true) and dims.x > 0.01 and dims.y > 0.01:
		var shape := BoxShape3D.new()
		shape.size = dims * 2.0
		var collider := CollisionShape3D.new()
		collider.shape = shape
		add_child(collider)
	else:
		collision_layer = 0
	return true

## A soft shadow under whatever stands upright on the ground and is neither
## tiny nor huge. Called again when something has moved it.
func ground() -> void:
	if _shadow == null:
		var wide := maxf(_half.x, _half.z)
		if not Settings.values.get("grounded", true) or global_basis.y.y < 0.95 or wide < 0.12 or wide > 8.0:
			return
		_shadow = GroundShadow.new()
		add_child(_shadow)
		_shadow.setup(_stage, Vector2(_half.x, _half.z) * 2.6, false, 0.6)
	_shadow.follow(global_position + Vector3.DOWN * _half.y, global_rotation.y, 0.4, self, 0.0, _half.y * 2.0)

## Half its size as it stands, in metres.
func room() -> Vector3:
	return _half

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
