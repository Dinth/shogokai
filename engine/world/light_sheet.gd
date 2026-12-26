class_name LightSheet
extends RefCounted
## Packs the baked light pictures of a level into one texture.

const WIDTH := 2048

var texture: ImageTexture
var _size := Vector2.ONE
var _spots := {}

func _init(world: WorldFile) -> void:
	var pictures := []
	for m in world.models:
		for i in m.polygon_picture.size():
			if m.polygon_picture[i]:
				pictures.append([m.polygon_picture[i], m, i])
	pictures.sort_custom(func(a: Array, b: Array) -> bool: return a[0].get_height() > b[0].get_height())
	var at := Vector2i(1, 0) # the first pixel stays white, for surfaces without a picture
	var row := 1
	var places: Array[Vector2i] = []
	for p in pictures:
		if at.x + p[0].get_width() > WIDTH:
			at = Vector2i(0, at.y + row)
			row = 1
		row = maxi(row, p[0].get_height())
		places.append(at)
		_spots.get_or_add(p[1], {})[p[2]] = at
		at.x += p[0].get_width()
	var sheet := Image.create_empty(WIDTH, at.y + row, false, Image.FORMAT_RGB565)
	sheet.set_pixel(0, 0, Color.WHITE)
	for i in pictures.size():
		var picture: Image = pictures[i][0]
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), places[i])
	_size = Vector2(sheet.get_size())
	sheet.convert(Image.FORMAT_RGB8)
	texture = ImageTexture.create_from_image(sheet)

func has_picture(m: WorldFile.Model, polygon: int) -> bool:
	return m.polygon_picture[polygon] != null

## The dots of the sheet that hold a polygon's picture: the first and the last,
## across and down. Nothing for a polygon without one.
func patch(m: WorldFile.Model, polygon: int) -> Color:
	var picture := m.polygon_picture[polygon]
	if picture == null:
		return Color(0, 0, 0, 0)
	var at: Vector2i = _spots[m][polygon]
	return Color(at.x, at.y, at.x + picture.get_width() - 1, at.y + picture.get_height() - 1)

## Texture position of a level point on a polygon.
func uv(m: WorldFile.Model, polygon: int, point: Vector3) -> Vector2:
	var picture := m.polygon_picture[polygon]
	if picture == null:
		return Vector2(0.5, 0.5) / _size
	var s := m.surfaces[m.polygon_surface[polygon]]
	var from := point - m.polygon_corner[polygon]
	var sample := (Vector2(from.dot(s.light_u), from.dot(s.light_v)) / WorldFile.LIGHT_STEP).clamp(Vector2.ZERO, Vector2(picture.get_size()) - Vector2.ONE)
	return (Vector2(_spots[m][polygon]) + sample + Vector2(0.5, 0.5)) / _size
