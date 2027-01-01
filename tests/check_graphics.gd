extends SceneTree
## The graphical improvements, each with its switch on and off, without a
## screen: a blast must leave its mark, rubble and smoke and shake a view
## nearby; a rocket must draw smoke; water must answer a shot, a blast and
## whoever falls in; and the shading of the models must fit their shapes.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_graphics.gd -- <game folder>

var stage: Stage
var player: Player
var builder: LevelBuilder
var world: WorldFile
var failed := 0

## A level in which people and things stand in the same light everywhere, in one colour.
class OneLight extends BodyLight:
	var shade := Color.WHITE
	func at(_place: Vector3) -> Color:
		return shade

## And one whose floors are all lit alike.
class OneFloor extends FloorLight:
	var shade := Color.WHITE
	func at(_place: Vector3, _smooth := false) -> Color:
		return shade

func _init() -> void:
	Player.register_actions()
	Settings.place = "user://test_settings.cfg"
	seed(7)
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

func _wait(seconds: float) -> void:
	for i in roundi(seconds * 60.0):
		await physics_frame

func _files() -> GameFiles:
	var files := GameFiles.new()
	files.mount_archive(OS.get_cmdline_user_args()[0].path_join("SHOGO.REZ"))
	return files

func _load(level: String) -> void:
	for old: Node in [player, stage, builder]:
		if old:
			old.queue_free()
	var files := _files()
	var sounds := GameFiles.new()
	sounds.mount_archive(OS.get_cmdline_user_args()[0].path_join("SOUND.REZ"))
	world = WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % level))
	builder = LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, level)
	stage = Stage.new()
	root.add_child(stage)
	stage.setup(files, builder, world, sounds)
	await _wait(0.05)
	player = Player.new()
	player.setup(builder.spawn, builder.spawn_body)
	root.add_child(player)
	player.arm(stage, stage.mechs)
	player.health = 1e7
	await _wait(6.0) # what the effects showed once to be ready is gone by then

func _rings() -> Array:
	return stage.effects.get_children().filter(func(c: Node) -> bool:
		return c is MeshInstance3D and not c.is_queued_for_deletion() and c.material_override is StandardMaterial3D and c.material_override.albedo_texture == stage.effects._ripple)

## What the effects hold: [scorch marks, pieces of rubble, sets of particles, rings on water].
## Without a screen particles never end, so their sets only ever grow.
func _count() -> Array[int]:
	var found: Array[int] = [stage.effects._scorches.size(), 0, 0, 0]
	for one in stage.effects.get_children():
		if one.is_queued_for_deletion():
			continue
		found[1] += int(one is RigidBody3D)
		found[2] += int(one is GPUParticles3D)
	found[3] = _rings().size() if stage.effects._ripple else 0
	return found

func _run() -> void:
	Settings.values = Settings.FIRST.duplicate()
	Settings.values.blast_force = false # what a blast shows is looked at from where the player stands
	for id in Settings.GRAPHICS: # all but the one that needs a program fetched first
		_expect("%s is a switch that starts %s" % [id, "off" if id == "enlarged" else "on"], Settings.FIRST.get(id) == (id != "enlarged"))
	await _blasts("06_ENTRANCE", true) # under a sun
	await _grounded(true)
	await _impacts(true)
	await _blasts("16_SLUMS", false) # lit by the baked light alone
	await _grounded(false)
	await _impacts(false)
	await _water()
	await _light_and_air()
	await _far_and_misty()
	_models()
	_sharpness()
	_rounding()
	_rounded_level("13_NEW_MCA")
	_haze_level("30_RESEARCH")
	_mist_levels()
	print("GRAPHICS %s" % ("all good" if failed == 0 else "%d FAILED" % failed))
	quit(1 if failed else 0)

func _blasts(level: String, sunny: bool) -> void:
	print(level)
	await _load(level)
	var ahead: Vector3 = -player.global_basis.z
	var spot := stage.floor_below(player.global_position + ahead * (9.0 if stage.mechs else 5.0), player) + Vector3.UP * 0.05
	var rocket := 3 if stage.mechs else 19
	_expect("the level is lit as expected", builder.materials.outdoor.is_empty() != sunny)
	Settings.values.aftermath = false
	var before := _count()
	Shot.go_off(stage, rocket, spot, 0.0, null, null)
	var plain := _count()
	_expect("switched off, a blast leaves no mark, rubble or smoke", plain[0] == before[0] and plain[1] == before[1], str(plain))
	_expect("switched off, the view stays still", player._shake == 0.0)
	var smokeless := plain[2] - before[2]
	await _wait(3.0)
	Settings.values.aftermath = true
	before = _count()
	player._dice.seed = 11 # the shaking is thrown with dice: the same ones every time, or the roll looked at below is now and then too small to count
	Shot.go_off(stage, rocket, spot, 0.0, null, null)
	var after := _count()
	_expect("a blast scorches the ground", after[0] == before[0] + 1, "as a %s" % stage.effects._scorches[-1].get_class())
	_expect("the mark is of the kind the level's light can darken", stage.effects._scorches[-1] is Decal == sunny)
	_expect("the mark lies on the ground by the blast", stage.effects._scorches[-1].global_position.distance_to(spot) < 4.0 and absf(stage.effects._scorches[-1].global_position.y - spot.y) < 0.2)
	_expect("it throws rubble", after[1] == before[1] + Effects.RUBBLE, "%d pieces" % (after[1] - before[1]))
	_expect("it leaves smoke", after[2] - before[2] > smokeless, "%d sets of particles against %d" % [after[2] - before[2], smokeless])
	_expect("it shakes a view nearby", player._shake > 0.05, "%.2f" % player._shake)
	var aim: Basis = player.camera.global_basis
	var place: Vector3 = player.camera.global_position
	await _wait(0.1)
	_expect("the shaken view rolls", absf(player.camera.rotation.z) > 0.0001)
	_expect("and still points where it did, from where it was", (-player.camera.global_basis.z).dot(-aim.z) > 0.99999 and player.camera.global_position.distance_to(place) < 0.02)
	await _wait(1.0)
	_expect("the view comes to rest level", player._shake == 0.0 and player.camera.rotation.z == 0.0 and player.camera.h_offset == 0.0)
	await _wait(1.6)
	var pieces := stage.effects.get_children().filter(func(c: Node) -> bool: return c is RigidBody3D and not c.is_queued_for_deletion())
	var down := pieces.filter(func(p: RigidBody3D) -> bool: return p.linear_velocity.length() < 2.0 and p.global_position.y > spot.y - 6.0).size()
	_expect("the rubble has come down on the level", pieces.size() == Effects.RUBBLE and down >= Effects.RUBBLE - 2, "%d of %d lie" % [down, pieces.size()])
	await _wait(6.0)
	_expect("the rubble is cleared away, the mark stays", _count()[1] == 0 and _count()[0] == after[0])
	player.shake(0.0)
	Shot.go_off(stage, rocket, spot + ahead * 400.0, 0.0, null, null)
	_expect("a blast far off shakes nothing", player._shake == 0.0)
	var marked: Vector3 = stage.effects._scorches[-1].global_position
	for i in Effects.MAX_SCORCHES + 5:
		stage.effects._burn(Vector3(marked.x, spot.y - 0.05, marked.z), Vector3.UP, 1.0)
	_expect("old marks make way for new ones", stage.effects._scorches.size() == Effects.MAX_SCORCHES)
	# rockets
	Settings.values.aftermath = false
	var from: Vector3 = player.camera.global_position + Vector3.UP * 1.0
	var laid: int = stage.effects.laid
	stage.fire(rocket, from, ahead, from, null)
	await _wait(0.2)
	_expect("switched off, a rocket draws no smoke", stage.effects.laid == laid)
	Settings.values.aftermath = true
	stage.fire(rocket, from, ahead, from, null)
	await _wait(0.2)
	var flown: float = Arms.of(rocket).speed * LevelBuilder.UNIT * 0.2
	_expect("a rocket draws smoke behind it, without a gap", stage.effects.laid - laid >= 10 and stage.effects.laid - laid >= flown / 1.5, "%d puffs over about %.1f m" % [stage.effects.laid - laid, flown])
	await _wait(9.0) # the rocket has met something or burnt out
	laid = stage.effects.laid
	stage.fire(4 if stage.mechs else 15, from, ahead, from, null)
	await _wait(0.2)
	_expect("other shots draw none", stage.effects.laid == laid)

## Puts one enemy on open ground in front of the player, facing the player.
func _place(ahead: float, what := {}) -> Fighter:
	var one := Fighter.new()
	var o := {"class": "CMC_Trooper", "Filename": "models\\enemies\\onfoot\\trooper.abc", "Skin": "", "WeaponId": 15.0, "HitPoints": -1.0}
	o.merge(what, true)
	if not one.setup(o, stage):
		return null
	stage.add_child(one)
	one.global_position = stage.floor_below(player.global_position - player.global_basis.z * ahead, player) + Vector3.UP * one.half.y
	one.global_rotation.y = player.global_rotation.y + PI
	one.calm = true
	one.settle(stage)
	return one

func _props() -> Array:
	return stage.get_children().filter(func(p: Node) -> bool: return p is Prop and not p.is_queued_for_deletion())

