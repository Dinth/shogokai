extends SceneTree
## Files that are damaged or made by hand, and what is kept between games.
## Four readers used to take a file's own counts and sizes on trust: models,
## PCX pictures, and the styles, sections and banks of the music. Each is given
## the game's own files cut short, with bytes changed and with sizes that are
## far too large, and files made up to claim what they do not hold. It must
## say that it cannot read them, or read what is left and hold together,
## without a script error, without a complaint from the engine and without a
## long wait. Then: a choice lent for one run is not saved, and progress that
## cannot be read is not written over.
## Nothing damaged is written anywhere: the copies live in memory.
## Usage: godot --headless --fixed-fps 60 --path shogokai -s tests/check_files.gd -- <game folder>

## Hears what the engine and the scripts complain of.
class Listener extends Logger:
	var scripts := 0
	var others := 0
	var first := ""
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		if error_type == ERROR_TYPE_SCRIPT:
			scripts += 1
		else:
			others += 1
		if first == "":
			first = "%s:%d %s %s" % [file.get_file(), line, code, rationale]

const TOO_LONG := 3.0 ## seconds for one file

var failed := 0
var dice := RandomNumberGenerator.new()
var heard := Listener.new()
var own: Array[String] = ["user://test_settings_files_%d.cfg" % OS.get_process_id(), "user://test_progress_files_%d.cfg" % OS.get_process_id()]

func _init() -> void:
	Settings.place = own[0]
	Progress.place = own[1]
	Settings.values = Settings.FIRST.duplicate()
	dice.seed = 1998
	OS.add_logger(heard)
	_run.call_deferred()

func _expect(name: String, good: bool, more := "") -> void:
	if not good:
		failed += 1
	print("  %s %s %s" % ["ok  " if good else "FAIL", name, more])

func _run() -> void:
	var game := OS.get_cmdline_user_args()[0]
	var files := GameFiles.new()
	files.mount_archive(game.path_join("SHOGO.REZ"))
	_listens()
	_models(files)
	_pictures(files)
	_music(game)
	_saving()
	OS.remove_logger(heard)
	for path: String in own:
		for one: String in [path, path + ".unreadable"]:
			if FileAccess.file_exists(one):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(one))
	print("FILES %s" % ("all good" if failed == 0 else "%d FAILED" % failed))
	quit(1 if failed else 0)

## What was complained of since the last asking, as "" or a few words.
func _complaints() -> String:
	var said := ""
	if heard.scripts + heard.others > 0:
		said = "%d script errors, %d others, first: %s" % [heard.scripts, heard.others, heard.first]
	heard.scripts = 0
	heard.others = 0
	heard.first = ""
	return said

## The listener must hear a complaint, or nothing here proves anything. A
## script's errors reach it the same way as the engine's own, one of which is
## asked for here: reading four bytes of two.
func _listens() -> void:
	_complaints()
	PackedByteArray([1, 2]).decode_u32(0)
	_expect("a complaint is heard by this test", heard.others == 1 and heard.scripts == 0, heard.first)
	_complaints()
	print("  (the error above is this test trying its own ears)")

## Copies of a file that are cut short, have bytes changed, or claim sizes they
## do not have. Half the changes fall in the first `head` bytes, where a file
## says what it holds.
func _damaged(data: PackedByteArray, cuts: int, changes: int, head := 400) -> Array[PackedByteArray]:
	var all: Array[PackedByteArray] = []
	for size: int in [0, 1, 4, 5, 8, 12, 16, 20, 32, 47, 48, 64, 100, 128, 200, 896, 897]:
		if size < data.size():
			all.append(data.slice(0, size))
	for i in cuts:
		all.append(data.slice(0, dice.randi_range(1, data.size() - 1)))
	for i in changes:
		var copy := data.duplicate()
		var reach := mini(data.size(), head) if i % 2 == 0 else data.size()
		for j in dice.randi_range(1, 6):
			var at := dice.randi_range(0, reach - 1)
			match dice.randi_range(0, 4):
				0: copy[at] = dice.randi_range(0, 255)
				1: copy[at] = 0xff
				2: copy[at] = 0
				3:
					if at + 4 <= copy.size():
						copy.encode_u32(at, [0xffffffff, 0x7fffffff, 0x80000000, 0x00ffffff, 0x0000ffff][dice.randi_range(0, 4)])
				4:
					if at + 2 <= copy.size():
						copy.encode_u16(at, [0xffff, 0x7fff, 0x8000, 0][dice.randi_range(0, 3)])
		all.append(copy)
	return all

