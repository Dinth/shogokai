extends SceneTree
## "Enlarged textures" without the program it fetches: a stand-in enlarges each
## picture plainly, four times, so every dot can be found again. A picture must
## be ringed with its own far sides and cut back exactly; a kept one must be
## made once only; its cover and its glow must survive; a level must be drawn
## with the large pictures while it still measures by the small ones; skins
## must follow once the level's cast is there; a fetched package must be the
## expected one or be thrown away; pictures that lie in the folder must be
## used without any program, with a look through the levels that says whether
## some are missing; and removing must take everything of the feature and
## nothing else.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_enlarged.gd -- <game folder>

const LEVEL := "MULTI/OF_SEC1"
var failed := 0
var home := ""
var runs := 0

func _init() -> void:
	Player.register_actions()
	Settings.place = "user://test_settings.cfg"
	Settings.values = Settings.FIRST.duplicate()
	home = ProjectSettings.globalize_path("user://test_enlarged_%d" % OS.get_process_id())
	Enlarger.root = home
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

## Stands in for the program: every picture four times as large, dot for dot.
func _plainly(from: String, to: String) -> bool:
	runs += 1
	for one in DirAccess.get_files_at(from):
		var image := Image.load_from_file(from.path_join(one))
		image.resize(image.get_width() * Enlarger.TIMES, image.get_height() * Enlarger.TIMES, Image.INTERPOLATE_NEAREST)
		image.save_webp(to.path_join(one.get_basename() + ".webp"))
	return true

func _broken(_from: String, _to: String) -> bool:
	runs += 1
	return false