## How often the light of the floor changes by a step that can be seen between
## two places two centimetres apart, on lines out from a place.
func _steps(at: Vector3, smooth: bool) -> int:
	var steps := 0
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(0.7, 0.0, 0.7), Vector3(-0.7, 0.0, 0.7)]:
		var last: Color = stage.light.at(at - way * 5.0, smooth)
		for i in range(1, 500):
			var now: Color = stage.light.at(at + way * (i * 0.02 - 5.0), smooth)
			steps += int(absf(now.r - last.r) + absf(now.g - last.g) + absf(now.b - last.b) > 0.02)
			last = now
	return steps

## Light and shadow on characters, in the level that is loaded.
func _grounded(sunny: bool) -> void:
	print("  light and shadow on characters")
	var put := 0
	for o: Dictionary in world.objects: # the level's own things; its people stay out
		if put < 60 and o["class"] in ["Prop", "GlassProp"] and o.get("Filename", "") != "" and stage.put(o, LevelBuilder.to_godot(o["Pos"]), LevelBuilder.to_basis(o["Rotation"])):
			put += 1
	var with_shadow := _props().filter(func(p: Prop) -> bool: return p._shadow != null)
	_expect("things that stand in the level have a shadow under them", with_shadow.size() > 0, "%d of %d" % [with_shadow.size(), _props().size()])
	if with_shadow.size() > 0:
		var thing: Prop = with_shadow[0]
		_expect("of the kind the level's light can darken", thing._shadow._mark is Decal == sunny, thing._shadow._mark.get_class())
		thing._shadow.free()
		thing._shadow = null
		Settings.values.grounded = false
		thing.ground()
		_expect("switched off, a thing gets none", thing._shadow == null)
		Settings.values.grounded = true
		thing.ground()
		_expect("switched on, it gets one", thing._shadow != null)
	Settings.values.grounded = false
	var plain := _place(5.0)
	await _wait(0.2)
	_expect("switched off, nobody has a shadow", plain._shadow == null)
	plain._tint = Color.BLACK
	plain._tint_goal = Color.BLACK
	plain.push(Vector3.RIGHT, 3.0)
	await physics_frame
	await physics_frame
	_expect("switched off, the light on somebody who moves changes at once", plain._tint == plain._tint_goal and plain._tint != Color.BLACK, str(plain._tint))
	plain.free()
	Settings.values.grounded = true
	var one := _place(5.0)
	await _wait(0.2)
	_expect("switched on, somebody has a shadow", one._shadow != null and one._shadow._mark is Decal == sunny)
	var feet := one.global_position + Vector3.DOWN * one.half.y
	if sunny:
		var lit := stage.in_sun(feet + Vector3.UP * 0.5)
		_expect("the sun shines through the sky, which is a wall of the level", stage.in_sun(player.global_position) or lit or not stage.can_see(feet, feet + Vector3.UP * 300.0), "on the player: %s" % stage.in_sun(player.global_position))
		_expect("under the sun the sun's own shadow does, in the shade this one", one._shadow.shows() != lit, "in the sun: %s" % lit)
		# Models shaped by light: under a sun the sun does it, and the light of their own is for the shade.
		var chest := one.global_position + Vector3.UP * one.half.y * 0.3
		var kept_lamps: Dictionary = stage._lamps
		stage._lamps = {}
		_expect("in the sun the sun alone shapes a body, in the shade a light from the open sky", is_zero_approx(stage.key_at(chest)[0].length()) == stage.in_sun(chest), "in the sun: %s, %.2f" % [stage.in_sun(chest), stage.key_at(chest)[0].length()])
		var roof := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(30.0, 0.3, 30.0)
		roof.add_child(shape)
		root.add_child(roof)
		roof.global_position = one.global_position + Vector3.UP * 6.0
		await _wait(0.1)
		one._ground(1.0)
		_expect("under a roof it shows", one._shadow.shows())
		var shaded: Array = stage.key_at(chest)
		_expect("under a roof that light is there, dim, from above and the sun's side", not stage.in_sun(chest) and is_equal_approx(shaded[0].length(), Stage.KEY_DIM) and shaded[0].normalized().dot(Vector3.UP) > 0.8 and shaded[0].dot(stage.sun_way) > 0.0, "%.2f" % shaded[0].length())
		stage._lamps = kept_lamps
		roof.free()
		await _wait(0.1)
		one._ground(1.0)
		_expect("and is gone again when the sun is back", one._shadow.shows() != lit)
	else:
		_expect("it shows", one._shadow.shows())
	one._shadow._shaded = true
	one._shadow._look = 1e6
	one._shadow._way = Vector3.ZERO # no lamp draws it out: that is looked at further down
	one._shadow._way_goal = Vector3.ZERO
	one._ground(1.0)
	_expect("it lies on the ground under the feet", one._shadow.shows() and one._shadow._mark.global_position.distance_to(feet) < 0.08, "%.2f m off" % one._shadow._mark.global_position.distance_to(feet))
	one.set_physics_process(false)
	one.global_position += Vector3.UP * 30.0
	one._ground(1.0)
	_expect("high in the air it throws none", not one._shadow.shows())
	one.global_position -= Vector3.UP * 30.0
	one._ground(1.0)
	one.set_physics_process(true)
	one._tint = Color.BLACK
	one._tint_goal = Color.BLACK
	one.push(Vector3.RIGHT, 3.0)
	await physics_frame
	await physics_frame
	_expect("switched on, the light on somebody who moves comes in softly", one._tint != one._tint_goal and one._tint != Color.BLACK, "%s on the way to %s" % [one._tint, one._tint_goal])
	await _wait(2.0)
	_expect("and arrives", one._tint == one._tint_goal and one._tint == stage.light_at(one.global_position))
	var rough := _steps(one.global_position, false)
	var even := _steps(one.global_position, true)
	if sunny and rough < 4:
		print("  (the floor here is lit evenly: %d steps)" % rough)
	else:
		_expect("so it changes in fewer steps that can be seen", rough >= 4 and even * 2 <= rough, "%d steps as stored, %d read between" % [rough, even])
	var kit := Pickup.new()
	kit.setup({"class": "FirstAid_25"}, stage)
	stage.add_child(kit)
	kit.global_position = stage.floor_below(player.global_position - player.global_basis.z * 7.0, player)
	kit.settle(stage)
	_expect("what lies to be picked up has a shadow too", kit._shadow != null)
	kit.free()
	one.free()

func _sets() -> int:
	return stage.effects.get_children().filter(func(c: Node) -> bool: return c is GPUParticles3D).size()

func _loose_pieces() -> Array:
	return stage.effects.get_children().filter(func(c: Node) -> bool: return c is RigidBody3D and not c.is_queued_for_deletion())