# Models

## True when what one part of a model says of another holds, so that whoever
## draws or moves it finds everything it reaches for.
func _holds(m: ModelFile) -> bool:
	for node in m.point_node:
		if node >= m.nodes.size():
			return false
	for corner in m.corners:
		if corner >= m.points.size():
			return false
	if m.points.size() != m.normals.size() or m.points.size() != m.point_node.size() or m.uvs.size() != m.corners.size():
		return false
	for i in m.nodes.size():
		if m.nodes[i].parent >= i:
			return false
	for a in m.animations:
		if a.places.size() != m.nodes.size() or a.turns.size() != m.nodes.size() or a.shapes.size() != m.nodes.size():
			return false
		if a.cues.size() != a.times.size() or a.boxes.size() != a.times.size():
			return false
		for i in m.nodes.size():
			if a.places[i].size() != a.times.size() or a.turns[i].size() != a.times.size() or a.shapes[i].size() != a.times.size() * m.nodes[i].soft_vertices.size():
				return false
		if a.times.size() > 0 and m.pose(a, a.times.size() - 1).size() != m.points.size():
			return false
	return true

func _models(files: GameFiles) -> void:
	print("models")
	var by_size := []
	for path in files.list("ABC"):
		by_size.append([files.read(path).size(), path])
	by_size.sort()
	var chosen := PackedStringArray()
	for i: int in [0, by_size.size() / 4, by_size.size() / 2, by_size.size() * 3 / 4, by_size.size() * 9 / 10, by_size.size() - 1]: # from the smallest to the largest
		chosen.append(by_size[i][1])
	var tried := 0
	var refused := 0
	var read := 0
	var silent := 0
	var loose := 0
	var aborted := 0
	var slowest := 0.0
	_complaints()
	for path in chosen:
		var data := files.read(path)
		var whole := ModelFile.new()
		_expect("%s is read whole, %d bytes" % [path.get_file(), data.size()], whole.parse(data) == OK and _holds(whole) and whole.nodes.size() > 0)
		for copy: PackedByteArray in _damaged(data, 40, 160):
			var began := Time.get_ticks_usec()
			var m := ModelFile.new()
			var said: Variant = m.parse(copy)
			slowest = maxf(slowest, (Time.get_ticks_usec() - began) / 1e6)
			tried += 1
			if said == null:
				aborted += 1
			elif said == OK:
				read += 1
				if not _holds(m):
					loose += 1
			else:
				refused += 1
				if m.error == "":
					silent += 1
	_expect("%d damaged models are refused or read, none breaks the reader off" % tried, aborted == 0 and refused > tried / 2, "%d refused, %d read" % [refused, read])
	_expect("whoever is refused is told why", silent == 0)
	_expect("whatever is read holds together", loose == 0, "%d do not" % loose)
	_expect("none takes long", slowest < TOO_LONG, "%.3f s at most" % slowest)
	var said := _complaints()
	_expect("and nothing complains", said == "", said)

	# Made up: a section that names the start of the file as what follows it.
	var data := files.read(chosen[0])
	var name_size := data.decode_u16(0)
	var next_at := 2 + name_size
	var looped := data.duplicate()
	looped.encode_s32(next_at, 0)
	var m := ModelFile.new()
	var began := Time.get_ticks_usec()
	var result: Variant = m.parse(looped)
	_expect("a model whose first section says nothing follows is not read for ever", result != null and (Time.get_ticks_usec() - began) / 1e6 < TOO_LONG and (result != OK or _holds(m)), m.error)
	var back := data.duplicate()
	var second := data.decode_s32(next_at) # where the second section begins
	var second_next := second + 2 + data.decode_u16(second)
	back.encode_s32(second_next, second)
	m = ModelFile.new()
	_expect("one whose section names itself as the next is refused", second > 0 and m.parse(back) != OK and m.error != "", m.error)
	back.encode_s32(second_next, 3)
	m = ModelFile.new()
	_expect("and so is one that points back to the start", m.parse(back) != OK and m.error != "", m.error)
	var deep := PackedByteArray()
	deep.resize(48)
	m = ModelFile.new()
	_expect("a file of nothing is refused", m.parse(deep) != OK and m.error != "", m.error)
	said = _complaints()
	_expect("without a complaint", said == "", said)