## A texture file's worth of nonsense with the right header.
func _made_up(w: int, h: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(DtxTexture.HEADER + DtxTexture.PALETTE + w * h * 2)
	data.encode_s32(4, -2)
	data.encode_u16(8, w)
	data.encode_u16(10, h)
	return data

func _same_dots(large: Image, small: Image) -> bool:
	for y in range(0, small.get_height(), 3):
		for x in range(0, small.get_width(), 3):
			var a := large.get_pixel(x * Enlarger.TIMES + 1, y * Enlarger.TIMES + 1)
			var b := small.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.02:
				return false
	return true

func _run() -> void:
	var game := OS.get_cmdline_user_args()[0]
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	_expect("the switch starts off", Settings.FIRST.enlarged == false and "enlarged" in Settings.GRAPHICS)
	_expect("nothing is installed in an empty folder", not Enlarger.installed() and not Enlarger.on())
	Settings.values.enlarged = true
	_expect("and the switch alone does not make it so", not Enlarger.on())
	_rings()
	_packages()
	await _asks()
	Enlarger.runner = _plainly
	_expect("with a program and the switch it is on", Enlarger.on())
	Settings.values.enlarged = false
	_expect("and off with the switch", not Enlarger.on())
	Settings.values.enlarged = true
	await _pictures(files)
	await _level(files, game)
	await _failing(files)
	_needs(files)
	await _without(files)
	await _menu(files)
	_removal()
	print("ENLARGED %s" % ("all good" if failed == 0 else "%d FAILED" % failed))
	quit(1 if failed else 0)

func _rings() -> void:
	for size: Vector2i in [Vector2i(8, 8), Vector2i(128, 32), Vector2i(5, 64)]:
		var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
		for y in size.y:
			for x in size.x:
				image.set_pixel(x, y, Color8(x * 2, y * 3, (x + y) % 256))
		var wide := Enlarger.ringed(image)
		var good := wide.get_size() == size + Vector2i.ONE * Enlarger.RING * 2
		for y in wide.get_height():
			for x in wide.get_width():
				good = good and wide.get_pixel(x, y) == image.get_pixel(posmod(x - Enlarger.RING, size.x), posmod(y - Enlarger.RING, size.y))
		_expect("a %d x %d picture is ringed with its own far sides" % [size.x, size.y], good)
	_expect("a tiny picture is not worth enlarging", not Enlarger.worth(_made_up(16, 16)))
	_expect("a long thin one is", Enlarger.worth(_made_up(128, 16)))
	_expect("nonsense is not", not Enlarger.worth(PackedByteArray([1, 2, 3])) and not Enlarger.worth(PackedByteArray()))
	var one := _made_up(64, 64)
	var other := _made_up(64, 64)
	other[200] = 9
	_expect("a picture's kept name follows from what is in it", Enlarger.name_of(one) == Enlarger.name_of(_made_up(64, 64)) and Enlarger.name_of(one) != Enlarger.name_of(other))

func _packages() -> void:
	for system: String in ["Windows", "Linux", "macOS"]:
		var pack: Dictionary = Enlarger.PACKAGES[system]
		_expect("the package for %s is pinned" % system, pack.sha256.length() == 64 and pack.bytes > 1000000 and (Enlarger.FROM + pack.file).begins_with("https://github.com/xinntao/Real-ESRGAN/releases/download/"))
	DirAccess.make_dir_recursive_absolute(home)
	var zip := home.path_join("made.zip")
	var packer := ZIPPacker.new()
	packer.open(zip)
	for name: String in ["tool", "extra.dll", "models/realesrgan-x4plus.bin", "models/realesrgan-x4plus.param", "input.jpg"]:
		packer.start_file(name)
		packer.write_file(("this is " + name).to_utf8_buffer())
		packer.close_file()
	packer.close()
	var pack := {"program": "tool", "with": ["extra.dll"], "sha256": "0".repeat(64)}
	var said := Enlarger.unpack(zip, pack)
	_expect("a package that is not the expected one is refused", said != "" and not DirAccess.dir_exists_absolute(home.path_join("program")), said)
	pack.sha256 = FileAccess.get_sha256(zip)
	said = Enlarger.unpack(zip, pack)
	var into := home.path_join("program")
	_expect("the expected one is unpacked", said == "" and FileAccess.get_file_as_string(into.path_join("tool")) == "this is tool"
		and FileAccess.file_exists(into.path_join("extra.dll")) and FileAccess.file_exists(into.path_join("models/realesrgan-x4plus.bin")), said)
	_expect("without what nobody needs", not FileAccess.file_exists(into.path_join("input.jpg")))
	if OS.get_name() != "Windows":
		_expect("and the program may be run", FileAccess.get_unix_permissions(into.path_join("tool")) & 0x49 == 0x49)
	pack.with = ["missing.dll"]
	_expect("a package with a part missing says so", Enlarger.unpack(zip, pack).contains("missing.dll"))
	Enlarger._empty(into)
	DirAccess.remove_absolute(zip)
	_expect("the unpacked program can be taken away", not DirAccess.dir_exists_absolute(into))

## One texture with a see-through part and one that glows, wherever the game has them.
func _special(files: GameFiles) -> PackedStringArray:
	var found := PackedStringArray(["", ""])
	for path in files.list("DTX"):
		if not path.replace("\\", "/").to_upper().begins_with("TEXTURES/"):
			continue
		var data := files.read(path)
		if not Enlarger.worth(data) or data.decode_u16(8) > 64 or data.decode_u16(10) > 64:
			continue
		if found[1] == "" and DtxTexture.glow_places(data):
			found[1] = path
		elif found[0] == "":
			var image := DtxTexture.decode(data)
			if image and image.detect_alpha() != Image.ALPHA_NONE:
				found[0] = path
		if found[0] != "" and found[1] != "":
			break
	return found

func _pictures(files: GameFiles) -> void:
	var special := _special(files)
	_expect("the game has a see-through texture and a glowing one to try", special[0] != "" and special[1] != "", str(special))
	var plain := "TEXTURES/LAYOUTS/9)COMMCENTER/COMMCENTER_02.DTX"
	var paths := PackedStringArray([plain, special[0], special[1], plain, "TEXTURES/NOT_THERE.DTX"])
	var heard := []
	var made: int = await Enlarger.fill(files, paths, self, func(done: int, all: int) -> void: heard.append([done, all]))
	_expect("three pictures are enlarged, the same one once", made == 3 and Enlarger.kept() == 3, "%d made, %d kept" % [made, Enlarger.kept()])
	_expect("nothing is left of the work", not DirAccess.dir_exists_absolute(home.path_join("work")))
	runs = 0
	made = await Enlarger.fill(files, paths, self)
	_expect("a kept picture is not made again", made == 0 and runs == 0)
	var data := files.read(plain)
	var small := DtxTexture.decode(data)
	var large := Enlarger.fetch(data)
	_expect("the large picture is four times the small one", large != null and large.get_size() == small.get_size() * Enlarger.TIMES)
	_expect("and is cut back to where the small one lay", large != null and _same_dots(large, small))
	_expect("a plain picture has no glow kept", Enlarger.fetch(data, true) == null)
	data = files.read(special[0])
	small = DtxTexture.decode(data)
	large = Enlarger.fetch(data)
	var good := large != null and large.detect_alpha() != Image.ALPHA_NONE and _same_dots(large, small)
	var off := 0.0
	if good:
		for y in range(2, small.get_height() - 2, 2): # away from the rim, where the soft steps differ
			for x in range(2, small.get_width() - 2, 2):
				var around := [small.get_pixel(x, y).a, small.get_pixel(x - 1, y).a, small.get_pixel(x + 1, y).a, small.get_pixel(x, y - 1).a, small.get_pixel(x, y + 1).a]
				if around.min() == around.max():
					off = maxf(off, absf(large.get_pixel(x * 4 + 2, y * 4 + 2).a - around[0]))
	_expect("a see-through picture keeps its cover", good and off < 0.1, "%s off by %.2f" % [special[0], off])
	data = files.read(special[1])
	small = DtxTexture.decode(data)
	large = Enlarger.fetch(data)
	var glow := Enlarger.fetch(data, true)
	var places := DtxTexture.glow_places(data)
	good = glow != null and large != null and glow.get_size() == large.get_size()
	var lit := 0
	var dark := 0
	if good:
		for y in range(1, small.get_height() - 1):
			for x in range(1, small.get_width() - 1):
				var here := places.get_pixel(x, y).a
				if here != places.get_pixel(x - 1, y).a or here != places.get_pixel(x + 1, y).a or here != places.get_pixel(x, y - 1).a or here != places.get_pixel(x, y + 1).a:
					continue
				var g := glow.get_pixel(x * 4 + 2, y * 4 + 2)
				var c := large.get_pixel(x * 4 + 2, y * 4 + 2)
				if here > 0.5:
					lit += 1
					good = good and absf(g.r - c.r) + absf(g.g - c.g) + absf(g.b - c.b) < 0.1
				else:
					dark += 1
					good = good and g.r + g.g + g.b < 0.05
	_expect("a glowing picture keeps its glow where it glowed and nowhere else", good and lit > 0 and dark > 0, "%s: %d lit, %d dark" % [special[1], lit, dark])

func _level(files: GameFiles, _game: String) -> void:
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	var wanted := Enlarger.wanted(world, files)
	var made: int = await Enlarger.fill(files, wanted, self)
	_expect("a level's textures are enlarged", made > 10, "%d of %d named" % [made, wanted.size()])
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, LEVEL)
	var library := builder.materials
	_expect("the level is built with enlarging on", library.enlarging)
	_expect("and none of its surfaces is left small", library.plain.is_empty(), str(library.plain.keys()))
	var path := ""
	for m in world.models:
		for t: String in m.textures:
			if path == "" and not t.to_upper().ends_with(".SPR") and Enlarger.has(files.read(t)):
				path = t
	var size := library.texture_size(path)
	var drawn := library._picture(path, false)
	_expect("a wall is drawn with the large picture", Vector2(drawn.get_size()) == size * Enlarger.TIMES, "%s %s for %s" % [path, drawn.get_size(), size])
	_expect("and is still measured by the small one", size == Vector2(DtxTexture.decode(files.read(path)).get_size()))
	_expect("its relief is as large", Vector2(library._relief_of(path).get_size()) == size * Enlarger.TIMES)
	_expect("a picture is made once for all that use it", library._picture(path, false) == drawn)
	var skin := "SKINS/WEAPONS/COLT45_PV_A.DTX"
	for one in files.list("DTX"):
		if one.replace("\\", "/").to_upper().begins_with("SKINS/") and Enlarger.worth(files.read(one)) and not Enlarger.has(files.read(one)):
			skin = one
			break
	var m: ShaderMaterial = library.model_material(skin)
	var before: Texture2D = m.get_shader_parameter("image")
	_expect("a skin without a large picture is drawn small and remembered", library.plain.has(skin) and Vector2(before.get_size()) == library.texture_size(skin), skin)
	made = await Enlarger.fill(files, PackedStringArray(library.plain.keys()), self)
	library.refresh()
	var after: Texture2D = m.get_shader_parameter("image")
	_expect("once enlarged it is drawn large, on the same material", made == 1 and library.plain.is_empty() and Vector2(after.get_size()) == library.texture_size(skin) * Enlarger.TIMES and library.model_material(skin) == m)
	builder.queue_free()
	Settings.values.enlarged = false
	var small_builder := LevelBuilder.new()
	root.add_child(small_builder)
	small_builder.build(world, files, LEVEL)
	_expect("with the switch off the level is drawn as it is in the files", not small_builder.materials.enlarging
		and Vector2(small_builder.materials._picture(path, false).get_size()) == size and small_builder.materials.plain.is_empty())
	small_builder.queue_free()
	Settings.values.enlarged = true