## Hits and breakage, in the level that is loaded.
func _impacts(sunny: bool) -> void:
	print("  hits and breakage")
	var eye: Vector3 = player.camera.global_position
	# marks on a body
	var one := _place(5.0)
	one.health = 1e6
	one.set_physics_process(false)
	await _wait(0.2)
	var chest := one.global_position + Vector3.UP * one.half.y * 0.3 - one.global_basis.z * 0.15
	Settings.values.impacts = false
	one.struck(1.0, chest, null, one.global_basis.z)
	await process_frame
	_expect("switched off, a hit leaves no mark and no flash", one._marks.is_empty() and one.view.body.get_instance_shader_parameter("flash") in [null, 0.0])
	Settings.values.impacts = true
	one.struck(1.0, chest, null, one.global_basis.z)
	var mark: Variant = one.view.body.get_instance_shader_parameter("hit_a")
	_expect("a hit leaves a mark on the body where it landed", one._marks.size() == 1 and mark is Vector4 and mark.w > 0.0 and (one.view.body.global_transform * Vector3(mark.x, mark.y, mark.z)).distance_to(chest) < 0.05)
	var wound: Variant = one.view.body.get_instance_shader_parameter("wound")
	_expect("on a person it is blood", wound is Color and wound.r > wound.g * 4.0 and wound.a == 0.0, str(wound))
	await process_frame
	await process_frame
	var flash: Variant = one.view.body.get_instance_shader_parameter("flash")
	_expect("and the body flashes", flash is float and flash > 0.0, str(flash))
	await _wait(0.4)
	_expect("for a moment", one.view.body.get_instance_shader_parameter("flash") == 0.0)
	for i in 5:
		one.struck(1.0, chest + Vector3.UP * 0.05 * i, null, one.global_basis.z)
	_expect("a body shows the last few hits", one._marks.size() == Fighter.MARKS)
	one.set_physics_process(true)
	await _wait(Fighter.MARK_LASTS + 0.3)
	mark = one.view.body.get_instance_shader_parameter("hit_a")
	_expect("the marks fade away", one._marks.is_empty() and mark.w == 0.0)
	one.struck(1.0, chest, null, one.global_basis.z)
	one.hurt(1e7, chest, null)
	await _wait(Fighter.MARK_LASTS + 0.5)
	_expect("but stay on the dead", one._marks.size() == 1 and one.view.body.get_instance_shader_parameter("hit_a").w > 0.0)
	one.free()
	for dropped: Node in get_nodes_in_group("loose"):
		dropped.queue_free()
	# a machine
	var mech := _place(8.0, {"class": "CMC_Andra5", "Filename": "models\\enemies\\mca\\andra5.abc", "WeaponId": 0.0})
	mech.health = 1e7
	mech.set_physics_process(false)
	await _wait(0.2)
	wound = mech.view.body.get_instance_shader_parameter("wound")
	_expect("on a machine the mark is scorched and glows", mech.machine and wound.a == 1.0 and wound.r < 0.1, str(wound))
	var thrown := {}
	for on: bool in [false, true]:
		Settings.values.impacts = on
		var before := _sets()
		stage.fire(4, eye, (mech.global_position - eye).normalized(), eye, player)
		thrown[on] = _sets() - before
	_expect("a shot that hits a machine throws more sparks", thrown[true] == thrown[false] + 2, "%d sets of particles against %d" % [thrown[true], thrown[false]])
	mech.free()
	await _wait(0.1)
	# bullet marks
	var down := (stage.floor_below(player.global_position - player.global_basis.z * 3.0, player) - eye).normalized()
	var kinds := {}
	for on: bool in [false, true]:
		Settings.values.impacts = on
		stage.fire(4, eye, down, eye, player)
		kinds[on] = stage.effects._marks[-1]
	var floor_hit := stage.ray(eye, eye + down * 50.0, player, Stage.WORLD)
	_expect("switched off, a bullet mark is laid over the wall as ever", kinds[false] is Decal)
	if sunny:
		_expect("under a sun it is with the switch on too", kinds[true] is Decal)
	else:
		var flat: Node3D = kinds[true]
		_expect("where only the baked light shines it is a flat piece that shows", flat is MeshInstance3D and flat.material_override is ShaderMaterial)
		_expect("it lies on what was hit and belongs to it", flat.get_parent() == floor_hit.collider and absf((flat.global_position - floor_hit.position).dot(floor_hit.normal) - 0.006) < 0.002 and flat.global_position.distance_to(floor_hit.position) < 0.02)
		var lit: Variant = flat.get_instance_shader_parameter("lit")
		_expect("and takes the light of the place", lit is Vector3 and lit.length() > 0.0, str(lit))
		stage.effects.mark(floor_hit.position, Vector3.RIGHT, 0.3)
		_expect("where the wall is not flat for all of it, it is laid over as ever", stage.effects._marks[-1] is Decal)
	for i in Effects.MAX_MARKS + 10:
		stage.effects.mark(floor_hit.position, floor_hit.normal, 0.2, "STONE1", floor_hit.collider if i % 2 else null)
	await _wait(0.1)
	var alive := stage.effects._marks.filter(func(m: Node3D) -> bool: return is_instance_valid(m) and not m.is_queued_for_deletion())
	_expect("old bullet marks make way for new ones", stage.effects._marks.size() == Effects.MAX_MARKS and alive.size() == Effects.MAX_MARKS)
	# breakage
	await _wait(1.0)
	var place := Transform3D(Basis.IDENTITY, stage.floor_below(player.global_position - player.global_basis.z * 4.0, player) + Vector3.UP * 0.6)
	Settings.values.impacts = false
	stage.effects.debris(place, Vector3.ONE * 0.4, Color(0.5, 0.4, 0.3), false, 8)
	_expect("switched off, what breaks throws no pieces", _loose_pieces().is_empty() and stage.effects.pieces == 0)
	Settings.values.impacts = true
	stage.effects.debris(place, Vector3.ONE * 0.4, Color(0.5, 0.4, 0.3), false, 8)
	var crate := _loose_pieces()
	_expect("what breaks throws pieces of itself", crate.size() == 8 and stage.effects.pieces == 8)
	var look: Material = crate[0].get_child(0).material_override
	var colour: Color = look.albedo_color if look is StandardMaterial3D else look.get_shader_parameter("tone")
	_expect("in its own colour", colour.r > colour.b and (look is ShaderMaterial or look.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED), str(colour))
	_expect("lit by the level's light where no sun shines, by the sun where one does", look is ShaderMaterial != sunny)
	stage.effects.debris(place, Vector3(0.6, 0.5, 0.02), Color.WHITE, true, 6)
	var shards := _loose_pieces().filter(func(p: Node) -> bool: return not p in crate)
	_expect("glass falls as clear shards", shards.size() == 6 and shards[0].get_child(0).material_override.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and shards[0].get_child(0).scale.y < shards[0].get_child(0).scale.x * 0.3)
	await _wait(2.5)
	var lying := _loose_pieces().filter(func(p: RigidBody3D) -> bool: return p.linear_velocity.length() < 1.0 and p.global_position.y > place.origin.y - 1.5)
	_expect("the pieces come down on the level", lying.size() >= 12, "%d of 14 lie" % lying.size())
	for p: RigidBody3D in _loose_pieces():
		if not p in lying:
			print("    one at %.2f m a second, %.2f m above where it broke, %.2f m away" % [p.linear_velocity.length(), p.global_position.y - place.origin.y, p.global_position.distance_to(place.origin)])
	stage.effects.debris(place, Vector3.ONE * 0.4, Color.GRAY, false, Effects.MAX_PIECES)
	_expect("there are never too many", stage.effects.pieces == 14)
	await _wait(7.0)
	_expect("and they are cleared away", _loose_pieces().is_empty() and stage.effects.pieces == 0, "%d left" % stage.effects.pieces)
	# things of the level's own
	for part: Array in stage._parts:
		if part[0] is Breakable and part[0].fragile == null and String(part[1].get("class", "")).begins_with("Destructable"):
			part[0].bind(part[1], stage, part[2])
	var breaks: Array = get_nodes_in_group("hurtable").filter(func(t: Node) -> bool:
		return (t is Prop or t is Breakable) and t.fragile != null and t.fragile._o.get("MaxNumDebris", 1.0) > 0.0 and not t.fragile._o.get("CreateExplosion", false) and not t.fragile._o.get("NeverDestroy", false))
	var kinds_found := {"Prop": breaks.filter(func(t: Node) -> bool: return t is Prop), "Breakable": breaks.filter(func(t: Node) -> bool: return t is Breakable)}
	for kind: String in kinds_found:
		var of_kind: Array = kinds_found[kind]
		if of_kind.is_empty():
			print("  (no %s in this level breaks)" % ("thing" if kind == "Prop" else "part of the level itself"))
			continue
		var thing: Node3D = of_kind[0]
		var named: String = "%s %s" % [thing.fragile._o.get("class", "?"), thing.fragile._o.get("Name", thing.fragile._o.get("Filename", ""))]
		var middle: Vector3 = thing.global_transform * thing.fragile.middle
		thing.fragile.destroy(null)
		var got := _loose_pieces()
		var near := got.filter(func(p: Node3D) -> bool: return p.global_position.distance_to(middle) < 6.0)
		_expect("a %s that breaks throws its pieces from where it was" % ("thing" if kind == "Prop" else "part of the level"), got.size() >= 4 and got.size() <= 12 and near.size() == got.size(), "%s: %d pieces" % [named, got.size()])
		for piece: Node in got:
			piece.free()
		await _wait(0.2)

func _water() -> void:
	print("16_SLUMS, water")
	await _load("16_SLUMS")
	_expect("a level with water watches it", stage.ripples != null)
	var pool: Medium
	for one in stage.media:
		if one.kind == "liquid" and one.on and one.holds(Vector3(one.box.get_center().x, one.top() - 0.05, one.box.get_center().z)):
			pool = one
	_expect("there is a pool to try", pool != null)
	if pool == null:
		return
	var at := Vector3(pool.box.get_center().x, pool.top(), pool.box.get_center().z)
	Settings.values.splashes = false
	var before := _count()
	stage.ripples.cross(at + Vector3.UP * 2.0, at + Vector3.DOWN, 0.4)
	stage.ripples.burst(at, 2.0)
	_expect("switched off, the water lies still", _count() == before, str(_count()))
	Settings.values.splashes = true
	stage.ripples.cross(at + Vector3.UP * 2.0, at + Vector3.DOWN, 0.4)
	var after := _count()
	_expect("a shot through the surface throws spray", after[2] == before[2] + 2)
	_expect("and sends out rings", after[3] == before[3] + 2)
	var rings := _rings()
	_expect("the rings lie on the surface, where the shot went in", rings.size() == 2 and rings.all(func(r: Node3D) -> bool: return absf(r.global_position.y - pool.top()) < 0.05 and Vector2(r.global_position.x - at.x, r.global_position.z - at.z).length() < 0.01))
	stage.ripples.cross(at + Vector3.UP * 2.0, at + Vector3.UP, 0.4)
	stage.ripples.cross(at + Vector3.DOWN * 0.2, at + Vector3.DOWN, 0.4)
	stage.ripples.cross(at + Vector3(500.0, 2.0, 0.0), at + Vector3(500.0, -1.0, 0.0), 0.4)
	_expect("a shot that stays above, stays below or goes by throws none", _count() == after, str(_count()))
	await _wait(2.5)
	_expect("the rings are gone in a moment", _count()[3] == before[3], str(_count()))
	stage.ripples.burst(at + Vector3.UP * 0.3, 2.0)
	_expect("a blast at the surface throws the water up", _count()[3] == before[3] + 2)
	stage.ripples.burst(at + Vector3.UP * 30.0, 2.0)
	_expect("a blast high above does not", _count()[3] == before[3] + 2)
	await _wait(2.5)
	# someone falls in
	before = _count()
	player.global_position = at + Vector3.UP * (player.half_height + 1.5)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	var most := 0
	for i in 72:
		await physics_frame
		most = maxi(most, _count()[3])
	_expect("whoever falls in makes a splash", most >= before[3] + 2, "%d rings" % (most - before[3]))
	_expect("and is known to be in the water", stage.ripples._wet.has(player))
	await _wait(2.5)
	var still := _count()
	await _wait(1.5)
	_expect("floating still, no more rings", _count()[3] <= still[3], str(_count()))
	var one := Fighter.new()
	if one.setup({"class": "CMC_Trooper", "Filename": "models\\enemies\\onfoot\\trooper.abc", "Skin": "", "WeaponId": 15.0, "VisibleRange": 2000.0, "HearingRange": 800.0, "HitPoints": -1.0, "Marksmanship": 3.0}, stage):
		stage.add_child(one)
		one.global_position = at + Vector3(1.5, one.half.y + 1.0, 0.0)
		one.settle(stage)
		before = _count()
		most = 0
		for i in 90:
			await physics_frame
			most = maxi(most, _count()[3])
		_expect("an enemy who falls in makes one too", stage.ripples._wet.has(one) and most >= before[3] + 2, "%d rings" % (most - before[3]))
	else:
		_expect("an enemy to drop in could be made", false)

