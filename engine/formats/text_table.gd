class_name TextTable
extends RefCounted
## The game's messages. They are kept as a string table in the resource section
## of CRES.DLL, a publicly documented layout. Only that section is read.

const STRINGS := 6 ## the resource type for string tables

var lines := {}
var _d: PackedByteArray
var _base := 0
var _shift := 0

func parse(data: PackedByteArray) -> Error:
	_d = data
	if data.size() < 256 or data.decode_u16(0) != 0x5a4d:
		return ERR_FILE_UNRECOGNIZED
	var head := data.decode_u32(60)
	if head + 248 > data.size() or data.decode_u32(head) != 0x4550:
		return ERR_FILE_UNRECOGNIZED
	var place := data.decode_u32(head + 24 + 96 + 16) # where the resources are once loaded
	var table := head + 24 + data.decode_u16(head + 20)
	for i in data.decode_u16(head + 6):
		var at := table + i * 40
		var from := data.decode_u32(at + 12)
		if place >= from and place < from + data.decode_u32(at + 16):
			_base = data.decode_u32(at + 20) + place - from
			_shift = _base - place
	if _base == 0:
		return ERR_FILE_CORRUPT
	for type: Vector2i in _entries(0):
		if type.x != STRINGS:
			continue
		for block: Vector2i in _entries(type.y):
			for language: Vector2i in _entries(block.y):
				_read_block((block.x - 1) * 16, _base + language.y)
	return OK

## A folder of the resource tree as [id, offset] pairs.
func _entries(offset: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var at := _base + (offset & 0x7fffffff)
	if at + 16 > _d.size():
		return found
	for i in _d.decode_u16(at + 12) + _d.decode_u16(at + 14):
		var entry := at + 16 + i * 8
		if entry + 8 <= _d.size():
			found.append(Vector2i(_d.decode_u32(entry), _d.decode_u32(entry + 4) & 0x7fffffff))
	return found

func _read_block(first: int, entry: int) -> void:
	if entry + 8 > _d.size():
		return
	var at := _d.decode_u32(entry) + _shift
	for i in 16:
		if at + 2 > _d.size():
			return
		var size := _d.decode_u16(at) * 2
		if size > 0:
			lines[first + i] = _d.slice(at + 2, at + 2 + size).get_string_from_utf16()
		at += 2 + size

func line(id: float) -> String:
	return lines.get(int(id), "")