# PCX pictures

func _pictures(files: GameFiles) -> void:
	print("PCX pictures")
	var by_size := []
	for path in files.list("PCX"):
		by_size.append([files.read(path).size(), path])
	by_size.sort()
	var chosen := PackedStringArray([by_size[0][1], by_size[by_size.size() / 2][1]])
	var tried := 0
	var refused := 0
	var wrong := 0
	var slowest := 0.0
	_complaints()
	for path in chosen:
		var data := files.read(path)
		var whole := PcxImage.decode(data)
		_expect("%s is read whole, %d bytes" % [path.get_file(), data.size()], whole != null and whole.get_width() > 0)
		for copy: PackedByteArray in _damaged(data, 30, 150, 128):
			var began := Time.get_ticks_usec()
			var image := PcxImage.decode(copy)
			slowest = maxf(slowest, (Time.get_ticks_usec() - began) / 1e6)
			tried += 1
			if image == null:
				refused += 1
			elif image.get_width() < 1 or image.get_height() < 1 or image.get_width() * image.get_height() > copy.size() * 32:
				wrong += 1
	_expect("%d damaged pictures are refused or read" % tried, refused > 0 and refused < tried, "%d refused" % refused)
	_expect("none is larger than its file can hold", wrong == 0)
	_expect("none takes long", slowest < TOO_LONG, "%.3f s at most" % slowest)
	var said := _complaints()
	_expect("and nothing complains", said == "", said)

	var made := PackedByteArray()
	made.resize(128 + 2 + 769)
	made[0] = 10
	made[3] = 8
	made[65] = 1
	made.encode_u16(66, 1)
	var one := PcxImage.decode(made)
	_expect("a made-up picture of one dot is read", one != null and one.get_size() == Vector2i(1, 1))
	made.encode_u16(8, 65534)
	made.encode_u16(10, 65534)
	var began := Time.get_ticks_usec()
	_expect("the same file claiming to be 65535 dots each way is refused at once", PcxImage.decode(made) == null and (Time.get_ticks_usec() - began) / 1e6 < 0.5)
	made.encode_u16(8, 0)
	made.encode_u16(4, 9)
	_expect("and so is one that claims less than nothing", PcxImage.decode(made) == null)
	said = _complaints()
	_expect("without a complaint", said == "", said)

# Music

func _find(data: PackedByteArray, word: String) -> int:
	var w := word.to_ascii_buffer()
	for i in data.size() - 3:
		if data[i] == w[0] and data[i + 1] == w[1] and data[i + 2] == w[2] and data[i + 3] == w[3]:
			return i
	return -1

## True when a score holds nothing that playing it would stumble over.
func _sound(score: Score) -> bool:
	for title: String in score.sections:
		var s: Score.Section = score.sections[title]
		if s.tempo < Score.SLOWEST or s.tempo > Score.FASTEST or s.ticks <= 0 or s.seconds() > Score.LONGEST:
			return false
		if s.programs.size() != 16 or s.volumes.size() != 16 or s.sides.size() != 16:
			return false
	for regions: Array in score.programs.values():
		for z: Score.Zone in regions:
			if z.gain > Score.LOUDEST or z.gain < 0.0 or z.home > Score.HIGHEST or absf(z.tune) > Score.OUT_OF_TUNE:
				return false
			if z.loop_from >= 0 and z.wave < score.waves.size() and (z.loop_length <= 0 or z.loop_from + z.loop_length > score.waves[z.wave].size()):
				return false
	return true