## Angle in degrees between the normals a model is given and those of its flat sides.
func _off_flat(kit: ModelLibrary.Kit) -> float:
	var arrays := kit.mesh.surface_get_arrays(0)
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sum := 0.0
	var count := 0
	for t in range(0, index.size(), 3):
		var face := (places[index[t + 2]] - places[index[t]]).cross(places[index[t + 1]] - places[index[t]])
		if face.length() < 1e-12:
			continue
		for k in 3:
			sum += rad_to_deg(face.normalized().angle_to(normals[index[t + k]]))
			count += 1
	return sum / maxi(count, 1)

func _models() -> void:
	print("models")
	var files := _files()
	var found := {}
	for smooth: bool in [false, true]:
		Settings.values.smooth = smooth
		var models := ModelLibrary.new(files, MaterialLibrary.new(files))
		found[smooth] = {}
		for path: String in ["MODELS/PROPS/CRATE64.ABC", "MODELS/CHARACTERS/KURA.ABC", "MODELS/PV_WEAPONS/COLT45_PV.ABC"]:
			var kit := models.kit(path)
			found[smooth][path] = [_off_flat(kit) if kit else -1.0, kit.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() if kit else 0]
	var crate := "MODELS/PROPS/CRATE64.ABC"
	_expect("as stored, a crate's sides are lit as if they lay flat", found[false][crate][0] > 40.0, "%.1f degrees off" % found[false][crate][0])
	_expect("worked out from its shape, every side is lit as it stands", found[true][crate][0] < 0.5 and found[true][crate][1] == 24, "%.1f degrees off, %d corners" % [found[true][crate][0], found[true][crate][1]])
	for path: String in ["MODELS/CHARACTERS/KURA.ABC", "MODELS/PV_WEAPONS/COLT45_PV.ABC"]:
		var was: float = found[false][path][0]
		var now: float = found[true][path][0]
		_expect("%s stays round" % path.get_file(), now > 10.0 and absf(now - was) < 12.0, "%.1f degrees from flat, %.1f as stored" % [now, was])
	Settings.values.smooth = true

func _sharpness() -> void:
	print("sharper surfaces")
	var layer := Settings.sharpening()
	_expect("the sharpening lies under everything drawn over the view", layer.layer < 0 and layer.get_child(0).material.shader != null)
	layer.free()
	for shader: String in ["res://engine/world/baked.gdshader", "res://engine/world/baked_clear.gdshader", "res://engine/models/model.gdshader"]:
		_expect("%s reads its picture the sharper way" % shader.get_file(), "read_crisp(image" in (load(shader) as Shader).code or "crisp.gdshaderinc" in (load(shader) as Shader).code or "baked.gdshaderinc" in (load(shader) as Shader).code)
	_expect("the shaders are told of the switch", ProjectSettings.has_setting("shader_globals/crisp"))
	Settings.put("sharp", false)
	Settings.put("sharp", true)
	_expect("the switch can be thrown without a screen", Settings.values.sharp)

## A level model of upright sides 64 units high along an outline on the ground,
## made the way the files make them: every side with corners of its own. One
## side can be cut in two across its height, as the files cut them.
func _upright(outline: PackedVector2Array, closed: bool, cut := -1) -> WorldFile.Model:
	var m := WorldFile.Model.new()
	m.textures = PackedStringArray(["WALL"])
	for s in outline.size() if closed else outline.size() - 1:
		var a := outline[s]
		var b := outline[(s + 1) % outline.size()]
		var out := Vector3(b.y - a.y, 0.0, a.x - b.x).normalized()
		var surface := WorldFile.Surface.new()
		surface.plane = m.planes.size()
		m.planes.append(Plane(out, out.dot(Vector3(a.x, 0.0, a.y))))
		m.surfaces.append(surface)
		var heights: Array[float] = [0.0, 64.0]
		if s == cut:
			heights = [0.0, 32.0, 64.0]
		var light := 0.2 + 0.08 * s
		for h in heights.size() - 1:
			var first := m.points.size()
			m.points.append_array([Vector3(a.x, heights[h], a.y), Vector3(b.x, heights[h], b.y), Vector3(b.x, heights[h + 1], b.y), Vector3(a.x, heights[h + 1], a.y)])
			m.polygon_surface.append(m.surfaces.size() - 1)
			m.polygon_points.append(PackedInt32Array([first, first + 1, first + 2, first + 3]))
			m.polygon_light.append(PackedFloat32Array([light, light, light, light]))
			m.polygon_tint.append(PackedColorArray([Color(light, light, light), Color(light, light, light), Color(light, light, light), Color(light, light, light)]))
			m.polygon_picture.append(null)
			m.polygon_corner.append(Vector3.ZERO)
	return m

func _ring(sides: int, radius: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for s in sides:
		outline.append(Vector2(100.0, 100.0) + Vector2.RIGHT.rotated(s * TAU / sides) * radius)
	return outline

## The least that the way a model's corners face agrees with straight out from
## the middle of a ring (1 is wholly), and the longest and shortest of them.
func _outward(m: WorldFile.Model, r: Rounding) -> Array[float]:
	var least := 1.0
	var long := 0.0
	var short := INF
	for i in m.polygon_points.size():
		for k in m.polygon_points[i].size():
			var at := m.points[m.polygon_points[i][k]]
			var n := r.normal(i, k)
			least = minf(least, n.dot(Vector3(at.x - 100.0, 0.0, at.z - 100.0).normalized()))
			long = maxf(long, n.length())
			short = minf(short, n.length())
	return [least, long, short]

func _rounding() -> void:
	print("rounded level geometry")
	var column := _upright(_ring(8, 32.0), true)
	var r := Rounding.new(column)
	var all_in := true
	for i in column.polygon_points.size():
		all_in = all_in and r.curve[i] == 0
	_expect("an eight-sided column is one round thing", r.curves == 1 and all_in, "%d found" % r.curves)
	var out := _outward(column, r)
	_expect("lit at every corner as facing straight out from its middle", out[0] > 0.999, "agrees %.4f" % out[0])
	_expect("the ways it faces are of length one", out[1] < 1.0001 and out[2] > 0.9999)
	# Side 2 ends where side 3 begins: second corner of the one, first of the other.
	var between := (0.2 + 0.08 * 2 + 0.2 + 0.08 * 3) / 2.0
	_expect("the stored light of two sides is evened out where they meet", absf(r.tint(2, 1).r - between) < 0.001 and r.tint(2, 1).is_equal_approx(r.tint(3, 0)), "%.3f and %.3f for %.3f" % [r.tint(2, 1).r, r.tint(3, 0).r, between])
	var cut := _upright(_ring(8, 32.0), true, 3)
	r = Rounding.new(cut)
	all_in = true
	for i in cut.polygon_points.size():
		all_in = all_in and r.curve[i] == 0
	out = _outward(cut, r)
	_expect("a side cut in two, with corners its neighbours lack, still belongs", r.curves == 1 and all_in and cut.polygon_points.size() == 9 and out[0] > 0.999, "agrees %.4f" % out[0])
	var box := _upright(_ring(4, 32.0), true)
	r = Rounding.new(box)
	_expect("a box stays a box", r.curves == 0 and r.normal(0, 0).is_equal_approx(box.planes[0].normal))
	var six := _upright(_ring(6, 32.0), true)
	_expect("a six-sided column is round", Rounding.new(six).curves == 1)
	var bevel := _upright(PackedVector2Array([Vector2(0, 0), Vector2(200, 0), Vector2(214, 14), Vector2(214, 214)]), false)
	r = Rounding.new(bevel)
	_expect("two walls with a bevel between them stay flat", r.curves == 0 and r.curve[0] == -1 and r.curve[2] == -1)
	var ridge := _upright(PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(51, 21)]), false)
	_expect("two sides alone are a ridge, not a curve", Rounding.new(ridge).curves == 0)
	var room := _upright(_ring(12, 600.0), true)
	_expect("a twelve-sided room is not a pipe", Rounding.new(room).curves == 0)

## Builds a level with the switch on and with it off.
func _rounded_level(level: String) -> void:
	var files := _files()
	var found := {}
	for on: bool in [true, false]:
		Settings.values.round = on
		var file := WorldFile.new()
		file.parse(files.read("WORLDS/%s.DAT" % level))
		var made := LevelBuilder.new()
		made.build(file, files, level)
		found[on] = made.stats.duplicate()
		made.free()
	Settings.values.round = true
	_expect("%s has round things in it" % level, found[true].rounded > 0, "%d of %d pieces" % [found[true].rounded, found[true].triangles])
	_expect("with the switch off nothing in it is rounded", found[false].rounded == 0 and found[false].triangles == found[true].triangles, "%d pieces" % found[false].rounded)

