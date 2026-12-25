class_name ModelLibrary
extends RefCounted
## Turns model files into meshes, skeletons and animations, each built once.

const UNIT := LevelBuilder.UNIT

class Kit:
	var file: ModelFile
	var mesh: ArrayMesh
	var skin: Skin
	var motions: AnimationLibrary
	var soft: Array[PackedInt32Array] = [] ## for each vertex that changes shape: vertex, node, place in the node's list

var missing: PackedStringArray
var _files: GameFiles
var _materials: MaterialLibrary
var _kits := {}

func _init(files: GameFiles, materials: MaterialLibrary) -> void:
	_files = files
	_materials = materials

func has(path: String) -> bool:
	return kit(path) != null

func kit(path: String) -> Kit:
	var key := path.replace("\\", "/").to_upper()
	if not _kits.has(key):
		var file := ModelFile.new()
		_kits[key] = _build(file) if file.parse(_files.read(key)) == OK else null
		if _kits[key] == null:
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

func _build(f: ModelFile) -> Kit:
	var k := Kit.new()
	k.file = f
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
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in f.corners.size():
		var c := f.corners[i]
		var n := f.normals[c]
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
