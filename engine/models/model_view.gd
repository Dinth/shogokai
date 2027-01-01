class_name ModelView
extends Node3D
## One model in the scene: skeleton, mesh and animation player.

signal cue(text: String) ## text stored in an animation, such as FOOTSTEP_KEY
signal finished(motion: String)

var kit: ModelLibrary.Kit
var bones := Skeleton3D.new()
var body := MeshInstance3D.new()
var player := AnimationPlayer.new()
var _mesh: ArrayMesh ## own copy, for models that change shape
var _places: PackedVector3Array
var _loops := false ## the motions belong to every model of the kind, so each view repeats its own
var _speed := 1.0
var _carried := [] ## models fixed to this one, which take its light; one that is gone may still stand here

func setup(from: ModelLibrary.Kit, material: Material, scale_by: float) -> void:
	kit = from
	scale = Vector3.ONE * scale_by
	bones.name = "Bones"
	for i in kit.file.nodes.size():
		bones.add_bone(str(i)) # names in the files repeat, so numbers are used
		if kit.file.nodes[i].parent >= 0:
			bones.set_bone_parent(i, kit.file.nodes[i].parent)
	add_child(bones)
	body.mesh = kit.mesh
	body.skin = kit.skin
	body.material_override = material
	body.custom_aabb = AABB(-Vector3.ONE * kit.reach, Vector3.ONE * kit.reach * 2.0)
	body.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	bones.add_child(body)
	body.skeleton = body.get_path_to(bones)
	if not kit.soft.is_empty():
		_mesh = kit.mesh.duplicate()
		_places = _mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		body.mesh = _mesh
	add_child(player)
	player.add_animation_library("", kit.motions)
	player.animation_finished.connect(_on_end)
	if not kit.file.animations.is_empty():
		player.play(kit.file.animations[0].name.to_lower())
		player.advance(0.0)

## Moves the points that no bone carries, between the shapes of two keys.
func _process(_delta: float) -> void:
	if _mesh == null:
		set_process(false)
		return
	var motion := kit.file.find(player.current_animation) if player.current_animation != "" else null
	if motion == null or motion.times.is_empty() or not is_visible_in_tree():
		return
	var now := player.current_animation_position
	var key := clampi(motion.times.bsearch(now, false) - 1, 0, motion.times.size() - 1)
	var next := mini(key + 1, motion.times.size() - 1)
	var part := clampf(inverse_lerp(motion.times[key], motion.times[next], now), 0.0, 1.0) if next > key else 0.0
	for spot in kit.soft:
		var shape := motion.shapes[spot[1]]
		var many := kit.file.nodes[spot[1]].soft_vertices.size()
		_places[spot[0]] = ModelLibrary.place(shape[key * many + spot[2]].lerp(shape[next * many + spot[2]], part))
	_mesh.surface_update_vertex_region(0, 0, _places.to_byte_array())

func announce(text: String) -> void:
	cue.emit(text)

func has(motion: String) -> bool:
	return kit.motions.has_animation(motion)

func length(motion: String) -> float:
	return kit.motions.get_animation(motion).length if has(motion) else 0.0

## Plays a motion; looping ones keep going when asked for again. "blend" is
## the time over which the pose it finds turns into its own.
func play(motion: String, looping := false, blend := 0.12, speed := 1.0) -> bool:
	if not has(motion):
		return false
	_loops = looping
	_speed = speed
	if looping:
		if player.current_animation == motion and player.is_playing():
			return true
	elif player.assigned_animation == motion:
		# The same motion once more starts from its beginning. Only then is the
		# player stopped: stopped before every motion, none would ever blend.
		player.stop(true)
	player.play(motion, blend, speed)
	return true

## A looping motion starts again, any other is over.
func _on_end(motion: StringName) -> void:
	if _loops:
		player.play(motion, 0.0, _speed)
	else:
		finished.emit(String(motion))

## Shows the last pose of a motion at once.
func settle(motion: String) -> void:
	if play(motion, false, 0.0):
		player.seek(player.current_animation_length, true)

## Half of the box the game uses for this model, in level units.
func dims(motion := "") -> Vector3:
	for a in kit.file.animations:
		if motion == "" or a.name.nocasecmp_to(motion) == 0:
			return a.dims * scale.x
	return Vector3.ONE * 16.0

func bone(wanted: String) -> int:
	for i in kit.file.nodes.size():
		if kit.file.nodes[i].name.nocasecmp_to(wanted) == 0:
			return i
	return -1

func attach(wanted: String, thing: Node3D) -> bool:
	var index := bone(wanted)
	if index < 0:
		return false
	var hook := BoneAttachment3D.new()
	bones.add_child(hook)
	hook.bone_idx = index
	hook.add_child(thing)
	if thing is ModelView:
		_carried.append(thing)
	return true

## The light here, for the body and for what is fixed to it: a gun, a turret.
func set_light(color: Color) -> void:
	body.set_instance_shader_parameter("tint", color)
	for thing: Variant in _carried:
		if is_instance_valid(thing):
			thing.set_light(color)

## The light that gives the body its shape, see Stage.key_at: the way towards
## it in the scene, as long as the light is strong, and its colour. What is fixed
## to the body has it too.
func set_key(towards: Vector3, color: Color) -> void:
	var strength := towards.length()
	var way := towards / strength if strength > 0.001 else Vector3.UP
	body.set_instance_shader_parameter("key", Vector4(way.x, way.y, way.z, strength))
	body.set_instance_shader_parameter("key_tint", color)
	for thing: Variant in _carried:
		if is_instance_valid(thing):
			thing.set_key(towards, color)

func set_flash(amount: float) -> void:
	body.set_instance_shader_parameter("flash", amount)

## The foremost points of the mesh in a pose, as [bone, place on that bone].
## With "both", one for each side, for weapons held in both hands.
func tips(motion: String, both: bool) -> Array:
	settle(motion if has(motion) else kit.file.animations[0].name.to_lower())
	var poses: Array[Transform3D] = []
	for i in bones.get_bone_count():
		poses.append(bones.get_bone_global_pose(i))
	var middle := 0.0
	var places := PackedVector3Array()
	for i in kit.file.points.size():
		places.append(poses[kit.file.point_node[i]] * ModelLibrary.place(kit.file.points[i]))
		middle += places[i].x / kit.file.points.size()
	var found := []
	for hand: int in [1, -1] if both else [0]:
		var best := -1
		for i in places.size():
			if (hand == 0 or signf(places[i].x - middle) == hand) and (best < 0 or places[i].z < places[best].z):
				best = i
		if best >= 0:
			found.append([kit.file.point_node[best], ModelLibrary.place(kit.file.points[best])])
	return found