func _failing(files: GameFiles) -> void:
	Enlarger.runner = _broken
	var path := ""
	for one in files.list("DTX"):
		if Enlarger.worth(files.read(one)) and not Enlarger.has(files.read(one)):
			path = one
			break
	var before := Enlarger.kept()
	runs = 0
	var made: int = await Enlarger.fill(files, PackedStringArray([path]), self)
	_expect("a program that fails leaves the picture as it is", made == 0 and runs == 1 and Enlarger.kept() == before and Enlarger.fetch(files.read(path)) == null)
	var library := MaterialLibrary.new(files)
	var drawn := library._picture(path, false)
	_expect("and the game draws the small one", Vector2(drawn.get_size()) == library.texture_size(path) and library.plain.has(path))
	made = await Enlarger.fill(files, PackedStringArray([path]), self)
	_expect("it is not tried again in the same game", made == 0 and runs == 1)
	Enlarger.runner = _plainly
	Enlarger._given_up.clear()
	made = await Enlarger.fill(files, PackedStringArray([path]), self)
	var kept_at := Enlarger._kept(Enlarger.name_of(files.read(path)))
	FileAccess.open(kept_at, FileAccess.WRITE).store_string("spoilt")
	_expect("a spoilt kept picture is thrown away", made == 1 and Enlarger.fetch(files.read(path)) == null and not FileAccess.file_exists(kept_at))
	made = await Enlarger.fill(files, PackedStringArray([path]), self)
	_expect("and made anew", made == 1 and Enlarger.fetch(files.read(path)) != null)

