class_name ModelFile
extends RefCounted
## Parses version 6 model files: a mesh cut into rigid parts, a tree of nodes
## that carry the parts, and keyed animations with text cues.
## Values stay in the file's own left-handed, Y-up units.

const BANNER := "MonolithExport Model File v6"
const DEFORMS := 4 ## Node flag: the part also changes shape while animating.
const DEEPEST := 64 ## nodes inside nodes; the game's own models stay far below

class ModelNode:
	var name: String
	var parent := -1
	var flags: int
	## Vertices whose place is stored per key frame.
	var soft_vertices: PackedInt32Array

class Motion:
	var name: String
	var seconds: float
	var dims: Vector3
	var times: PackedFloat32Array
	## Text cue of each key frame, usually empty.
	var cues: PackedStringArray
	## Box around the whole model at each key frame.
	var boxes: Array[AABB] = []
	## Per node: place and turn relative to the parent, one per key frame.
	var places: Array[PackedVector3Array] = []
	var turns: Array[Array] = []
	## Per node with soft vertices: their places, key frame after key frame.
	var shapes: Array[PackedVector3Array] = []

var error: String
var options: String
var low := Vector3.ZERO
var high := Vector3.ZERO
## Three entries per triangle.
var uvs: PackedVector2Array
var corners: PackedInt32Array
## Vertex places are relative to the node that carries them.
var points: PackedVector3Array
var normals: PackedVector3Array
var point_node: PackedInt32Array
var nodes: Array[ModelNode] = []
var animations: Array[Motion] = []
var _d: PackedByteArray
var _at := 0
var _end := 0 ## where the section being read ends
var _short := false ## something was asked for past that end

func parse(data: PackedByteArray) -> Error:
	_d = data
	if data.size() < 48:
		return _fail("too short")
	var pos := 0
	while pos >= 0:
		if pos + 6 > data.size():
			return _fail("section outside the file")
		_at = pos
		_end = data.size()
		var section := _text()
		if _short or _at + 4 > data.size():
			return _fail("section outside the file")
		var next := _d.decode_s32(_at)
		_at += 4
		var end := next if next > 0 else data.size()
		if end > data.size() or end <= pos or _at > end:
			return _fail("bad section size")
		_end = end
		match section:
			"Header":
				if _text() != BANNER:
					return _fail("unknown model version")
				options = _text()
			"Geometry":
				if not _geometry(end):
					return _fail("bad geometry")
			"Nodes":
				if not _node(-1, end):
					return _fail("bad nodes")
			"Animation":
				if not _animation(end):
					return _fail("bad animation")
			"AnimDims":
				for a in animations:
					a.dims = _vec()
			_:
				return _fail("unknown section " + section)
		if _short:
			return _fail("%s is cut short" % section)
		if _at != end:
			return _fail("%s ends at %d instead of %d" % [section, _at, end])
		pos = next if next > 0 else -1 # anything else marks the last section
	_d = PackedByteArray()
	# What one section says of another must hold, whichever came first.
	for node in point_node:
		if node >= nodes.size():
			return _fail("a point on a node that is not there")
	for a in animations:
		if a.places.size() != nodes.size():
			return _fail("%s was not made for these nodes" % a.name)
	return OK

func find(name: String) -> Motion:
	for a in animations:
		if a.name.nocasecmp_to(name) == 0:
			return a
	return null

## Where every vertex is at one key frame.
func pose(a: Motion, key: int) -> PackedVector3Array:
	var frames: Array[Transform3D] = []
	for i in nodes.size():
		var here := Transform3D(Basis(a.turns[i][key]), a.places[i][key])
		frames.append(frames[nodes[i].parent] * here if nodes[i].parent >= 0 else here)
	var local := points.duplicate()
	for i in nodes.size():
		var soft := nodes[i].soft_vertices
		for j in soft.size():
			if soft[j] < local.size():
				local[soft[j]] = a.shapes[i][key * soft.size() + j]
	for i in local.size():
		local[i] = frames[point_node[i]] * local[i]
	return local

func _fail(message: String) -> Error:
	error = message
	return ERR_FILE_CORRUPT

