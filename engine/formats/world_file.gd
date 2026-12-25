class_name WorldFile
extends RefCounted
## Parses version 56 world files: properties, objects and brush geometry.
## Values stay in the file's own left-handed, Y-up units.

const VERSION := 56
const LIGHT_STEP := 20.0 ## Units between two samples of a light picture.
const SURFACE_SOLID := 0x1
const SURFACE_INVISIBLE := 0x4
const SURFACE_TRANSLUCENT := 0x8
const SURFACE_SKY := 0x10
const SURFACE_BRIGHT := 0x20
const SURFACE_PICTURED := 0x80 # its baked light is a picture, not corner colours
const SURFACE_CLOUDED := 0x8000 # crossed by drifting cloud shadows, walls included

class Surface:
	var origin: Vector3
	var u_axis: Vector3
	var v_axis: Vector3
	## Axes of the light pictures. Not unit length on slopes.
	var light_u: Vector3
	var light_v: Vector3
	var texture: int
	var plane: int
	var flags: int
	var effect: String
	var effect_args: String

class Model:
	var name: String
	var offset: Vector3
	var textures: PackedStringArray
	var planes: Array[Plane] = []
	var surfaces: Array[Surface] = []
	var points: PackedVector3Array
	## Per polygon: surface index, and point indices of its outline.
	var polygon_surface: PackedInt32Array
	var polygon_points: Array[PackedInt32Array] = []
	## Baked light brightness (0 to 1) for each outline corner.
	var polygon_light: Array[PackedFloat32Array] = []
	## The same light with its colour.
	var polygon_tint: Array[PackedColorArray] = []
	## Baked light picture of each polygon, or null, and where its first sample lies.
	var polygon_picture: Array[Image] = []
	var polygon_corner: PackedVector3Array

var info: String
var objects: Array[Dictionary] = []
## The first model is the main level shell.
var models: Array[Model] = []
var error: String
var _d: PackedByteArray

func parse(data: PackedByteArray) -> Error:
	_d = data
	if data.size() < 48 or data.decode_u32(0) != VERSION:
		return _fail("not a version 56 world")
	var objects_at := data.decode_u32(4)
	var geometry_at := data.decode_u32(8)
	var info_size := data.decode_u32(12)
	if 16 + info_size > data.size() or objects_at + 4 > data.size() or geometry_at + 40 > data.size():
		return _fail("header offsets are out of range")
	info = data.slice(16, 16 + info_size).get_string_from_ascii()
	if not _parse_objects(objects_at, geometry_at):
		return _fail("bad object list")
	var list_at := data.decode_u32(geometry_at)
	if not _parse_model(geometry_at + 36):
		return _fail("bad main geometry")
	if list_at + 4 > data.size():
		return _fail("bad sub-model list")
	var pos := list_at + 4
	for i in data.decode_u32(list_at):
		if pos + 40 > data.size():
			return _fail("sub-model %d is out of range" % i)
		var next := data.decode_u32(pos)
		if not _parse_model(pos + 36):
			return _fail("bad sub-model %d" % i)
		if next <= pos:
			return _fail("sub-model list does not advance")
		pos = next
	_d = PackedByteArray()
	return OK

func setting(key: String, fallback := "") -> String:
	for part in info.split(";"):
		var text := part.strip_edges()
		if text.to_lower().begins_with(key.to_lower() + " "):
			return text.substr(key.length() + 1).strip_edges()
	return fallback

func _fail(message: String) -> Error:
	error = message
	return ERR_FILE_CORRUPT

func _vec(pos: int) -> Vector3:
	return Vector3(_d.decode_float(pos), _d.decode_float(pos + 4), _d.decode_float(pos + 8))

func _text(pos: int) -> String:
	return _d.slice(pos + 2, pos + 2 + _d.decode_u16(pos)).get_string_from_ascii()

func _parse_objects(pos: int, limit: int) -> bool:
	var count := _d.decode_u32(pos)
	pos += 4
	for i in count:
		if pos + 2 > limit:
			return false
		var end := pos + 2 + _d.decode_u16(pos)
		if end > limit:
			return false
		pos += 2
		var object := {"class": _text(pos)}
		pos += 2 + _d.decode_u16(pos)
		var properties := _d.decode_u32(pos)
		pos += 4
		for j in properties:
			var key := _text(pos)
			pos += 2 + _d.decode_u16(pos)
			var type := _d[pos]
			var size := _d.decode_u16(pos + 5)
			pos += 7
			if pos + size > end:
				return false
			match type:
				0: object[key] = _text(pos)
				1, 2: object[key] = _vec(pos)
				3, 6: object[key] = _d.decode_float(pos)
				5: object[key] = _d[pos] != 0
				7: object[key] = _vec(pos) # pitch, yaw, roll in radians
				_: object[key] = _d.slice(pos, pos + size)
			pos += size
		if pos != end:
			return false
		objects.append(object)
	return pos == limit