func _needs(files: GameFiles) -> void:
	Enlarger.note(PackedStringArray(["skins\\props\\crate1.dtx", "SKINS/PROPS/CRATE1.DTX", "Sprites\\A.spr"]))
	Enlarger.note(PackedStringArray(["skins/props/crate1.dtx"]))
	var needs := Enlarger.needs()
	_expect("what play turned out to need is remembered once", needs.size() == 2 and "SKINS/PROPS/CRATE1.DTX" in needs, str(needs))
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	_expect("and wanted by the next level", "SKINS/PROPS/CRATE1.DTX" in Enlarger.wanted(world, files))

func _button(menu: Menu, text: String) -> Button:
	for one: Button in menu.find_children("*", "Button", true, false):
		if not one.is_queued_for_deletion() and (one.text == text or one.name == text):
			return one
	return null

func _said(menu: Menu) -> String:
	var words := ""
	for one: Label in menu.find_children("*", "Label", true, false):
		if not one.is_queued_for_deletion():
			words += one.text + "\n"
	return words

## Nothing in the folder and no program: switching on asks before it fetches.
func _asks() -> void:
	Settings.values.enlarged = false
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("graphics")
	await process_frame
	var words := _said(menu)
	_expect("the page says what enlarging costs", words.contains("Enlarged textures") and words.contains("loads longer the first time"))
	_expect("and offers no removal while nothing is installed", _button(menu, "Remove the program and its pictures") == null and _button(menu, "Remove the pictures") == null)
	_button(menu, "enlarged").pressed.emit()
	_expect("switching on without the program asks first", menu.page == "enlarge" and not Settings.values.enlarged)
	await process_frame
	words = _said(menu)
	var has_pack := not Enlarger.package().is_empty()
	_expect("the question names the software, its source, the folder and the longer loading", not has_pack or (words.contains("additional software")
		and words.contains("Real-ESRGAN") and words.contains(Enlarger.ABOUT) and words.contains(home) and words.contains("Loading screens will be longer")))
	_expect("declining is the first choice", not has_pack or menu.find_children("*", "Button", true, false)[0].text == "Not now")
	_button(menu, "Not now" if has_pack else "Back").pressed.emit()
	_expect("declining leaves it off and fetches nothing", menu.page == "graphics" and not Settings.values.enlarged and not Enlarger.installed())
	menu.queue_free()
	Settings.values.enlarged = true

