extends Node
## Sonido procedural: todos los efectos y el ambiente se sintetizan en código (sin archivos de audio),
## así el proyecto pesa casi nada y no depende de assets externos.

const RATE := 22050

# nombre: [duración, función generadora, ¿en bucle?]
const SOUNDS := {
	"blip": [0.06, "_f_blip", false],
	"select": [0.16, "_f_select", false],
	"pickup": [0.30, "_f_pickup", false],
	"alert": [0.90, "_f_alert", false],
	"spotted": [0.40, "_f_spotted", false],
	"capture": [1.20, "_f_capture", false],
	"heart": [0.90, "_f_heart", false],
	"clink": [0.25, "_f_clink", false],
	"satwarn": [1.20, "_f_satwarn", false],
	"beam": [2.50, "_f_beam", false],
	"type": [0.03, "_f_type", false],
	"bell": [1.80, "_f_bell", false],
	"hum": [1.0, "_f_hum", true],
	"ambient": [4.0, "_f_ambient", true],
}

var enabled := true
var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _ambient: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func play(sound_name: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not enabled or not SOUNDS.has(sound_name):
		return
	var s := stream(sound_name)
	for p in _pool:
		if not p.playing:
			p.stream = s
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return


func stream(sound_name: String) -> AudioStreamWAV:
	if not _cache.has(sound_name):
		var spec: Array = SOUNDS[sound_name]
		_cache[sound_name] = _wav(_synth(float(spec[0]), Callable(self, str(spec[1]))), bool(spec[2]))
	return _cache[sound_name]


func start_ambient() -> void:
	if _ambient == null:
		_ambient = AudioStreamPlayer.new()
		_ambient.stream = stream("ambient")
		_ambient.volume_db = -17.0
		add_child(_ambient)
	if not _ambient.playing:
		_ambient.play()


func stop_ambient() -> void:
	if _ambient != null:
		_ambient.stop()


# ───────────────────────── síntesis ─────────────────────────

func _synth(dur: float, fn: Callable) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = fn.call(float(i) / RATE)
	return out


func _wav(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _f_blip(t: float) -> float:
	return sin(TAU * 880.0 * t) * exp(-t * 55.0) * 0.35


func _f_select(t: float) -> float:
	return sin(TAU * (440.0 + 900.0 * t) * t) * exp(-t * 16.0) * 0.4


func _f_pickup(t: float) -> float:
	var f := 520.0 if t < 0.09 else (660.0 if t < 0.18 else 880.0)
	return sin(TAU * f * t) * exp(-fmod(t, 0.09) * 20.0) * 0.4


func _f_alert(t: float) -> float:
	var f := 760.0 + 260.0 * sin(TAU * 2.6 * t)
	return signf(sin(TAU * f * t)) * 0.16 * minf(1.0, (0.9 - t) * 6.0)


func _f_spotted(t: float) -> float:
	var k := 1.0 - t / 0.4
	var f := 1500.0 - 1000.0 * t / 0.4
	return sin(TAU * f * t) * k * 0.35 + signf(sin(TAU * f * 0.5 * t)) * 0.07 * k


func _f_capture(t: float) -> float:
	return (randf() * 2.0 - 1.0) * exp(-t * 6.0) * 0.45 + sin(TAU * 55.0 * t) * exp(-t * 3.0) * 0.6


func _f_heart(t: float) -> float:
	var a := exp(-t * 14.0) if t < 0.3 else exp(-(t - 0.3) * 14.0) * 0.7
	return sin(TAU * 52.0 * t) * a * 0.9


func _f_clink(t: float) -> float:
	return (sin(TAU * 2300.0 * t) + 0.6 * sin(TAU * 3470.0 * t)) * exp(-t * 28.0) * 0.25


func _f_satwarn(t: float) -> float:
	var f := 300.0 + 600.0 * t / 1.2
	return sin(TAU * f * t) * (0.6 + 0.4 * sin(TAU * 9.0 * t)) * 0.3 * minf(1.0, (1.2 - t) * 4.0)


func _f_beam(t: float) -> float:
	var f := 180.0 + 900.0 * t / 2.5
	return sin(TAU * f * t) * sin(PI * t / 2.5) * 0.3


func _f_type(t: float) -> float:
	return (randf() * 2.0 - 1.0) * exp(-t * 160.0) * 0.12


func _f_bell(t: float) -> float:
	return (sin(TAU * 523.0 * t) + 0.5 * sin(TAU * 1046.0 * t) + 0.25 * sin(TAU * 1568.0 * t)) * exp(-t * 3.5) * 0.3


# Las dos de abajo son bucles: todas las frecuencias son múltiplos exactos de 1/duración, así empalman sin «clic».
func _f_hum(t: float) -> float:
	return sin(TAU * 92.0 * t) * 0.35 + sin(TAU * 184.0 * t) * 0.2 + sin(TAU * 276.0 * t) * 0.1 \
		+ sin(TAU * 7.0 * t) * sin(TAU * 92.0 * t) * 0.05


func _f_ambient(t: float) -> float:
	var lfo := 0.5 + 0.5 * sin(TAU * 0.25 * t)
	return sin(TAU * 55.0 * t) * 0.35 + sin(TAU * 82.5 * t) * 0.2 \
		+ (sin(TAU * 110.0 * t) * 0.12 + sin(TAU * 165.0 * t) * 0.08) * lfo
