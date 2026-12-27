class_name ModelLibrary
extends RefCounted
## Turns model files into meshes, skeletons and animations, each built once:
## once for all the levels that are played from the same files, see `_kept`.

const UNIT := LevelBuilder.UNIT
const CREASE := 60.0 ## degrees; a gentler edge is shaded round whatever the file says
const FITS := 75.0 ## a stored normal further than this from a face says nothing about it

class Kit:
	var file: ModelFile
	var mesh: ArrayMesh
	var skin: Skin
	var motions: AnimationLibrary
	var soft: Array[PackedInt32Array] = [] ## for each vertex that changes shape: vertex, node, place in the node's list
	var reach := 1.0 ## metres from its origin beyond which the model goes in no pose

var missing: PackedStringArray
var _files: GameFiles
var _materials: MaterialLibrary
var _kits := {}
var _smooth := true ## "Smoother model shading", as it stood when the level began
## A kit is the same in every level, and building those of one level takes a
## fifth of a second or more, so they outlast it: [the files they are from,
## whether they are shaded smooth, the kits]. Begun anew when either changes.
static var _kept := []

func _init(files: GameFiles, materials: MaterialLibrary) -> void:
	_files = files
	_materials = materials
	_smooth = Settings.values.get("smooth", true)
	if _kept.is_empty() or _kept[0] != files or _kept[1] != _smooth:
		_kept = [files, _smooth, {}]
	_kits = _kept[2]

func has(path: String) -> bool:
	return kit(path) != null

func kit(path: String) -> Kit:
	var key := path.replace("\\", "/").to_upper()
	if not _kits.has(key):
		var file := ModelFile.new()
		_kits[key] = _build(file) if file.parse(_files.read(key)) == OK else null
	if _kits[key] == null and not missing.has(key):
		missing.append(key)
	return _kits[key]

## A new model in the scene, or null when the file is missing.
func make(path: String, skin_path: String, scale := 1.0) -> ModelView:
	var k := kit(path)
	if k == null:
		return null
	var view := ModelView.new()
	view.setup(k, _materials.model_material(skin_path), scale)
	return view

## Unlike the levels, model files are right-handed: they face -Z, as in Godot.
static func place(v: Vector3) -> Vector3:
	return v * UNIT

static func turn(q: Quaternion) -> Quaternion:
	return q.normalized()

## A normal for every corner of every triangle, worked out from the shape.
## The files hold one normal for each point, and many do not fit: the corners of
## a crate only say up or down, so its sides were lit as if they lay flat. Here
## faces that meet gently share a normal and shade round, and so do faces the
## file joins at a point with a normal that suits them all, such as the four
## sides of an arm. Every other edge stays an edge.
static func _normals(f: ModelFile, points: PackedVector3Array) -> PackedVector3Array:
	var frames: Array[Basis] = [] # the pose the shape is measured in
	for i in f.nodes.size():
		var here := Basis.IDENTITY
		if not f.animations.is_empty():
			here = Basis(f.animations[0].turns[i][0])
		frames.append(frames[f.nodes[i].parent] * here if f.nodes[i].parent >= 0 else here)
	var places := points
	var stored := f.normals.duplicate()
	if not f.animations.is_empty():
		places = f.pose(f.animations[0], 0)
		for i in stored.size():
			stored[i] = frames[f.point_node[i]] * stored[i]
	var size := 0.0
	for p in places:
		size = maxf(size, p.length())
	var grid := maxf(size * 0.002, 0.0001)
	var spots := {} # points at one place count as one
	var spot_of := PackedInt32Array()
	for p in places:
		var key := Vector3i((p / grid).round())
		if not spots.has(key):
			spots[key] = spots.size()
		spot_of.append(spots[key])
	var faces := PackedVector3Array()
	var around: Array[Array] = [] # for each place: [face normal, angle there, point]
	around.resize(spots.size())
	for t in range(0, f.corners.size(), 3):
		var first := places[f.corners[t]]
		var normal := (places[f.corners[t + 2]] - first).cross(places[f.corners[t + 1]] - first)
		faces.append(normal.normalized() if normal.length() > 1e-9 else Vector3.ZERO)
		if faces[-1] == Vector3.ZERO:
			continue
		for k in 3:
			var c := f.corners[t + k]
			var one := (places[f.corners[t + (k + 1) % 3]] - places[c]).normalized()
			var other := (places[f.corners[t + (k + 2) % 3]] - places[c]).normalized()
			around[spot_of[c]].append([faces[-1], acos(clampf(one.dot(other), -1.0, 1.0)), c])
	var gentle := cos(deg_to_rad(CREASE))
	var fits := cos(deg_to_rad(FITS))
	var found := PackedVector3Array()
	for i in f.corners.size():
		var c := f.corners[i]
		var face := faces[i / 3]
		var sum := Vector3.ZERO
		if face != Vector3.ZERO:
			var joined := stored[c].dot(face) >= fits
			for other: Array in around[spot_of[c]]:
				if face.dot(other[0]) >= gentle or joined and other[2] == c and stored[c].dot(other[0]) >= fits:
					sum += other[0] * other[1]
		var normal := sum.normalized() if sum.length() > 1e-6 else stored[c]
		found.append(frames[f.point_node[c]].inverse() * normal if not frames.is_empty() else normal)
	return found