## Large pictures in the folder and no program, as when the folder was made on
## another computer: they are used as they are, nothing is made, and a look
## through the levels says whether any are missing.
func _without(files: GameFiles) -> void:
	var world := WorldFile.new()
	world.parse(files.read("WORLDS/%s.DAT" % LEVEL))
	await Enlarger.fill(files, Enlarger.wanted(world, files), self) # with what play noted since
	Enlarger.runner = Callable() # the program is gone, its pictures are not
	Settings.values.enlarged = true
	_expect("pictures without the program are enough for the switch", not Enlarger.installed() and Enlarger.kept() > 10 and Enlarger.on())
	var lacking := ""
	for one in files.list("DTX"):
		if one.replace("\\", "/").to_upper().begins_with("TEXTURES/") and Enlarger.worth(files.read(one)) and not Enlarger.has(files.read(one)):
			lacking = one
			break
	var before := Enlarger.kept()
	runs = 0
	var made: int = await Enlarger.fill(files, PackedStringArray([lacking]), self)
	_expect("nothing is made without the program", made == 0 and runs == 0 and Enlarger.kept() == before and not DirAccess.dir_exists_absolute(home.path_join("work")))
	var builder := LevelBuilder.new()
	root.add_child(builder)
	builder.build(world, files, LEVEL)
	var library := builder.materials
	var path := ""
	for m in world.models:
		for t: String in m.textures:
			if path == "" and not t.to_upper().ends_with(".SPR") and Enlarger.has(files.read(t)):
				path = t
	_expect("a level is drawn with the pictures that are there", library.enlarging and library.plain.is_empty()
		and Vector2(library._picture(path, false).get_size()) == library.texture_size(path) * Enlarger.TIMES)
	_expect("and a picture that has none stays small", Vector2(library._picture(lacking, false).get_size()) == library.texture_size(lacking) and library.plain.has(lacking), lacking)
	builder.queue_free()
	_expect("before anybody looked, nothing is known to be all there", not Enlarger.complete())
	Enlarger.levels = PackedStringArray([LEVEL])
	var heard := []
	var found: Dictionary = await Enlarger.survey(files, self, func(done: int, all: int) -> void: heard.append([done, all]))
	_expect("a look through a level finds a large picture for each of its own", found.get("wanted", 0) > 10 and found.get("kept", 0) == found.get("wanted", 0)
		and found.get("folder", "") == home and Enlarger.complete() and heard == [[0, 1]], str(found))
	Enlarger.levels = PackedStringArray([LEVEL, "01_AMBUSH"])
	found = await Enlarger.survey(files, self)
	_expect("with another level it counts what is missing", found.get("wanted", 0) > found.get("kept", 0) and found.get("kept", 0) > 10 and not Enlarger.complete(), str(found))
	var known := Enlarger.found
	var answer := [null]
	var look := func() -> void: answer[0] = await Enlarger.survey(files, self)
	look.call()
	Enlarger.stop()
	await process_frame
	await process_frame
	_expect("a look that is stopped gives up and changes nothing", answer[0] == {} and Enlarger.found == known, str(answer[0]))
	var elsewhere := Enlarger.root
	Enlarger.root = home + "_other"
	_expect("what was counted in one folder says nothing about another", not Enlarger.complete() and not Enlarger.on())
	Enlarger.root = elsewhere

func _until(menu: Menu, left: String) -> void:
	for i in 1200:
		if menu.page != left:
			return
		await process_frame

