class_name RezArchive
extends RefCounted
## Read-only access to one user-supplied REZ archive.

const BANNER_SIZE := 127
const MAX_DEPTH := 32

## Upper-case "DIR/NAME.EXT" -> Vector2i(offset, size)
var entries: Dictionary = {}
var _file: FileAccess

func open(path: String) -> Error:
	_file = FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return FileAccess.get_open_error()
	if _file.get_length() < BANNER_SIZE + 12:
		return ERR_FILE_CORRUPT
	_file.seek(BANNER_SIZE)
	if _file.get_32() != 1:
		return ERR_FILE_UNRECOGNIZED
	var root := _file.get_32()
	var size := _file.get_32()
	return _read_directory(root, size, "", 0)

func read(key: String) -> PackedByteArray:
	if not entries.has(key):
		return PackedByteArray()
	var span: Vector2i = entries[key]
	_file.seek(span.x)
	return _file.get_buffer(span.y)

func _read_directory(offset: int, size: int, prefix: String, depth: int) -> Error:
	if depth > MAX_DEPTH or offset + size > _file.get_length():
		return ERR_FILE_CORRUPT
	_file.seek(offset)
	var block := _file.get_buffer(size)
	var pos := 0
	while pos < size:
		if pos + 16 > size:
			return ERR_FILE_CORRUPT
		var kind := block.decode_u32(pos)
		var start := block.decode_u32(pos + 4)
		var length := block.decode_u32(pos + 8)
		pos += 16
		if kind == 1:
			var stop := block.find(0, pos)
			if stop < 0:
				return ERR_FILE_CORRUPT
			var folder := block.slice(pos, stop).get_string_from_ascii().to_upper()
			pos = stop + 1
			if length > 0:
				var err := _read_directory(start, length, prefix + folder + "/", depth + 1)
				if err != OK:
					return err
		elif kind == 0:
			if pos + 12 > size or start + length > _file.get_length():
				return ERR_FILE_CORRUPT
			var ext_bytes := block.slice(pos + 4, pos + 8)
			ext_bytes.reverse()
			var ext := ""
			for b in ext_bytes:
				if b != 0:
					ext += char(b)
			var keys := block.decode_u32(pos + 8)
			var name_end := block.find(0, pos + 12)
			var note_end := block.find(0, name_end + 1) if name_end >= 0 else -1
			if note_end < 0:
				return ERR_FILE_CORRUPT
			var name := block.slice(pos + 12, name_end).get_string_from_ascii().to_upper()
			pos = note_end + 1 + keys * 4
			if ext != "":
				entries[prefix + name + "." + ext.to_upper()] = Vector2i(start, length)
		else:
			return ERR_FILE_CORRUPT
	return OK
