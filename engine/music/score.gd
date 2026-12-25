class_name Score
extends RefCounted
## Reads one folder of the user's music: short sections, the styles that hold their
## notes, and the bank of instruments. The layout was learned from the files alone.
##
## A section names a style and one of its four patterns, a tempo and a number of
## bars. Sections are called a, c and h with a number for calm, combat and heavy
## fighting, "s" for silence, and "atc" and the like for the way from one to another.

const RATE := 22050 ## samples per second of every recording in the banks
const BEAT := 192 ## ticks

class Note:
	var start := 0 ## ticks from the start of the section
	var length := 0
	var part := 0
	var key := 60
	var force := 127
	var variations := 0xffff ## one bit for each variation that plays this note

class Section:
	var title := ""
	var tempo := 120.0
	var ticks := 0
	var programs: PackedByteArray
	var volumes: PackedByteArray
	var sides: PackedByteArray
	var notes: Array[Note] = []
	func seconds() -> float:
		return ticks * 60.0 / (tempo * BEAT)

class Zone:
	var low := 0
	var high := 127
	var wave := 0
	var home := 60 ## the key that plays the recording as it is
	var tune := 0.0 ## in keys
	var gain := 1.0
	var loop_from := -1
	var loop_length := 0
	var attack := 0.0 ## seconds
	var release := 0.0

var sections := {} ## title to Section
var programs := {} ## program number to its regions
var waves: Array[PackedFloat32Array] = []
var problems: PackedStringArray = []

## Opens a folder whatever the case of its name. Returns false when it is not there.
func open(folder: String) -> bool:
	var dir := DirAccess.open(folder)
	if dir == null:
		return false
	var styles := {}
	var plans: PackedStringArray = []
	for file in dir.get_files():
		match file.get_extension().to_lower():
			"sty": _read_style(FileAccess.get_file_as_bytes(folder.path_join(file)), styles)
			"dls": _read_bank(FileAccess.get_file_as_bytes(folder.path_join(file)))
			"sec": plans.append(file)
	for file in plans:
		_read_section(file.get_basename().to_lower(), FileAccess.get_file_as_bytes(folder.path_join(file)), styles)
	return not sections.is_empty() and not waves.is_empty()

## The numbered sections of a mood in the order they are meant to follow.
func of_mood(letter: String) -> PackedStringArray:
	var numbers := []
	for title: String in sections:
		if title.begins_with(letter) and title.substr(1).is_valid_int():
			numbers.append(title.substr(1).to_int())
	numbers.sort()
	return PackedStringArray(numbers.map(func(n: int) -> String: return letter + str(n)))

## Chunks between two offsets as [list name, chunk name, from, to]. In the style
## and section files a chunk of odd length may be followed by a stray byte.
static func _chunks(data: PackedByteArray, at: int, end: int, inside := "") -> Array:
	var found := []
	end = mini(end, data.size())
	while at + 8 <= end:
		if data[at] == 0:
			at += 1
			continue
		var name := data.slice(at, at + 4).get_string_from_ascii()
		var size := data.decode_u32(at + 4)
		if name == "RIFF" or name == "LIST":
			var kind := data.slice(at + 8, at + 12).get_string_from_ascii()
			found.append([inside, kind, at + 12, at + 8 + size])
			found.append_array(_chunks(data, at + 12, at + 8 + size, kind))
		else:
			found.append([inside, name, at + 8, mini(at + 8 + size, end)])
		at += 8 + size
	return found

static func _text(data: PackedByteArray, at: int, room: int) -> String:
	return data.slice(at, at + room).get_string_from_utf16()

func _read_style(data: PackedByteArray, styles: Dictionary) -> void:
	var patterns := []
	var step := 0
	var pattern := {}
	for chunk: Array in _chunks(data, 0, data.size()):
		var at: int = chunk[2]
		match chunk[1]:
			"styl": styles[_text(data, at, 32).to_lower()] = patterns
			"patt":
				pattern = {"ticks": data.decode_u32(at + 4), "groove": data.decode_u32(at + 8), "grid": data.decode_u16(at + 12), "notes": [] as Array[Note]}
				patterns.append(pattern)
			"clik": step = data.decode_u16(at)
			"note":
				var size := data.decode_u16(at)
				for i in range(at + 2, chunk[3] - size + 1, size):
					var note := Note.new()
					note.part = data[i + 1]
					note.start = step * pattern.grid + data.decode_s16(i + 2)
					note.variations = data.decode_u32(i + 4)
					note.key = data[i + 8]
					note.force = data[i + 9]
					note.length = data.decode_u16(i + 12)
					pattern.notes.append(note)