func _menu(files: GameFiles) -> void:
	Settings.values.enlarged = false
	Enlarger.runner = Callable()
	Enlarger.found = {}
	Enlarger.levels = PackedStringArray([LEVEL, "01_AMBUSH"])
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	menu.go("graphics")
	await process_frame
	var words := _said(menu)
	_expect("the page says that the pictures are used without a program", words.contains("No program is in place") and words.contains("the %d enlarged pictures" % Enlarger.kept())
		and words.contains(home) and _button(menu, "Download the program") != null and _button(menu, "Remove the pictures") != null and _button(menu, "Remove the program and its pictures") == null)
	_button(menu, "enlarged").pressed.emit()
	_expect("a menu that cannot look into the game asks what to do with them", menu.page == "partly" and not Settings.values.enlarged)
	await process_frame
	words = _said(menu)
	_expect("and says how many lie where, and that nothing is downloaded", words.contains("%d large pictures lie in this folder" % Enlarger.kept()) and words.contains(home) and words.contains("nothing is downloaded"))
	_expect("declining is the first choice there too", menu.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())[0].text == "Not now")
	_button(menu, "Not now").pressed.emit()
	_expect("declining leaves it off", menu.page == "graphics" and not Settings.values.enlarged)
	await process_frame
	menu.files = files
	_button(menu, "enlarged").pressed.emit()
	_expect("with the game's files it looks through the levels first", menu.page == "kept" and not Settings.values.enlarged)
	await process_frame
	_button(menu, "Stop").pressed.emit()
	_expect("the look can be stopped", menu.page == "graphics" and not Settings.values.enlarged)
	for i in 6:
		await process_frame
	_expect("and then leaves everything as it was", menu.page == "graphics" and not Settings.values.enlarged and Enlarger.found.is_empty())
	_button(menu, "enlarged").pressed.emit()
	await _until(menu, "kept")
	_expect("it finds pictures missing and asks", menu.page == "partly" and not Settings.values.enlarged and Enlarger.found.get("wanted", 0) > Enlarger.found.get("kept", 0), str(Enlarger.found))
	await process_frame
	_expect("with the count of both", _said(menu).contains("%d of the %d pictures the levels are built from" % [Enlarger.found.get("kept", 0), Enlarger.found.get("wanted", 0)]))
	_button(menu, "Switch on with what is here").pressed.emit()
	_expect("they can be switched on as they are", menu.page == "graphics" and Settings.values.enlarged and Enlarger.on())
	await process_frame
	_expect("and the page shows it", _button(menu, "enlarged").text == "On" and _said(menu).contains("A picture that has none stays small."))
	_button(menu, "enlarged").pressed.emit()
	_expect("the switch switches off as ever", menu.page == "graphics" and not Settings.values.enlarged)
	_button(menu, "enlarged").pressed.emit()
	_expect("what was counted once is not counted again", menu.page == "partly")
	menu.back()
	await process_frame
	Enlarger.found = {}
	Enlarger.levels = PackedStringArray([LEVEL])
	_button(menu, "enlarged").pressed.emit()
	_expect("with every picture there it looks", menu.page == "kept")
	await _until(menu, "kept")
	_expect("and switches on without a question", menu.page == "graphics" and Settings.values.enlarged and Enlarger.complete())
	await process_frame
	_expect("saying so", _said(menu).contains("Every picture the levels are built from is among them."))
	_button(menu, "enlarged").pressed.emit()
	_button(menu, "enlarged").pressed.emit()
	_expect("after that the switch just switches", menu.page == "graphics" and Settings.values.enlarged)
	_button(menu, "Remove the pictures").pressed.emit()
	_expect("removing the pictures asks first, and speaks of pictures only", menu.page == "unenlarge")
	await process_frame
	_expect("in its own words", _said(menu).contains("The %d enlarged pictures are deleted" % Enlarger.kept()))
	_button(menu, "Keep them").pressed.emit()
	_expect("and can be declined", menu.page == "graphics" and Enlarger.kept() > 0 and Settings.values.enlarged)
	await process_frame
	Settings.values.enlarged = false
	Enlarger.found = {}
	Enlarger.runner = _plainly # as if it were installed
	menu.go("graphics")
	await process_frame
	_button(menu, "enlarged").pressed.emit()
	_expect("with the program in place the switch just switches", menu.page == "graphics" and Settings.values.enlarged and _button(menu, "enlarged").text == "On")
	_button(menu, "Remove the program and its pictures").pressed.emit()
	_expect("removal asks first", menu.page == "unenlarge" and Enlarger.kept() > 0)
	_button(menu, "Keep them").pressed.emit()
	_expect("and can be declined", menu.page == "graphics" and Enlarger.kept() > 0 and Settings.values.enlarged)
	menu.queue_free()
	Enlarger.levels = PackedStringArray()

func _removal() -> void:
	var beside := home + "_beside.txt"
	FileAccess.open(beside, FileAccess.WRITE).store_string("not ours")
	Enlarger._empty(home.get_base_dir())
	_expect("nothing outside the feature's folder can be emptied", FileAccess.file_exists(beside) and DirAccess.dir_exists_absolute(home))
	Enlarger.found = {"wanted": 3, "kept": 3, "folder": home}
	var menu := Menu.new()
	root.add_child(menu)
	menu.go("unenlarge")
	_button(menu, "Remove").pressed.emit()
	_expect("removing takes the pictures, the list and the folder, and switches off",
		not DirAccess.dir_exists_absolute(home) and not Settings.values.enlarged and Enlarger.kept() == 0 and Enlarger.needs().is_empty())
	_expect("and what a look had counted", Enlarger.found.is_empty() and not Enlarger.complete())
	_expect("and leaves what lies beside it", FileAccess.file_exists(beside))
	DirAccess.remove_absolute(beside)
	menu.queue_free()