func _particles() -> int:
	return stage.effects.get_children().filter(func(n: Node) -> bool: return n is GPUParticles3D and not n.is_queued_for_deletion()).size()

func _lamps_of_effects() -> Array:
	return stage.effects.get_children().filter(func(n: Node) -> bool: return n is OmniLight3D and not n.is_queued_for_deletion())

## Softer baked shadows, shadows from gunfire, shadows that reach away from
## lamps, smoke as a cloud, dust, fire and blood on the wall. In the level the
## water was tried in, which has no sun.
func _light_and_air() -> void:
	print("softer baked shadows")
	var effects := stage.effects
	_expect("the shaders are told of the switch", ProjectSettings.has_setting("shader_globals/soft_light") and "light_at(UV2)" in (load("res://engine/world/baked.gdshaderinc") as ShaderInclude).code)
	var sheet: LightSheet = builder._light
	var shell := world.models[0]
	var tried := 0
	var inside := 0
	for i in shell.polygon_points.size():
		if shell.polygon_picture[i] == null or tried >= 400:
			continue
		tried += 1
		var patch := sheet.patch(shell, i)
		var fits := patch.b - patch.r == shell.polygon_picture[i].get_width() - 1 and patch.a - patch.g == shell.polygon_picture[i].get_height() - 1
		for index in shell.polygon_points[i]:
			var dot := sheet.uv(shell, i, shell.points[index]) * Vector2(sheet.texture.get_size())
			fits = fits and dot.x >= patch.r and dot.x <= patch.b + 1.0 and dot.y >= patch.g and dot.y <= patch.a + 1.0
		inside += int(fits)
	_expect("every polygon knows the dots of the light sheet that are its own", tried > 50 and inside == tried, "%d of %d" % [inside, tried])
	_expect("one without a picture of its light has none", shell.polygon_picture.has(null) and sheet.patch(shell, shell.polygon_picture.find(null)) == Color(0, 0, 0, 0))
	var with_patch := 0
	var meshes := 0
	for part: Node in builder.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = part.mesh
		if mesh is ArrayMesh and mesh.get_surface_count() > 0 and mesh.surface_get_material(0) is ShaderMaterial and "baked" in (mesh.surface_get_material(0) as ShaderMaterial).shader.resource_path:
			meshes += 1
			with_patch += int(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0 != 0)
	_expect("and the level's surfaces carry them to the shader", meshes > 0 and with_patch > 0, "%d of %d parts" % [with_patch, meshes])

	print("shadows from gunfire and blasts")
	var ahead: Vector3 = -player.global_basis.z
	var ground := stage.floor_below(player.global_position + ahead * 4.0, player)
	for lamp: Node in _lamps_of_effects():
		lamp.free()
	effects.casting = 0
	effects._glow(player.camera.global_position + ahead, Color.WHITE, 5.0, 8.0, 0.0, 0.4, 0.05)
	var shot: Array = _lamps_of_effects()
	_expect("the light of a shot throws shadows", shot.size() == 1 and shot[0].shadow_enabled and effects.casting == 1)
	effects._light(ground, Color.WHITE, 12.0, 6.0, 0.45)
	var blast: OmniLight3D = _lamps_of_effects()[-1]
	_expect("so does the light of a blast, lifted off the ground it lies on", blast.shadow_enabled and blast.global_position.y - ground.y > 0.2 and blast.global_position.y - ground.y < 0.3, "%.2f m up" % (blast.global_position.y - ground.y))
	effects._glow(player.camera.global_position + ahead * 2.0, Color.WHITE, 5.0, 8.0, 0.0, 0.4, 0.05)
	_expect("only the first few at one time", effects.casting == Effects.SHADOWED and not _lamps_of_effects()[-1].shadow_enabled, "%d cast" % effects.casting)
	await _wait(1.0)
	_expect("and the count goes down as they go out", effects.casting == 0 and _lamps_of_effects().is_empty(), "%d left" % effects.casting)
	effects._glow(player.camera.global_position + ahead * 60.0, Color.WHITE, 5.0, 8.0, 0.0, 0.2, 0.05)
	_expect("none far from the eye", effects.casting == 0)
	Settings.values.quality = 0
	effects._glow(player.camera.global_position + ahead, Color.WHITE, 5.0, 8.0, 0.0, 0.2, 0.05)
	_expect("none at the lowest picture quality", effects.casting == 0)
	Settings.values.quality = 2
	Settings.values.flash_shadows = false
	effects._glow(player.camera.global_position + ahead, Color.WHITE, 5.0, 8.0, 0.0, 0.2, 0.05)
	_expect("and none with the switch off", effects.casting == 0 and not _lamps_of_effects()[-1].shadow_enabled)
	Settings.values.flash_shadows = true
	await _wait(0.5)

	print("shadows that reach away from the lamps")
	var kept: Dictionary = stage._lamps
	var cell := Vector2i(floori(ground.x / Stage.LAMP_SQUARE), floori(ground.z / Stage.LAMP_SQUARE))
	var side := ahead.cross(Vector3.UP)
	stage._lamps = {cell: [[ground - ahead * 1.5 + Vector3.UP * 2.6, 8.0, 5.0]]}
	var way := stage.shadow_way(ground, 1.8)
	_expect("the shadow of somebody falls away from a lamp", way.normalized().dot(ahead) > 0.95 and way.length() > 0.5 and way.length() < 4.6 and absf(way.y) < 0.001, "%.2f m" % way.length())
	_expect("and not at all straight under one", (stage._lamps[cell][0] as Array)[0] != Vector3.ZERO and _under(cell, ground, 1.8) < 0.05, "%.2f m" % _under(cell, ground, 1.8))
	stage._lamps = {cell: [[ground - ahead * 1.5 + Vector3.UP * 2.6, 8.0, 5.0], [ground + ahead * 1.5 + Vector3.UP * 2.6, 8.0, 5.0]]}
	_expect("between two lamps alike it stays under the feet", stage.shadow_way(ground, 1.8).length() < 0.05)
	stage._lamps = {cell: [[ground - ahead * 1.5 + Vector3.DOWN * 0.5, 8.0, 5.0]]}
	_expect("a lamp below the feet throws none on the ground", stage.shadow_way(ground, 1.8) == Vector3.ZERO)
	stage._lamps = {cell: [[ground - ahead * 1.5 + Vector3.UP * 2.6, 8.0, 5.0]]}
	var foe := _place(4.0)
	await _wait(1.5)
	var mark: Node3D = foe._shadow._mark
	var along := mark.global_basis.x.normalized()
	_expect("the soft shadow under somebody is drawn out that way", foe._shadow.shows() and absf(along.dot(ahead)) > 0.9 and mark.global_basis.x.length() > mark.global_basis.z.length() * 1.2 and (mark.global_position - foe.global_position).dot(ahead) > 0.1,
			"%.2f by %.2f m, %.2f m off" % [mark.global_basis.x.length(), mark.global_basis.z.length(), (mark.global_position - foe.global_position).dot(ahead)])
	stage._lamps = {}
	foe._ground(0.0)
	var off := Vector2(mark.global_position.x - foe.global_position.x, mark.global_position.z - foe.global_position.z).length()
	_expect("and lies round under the feet where no lamp shines", absf(mark.global_basis.x.length() - mark.global_basis.z.length()) < 0.05 and off < 0.05,
			"%.2f by %.2f m, %.2f m off" % [mark.global_basis.x.length(), mark.global_basis.z.length(), off])
	stage._lamps = kept
	_expect("the level's own lamps are known by where they reach", kept.size() > 10)
	foe.free()

	print("models shaped by light")
	var chest := ground + Vector3.UP * 1.2
	var lamp_at := chest - ahead * 2.0 + Vector3.UP * 1.4
	stage._lamps = {}
	var bare: Array = stage.key_at(chest)
	_expect("with no lamp near, the light that shapes a body comes dimly from above and one side", bare[0].normalized().is_equal_approx(Stage.KEY_FROM.normalized()) and is_equal_approx(bare[0].length(), Stage.KEY_DIM) and bare[1] == Stage.hue(stage.light_at(chest)), "%.2f" % bare[0].length())
	# The light on a body is held to the colour of the room, and the light that shapes it has a colour:
	# the lamps', and where none is in sight that of the light of the place.
	var red := Color(0.9, 0.1, 0.1)
	var grey := Color(0.6, 0.6, 0.6)
	_expect("a light has a colour, whatever its strength", Stage.hue(red).is_equal_approx(Color(1.0, 0.1 / 0.9, 0.1 / 0.9)) and Stage.hue(Color(0.3, 0.3, 0.3)) == Color.WHITE and Stage.hue(Color.BLACK) == Color.WHITE, str(Stage.hue(red)))
	_expect("white light in a room with red walls turns red, and is as bright", Stage.held(Color.WHITE, red).r == 1.0 and Stage.held(Color.WHITE, red).g < 0.25 and Stage.held(grey, red).r == grey.r, str(Stage.held(Color.WHITE, red)))
	_expect("light that agrees with the room stays as it is, and a coloured lamp's over a white floor", Stage.held(Color(0.2, 0.2, 1.0), Color(0.1, 0.1, 0.5)).is_equal_approx(Color(0.2, 0.2, 1.0)) and Stage.held(Color(0.2, 0.2, 1.0), grey).is_equal_approx(Color(0.2, 0.2, 1.0)),
			str(Stage.held(Color(0.2, 0.2, 1.0), Color(0.1, 0.1, 0.5))))
	_expect("a dark floor has no colour to hold it to", Stage.held(Color.WHITE, Color(0.03, 0.0, 0.0)) == Color.WHITE and Stage.held(Color.WHITE, Color(0.08, 0.0, 0.0)).g > 0.5, str(Stage.held(Color.WHITE, Color(0.08, 0.0, 0.0))))
	var own_light: BodyLight = stage.body_light
	var own_floor: FloorLight = stage.light
	var one_light := OneLight.new(world)
	var one_floor := OneFloor.new(world, {})
	stage.body_light = one_light
	stage.light = one_floor
	one_light.shade = grey
	one_floor.shade = grey
	var white_key: Array = stage.key_at(chest)
	one_floor.shade = red
	var in_red := stage.light_at(ground)
	_expect("where the lamps add up to white and the walls are red, somebody is lit red", is_equal_approx(in_red.r, grey.r) and in_red.g < in_red.r / 3.0, str(in_red))
	_expect("the light that shapes a body has the colour of the place where no lamp is", stage.key_at(chest)[1].is_equal_approx(Stage.hue(in_red)) and white_key[1] == Color.WHITE and stage.key_at(chest)[0].is_equal_approx(white_key[0]), str(stage.key_at(chest)[1]))
	var reddened := _place(4.0)
	var worn: Variant = reddened.view.body.get_instance_shader_parameter("tint")
	var worn_key: Variant = reddened.view.body.get_instance_shader_parameter("key_tint")
	_expect("somebody who is put there has it, and is shaped by red light", worn is Color and worn.r > worn.g * 3.0 and worn_key is Color and worn_key.r > worn_key.g * 3.0, "%s, %s" % [worn, worn_key])
	reddened.free()
	await _wait(0.5)
	var in_hand: Variant = player.arsenal.view.body.get_instance_shader_parameter("tint") if player.arsenal.view else null
	var hand_key: Variant = player.arsenal.view.body.get_instance_shader_parameter("key_tint") if player.arsenal.view else null
	_expect("and so has the weapon in view", in_hand is Color and in_hand.r > in_hand.g * 3.0 and hand_key is Color and hand_key.r > hand_key.g * 3.0, "%s, %s" % [in_hand, hand_key])
	Settings.values.formed = false
	_expect("with the switch off it is the original's light, whatever the walls", stage.light_at(ground) == grey, str(stage.light_at(ground)))
	Settings.values.formed = true
	one_floor.shade = grey # white from here on, so that what follows shows the colour of the lamps alone
	await _wait(0.5)
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color(1.0, 0.2, 0.2) * 5.0]]}
	var keyed: Array = stage.key_at(chest)
	var to_lamp := chest.direction_to(lamp_at)
	_expect("near a lamp it stands where the lamp is, and is stronger", keyed[0].normalized().dot(to_lamp) > 0.85 and keyed[0].normalized().dot(to_lamp) > bare[0].normalized().dot(to_lamp) and keyed[0].length() > Stage.KEY_DIM + 0.2 and keyed[0].length() <= Stage.KEY_FULL,
			"%.2f towards the lamp, %.2f strong" % [keyed[0].normalized().dot(to_lamp), keyed[0].length()])
	_expect("leaning to one side all the same", keyed[0].normalized().dot(to_lamp) < 0.999)
	_expect("and has the lamp's colour, as far as it is the lamp's light", keyed[1].r == 1.0 and keyed[1].g < 0.7 and keyed[1].g > 0.2 and is_equal_approx(keyed[1].g, keyed[1].b), str(keyed[1]))
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color(1.0, 0.2, 0.2) * 50.0]]}
	var strong: Color = stage.key_at(chest)[1]
	_expect("all of it close under a strong one", strong.r == 1.0 and absf(strong.g - 0.2) < 0.01 and absf(strong.b - 0.2) < 0.01, str(strong))
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.WHITE * 5.0]]}
	var white: Array = stage.key_at(chest)
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.BLUE * 5.0]]}
	var blue: Array = stage.key_at(chest)
	_expect("a blue lamp counts as much as a white one, and lights blue", blue[0].is_equal_approx(white[0]) and blue[1].b == 1.0 and blue[1].r < white[1].r - 0.3, "%s, white %s" % [blue, white])
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.WHITE * 5.0, lamp_at.direction_to(chest), cos(deg_to_rad(30.0))]]}
	_expect("a lamp that shines one way counts where it shines", stage.key_at(chest)[0].is_equal_approx(white[0]), str(stage.key_at(chest)[0]))
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.WHITE * 5.0, -lamp_at.direction_to(chest), cos(deg_to_rad(30.0))]]}
	_expect("and not behind it", stage.key_at(chest)[0].is_equal_approx(bare[0]), str(stage.key_at(chest)[0]))
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.WHITE * 5.0], [chest + ahead * 2.0 + Vector3.UP * 1.4, 8.0, 5.0, Color.WHITE * 5.0]]}
	var between: Array = stage.key_at(chest)
	var lean := Vector3(Stage.KEY_FROM.x, 0.0, Stage.KEY_FROM.z).normalized()
	_expect("between two lamps alike it comes from above, leaning to its one side and to neither lamp", between[0].normalized().y > 0.8 and Vector3(between[0].x, 0.0, between[0].z).normalized().dot(lean) > 0.99, str(between[0].normalized()))
	stage._lamps = {cell: [[chest - ahead * 2.0 + Vector3.DOWN * 1.0, 8.0, 5.0, Color.WHITE * 5.0]]}
	_expect("a lamp on the floor lights nobody from below", stage.key_at(chest)[0].normalized().y >= 0.19, "%.2f" % stage.key_at(chest)[0].normalized().y)
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color.WHITE * 5.0]]}
	var screen := StaticBody3D.new()
	var board := CollisionShape3D.new()
	board.shape = SphereShape3D.new()
	board.shape.radius = 0.4
	screen.add_child(board)
	root.add_child(screen)
	screen.global_position = chest.lerp(lamp_at, 0.5)
	await _wait(0.1)
	var hidden: Array = stage.key_at(chest)
	_expect("a lamp that cannot be seen from there does not count", hidden[0].is_equal_approx(bare[0]), "%.2f" % hidden[0].length())
	screen.free()
	await _wait(0.1)
	stage._lamps = {cell: [[lamp_at, 8.0, 5.0, Color(1.0, 0.2, 0.2) * 5.0]]}
	var shaped := _place(4.0)
	var told: Variant = shaped.view.body.get_instance_shader_parameter("key")
	var told_tint: Variant = shaped.view.body.get_instance_shader_parameter("key_tint")
	_expect("somebody who is put there has that light from the start", shaped._key == shaped._key_goal and shaped._key.length() > Stage.KEY_DIM and told is Vector4 and is_equal_approx(told.w, shaped._key.length())
			and Vector3(told.x, told.y, told.z).is_equal_approx(shaped._key.normalized()) and told_tint is Color and told_tint.r > told_tint.g, str(told))
	_expect("and so has what is fixed to the body", shaped._views().size() > 1 and shaped._views().all(func(v: ModelView) -> bool: return v.body.get_instance_shader_parameter("key") == told), "%d parts" % shaped._views().size())
	_expect("the shaders are told of the switch", (shaped.view.body.material_override as ShaderMaterial).get_shader_parameter("formed") == true)
	stage._lamps = {}
	shaped.push(ahead.cross(Vector3.UP), 3.0)
	await _wait(0.5)
	_expect("it swings round softly as somebody moves", shaped._key_goal.is_equal_approx(bare[0]) and shaped._key != shaped._key_goal and shaped._key.length() < keyed[0].length(), "%s on the way to %s" % [shaped._key, shaped._key_goal])
	await _wait(3.0)
	_expect("and arrives", shaped._key == shaped._key_goal and shaped._key_tint == Color.WHITE, "%s, %s" % [shaped._key, shaped._key_tint])
	var crate: Prop = _props()[0] if not _props().is_empty() else null
	if crate:
		stage.light_up(crate.view, crate.global_position)
		_expect("things have it too", crate.view.body.get_instance_shader_parameter("key") is Vector4)
	var aid := Pickup.new()
	aid.setup({"class": "FirstAid_25"}, stage)
	stage.add_child(aid)
	aid.global_position = ground
	aid.settle(stage)
	_expect("and what lies to be picked up", aid.view.body.get_instance_shader_parameter("key") is Vector4)
	aid.free()
	await _wait(0.5)
	var held: Variant = player.arsenal.view.body.get_instance_shader_parameter("key") if player.arsenal.view else null
	_expect("the weapon in view takes a part of it", held is Vector4 and held.w > 0.0 and held.w <= Stage.KEY_FULL * Arsenal.HAND_KEY + 0.001, str(held))
	Settings.values.formed = false
	var flat := _place(4.0)
	_expect("with the switch off nobody has such a light", flat._key == Vector3.ZERO and flat.view.body.get_instance_shader_parameter("key") == null, str(flat.view.body.get_instance_shader_parameter("key")))
	var plain_skin: ShaderMaterial = builder.materials.model_material("a skin nobody wears, made with the switch off")
	_expect("and the shaders are told", plain_skin.get_shader_parameter("formed") == false)
	Settings.values.formed = true
	flat.free()
	shaped.free()
	stage._lamps = kept
	stage.body_light = own_light
	stage.light = own_floor

	print("light shafts and smoke")
	effects._glow(player.camera.global_position + ahead, Color.WHITE, 5.0, 8.0, 0.0, 0.2, 0.05)
	_expect("a shot lights the haze and the smoke", is_equal_approx(_lamps_of_effects()[-1].light_volumetric_fog_energy, Effects.FLASH_HAZE))
	var before := effects.get_children().filter(func(n: Node) -> bool: return n is FogVolume).size()
	effects.smoke(ground + Vector3.UP, 1.0, 1.0)
	var fogs: Array = effects.get_children().filter(func(n: Node) -> bool: return n is FogVolume)
	_expect("smoke is a cloud in the air as well", fogs.size() == before + 1 and effects.clouds == fogs.size())
	for i in Effects.CLOUDS + 3:
		effects.smoke(ground + Vector3.UP, 1.0, 1.0)
	_expect("of which only so many hang at one time", effects.clouds == Effects.CLOUDS, "%d" % effects.clouds)
	await _wait(0.5)
	var thick: float = ((fogs[0] as FogVolume).material as FogMaterial).density
	await _wait(1.0)
	_expect("it thickens, thins out and is gone", thick > 0.5 and effects.clouds == 0 and effects.get_children().filter(func(n: Node) -> bool: return n is FogVolume).is_empty(), "%.2f at its thickest" % thick)
	Settings.values.quality = 0
	effects.smoke(ground + Vector3.UP, 1.0, 0.3)
	_expect("no cloud at the lowest picture quality", effects.clouds == 0)
	Settings.values.quality = 2
	Settings.values.shafts = false
	effects.smoke(ground + Vector3.UP, 1.0, 0.3)
	effects._glow(player.camera.global_position + ahead, Color.WHITE, 5.0, 8.0, 0.0, 0.2, 0.05)
	_expect("with the switch off smoke is flat pictures, and a shot lights the haze as before", effects.clouds == 0 and is_equal_approx(_lamps_of_effects()[-1].light_volumetric_fog_energy, 1.0))
	Settings.values.shafts = true
	await _wait(1.0)

	print("dust, wrecks and heat")
	var had := _particles()
	effects.dust(ground, 1.0)
	_expect("dust rises where it is asked for", _particles() == had + 1)
	had = _particles()
	stage.footstep(ground + Vector3.UP, 1.0, "M", null, -80.0)
	var by_mech := _particles() - had
	stage.footstep(ground + Vector3.UP, 1.0, "F", null, -80.0)
	_expect("a mech's step raises it on stone or earth, a person's does not", (by_mech == 1) == (Stage.SURFACES[clampi(stage.surface(stage.ray(ground + Vector3.UP, ground + Vector3.DOWN, null, Stage.WORLD)) / 10 - 1, 0, 8)] in ["STONE", "WOOD", "BUILDING", "TERRAIN"]) and _particles() - had == by_mech, "%d puffs" % by_mech)
	foe = _place(4.0)
	await _wait(0.5)
	had = _particles()
	foe.global_position.y += 3.0
	foe.reset_physics_interpolation()
	foe._thrown = Vector3(0.2, 0.0, 0.0) # somebody at rest is not moved at all: a nudge, as from a blast
	var puffs := 0
	for i in 90:
		await physics_frame
		puffs = maxi(puffs, _particles() - had)
	_expect("somebody who comes down from three metres raises dust", puffs >= 1 and foe.is_on_floor(), "%d puffs" % puffs)
	await _wait(1.2)
	had = _particles()
	foe.machine = true
	foe.health = foe.full * 0.2
	puffs = 0
	for i in 120:
		await physics_frame
		puffs = maxi(puffs, _particles() - had)
	_expect("a machine that is badly hit smokes", puffs >= 1, "%d puffs at one time" % puffs)
	foe.health = foe.full
	await _wait(2.5)
	had = _particles()
	for i in 60:
		await physics_frame
	_expect("one that is whole does not", _particles() <= had, "%d more" % (_particles() - had))
	foe.free()
	var hearths := func() -> Array: return effects.get_children().filter(func(n: Node) -> bool: return n.get_child_count() == 3 and n.get_child(0) is GPUParticles3D and n.get_child(1) is OmniLight3D)
	effects.fire(null, ground, 0.8, 2.0)
	var burning: Array = hearths.call()
	var dim := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	dim.fill(Color(0.04, 0.03, 0.02)) # the dark of a picture that is added to the view, not quite black
	dim.fill_rect(Rect2i(6, 6, 4, 4), Color(1.0, 0.6, 0.2))
	var clean := Effects._clean_flame(ImageTexture.create_from_image(dim)).get_image()
	_expect("the picture of a flame is black where it shows nothing, or its square would show", clean.get_pixel(1, 8) == Color(0, 0, 0, 1) and clean.get_pixel(0, 0) == Color(0, 0, 0, 1) and clean.get_pixel(8, 8).r > 0.9)
	_expect("and the haze is not added once more over what is added to the view", effects._glow_material(Color.WHITE, 1.0).disable_fog and not effects._glow_material(Color.WHITE, 1.0, false).disable_fog)
	_expect("a wreck burns: flames, a light and hot air over it", burning.size() == 1 and effects.fires == 1 and (burning[0].get_child(2) as MeshInstance3D).material_override == effects._heat)
	await _wait(1.0)
	_expect("the light flickers and smoke goes up from it", (burning[0].get_child(1) as OmniLight3D).light_energy > 0.5 and _particles() >= 1, "light %.1f" % (burning[0].get_child(1) as OmniLight3D).light_energy)
	for i in Effects.FIRES + 2:
		effects.fire(null, ground + ahead * (i + 1.0), 0.8, 1.0)
	_expect("only so many burn at one time", effects.fires == Effects.FIRES, "%d" % effects.fires)
	await _wait(3.5)
	_expect("and then it has burnt out", effects.fires == 0 and (hearths.call() as Array).is_empty(), "%d left" % effects.fires)
	var airs := func() -> int: return effects.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.material_override == effects._heat and not n.is_queued_for_deletion()).size()
	effects.explosion(ground + Vector3.UP, 1.5, Color(1.0, 0.6, 0.25))
	_expect("the air wavers over a fresh blast", airs.call() == 1)
	await _wait(3.2)
	_expect("for a moment", airs.call() == 0)
	Settings.values.dust = false
	had = _particles()
	effects.dust(ground, 1.0)
	stage.footstep(ground + Vector3.UP, 1.0, "M", null, -80.0)
	var dusty := _particles() - had
	effects.fire(null, ground, 0.8, 1.0)
	effects.explosion(ground + Vector3.UP, 1.5, Color(1.0, 0.6, 0.25))
	_expect("with the switch off there is no dust, no fire and no wavering air", dusty == 0 and effects.fires == 0 and airs.call() == 0 and (hearths.call() as Array).is_empty(), "%d puffs" % dusty)
	Settings.values.dust = true
	await _wait(2.5)

	print("blood on the wall")
	var marks: int = effects._marks.size()
	effects.spatter(ground + Vector3.UP * 1.2, Vector3.DOWN)
	_expect("blood lands on the ground behind a shot that went down through somebody", effects._marks.size() == marks + 1 and effects._mark_pictures.keys().any(func(k: String) -> bool: return k.begins_with("BLOOD")))
	effects.spatter(ground + Vector3.UP * 30.0, Vector3.UP)
	_expect("and nowhere when nothing is within reach", effects._marks.size() == marks + 1)
	var blot := Effects._draw_spatter(1).get_image()
	var covered := 0
	for y in blot.get_height():
		for x in blot.get_width():
			covered += int(blot.get_pixel(x, y).a > 0.5)
	var share := float(covered) / (blot.get_width() * blot.get_height())
	_expect("the picture of it is a blot with room round it", share > 0.08 and share < 0.6 and blot.get_pixel(0, 0).a == 0.0, "%.0f %% covered" % (share * 100.0))
	foe = _place(4.0)
	await _wait(0.3)
	marks = effects._marks.size()
	for i in 12:
		foe.struck(1.0, foe.global_position, null, Vector3.DOWN + ahead * 0.1)
	_expect("somebody who is shot leaves some on the ground", effects._marks.size() > marks, "%d marks" % (effects._marks.size() - marks))
	foe.machine = true
	marks = effects._marks.size()
	for i in 12:
		foe.struck(1.0, foe.global_position, null, Vector3.DOWN + ahead * 0.1)
	_expect("a machine leaves none", effects._marks.size() == marks)
	foe.free()

