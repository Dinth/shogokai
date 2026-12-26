class_name FloorLight
extends RefCounted
## Looks up the baked light of the nearest floor below a point, so moving
## things can be lit like the place they stand in.

const CELL := 128.0
const WHITE := Color(1, 1, 1)

var _floors: Array = [] ## [model, polygon]
var _cells := {}

func _init(world: WorldFile, skip: Dictionary) -> void:
	for m in world.models:
		if skip.has(m.name) and m.name != "":
			continue
		for i in m.polygon_points.size():
			var s := m.surfaces[m.polygon_surface[i]]
			if s.flags & WorldFile.SURFACE_SOLID == 0 or s.flags & WorldFile.SURFACE_INVISIBLE or m.planes[s.plane].normal.y < 0.3:
				continue
			var box := Rect2(_flat(m.points[m.polygon_points[i][0]]), Vector2.ZERO)
			for index in m.polygon_points[i]:
				box = box.expand(_flat(m.points[index]))
			for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for y in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					_cells.get_or_add(Vector2i(x, y), []).append(_floors.size())
			_floors.append([m, i])

static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## Takes a place in the scene and returns the baked light in screen colours:
## that of the nearest dot of the light's picture, or, with "smooth", a blend of
## the four around the place, so that what walks does not change in steps.
func at(place: Vector3, smooth := false) -> Color:
	var p := Vector3(place.x, place.y, -place.z) / LevelBuilder.UNIT
	var best := -INF
	var color := Color(0.5, 0.5, 0.5)
	for index: int in _cells.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), []):
		var m: WorldFile.Model = _floors[index][0]
		var i: int = _floors[index][1]
		var s := m.surfaces[m.polygon_surface[i]]
		var n: Vector3 = m.planes[s.plane].normal
		var outline := m.polygon_points[i]
		var a := m.points[outline[0]]
		var height := a.y - ((p.x - a.x) * n.x + (p.z - a.z) * n.z) / n.y
		if height > p.y + 8.0 or height <= best:
			continue
		var shape := PackedVector2Array()
		for corner in outline:
			shape.append(_flat(m.points[corner]))
		if not Geometry2D.is_point_in_polygon(_flat(p), shape):
			continue
		best = height
		color = _light(m, i, Vector3(p.x, height, p.z), smooth)
	return color

func _light(m: WorldFile.Model, i: int, p: Vector3, smooth := false) -> Color:
	var picture := m.polygon_picture[i]
	if picture:
		var s := m.surfaces[m.polygon_surface[i]]
		var from := p - m.polygon_corner[i]
		var spot := Vector2(from.dot(s.light_u), from.dot(s.light_v)) / WorldFile.LIGHT_STEP
		var last := Vector2(picture.get_size()) - Vector2.ONE
		if not smooth:
			return picture.get_pixelv(Vector2i(spot.round().clamp(Vector2.ZERO, last)))
		spot = spot.clamp(Vector2.ZERO, last)
		var low := Vector2i(spot.floor())
		var high := Vector2i((spot.floor() + Vector2.ONE).min(last))
		var part := spot - spot.floor()
		return picture.get_pixel(low.x, low.y).lerp(picture.get_pixel(high.x, low.y), part.x).lerp(
				picture.get_pixel(low.x, high.y).lerp(picture.get_pixel(high.x, high.y), part.x), part.y)
	# No picture: weigh the corner colours by distance.
	var sum := Color(0, 0, 0)
	var weight := 0.0
	var outline := m.polygon_points[i]
	for k in outline.size():
		var w := 1.0 / maxf(m.points[outline[k]].distance_squared_to(p), 1.0)
		sum += m.polygon_tint[i][k] * w
		weight += w
	return sum / weight
