class_name BodyLight
extends RefCounted
## The light that people, mechs, weapons lying about and props stand in. It is
## not the baked light of the floor: the original adds up the lamps of the level.
## Measured with whitewashed mechs in five levels: the level's AmbientLight, and
## of every lamp in reach its colour, which fades evenly to nothing at its radius.
## Walls do not stop it, a spotlight's direction and cone do not matter, and its
## BrightScale and OuterColor are not used. The sum ends at full light.
## How a body is shaded in that light is in model.gdshader.

const SQUARE := 8.0 ## metres along a square of ground in the list of lamps
const MIDDLE := 0.41 ## the part of its light that a face pointing sideways shows, as in model.gdshader

var ambient := Color.BLACK
var lamps := 0
var _near := {} ## by the squares of ground they reach: [place, reach, colour]

func _init(world: WorldFile) -> void:
	var parts := world.setting("AmbientLight").split(" ", false)
	if parts.size() >= 3:
		ambient = Color(parts[0].to_float() / 255.0, parts[1].to_float() / 255.0, parts[2].to_float() / 255.0)
	for o in world.objects:
		add(o)

## Adds one object of the level, if it is a lamp that lights bodies.
func add(o: Dictionary) -> void:
	if not o["class"] in ["Light", "ObjectLight", "DirLight"] or not o.get("LightObjects", true):
		return
	var reach: float = o.get("LightRadius", 0.0) * LevelBuilder.UNIT
	if reach <= 0.0 or not LevelBuilder.to_godot(o["Pos"]).is_finite(): # one lamp in 35_FORTRESS has no place
		return
	var place := LevelBuilder.to_godot(o["Pos"])
	var lamp := [place, reach, LevelBuilder._color(o["LightColor"] if o.has("LightColor") else o["InnerColor"])]
	lamps += 1
	for x in range(floori((place.x - reach) / SQUARE), floori((place.x + reach) / SQUARE) + 1):
		for z in range(floori((place.z - reach) / SQUARE), floori((place.z + reach) / SQUARE) + 1):
			_near.get_or_add(Vector2i(x, z), []).append(lamp)

func at(place: Vector3) -> Color:
	var sum := ambient
	for lamp: Array in _near.get(Vector2i(floori(place.x / SQUARE), floori(place.z / SQUARE)), []):
		var left: float = 1.0 - place.distance_to(lamp[0]) / lamp[1]
		if left > 0.0:
			sum += lamp[2] * left
	return Color(minf(sum.r, 1.0), minf(sum.g, 1.0), minf(sum.b, 1.0))
