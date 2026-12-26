class_name Breakable
extends StaticBody3D
## A piece of level geometry that can be shot to pieces or moved by messages.

var home := Transform3D.IDENTITY ## where the level file puts its object
var fragile: Fragile

func bind(o: Dictionary, stage: Stage, at: Vector3) -> void:
	fragile = Fragile.new(o, stage, self, at)

func hurt(amount: float, _at: Vector3, by: Node3D) -> void:
	if fragile:
		fragile.hurt(amount, by)

func middle() -> Vector3:
	return global_transform * fragile.middle if fragile else global_position

func carry_to(place: Transform3D) -> void:
	transform = place * home.affine_inverse()

func receive(message: String, from: Node3D) -> void:
	for order in Events.orders(message):
		obey(order, from)

## One order of a message.
func obey(order: PackedStringArray, from: Node3D) -> void:
	if fragile:
		fragile.receive(order, from)