## How far from its origin a model reaches in any pose of any motion, in the
## file's units. The file's own box holds the model as it was made, and a motion
## may carry a part of it further: a gun's barrel swung up, a grenade put away.
## Each part's points are taken as a ball round their middle, so this is never
## too little and seldom much too much.
static func reach_of(f: ModelFile) -> float:
	var far := maxf(f.high.length(), f.low.length())
	var parts := f.nodes.size()
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	var used := PackedByteArray()
	low.resize(parts)
	high.resize(parts)
	used.resize(parts)
	var soft := {}
	# Points that change shape have a place for every key, relative to their own part.
	for n in parts:
		var list := f.nodes[n].soft_vertices
		for j in list.size():
			var part := f.point_node[list[j]] if list[j] < f.point_node.size() else -1
			if part < 0 or part >= parts:
				continue
			soft[list[j]] = true
			for a in f.animations:
				for key in a.times.size():
					var p := a.shapes[n][key * list.size() + j]
					low[part] = p if used[part] == 0 else low[part].min(p)
					high[part] = p if used[part] == 0 else high[part].max(p)
					used[part] = 1
	for i in f.points.size():
		var part := f.point_node[i]
		if soft.has(i) or part < 0 or part >= parts:
			continue
		low[part] = f.points[i] if used[part] == 0 else low[part].min(f.points[i])
		high[part] = f.points[i] if used[part] == 0 else high[part].max(f.points[i])
		used[part] = 1
	for a in f.animations:
		for key in a.times.size():
			var frames: Array[Transform3D] = []
			for i in parts:
				var here := Transform3D(Basis(a.turns[i][key]), a.places[i][key])
				frames.append(frames[f.nodes[i].parent] * here if f.nodes[i].parent >= 0 else here)
				if used[i] == 1:
					far = maxf(far, (frames[i] * ((low[i] + high[i]) * 0.5)).length() + (high[i] - low[i]).length() * 0.5)
	return far

func _build(f: ModelFile) -> Kit:
	var k := Kit.new()
	k.file = f
	k.reach = reach_of(f) * UNIT
	k.skin = Skin.new()
	for i in f.nodes.size():
		k.skin.add_bind(i, Transform3D.IDENTITY) # vertices are stored relative to their node
	var points := f.points.duplicate()
	if not f.animations.is_empty(): # parts that change shape keep their first shape
		for n in f.nodes.size():
			var soft := f.nodes[n].soft_vertices
			for i in soft.size():
				if soft[i] < points.size():
					points[soft[i]] = f.animations[0].shapes[n][i]
	var changes := f.nodes.any(func(n: ModelFile.ModelNode) -> bool: return not n.soft_vertices.is_empty()) and not f.animations.is_empty()
	var fresh := _normals(f, points) if _smooth else PackedVector3Array()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in f.corners.size():
		var c := f.corners[i]
		var n := f.normals[c] if fresh.is_empty() else fresh[i]
		tool.set_uv(f.uvs[i])
		if changes:
			tool.set_uv2(Vector2(c, 0.0)) # remembers which point a vertex came from
		tool.set_normal(n)
		tool.set_bones(PackedInt32Array([f.point_node[c], 0, 0, 0]))
		tool.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		tool.add_vertex(place(points[c]))
	tool.index()
	if not f.corners.is_empty():
		tool.generate_tangents()
	k.mesh = tool.commit()
	if changes:
		var spots := {}
		for n in f.nodes.size():
			for i in f.nodes[n].soft_vertices.size():
				spots[f.nodes[n].soft_vertices[i]] = Vector2i(n, i)
		var from: PackedVector2Array = k.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		for v in from.size():
			var spot: Vector2i = spots.get(int(from[v].x), Vector2i(-1, 0))
			if spot.x >= 0:
				k.soft.append(PackedInt32Array([v, spot.x, spot.y]))
	k.motions = AnimationLibrary.new()
	for a in f.animations:
		var motion := Animation.new()
		motion.length = maxf(a.seconds, 0.001)
		for n in f.nodes.size():
			var slot := motion.add_track(Animation.TYPE_POSITION_3D)
			motion.track_set_path(slot, "Bones:%d" % n)
			var spin := motion.add_track(Animation.TYPE_ROTATION_3D)
			motion.track_set_path(spin, "Bones:%d" % n)
			for i in a.times.size():
				motion.position_track_insert_key(slot, a.times[i], place(a.places[n][i]))
				motion.rotation_track_insert_key(spin, a.times[i], turn(a.turns[n][i]))
		var cues := motion.add_track(Animation.TYPE_METHOD)
		motion.track_set_path(cues, ".")
		for i in a.times.size():
			if a.cues[i] != "":
				motion.track_insert_key(cues, a.times[i], {"method": "announce", "args": [a.cues[i]]})
		var name := a.name.to_lower().validate_node_name()
		if not k.motions.has_animation(name):
			k.motions.add_animation(name, motion)
	return k