## True when so many bytes are left in the section. A file that asks for more
## is damaged: what is read then is nothing, and parse() gives up after the section.
func _left(bytes: int) -> bool:
	if bytes < 0 or _at + bytes > _end:
		_short = true
		return false
	return true

func _text() -> String:
	if not _left(2) or not _left(2 + _d.decode_u16(_at)):
		return ""
	var size := _d.decode_u16(_at)
	_at += 2 + size
	return _d.slice(_at - size, _at).get_string_from_ascii()

func _number() -> int:
	if not _left(4):
		return 0
	_at += 4
	return _d.decode_u32(_at - 4)

func _vec() -> Vector3:
	if not _left(12):
		return Vector3.ZERO
	_at += 12
	return Vector3(_d.decode_float(_at - 12), _d.decode_float(_at - 8), _d.decode_float(_at - 4))

func _geometry(end: int) -> bool:
	low = _vec()
	high = _vec()
	var levels := _number() # a table for drawing fewer triangles far away
	if _short or not _left((levels + 1) * 2 + 4):
		return false
	_at += (levels + 1) * 2
	var triangles := _number()
	if _at + triangles * 33 + 8 > end:
		return false
	for i in triangles:
		for j in 3:
			uvs.append(Vector2(_d.decode_float(_at + j * 8), _d.decode_float(_at + j * 8 + 4)))
			corners.append(_d.decode_u16(_at + 24 + j * 2))
		_at += 33
	var count := _number()
	_number() # vertices left when drawn at full detail
	if _at + count * 20 > end:
		return false
	for i in count:
		points.append(_vec())
		normals.append(Vector3(_d.decode_s8(_at), _d.decode_s8(_at + 1), _d.decode_s8(_at + 2)).normalized())
		point_node.append(_d[_at + 3])
		_at += 8
	for c in corners:
		if c >= count:
			return false
	return true

func _node(parent: int, end: int, depth := 0) -> bool:
	if _at + 37 > end or depth > DEEPEST:
		return false
	_at += 24 # its box
	var node := ModelNode.new()
	node.name = _text()
	if _short or _at + 11 > end: # its number, its flags, two counts
		return false
	node.parent = parent
	var index := _d.decode_u16(_at)
	node.flags = _d[_at + 2]
	_at += 3
	if index != nodes.size():
		return false
	nodes.append(node)
	var soft := _number()
	if _at + soft * 2 + 4 > end:
		return false
	for i in soft:
		node.soft_vertices.append(_d.decode_u16(_at))
		_at += 2
	for i in _number():
		if not _node(index, end, depth + 1):
			return false
	return true

func _animation(end: int) -> bool:
	for i in _number():
		var a := Motion.new()
		a.name = _text()
		# Its length, its box and its count of key frames; and each key frame it
		# claims takes room, so a file cannot claim more than it holds.
		if _short or not _left(32):
			return false
		a.seconds = _number() / 1000.0
		_at += 24
		var keys := _number()
		if keys * 30 > end - _at:
			return false
		for k in keys:
			if _at + 30 > end:
				return false
			a.times.append(_number() / 1000.0)
			var from := _vec()
			a.boxes.append(AABB(from, _vec() - from))
			a.cues.append(_text())
			if _short:
				return false
		for n in nodes:
			var soft := n.soft_vertices.size()
			if _at + keys * (28 + soft * 3) + 24 > end:
				return false
			var places := PackedVector3Array()
			var turns := []
			for k in keys:
				places.append(_vec())
				# Stored the other way round: checked against the stored boxes.
				var q := Quaternion(-_d.decode_float(_at), -_d.decode_float(_at + 4), -_d.decode_float(_at + 8), _d.decode_float(_at + 12))
				turns.append(q.normalized() if q.is_finite() and q.length_squared() > 0.001 else Quaternion.IDENTITY)
				_at += 16
			a.places.append(places)
			a.turns.append(turns)
			var raw := _at
			_at += keys * soft * 3
			var size := _vec()
			var base := _vec()
			var shape := PackedVector3Array()
			for k in keys * soft:
				shape.append(Vector3(_d[raw + k * 3], _d[raw + k * 3 + 1], _d[raw + k * 3 + 2]) * size + base)
			a.shapes.append(shape)
		animations.append(a)
	return true
