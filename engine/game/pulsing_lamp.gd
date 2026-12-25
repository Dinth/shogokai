class_name PulsingLamp
extends OmniLight3D
## A lamp that messages switch, or that swells and flickers. The numbers mean
## what they were seen to do in the original.

const FULL := 5.0 ## energy at intensity 1; the surface shader knows it too
const LIVE := 0.0 ## no highlights: this is how the surface shader knows it from baked lamps
enum Wave { STEADY = 0, SINE = 5, FLICKER = 6 }

var _o: Dictionary
var _on := false
var _clock := 0.0
var _left := 0.0
var _high := true

func setup(o: Dictionary, _stage: Stage) -> bool:
	_o = o
	_on = o.get("LightSwitch", true)
	light_color = LevelBuilder._color(o["Color"])
	light_specular = LIVE
	light_indirect_energy = 1.0
	omni_attenuation = 0.4
	visible = _on
	_shine()
	return true

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on", "start": _on = true
			"off", "stop": _on = false
			"trigger", "toggle": _on = not _on
			"destroy", "remove": queue_free()
	visible = _on

func running() -> bool:
	return _on

func _process(delta: float) -> void:
	if not _on:
		return
	_clock += delta
	_left -= delta
	if _left <= 0.0: # a flicker jumps between its two ends
		_left = randf_range(0.03, 0.8 / maxf(_o["IntensityFreq"], 0.5))
		_high = randf() < 0.5
	_shine()

func _shine() -> void:
	light_energy = _wave("Intensity") * FULL
	omni_range = maxf(_wave("Radius") * LevelBuilder.UNIT, 0.01)

func _wave(what: String) -> float:
	var least: float = _o[what + "Min"]
	var most: float = _o[what + "Max"]
	match int(_o[what + "Waveform"]):
		Wave.SINE: return lerpf(least, most, 0.5 + 0.5 * sin(_clock * _o[what + "Freq"] + _o[what + "Phase"]))
		Wave.FLICKER: return most if _high else least
	return most