## How long the shadow is of something straight under the only lamp of a square.
func _under(cell: Vector2i, ground: Vector3, tall: float) -> float:
	var kept: Array = stage._lamps[cell]
	stage._lamps[cell] = [[ground + Vector3.UP * 2.6, 8.0, 5.0]]
	var long := stage.shadow_way(ground, tall).length()
	stage._lamps[cell] = kept
	return long

## Builds a level full of lamps with "Light shafts and smoke" on and off.
func _haze_level(level: String) -> void:
	var files := _files()
	var found := {}
	for on: bool in [true, false]:
		Settings.values.shafts = on
		var file := WorldFile.new()
		file.parse(files.read("WORLDS/%s.DAT" % level))
		var made := LevelBuilder.new()
		var began := Time.get_ticks_msec()
		made.build(file, files, level)
		var spots := []
		var bulbs := []
		for lamp: Node in made.get_children():
			if lamp is SpotLight3D:
				spots.append(lamp.light_volumetric_fog_energy)
			elif lamp is OmniLight3D:
				bulbs.append(lamp.light_volumetric_fog_energy)
		found[on] = [spots, bulbs, Time.get_ticks_msec() - began]
		if on: # an eye under a lamp, inside its shaft; beside the lamp, outside it; and far off
			var lamp: SpotLight3D
			for pair: Array in (made._shafts.values() as Array).front():
				lamp = pair[0]
			var full := lamp.light_volumetric_fog_energy
			var way := -lamp.basis.z
			var began_near := Time.get_ticks_usec()
			made.near_shafts(lamp.position + way * minf(lamp.spot_range, LevelBuilder.CROWD) * 0.3)
			var took := Time.get_ticks_usec() - began_near
			var inside := lamp.light_volumetric_fog_energy
			made.near_shafts(lamp.position - way * 1.0)
			var behind := lamp.light_volumetric_fog_energy
			made.near_shafts(lamp.position + way * 200.0)
			found["near"] = [full, inside, behind, lamp.light_volumetric_fog_energy, made._dimmed.size(), took]
		made.free()
	Settings.values.shafts = true
	var spots: Array = found[true][0]
	var bulbs: Array = found[true][1]
	_expect("%s: lamps that shine one way light the haze most" % level, spots.size() > 50 and spots.max() > LevelBuilder.HALO and spots.max() <= LevelBuilder.SHAFT, "%d of them, up to %.0f" % [spots.size(), spots.max()])
	_expect("lamps that shine all round less", bulbs.size() > 50 and bulbs.max() <= LevelBuilder.HALO and bulbs.min() > 0.0, "%d of them, up to %.0f" % [bulbs.size(), bulbs.max()])
	_expect("and a row of lamps side by side counts as one", spots.min() < LevelBuilder.SHAFT * 0.5 and bulbs.min() < LevelBuilder.HALO * 0.5, "down to %.1f and %.1f" % [spots.min(), bulbs.min()])
	var near: Array = found.near
	_expect("for an eye inside its shaft, under it, a lamp lights the haze much less", is_equal_approx(near[1], near[0] * LevelBuilder.CLOSE), "%.0f of %.0f, worked out in %d millionths of a second" % [near[1], near[0], near[5]])
	_expect("and as much as ever from behind it or from afar", near[2] == near[0] and near[3] == near[0] and near[4] == 0)
	_expect("with the switch off every lamp lights it as before", (found[false][0] as Array).all(func(e: float) -> bool: return e == 1.0) and (found[false][1] as Array).all(func(e: float) -> bool: return e == 1.0), "built in %d ms with, %d ms without" % [found[true][2], found[false][2]])