func _music(game: String) -> void:
	print("music")
	var folder := ""
	for top in DirAccess.get_directories_at(game):
		if top.to_lower() == "music":
			for one in DirAccess.get_directories_at(game.path_join(top)):
				if one.to_lower() == "kumob":
					folder = game.path_join(top).path_join(one)
	var whole := Score.new()
	_expect("the game has a folder of music to try", folder != "" and whole.open(folder) and whole.problems.is_empty() and _sound(whole), folder.get_file())
	if folder == "":
		return
	var styles_in := {}
	var sections_in := {}
	var bank := PackedByteArray()
	for file in DirAccess.get_files_at(folder):
		var bytes := FileAccess.get_file_as_bytes(folder.path_join(file))
		match file.get_extension().to_lower():
			"sty": styles_in[file] = bytes
			"sec": sections_in[file.get_basename().to_lower()] = bytes
			"dls": bank = bytes
	var good_styles := {}
	var reader := Score.new()
	for file: String in styles_in:
		reader._read_style(styles_in[file], good_styles)
	var shortest := ""
	for title: String in whole.sections:
		if shortest == "" or whole.sections[title].notes.size() < whole.sections[shortest].notes.size():
			if whole.sections[title].notes.size() > 3:
				shortest = title
	_complaints()

	# Sections.
	var tried := 0
	var kept := 0
	var unsound := 0
	var untold := 0
	var slowest := 0.0
	for title: String in ["a1", "c1", "h1", "atc"]:
		for copy: PackedByteArray in _damaged(sections_in[title], 30, 200, 200):
			var score := Score.new()
			var began := Time.get_ticks_usec()
			score._read_section(title, copy, good_styles)
			slowest = maxf(slowest, (Time.get_ticks_usec() - began) / 1e6)
			tried += 1
			if score.sections.has(title):
				kept += 1
				if not _sound(score):
					unsound += 1
			elif score.problems.is_empty():
				untold += 1
	_expect("%d damaged sections are refused or read" % tried, kept > 0 and kept < tried, "%d read" % kept)
	_expect("whatever is read can be played: a tempo and a length within bounds, sixteen parts", unsound == 0, "%d cannot" % unsound)
	_expect("whatever is refused is named among the problems", untold == 0, "%d are not" % untold)
	var secn := _find(sections_in["a1"], "secn")
	var made: PackedByteArray = sections_in["a1"].duplicate()
	var claims := {"no tempo": [36, 0], "a tempo of one beat a minute": [36, 1], "a tempo of 60000": [36, 60000], "no length": [40, 0]}
	var refused := 0
	for claim: String in claims:
		made = sections_in["a1"].duplicate()
		made.encode_u16(secn + 8 + claims[claim][0], claims[claim][1])
		var score := Score.new()
		score._read_section("a1", made, good_styles)
		refused += int(not score.sections.has("a1") and score.problems.size() == 1)
	_expect("a section that claims no tempo, a tempo out of all bounds or no length is refused", secn > 0 and refused == claims.size(), "%d of %d" % [refused, claims.size()])
	made = sections_in["a1"].duplicate()
	made.encode_u16(secn + 8 + 36, 20) # as slow as may be
	made.encode_u16(secn + 8 + 40, 65535) # and as long as a file can say
	made.encode_u16(secn + 8 + 42, 65535)
	var long := Score.new()
	long._read_section("a1", made, good_styles)
	_expect("and so is one that would play for years", not long.sections.has("a1"))

	# Styles.
	tried = 0
	unsound = 0
	var played := 0
	for file: String in styles_in.keys().slice(0, 3):
		for copy: PackedByteArray in _damaged(styles_in[file], 20, 100, 300):
			var styles := good_styles.duplicate()
			var score := Score.new()
			var began := Time.get_ticks_usec()
			score._read_style(copy, styles)
			for title: String in ["a1", "c1"]:
				score._read_section(title, sections_in[title], styles)
			slowest = maxf(slowest, (Time.get_ticks_usec() - began) / 1e6)
			tried += 1
			if not _sound(score):
				unsound += 1
			for title: String in score.sections:
				var picks := PackedInt32Array()
				picks.resize(16)
				played += Band.chosen(score.sections[title], picks).size()
	_expect("%d damaged styles leave sections that can be played, or none" % tried, unsound == 0 and played > 0, "%d notes chosen" % played)

	# Banks.
	tried = 0
	unsound = 0
	var silent := 0
	var sounded := 0
	var instruments := _find(bank, "lins")
	_expect("the bank lists its instruments before its recordings", instruments > 0 and instruments < 200, str(instruments))
	var copies := _damaged(bank, 6, 44, 6000)
	var slowest_bank := 0.0
	for i in copies.size():
		var score := Score.new()
		var began := Time.get_ticks_usec()
		score._read_bank(copies[i])
		score._settle()
		slowest_bank = maxf(slowest_bank, (Time.get_ticks_usec() - began) / 1e6)
		score._read_section(shortest, sections_in[shortest], good_styles)
		tried += 1
		if not _sound(score):
			unsound += 1
		if i % 4 == 0 and score.sections.has(shortest): # playing takes its time
			var picks := PackedInt32Array()
			picks.resize(16)
			var sound: Variant = Band.play(score, score.sections[shortest], picks)
			if sound == null or sound.size() != 2 or sound[0].size() != sound[1].size():
				silent += 1
			else:
				sounded += 1
	_expect("%d damaged banks are read as far as they go, and hold together" % tried, unsound == 0)
	_expect("a section is played with what is left of them", silent == 0 and sounded > 5, "%d times" % sounded)
	_expect("a bank takes no longer to read than a whole one", slowest_bank < TOO_LONG * 2.0, "%.2f s at most" % slowest_bank)

	# Made up: lists inside lists without end, sizes past the end of the file.
	var nest := PackedByteArray()
	for i in 400:
		nest.append_array("LIST".to_ascii_buffer())
		nest.append_array(PackedByteArray([0xff, 0xff, 0xff, 0x7f]))
		nest.append_array("lins".to_ascii_buffer())
	var deep := Score.new()
	var began := Time.get_ticks_usec()
	deep._read_bank(nest)
	deep._read_style(nest, {})
	deep._read_section("deep", nest, {})
	_expect("four hundred lists inside one another are read and dropped", deep.waves.is_empty() and deep.sections.is_empty() and (Time.get_ticks_usec() - began) / 1e6 < TOO_LONG)
	var wild := Score.new()
	# An instrument whose one region is tuned out of all bounds, far too loud, and loops past its recording.
	var zone := _bank_of(65535, 32767, 0x7fffffff, 5, 100000)
	wild._read_bank(zone)
	wild._settle()
	var only: Score.Zone = wild.programs.get(0, [null])[0]
	_expect("a region tuned out of all bounds, far too loud and looped past its recording is brought within them", only != null and wild.waves.size() == 1 and _sound(wild)
		and only.home == Score.HIGHEST and only.tune == Score.OUT_OF_TUNE and only.gain == Score.LOUDEST and only.loop_from == -1, str(wild.programs.keys()))
	wild._read_section(shortest, sections_in[shortest], good_styles)
	var picks := PackedInt32Array()
	picks.resize(16)
	began = Time.get_ticks_usec()
	var out: Variant = Band.play(wild, wild.sections[shortest], picks)
	_expect("and a section is played with it", out != null and out.size() == 2 and (Time.get_ticks_usec() - began) / 1e6 < TOO_LONG * 4.0)
	_expect("none of the smaller files takes long", slowest < TOO_LONG, "%.3f s at most" % slowest)
	var said := _complaints()
	_expect("and nothing complains", said == "", said)