func _parse_model(pos: int) -> bool:
	var m := Model.new()
	pos += 4
	m.name = _text(pos)
	pos += 2 + _d.decode_u16(pos)
	var end := _d.decode_u32(pos)
	if end > _d.size():
		return false
	var n := _d.slice(pos + 4, pos + 48).to_int32_array()
	# n: points, planes, surfaces, portals, polygons, leaves, corners, ..., nodes
	m.offset = _vec(pos + 72)
	var names_size := _d.decode_u32(pos + 84)
	var texture_count := _d.decode_u32(pos + 88)
	pos += 92
	var names_end := pos + names_size
	for i in texture_count:
		var stop := _d.find(0, pos)
		if stop < 0 or stop >= names_end:
			return false
		m.textures.append(_d.slice(pos, stop).get_string_from_ascii())
		pos = stop + 1
	pos = names_end
	var sizes_at := pos
	pos += n[4] * 2
	for i in n[5]: # visibility leaves, unused by a modern renderer
		if pos + 8 > end:
			return false
		var lists := _d.decode_u16(pos)
		pos += 2
		if lists == 0xFFFF:
			pos += 2
		else:
			for j in lists:
				pos += 4 + _d.decode_u16(pos + 2)
				if pos + 2 > end:
					return false
		pos += 2 + _d.decode_u16(pos) * 4 + 4
	if pos + n[1] * 16 > end:
		return false
	for i in n[1]:
		m.planes.append(Plane(_vec(pos), _d.decode_float(pos + 12)))
		pos += 16
	for i in n[2]:
		if pos + 89 > end:
			return false
		var s := Surface.new()
		s.origin = _vec(pos)
		s.u_axis = _vec(pos + 12)
		s.v_axis = _vec(pos + 24)
		s.light_u = _vec(pos + 36)
		s.light_v = _vec(pos + 48)
		s.texture = _d.decode_u16(pos + 72)
		s.plane = _d.decode_u16(pos + 74)
		s.flags = _d.decode_u32(pos + 78)
		var has_effect := _d[pos + 86] != 0
		pos += 87
		if has_effect:
			s.effect = _text(pos)
			pos += 2 + _d.decode_u16(pos)
			s.effect_args = _text(pos)
			pos += 2 + _d.decode_u16(pos)
		pos += 2
		if s.plane >= n[1] or s.texture >= texture_count:
			return false
		m.surfaces.append(s)
	for i in n[4]:
		var outline := _d[sizes_at + i * 2]
		var stored := outline + _d[sizes_at + i * 2 + 1]
		if pos + 16 + stored * 5 > end:
			return false
		var surface := _d.decode_u32(pos + 12)
		if surface >= n[2]:
			return false
		var indices := PackedInt32Array()
		var light := PackedFloat32Array()
		var tint := PackedColorArray()
		for j in outline:
			var index := _d.decode_u16(pos + 16 + j * 5)
			if index >= n[0]:
				return false
			indices.append(index)
			var c := pos + 18 + j * 5
			light.append((_d[c] + _d[c + 1] + _d[c + 2]) / 765.0)
			tint.append(Color8(_d[c], _d[c + 1], _d[c + 2]))
		m.polygon_surface.append(surface)
		m.polygon_points.append(indices)
		m.polygon_light.append(light)
		m.polygon_tint.append(tint)
		pos += 16 + stored * 5
	pos += n[9] * 34
	for i in n[3]:
		if pos + 2 > end:
			return false
		pos += 32 + _d.decode_u16(pos)
	if pos + n[0] * 12 > end:
		return false
	for i in n[0]:
		m.points.append(_vec(pos + i * 12))
	if not _parse_pictures(m, end + 4):
		return false
	models.append(m)
	return true

## Reads the light pictures: a corner for every polygon, a byte count, then
## width, height and 16-bit colours for each polygon that has a picture.
func _parse_pictures(m: Model, pos: int) -> bool:
	var count := m.polygon_surface.size()
	if pos + count * 12 + 4 > _d.size():
		return false
	for i in count:
		m.polygon_corner.append(_vec(pos + i * 12))
	pos += count * 12
	var end := pos + 4 + _d.decode_u32(pos)
	pos += 4
	if end > _d.size():
		return false
	m.polygon_picture.resize(count)
	for i in count:
		if not m.surfaces[m.polygon_surface[i]].flags & SURFACE_PICTURED:
			continue
		if pos + 2 > end:
			return false
		var width := _d[pos]
		var height := _d[pos + 1]
		var size := width * height * 2
		if pos + 2 + size > end:
			return false
		if size > 0:
			m.polygon_picture[i] = Image.create_from_data(width, height, false, Image.FORMAT_RGB565, _d.slice(pos + 2, pos + 2 + size))
		pos += 2 + size
	return pos == end