## "Lamp glow", "Distance haze and mist" and "Sun beams".
func _far_and_misty() -> void:
	print("glow, haze, mist and beams")
	await _load("06_ENTRANCE") # under a sun and an open sky
	var air := builder.air
	Settings.show_picture(air)
	_expect("lamp glow: what is bright shines past its edges", air.glow_enabled and air.glow_blend_mode == Environment.GLOW_BLEND_MODE_ADDITIVE and is_equal_approx(air.glow_hdr_threshold, Settings.GLOW_FROM))
	Settings.values.glow = false
	Settings.show_picture(air)
	_expect("and with the switch off as little as before", air.glow_blend_mode == Environment.GLOW_BLEND_MODE_SOFTLIGHT and air.glow_hdr_threshold == 1.0 and is_equal_approx(air.glow_intensity, 0.8))
	Settings.values.glow = true
	Settings.show_picture(air)
	var eye := player.camera.global_position
	_expect("the level starts under an open sky", builder.far_haze and builder.open_above(eye))
	var began := Time.get_ticks_usec()
	for i in 200:
		builder.open_above(eye + Vector3(i % 20 - 10, 0.0, i / 20 - 5))
	var took := (Time.get_ticks_usec() - began) / 200.0
	_expect("which takes no time to find out", took < 400.0, "%.0f millionths of a second" % took)
	var whole := 0
	var same := 0
	for i in 60: # the short way must say what looking at every polygon says
		var place := eye + Vector3(i % 10 - 5, 0.0, i / 10 - 3) * 7.0
		whole += 1
		same += int(builder.open_above(place) == builder._under_sky(world.models[0], Vector3(place.x, place.y, -place.z) / LevelBuilder.UNIT))
	_expect("and comes out the same as the long way", same == whole, "%d of %d places" % [same, whole])
	await _wait(2.5)
	_expect("there far things fade into the sky's colour", air.fog_enabled and air.fog_mode == Environment.FOG_MODE_DEPTH and is_equal_approx(air.fog_density, LevelBuilder.FAR_HAZE) and air.fog_depth_begin == LevelBuilder.HAZE_FROM and air.fog_sky_affect == 0.0, "%.2f" % air.fog_density)
	Settings.values.haze = false
	await _wait(0.1)
	_expect("and not with the switch off", air.fog_density == 0.0)
	Settings.values.haze = true
	await _wait(0.1)
	_expect("the level has a sun, and beams from it", builder.beams != null and builder.beams.sheet.visible and builder.beams.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	var drawn := builder.beams.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D)
	var skies := drawn.filter(func(c: MeshInstance3D) -> bool: return c.material_override != null and c.material_override.albedo_color == Color.WHITE)
	_expect("their small view holds the level, the sky white and the rest black", drawn.size() >= 2 and skies.size() >= 1 and skies.size() < drawn.size(), "%d parts, %d of sky" % [drawn.size(), skies.size()])
	var way: Vector3 = builder.beams._look.get_shader_parameter("toward")
	_expect("and they come from where the sun stands", way.is_normalized() and way.y > 0.3 and way.dot(stage.sun_way) > 0.999)
	Settings.values.sun_beams = false
	await _wait(0.1)
	_expect("with the switch off there are none, and nothing is drawn for them", not builder.beams.sheet.visible and builder.beams.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	Settings.values.sun_beams = true

	await _load("15_DEPOT") # a harbour at night: no sun, one large pool
	_expect("a level without a sun has no beams", builder.beams == null)
	var pools := stage.media.filter(func(m: Medium) -> bool: return m.kind == "liquid")
	_expect("mist lies over its pool", stage.mists.size() == 1 and pools.size() >= 1, "%d for %d" % [stage.mists.size(), pools.size()])
	if stage.mists.size() == 1:
		var mist := stage.mists[0]
		var pool: Medium = pools[0]
		var look := mist.material as FogMaterial
		_expect("as wide as the pool, right on its surface", is_equal_approx(mist.size.x, pool.box.size.x) and is_equal_approx(mist.size.z, pool.box.size.z) and is_equal_approx(mist._home.y - Mist.DEEP * 0.5, pool.top()))
		_expect("thin, pale and never a white sheet", is_equal_approx(look.density, Mist.THICK) and look.emission.get_luminance() > 0.02 and look.emission.get_luminance() <= Mist.PALE + 0.001, "%.2f" % look.emission.get_luminance())
		var was := mist.position
		await _wait(1.0)
		_expect("and it drifts", mist.visible and mist.position.distance_to(was) > 0.01 and mist.position.distance_to(mist._home) <= Mist.DRIFT * 1.5)
		Settings.values.haze = false
		await _wait(0.1)
		_expect("with the switch off it is gone", not mist.visible)
		Settings.values.haze = true
	var small := Medium.new()
	small.box = AABB(Vector3.ZERO, Vector3(1.5, 4.0, 1.5))
	small.kind = "liquid"
	var none := Mist.new()
	_expect("a pipe or a tank of water gets none", not none.over(small, stage.light))
	none.free()
	small.free()

	await _load("24_CMC_SEC1") # a shaft one falls into without end
	var murk := stage.mists.filter(func(m: Mist) -> bool: return m._still)
	_expect("murk hides the bottom of a pit without a floor", murk.size() == 1 and murk[0].size.y > 5.0 and (murk[0].material as FogMaterial).emission == Color.BLACK, "%d" % murk.size())
	_expect("indoors nothing far fades", not builder.open_above(player.camera.global_position) and builder.air.fog_density == 0.0)

## Where buildings end in mid-air above ground that is only painted on the sky.
func _mist_levels() -> void:
	var files := _files()
	var found := {}
	var made := LevelBuilder.new()
	for level: String in ["34_SPIRES", "25_CMC_SEC2", "16_SLUMS", "37_GABRIEL", "24_CMC_SEC1"]:
		var file := WorldFile.new()
		file.parse(files.read("WORLDS/%s.DAT" % level))
		found[level] = made._painted_ground(file)
	made.free()
	var spires: Vector2 = found["34_SPIRES"]
	_expect("the spires stand on a slab among walls of sky: mist round their feet", spires != Vector2.ZERO and spires.x > spires.y and spires.x - spires.y > 100.0, "from %.0f down to %.0f" % [spires.x, spires.y])
	_expect("the pit of 25_CMC_SEC2 keeps its mist", found["25_CMC_SEC2"] == Vector2(-2560.0, -4608.0), str(found["25_CMC_SEC2"]))
	_expect("levels that stand on their own ground get none", found["16_SLUMS"] == Vector2.ZERO and found["37_GABRIEL"] == Vector2.ZERO and found["24_CMC_SEC1"] == Vector2.ZERO)