func _chunk(name: String, body: PackedByteArray) -> PackedByteArray:
	var all := name.to_ascii_buffer()
	all.resize(8)
	all.encode_u32(4, body.size())
	all.append_array(body)
	if body.size() & 1:
		all.append(0)
	return all

func _list(kind: String, body: PackedByteArray, name := "LIST") -> PackedByteArray:
	var inside := kind.to_ascii_buffer()
	inside.append_array(body)
	return _chunk(name, inside)

## A bank of one instrument with one region and one short recording, the way
## the game's own are laid out, with whatever the region is to claim.
func _bank_of(home: int, tune: int, gain: int, loop_from: int, loop_length: int) -> PackedByteArray:
	var insh := PackedByteArray()
	insh.resize(12)
	insh.encode_u32(0, 1)
	var rgnh := PackedByteArray()
	rgnh.resize(12)
	rgnh.encode_u16(2, 127)
	var wsmp := PackedByteArray()
	wsmp.resize(36)
	wsmp.encode_u32(0, 20)
	wsmp.encode_u16(4, home)
	wsmp.encode_s16(6, tune)
	wsmp.encode_s32(8, gain)
	wsmp.encode_u32(16, 1)
	wsmp.encode_u32(20, 16)
	wsmp.encode_u32(28, loop_from)
	wsmp.encode_u32(32, loop_length)
	var wlnk := PackedByteArray()
	wlnk.resize(12)
	var region := _chunk("rgnh", rgnh)
	region.append_array(_chunk("wsmp", wsmp))
	region.append_array(_chunk("wlnk", wlnk))
	var instrument := _chunk("insh", insh)
	instrument.append_array(_list("lrgn", _list("rgn ", region)))
	var fmt := PackedByteArray()
	fmt.resize(16)
	fmt.encode_u16(0, 1)
	fmt.encode_u16(2, 1)
	fmt.encode_u32(4, Score.RATE)
	fmt.encode_u16(14, 16)
	var samples := PackedByteArray()
	samples.resize(400)
	for i in 200:
		samples.encode_s16(i * 2, roundi(sin(i * 0.3) * 20000.0))
	var wave := _chunk("fmt ", fmt)
	wave.append_array(_chunk("data", samples))
	var all := _list("lins", _list("ins ", instrument))
	all.append_array(_list("wvpl", _list("wave", wave)))
	return _list("DLS ", all, "RIFF")

