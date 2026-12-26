class_name Events
extends Node
## Carries messages between the named things in a level. Anything that has a
## name in the level file and a receive() method can be told to do something.

const MECHS := ["ordog", "akuma", "predator", "enforcer"]
const PER_STEP := 200 ## stops things that keep triggering each other

## Choices the story remembers from level to level, such as a spared life.
static var story := {}

var sent := 0
var unheard := {} ## names nothing answers to, for tests
var paths := {} ## places people walk along, by name
var _named := {}
var _queue: Array[Array] = []
var _later: Array[Array] = []

func add(name_of: String, thing: Object) -> void:
	if name_of != "":
		_named.get_or_add(name_of.to_lower(), []).append(thing)

func all(name_of: String) -> Array:
	var things: Array = _named.get(name_of.to_lower(), [])
	return things.filter(func(t: Variant) -> bool: return is_instance_valid(t) and not (t is Node and t.is_queued_for_deletion()))

## True when something had this name, even if it is gone by now.
func knows(name_of: String) -> bool:
	return _named.has(name_of.to_lower())

func find(name_of: String) -> Node3D:
	for thing: Variant in all(name_of):
		if thing is Node3D:
			return thing
	return null

func send(target: String, message: String, from: Node3D = null, delay := 0.0) -> void:
	if target.strip_edges() == "" or message.strip_edges() == "":
		return
	if delay > 0.0:
		_later.append([delay, target, message, weakref(from) if from else null])
	else:
		_queue.append([target, message, weakref(from) if from else null])

func _physics_process(delta: float) -> void:
	var waiting: Array[Array] = [] # in the order they were sent, like those without a delay
	for note in _later:
		note[0] -= delta
		if note[0] <= 0.0:
			_queue.append(note.slice(1))
		else:
			waiting.append(note)
	_later = waiting
	for i in PER_STEP:
		if _queue.is_empty():
			break
		var note: Array = _queue.pop_front()
		_deliver(note[0], note[1], note[2].get_ref() if note[2] else null)

func _deliver(target: String, message: String, from: Node3D) -> void:
	sent += 1
	if target.to_lower() == "story":
		var words := message.strip_edges().split(" ", false)
		if words.size() > 1:
			story[words[0].to_lower()] = words[1].to_upper()
		return
	var things := all(target)
	if things.is_empty():
		unheard[target.to_lower()] = unheard.get(target.to_lower(), 0) + 1
	for thing: Object in things:
		if is_instance_valid(thing) and thing.has_method("receive"):
			thing.receive(message, from)

## True when a condition such as "Ordog TRUE" holds. What nobody has set is false:
## the original leaves the mech bay empty when a level is started without a choice.
static func holds(condition: String) -> bool:
	var words := condition.strip_edges().split(" ", false)
	if words.size() < 2:
		return true
	return story.get(words[0].to_lower(), "FALSE") == words[1].to_upper()

## Splits "Word rest; Word rest" into [lower-case word, rest] pairs.
static func orders(message: String) -> Array[PackedStringArray]:
	var found: Array[PackedStringArray] = []
	for part in message.split(";", false):
		var clean := part.strip_edges()
		if clean != "":
			var word := clean.get_slice(" ", 0)
			found.append(PackedStringArray([word.to_lower(), clean.substr(word.length()).strip_edges()]))
	return found

func add_paths(objects: Array[Dictionary]) -> void:
	var spots := {}
	for o in objects:
		if o["class"] == "AIKey":
			spots[String(o["Name"]).to_lower()] = LevelBuilder.to_godot(o["Pos"])
	for name_of: String in spots:
		var base := name_of.rstrip("0123456789")
		var number := name_of.trim_prefix(base)
		if number == "" or number == "0" or number == "1" and not spots.has(base + "0"):
			var route := PackedVector3Array([spots[name_of]])
			var i := int(number) + 1
			while spots.has(base + str(i)):
				route.append(spots[base + str(i)])
				i += 1
			paths[base] = route

## A path by name. Names that end in a digit are looked up without it too.
func path(name_of: String) -> PackedVector3Array:
	var key := name_of.to_lower()
	return paths.get(key, paths.get(key.rstrip("0123456789"), PackedVector3Array()))
