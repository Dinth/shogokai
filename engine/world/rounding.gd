class_name Rounding
extends RefCounted
## Finds the round things in a level: pipes, columns, arches, domes. The level
## builds each from flat sides and its files light every side on its own, so a
## column shows as a prism. Sides that belong to one curve are found here by
## their shape alone, and the light is spread over them as over one surface.
##
## The file cuts a side into pieces whose corners need not meet those of the
## next side, so sides are put together again first: pieces in one plane with
## one picture that touch. Two sides belong together when they lie along one
## line, meet at a shallow angle and are about as wide as each other: a bevel
## between two walls is no curve, and neither wall may be bent for it. A curve
## is three or more such sides in a row; two alone are a ridge.

const LEAST := 0.07 ## radians between two sides: flatter than this is one flat side in two pieces
const MOST := 1.09 ## steeper than this is a corner (a six-sided column turns by 1.05)
const WIDEST := 128.0 ## level units across one side: wider is a wall of a many-sided room
const ALIKE := 2.6 ## how many times wider one side may be than the next
const NEAR := 0.06 ## level units within which a point lies in a plane

var curve := PackedInt32Array() ## for each polygon the curve it is a side of, or -1
var curves := 0
var _m: WorldFile.Model
var _points := PackedInt32Array() ## each point's first twin at the same place
var _side := PackedInt32Array() ## for each polygon the side it is a piece of, or -1
var _pieces: Array[PackedInt32Array] = [] ## the polygons of each side
var _corners := {} ## [curve, point] to the summed way its sides face there
var _counted := {} ## [curve, point, side] already in that sum
var _tints := {} ## [curve, point] to [summed baked light of its pieces without a picture, how many]

func _init(m: WorldFile.Model) -> void:
	_m = m
	var count := m.polygon_points.size()
	curve.resize(count)
	curve.fill(-1)
	if count < 3:
		return
	# Points at one place count as one: the file repeats them between pieces.
	var seen := {}
	_points.resize(m.points.size())
	for k in m.points.size():
		_points[k] = seen.get_or_add(Vector3i((m.points[k] * 16.0).round()), k)
	_join_pieces(count)
	# Sides that touch somewhere and meet at a shallow angle may lie along one line.
	var at_point := {}
	for s in _pieces.size():
		for i in _pieces[s]:
			for index in m.polygon_points[i]:
				var here: PackedInt32Array = at_point.get_or_add(_points[index], PackedInt32Array())
				if not s in here:
					here.append(s)
	var tried := {}
	var next: Array[PackedInt32Array] = []
	next.resize(_pieces.size())
	var seams := [] ## [side, side, [point, the side that passes it without a corner there, ...]]
	for here: PackedInt32Array in at_point.values():
		for a in here.size():
			for b in range(a + 1, here.size()):
				var pair := Vector2i(mini(here[a], here[b]), maxi(here[a], here[b]))
				if tried.has(pair):
					continue
				tried[pair] = true
				var passing := _seam(pair.x, pair.y)
				if passing.is_empty():
					continue
				next[pair.x].append(pair.y)
				next[pair.y].append(pair.x)
				seams.append([pair.x, pair.y, passing[0]])
	var of_side := PackedInt32Array()
	of_side.resize(_pieces.size())
	of_side.fill(-1)
	for s in _pieces.size():
		if of_side[s] != -1 or next[s].is_empty():
			continue
		var run := PackedInt32Array([s])
		of_side[s] = curves
		var at := 0
		while at < run.size():
			for t in next[run[at]]:
				if of_side[t] == -1:
					of_side[t] = curves
					run.append(t)
			at += 1
		if run.size() < 3:
			for t in run:
				of_side[t] = -2 # looked at, and no curve
			continue
		curves += 1
	for s in _pieces.size():
		if of_side[s] < 0:
			continue
		for i in _pieces[s]:
			curve[i] = of_side[s]
			var outline := m.polygon_points[i]
			for e in outline.size():
				_faces(of_side[s], _points[outline[e]], s)
				if m.polygon_picture[i] == null:
					var sum: Array = _tints.get_or_add(Vector2i(of_side[s], _points[outline[e]]), [Color(0, 0, 0), 0])
					sum[0] += m.polygon_tint[i][e]
					sum[1] += 1
	for seam: Array in seams:
		if of_side[seam[0]] < 0:
			continue
		var passing: PackedInt32Array = seam[2]
		for k in range(0, passing.size(), 2):
			_faces(of_side[seam[0]], passing[k], passing[k + 1])

func _drawn(i: int) -> bool:
	return _m.surfaces[_m.polygon_surface[i]].flags & (WorldFile.SURFACE_INVISIBLE | WorldFile.SURFACE_SKY) == 0

func _normal(i: int) -> Vector3:
	return _m.planes[_m.surfaces[_m.polygon_surface[i]].plane].normal

