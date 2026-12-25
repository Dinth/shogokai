extends SceneTree
## Opens and closes every movable door in the user's levels, then walks a real
## player through some of them and gives one a ride on every lift.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_doors.gd -- <game folder> <part> <parts>

func _init() -> void:
	Player.register_actions()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	files.mount_archive(args[0].path_join("SHOGO.REZ"))
	var paths := files.list("DAT")
	var opened := 0
	var closed := 0
	var total := 0
	var passed := 0
	var walked := 0
	var rides := 0
	var rode := 0
	var returned := 0
	var barred := 0
	var bars := 0
	for n in range(int(args[1]), paths.size(), int(args[2])):
		var world := WorldFile.new()
		world.parse(files.read(paths[n]))
		var builder := LevelBuilder.new()
		root.add_child(builder)
		builder.build(world, files, paths[n])
		var doors: Array[Node] = builder.find_children("*", "AnimatableBody3D", true, false).filter(func(n: Node) -> bool: return n is SlidingDoor)
		for i in 5:
			await physics_frame
		var lifts: Array[Node] = doors.filter(func(d: Node) -> bool: return d.is_lift() or _is_pillar(d))
		doors = doors.filter(func(d: Node) -> bool: return not lifts.has(d))
		var mates := _mates(world, builder)
		# Some stand open until a message shuts them for good. The player goes
		# through before that, and must not get through afterwards.
		var barriers := doors.filter(func(d: SlidingDoor) -> bool: return d.starts_open() and d.stays() and not d.opens_itself())
		var was_open := {}
		for door: Node3D in barriers:
			was_open[door] = await _walk_through(door, mates)
		var visitors: Array[Node3D] = []
		for door: Node3D in doors:
			var visitor := Node3D.new()
			visitor.position = door.bounds().get_center()
			visitor.add_to_group("player")
			root.add_child(visitor)
			visitors.append(visitor)
			if not door.opens_itself():
				door.operate()
		var reached := {}
		for i in 1900: # the slowest take half a minute
			await physics_frame
			if i > 420 and reached.size() == doors.size():
				break
			for door in doors:
				if door.away():
					reached[door] = true
		for door in doors:
			total += 1
			if reached.has(door):
				opened += 1
			else:
				print("STAYS SHUT ", paths[n].get_file(), " ", door.name)
		for visitor in visitors:
			visitor.free()
		for i in 560: # lifts called by the visitors go home first
			await physics_frame
		var riders: Array[Player] = []
		var starts: Array[float] = []
		var ends: Array[float] = []
		for lift: Node3D in lifts:
			var box: AABB = lift.bounds()
			var rider := Player.new()
			var on_top := Vector3(box.get_center().x, box.end.y + 1.0, box.get_center().z)
			var down := PhysicsRayQueryParameters3D.create(on_top, on_top + Vector3.DOWN * 0.95)
			down.from.y = box.position.y + 1.4 # a cabin has a floor to stand on
			down.to.y = box.position.y - 0.1
			down.from += lift.position # some start at their far end
			down.to += lift.position
			var floor_hit := root.world_3d.direct_space_state.intersect_ray(down)
			if box.size.y > 1.4 and floor_hit and floor_hit.collider == lift:
				on_top.y = floor_hit.position.y - lift.position.y + 1.0
			starts.append(on_top.y - box.end.y)
			ends.append(lift.end())
			rider.setup(Transform3D(Basis.IDENTITY, on_top + lift.position), "foot")
			root.add_child(rider)
			riders.append(rider)
		for i in 30:
			await physics_frame
		for lift in lifts:
			if not lift.opens_itself():
				lift.operate()
				for mate: SlidingDoor in mates.get(lift, []): # a hatch above it, for one
					if not mate.is_lift() and not mate.opens_itself() and mate.at_home():
						mate.operate()
		var above := {} ## how high each rider was when the lift arrived
		for i in 1900:
			await physics_frame
			if i > 60 and above.size() == lifts.size():
				break
			for n_lift in lifts.size():
				if lifts[n_lift].resting() and lifts[n_lift].end() != ends[n_lift] and not above.has(n_lift):
					above[n_lift] = riders[n_lift].global_position.y - lifts[n_lift].bounds().end.y - lifts[n_lift].position.y
		for i in lifts.size():
			rides += 1
			if above.has(i) and absf(above[i] - starts[i]) < 0.5:
				rode += 1
			else:
				print("NOT CARRIED ", paths[n].get_file(), " ", lifts[i].name, " arrived ", above.has(i), " above ", snappedf(above.get(i, 0.0), 0.01), " began ", snappedf(starts[i], 0.01))
		for rider in riders:
			rider.free()
		for i in 2400: # home again, however slow
			await physics_frame
			if i > 560 and lifts.all(func(l: Node) -> bool: return l.at_home() or l.stays()):
				break
		for lift in lifts:
			returned += int(lift.at_home() or lift.stays())
			if not lift.at_home() and not lift.stays():
				print("NOT BACK ", paths[n].get_file(), " ", lift.name)
		for door in doors:
			var rests: bool = door.at_home() or door.stays() or door.open_for() > 600.0 # one is told to wait a day
			closed += int(rests)
			if not rests:
				print("NOT CLOSED ", paths[n].get_file(), " ", door.name)
		for door: Node3D in doors:
			var result := await _walk_through(door, mates)
			if door in barriers:
				if was_open[door] >= 0:
					bars += 1
					if was_open[door] == 1 and result == 0:
						barred += 1
					else:
						print("BARRIER ", paths[n].get_file(), " ", door.name, " before ", was_open[door], " after ", result)
				continue
			walked += int(result >= 0)
			passed += int(result == 1)
			if result == 0:
				print("BLOCKED ", paths[n].get_file(), " ", door.name)
		builder.free()
	print("OPENED ", opened, " CLOSED ", closed, " OF ", total, "; PASSED ", passed, " OF ", walked, "; RODE ", rode, " RETURNED ", returned, " OF ", rides, "; BARRED ", barred, " OF ", bars)
	quit()

