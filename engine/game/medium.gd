class_name Medium
extends Region
## Water to swim in, a ladder, a wind shaft or a place without weight.

const LIQUIDS := ["ClearWater", "BlueWater", "DirtyWater", "CorrosiveFluid"]
const REACH := 8.0 * LevelBuilder.UNIT ## a ladder can be held from this far

var kind := ""
var push := Vector3.ZERO ## speed gained per second, from wind or a current
var sight := 0.0 ## how far one can see under the surface, in metres
var tint := Color.WHITE

## True for objects in a level file that this class can act out.
static func fits(o: Dictionary) -> bool:
	var name_of: String = o.get("class", "")
	return name_of in LIQUIDS or name_of in ["Ladder", "Wind", "ZeroGravity"] or name_of == "VolumeBrush" and o.get("Current", Vector3.ZERO) != Vector3.ZERO

func setup(o: Dictionary, faces: PackedVector3Array) -> void:
	shape(o, faces)
	var name_of: String = o["class"]
	kind = "liquid" if name_of in LIQUIDS else {"Ladder": "ladder", "ZeroGravity": "weightless"}.get(name_of, "wind")
	push = LevelBuilder.to_godot(o.get("Current", Vector3.ZERO))
	if kind == "liquid":
		tint = {"ClearWater": Color(0.55, 0.8, 0.9), "BlueWater": Color(0.3, 0.58, 0.95), "DirtyWater": Color(0.75, 0.55, 0.3), "CorrosiveFluid": Color(0.65, 0.85, 0.25)}[name_of]
		sight = 24.0
		if o.get("FogEnable", false):
			sight = maxf(o.get("FogFarZ", 1000.0) * LevelBuilder.UNIT, 4.0)

func top() -> float:
	return box.end.y

## Ladders are thin and stand against a wall, so being close is enough.
func in_reach(middle: Vector3, half: float, radius: float) -> bool:
	return box.grow(REACH).intersects(AABB(middle - Vector3(radius, half, radius), Vector3(radius, half, radius) * 2.0)) and middle.y - half < box.end.y