func _read_section(title: String, data: PackedByteArray, styles: Dictionary) -> void:
	var section := Section.new()
	section.title = title
	var style := ""
	var groove := 0
	for chunk: Array in _chunks(data, 0, data.size()):
		var at: int = chunk[2]
		match chunk[1]:
			"secn":
				section.tempo = data.decode_u16(at + 36)
				section.ticks = data.decode_u16(at + 40) * data.decode_u16(at + 42)
			"sref": style = _text(data, at, chunk[3] - at).to_lower()
			"band":
				section.programs = data.slice(at + 40, at + 56)
				section.volumes = data.slice(at + 56, at + 72)
				section.sides = data.slice(at + 72, at + 88)
			"cmnd": groove = data.decode_u32(at + 6)
	for pattern: Dictionary in styles.get(style, []):
		if pattern.groove & groove:
			section.notes = pattern.notes
			sections[title] = section
			return
	problems.append("%s has no pattern in %s" % [title, style])

func _read_bank(data: PackedByteArray) -> void:
	var regions: Array = []
	var region: Zone = null
	var shape := [0.0, 0.0] # attack and release of the whole instrument
	var list := []
	var walk := func(self_: Callable, at: int, end: int, inside: String) -> void:
		while at + 8 <= mini(end, data.size()):
			var name := data.slice(at, at + 4).get_string_from_ascii()
			var size := data.decode_u32(at + 4)
			if name == "RIFF" or name == "LIST":
				var kind := data.slice(at + 8, at + 12).get_string_from_ascii()
				list.append([kind, "begin", 0, 0])
				self_.call(self_, at + 12, at + 8 + size, kind)
				list.append([kind, "end", 0, 0])
			else:
				list.append([inside, name, at + 8, at + 8 + size])
			at += 8 + size + (size & 1)
	walk.call(walk, 0, data.size(), "")
	var in_region := false
	for chunk: Array in list:
		var at: int = chunk[2]
		match [chunk[0], chunk[1]]:
			["ins ", "begin"]:
				regions = []
				shape = [0.0, 0.0]
			["ins ", "insh"]: programs[data.decode_u32(at + 8) & 127] = regions
			["ins ", "end"]:
				for one: Zone in regions:
					if one.attack < 0.0:
						one.attack = shape[0]
						one.release = shape[1]
			["rgn ", "begin"]:
				region = Zone.new()
				region.attack = -1.0
				in_region = true
				regions.append(region)
			["rgn ", "end"]: in_region = false
			["rgn ", "rgnh"]:
				region.low = data.decode_u16(at)
				region.high = data.decode_u16(at + 2)
			["rgn ", "wsmp"]:
				region.home = data.decode_u16(at + 4)
				region.tune = data.decode_s16(at + 6) / 100.0
				region.gain = db_to_linear(data.decode_s32(at + 8) / 655360.0)
				if data.decode_u32(at + 16) > 0:
					region.loop_from = data.decode_u32(at + 28)
					region.loop_length = data.decode_u32(at + 32)
			["rgn ", "wlnk"]: region.wave = data.decode_u32(at + 8)
			["lart", "art1"]:
				var attack := 0.0
				var release := 0.0
				for i in data.decode_u32(at + 4):
					var link := at + 8 + 12 * i
					if data.decode_u16(link) == 0 and data.decode_u16(link + 2) == 0: # not steered by anything
						var seconds := pow(2.0, data.decode_s32(link + 8) / 65536.0 / 1200.0)
						match data.decode_u16(link + 4):
							0x206: attack = seconds
							0x209: release = seconds
				if in_region:
					region.attack = attack
					region.release = release
				else:
					shape = [attack, release]
			["wave", "fmt "]:
				if data.decode_u16(at + 2) != 1 or data.decode_u32(at + 4) != RATE or data.decode_u16(at + 14) != 16:
					problems.append("a recording of another kind")
			["wave", "data"]:
				var wave := PackedFloat32Array()
				wave.resize((chunk[3] - at) / 2)
				for i in wave.size():
					wave[i] = data.decode_s16(at + i * 2) / 32768.0
				waves.append(wave)

## Where a key of a program sounds from, or null when it is silent.
func region_of(program: int, key: int) -> Zone:
	for one: Zone in programs.get(program, []):
		if key >= one.low and key <= one.high and one.wave < waves.size():
			return one
	return null