# What is kept between games

func _saved(id: String) -> Variant:
	var file := ConfigFile.new()
	file.load(own[0])
	return file.get_value("settings", id, null)

func _saving() -> void:
	print("what is kept between games")
	Settings.open()
	Settings.put("music", 70.0)
	Settings.save()
	Settings.lend("music", 20.0) # as --music=20 does
	var bus := AudioServer.get_bus_index(Settings.BUSES.music)
	_expect("a loudness given for one run counts at once", Settings.values.music == 20.0 and absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.2)) < 0.01)
	Settings.save()
	_expect("and is not what is saved", _saved("music") == 70.0)
	Settings.put("mouse", 120.0)
	Settings.save()
	_expect("another choice is saved beside it", _saved("mouse") == 120.0 and _saved("music") == 70.0 and Settings.values.music == 20.0)
	Settings.lend("music", 35.0)
	Settings.save()
	_expect("given twice, the player's own is still what is saved", _saved("music") == 70.0 and Settings.values.music == 35.0)
	Settings.put("music", 55.0) # the slider in the menu
	Settings.save()
	_expect("a choice the player makes after that is saved", _saved("music") == 55.0)
	Settings.lend("music", 0.0)
	Settings.open()
	_expect("opened anew, the settings are the saved ones and nothing is lent", Settings.values.music == 55.0 and Settings.values.mouse == 120.0)
	Settings.save()
	_expect("and saved as they are", _saved("music") == 55.0)
	Settings.values = Settings.FIRST.duplicate()

	var where := ProjectSettings.globalize_path(own[1])
	var aside := where + ".unreadable"
	Progress.keep({"level": "01_AMBUSH", "start": "", "bag": {}, "story": {}}, "Ambush")
	Progress.keep({"level": "02_DEPOT", "start": "", "bag": {}, "story": {}}, "Depot")
	_expect("two levels are kept", Progress.reached().size() == 2 and Progress.journey("01_AMBUSH").get("level", "") == "01_AMBUSH" and not FileAccess.file_exists(aside))
	var spoilt := "[game]\nnewest=\"01_AMBUSH\n[01_AMBUSH]\njourney={ this was cut off"
	FileAccess.open(own[1], FileAccess.WRITE).store_string(spoilt)
	_expect("a progress file that was cut off cannot be read", ConfigFile.new().load(own[1]) != OK and Progress.reached().is_empty())
	_complaints()
	Progress.keep({"level": "03_NEXT", "start": "", "bag": {}, "story": {}}, "Next")
	_expect("it is put aside as it is before the new level is kept", FileAccess.get_file_as_string(aside) == spoilt and Progress.journey("03_NEXT").get("level", "") == "03_NEXT")
	DirAccess.remove_absolute(aside)
	DirAccess.make_dir_absolute(aside) # nothing can be copied to a folder's name
	FileAccess.open(own[1], FileAccess.WRITE).store_string(spoilt)
	Progress.keep({"level": "04_LATER", "start": "", "bag": {}, "story": {}}, "Later")
	_expect("where it cannot be put aside, nothing is written over it", FileAccess.get_file_as_string(own[1]) == spoilt)
	DirAccess.remove_absolute(aside)
	DirAccess.remove_absolute(where)
	Progress.keep({"level": "05_FIRST", "start": "", "bag": {}, "story": {}}, "First")
	_expect("with no file at all a level is kept as ever, and nothing put aside", Progress.reached().size() == 1 and not FileAccess.file_exists(aside) and not DirAccess.dir_exists_absolute(aside))
	_expect("and none of this is a script error", heard.scripts == 0, heard.first)
	_complaints()