## Pieces in one plane with one picture that share a corner are one side.
func _join_pieces(count: int) -> void:
	var lead := PackedInt32Array()
	lead.resize(count)
	for i in count:
		lead[i] = i
	var first := {} ## [plane, picture and kind, point] to the first piece found there
	for i in count:
		if not _drawn(i):
			continue
		var s := _m.surfaces[_m.polygon_surface[i]]
		for index in _m.polygon_points[i]:
			var key := Vector3i(s.plane, s.texture * 2 + int(s.flags & WorldFile.SURFACE_TRANSLUCENT != 0), _points[index])
			if not first.has(key):
				first[key] = i
				continue
			var a := i
			while lead[a] != a:
				a = lead[a]
			var b: int = first[key]
			while lead[b] != b:
				b = lead[b]
			lead[maxi(a, b)] = mini(a, b)
	_side.resize(count)
	_side.fill(-1)
	var named := {}
	for i in count:
		if not _drawn(i):
			continue
		var a := i
		while lead[a] != a:
			a = lead[a]
		if not named.has(a):
			named[a] = _pieces.size()
			_pieces.append(PackedInt32Array())
		_side[i] = named[a]
		_pieces[named[a]].append(i)

## Whether two sides are sides of one curve. If so, [the points on the line
## between them where one has a corner and the other passes without one, each
## followed by the side that passes]; otherwise nothing.
func _seam(s: int, t: int) -> Array:
	var ps := _m.polygon_surface[_pieces[s][0]]
	var pt := _m.polygon_surface[_pieces[t][0]]
	var ss := _m.surfaces[ps]
	var st := _m.surfaces[pt]
	if _m.textures[ss.texture] != _m.textures[st.texture] or (ss.flags ^ st.flags) & WorldFile.SURFACE_TRANSLUCENT:
		return []
	var plane_s := _m.planes[ss.plane]
	var plane_t := _m.planes[st.plane]
	var turn := plane_s.normal.angle_to(plane_t.normal)
	if turn < LEAST or turn > MOST:
		return []
	var along := plane_s.normal.cross(plane_t.normal).normalized()
	var on_s := _edges_in(s, plane_t, along)
	var on_t := _edges_in(t, plane_s, along)
	if on_s.is_empty() or on_t.is_empty():
		return []
	# Where the edges of one lie along those of the other.
	var shared := 0.0
	var passing := PackedInt32Array()
	for a: Array in on_s:
		for b: Array in on_t:
			var over := minf(a[1], b[1]) - maxf(a[0], b[0])
			if over < 0.5:
				continue
			shared += over
			for k in 2:
				if a[k] > b[0] + 0.25 and a[k] < b[1] - 0.25:
					passing.append(a[2 + k])
					passing.append(t)
				if b[k] > a[0] + 0.25 and b[k] < a[1] - 0.25:
					passing.append(b[2 + k])
					passing.append(s)
	if shared < 2.0:
		return []
	var origin: Vector3 = _m.points[on_s[0][2]]
	var ws := _width(s, origin, along)
	var wt := _width(t, origin, along)
	if maxf(ws, wt) > WIDEST or maxf(ws, wt) > minf(ws, wt) * ALIKE:
		return []
	return [passing]

## The edges of a side that lie in a plane, each as [from, to, point, point]
## measured along a line.
func _edges_in(s: int, plane: Plane, along: Vector3) -> Array:
	var found := []
	for i in _pieces[s]:
		var outline := _m.polygon_points[i]
		var last := outline[outline.size() - 1]
		var last_in := absf(plane.distance_to(_m.points[last])) < NEAR
		for index in outline:
			var now_in := absf(plane.distance_to(_m.points[index])) < NEAR
			if last_in and now_in and _points[last] != _points[index]:
				var a := _m.points[last].dot(along)
				var b := _m.points[index].dot(along)
				found.append([a, b, _points[last], _points[index]] if a < b else [b, a, _points[index], _points[last]])
			last = index
			last_in = now_in
	return found

## How far a side reaches away from a line through a point.
func _width(s: int, origin: Vector3, along: Vector3) -> float:
	var most := 0.0
	for i in _pieces[s]:
		for index in _m.polygon_points[i]:
			var from := _m.points[index] - origin
			most = maxf(most, (from - along * from.dot(along)).length_squared())
	return sqrt(most)

func _faces(of_curve: int, point: int, s: int) -> void:
	var key := Vector3i(of_curve, point, s)
	if _counted.has(key):
		return
	_counted[key] = true
	var corner := Vector2i(of_curve, point)
	_corners[corner] = _corners.get(corner, Vector3.ZERO) + _normal(_pieces[s][0])

## The way the surface faces at a corner of a polygon, in the file's own axes:
## that of its plane, or on a curve that of the curve there.
func normal(i: int, corner: int) -> Vector3:
	if curve[i] < 0:
		return _normal(i)
	return (_corners[Vector2i(curve[i], _points[_m.polygon_points[i][corner]])] as Vector3).normalized()

## The baked light at a corner of a polygon that has no picture of it: on a
## curve the same for every piece that meets there.
func tint(i: int, corner: int) -> Color:
	if curve[i] < 0:
		return _m.polygon_tint[i][corner]
	var sum: Array = _tints[Vector2i(curve[i], _points[_m.polygon_points[i][corner]])]
	return sum[0] / float(sum[1])