## A part that rises with open air above it can lift somebody without being a
## lift by name or floor: a pillar that comes up out of the lava, for one.
func _is_pillar(d: SlidingDoor) -> bool:
	var box := d.bounds()
	if d.opens_itself() or d.starts_open() or d.travel().y < 1.0 or d.travel().y < 0.9 * d.travel().length() or minf(box.size.x, box.size.z) < 1.1:
		return false
	# Coils without substance and force fields that shoot away carry nobody.
	if d.find_children("*", "CollisionShape3D", false, false).is_empty() or d.travel().y / d._open_seconds > 12.0:
		return false
	var top := Vector3(box.get_center().x, box.end.y, box.get_center().z)
	var ray := PhysicsRayQueryParameters3D.create(top + Vector3.UP * 0.05, top + Vector3.UP * 2.0, 1, [d.get_rid()])
	return root.world_3d.direct_space_state.intersect_ray(ray).is_empty()

## Which doors a single box sets off together.
func _mates(world: WorldFile, builder: LevelBuilder) -> Dictionary:
	var by_name := {}
	for part: Array in builder.parts:
		if part[0] is SlidingDoor:
			by_name.get_or_add(String(part[1].get("Name", "")).to_lower(), []).append(part[0])
	var mates := {}
	for o in world.objects:
		var group := []
		for i in range(1, 11):
			group.append_array(by_name.get(String(o.get("TargetName%d" % i, "")).to_lower(), []))
		for door: SlidingDoor in group:
			for other: SlidingDoor in group:
				if other != door:
					mates.get_or_add(door, []).append(other)
	return mates

## 1 when a player gets through, 0 when stuck, -1 when the spot is unsuitable.
func _walk_through(door: Node3D, mates: Dictionary) -> int:
	var box: AABB = door.bounds()
	if box.size.y < 1.6 or minf(box.size.x, box.size.z) > 1.0 or maxf(box.size.x, box.size.z) < 1.0:
		return -1
	var across := Vector3.RIGHT if box.size.x < box.size.z else Vector3.BACK
	var middle := box.get_center()
	var space := root.world_3d.direct_space_state
	var feet := Vector3(middle.x, box.position.y + 0.3, middle.z)
	var lifted := []
	for side in [1.0, -1.0]: # both sides need a floor and open space
		var spot: Vector3 = feet + across * side * 2.0
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 0.8))
		if not ground:
			return -1
		lifted.append(ground.collider is SlidingDoor)
		for height in [0.3, 1.0]:
			var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * height, feet + Vector3.UP * height, 0xffffffff, [door.get_rid()])
			if space.intersect_ray(ray):
				return -1
	if lifted[1] and not lifted[0]: # do not begin on a lift, it would leave
		across = -across
	# Many doors keep a strip in the doorway, so aim for the middle of the gap.
	var along := Vector3(across.z, 0.0, across.x).abs()
	var gap: float = door.travel().dot(along)
	var width := box.size.dot(along)
	if absf(gap) > 0.1 and absf(gap) < width and absf(door.travel().y) < 0.3: # slanted ones clear the middle
		feet -= along * signf(gap) * (width - absf(gap)) * 0.5
	var player := Player.new()
	player.setup(Transform3D(Basis.looking_at(across), feet - across * 2.0 + Vector3.UP * 0.8), "foot")
	root.add_child(player)
	for leaf: SlidingDoor in door.get_parent().find_children("*", "AnimatableBody3D", true, false).filter(func(n: Node) -> bool: return n is SlidingDoor):
		# double doors share one trigger, so both leaves open together
		if not leaf.opens_itself() and leaf.at_home() and not leaf.starts_open() and (leaf.bounds().grow(0.7).intersects(box) or leaf in mates.get(door, [])):
			leaf.operate()
	Input.action_press("move_forward")
	var through := false
	for i in 420: # runs straight at the door without waiting for it
		await physics_frame
		if (player.global_position - feet).dot(across) > 0.8:
			through = true
			break
	Input.action_release("move_forward")
	player.free()
	return int(through)
