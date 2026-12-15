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
	"step": [0.16, "_f_step", false],
	"dog_step": [0.08, "_f_dog_step", false],
	"neon": [1.0, "_f_neon", true],
	"generator": [1.0, "_f_generator", true],
	"radio": [4.0, "_f_radio", true],
	"wind": [4.0, "_f_wind", true],
	"pa_on": [0.55, "_f_pa_on", false],
}

var enabled := true
var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _ambient: AudioStreamPlayer
var _wind: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in 10:
		var q := AudioStreamPlayer3D.new()
		q.unit_size = 4.0
		q.max_distance = 45.0
		add_child(q)
		_pool3d.append(q)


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


## Efecto puntual en un lugar del mundo: se atenúa con la distancia y suena del lado de donde viene.
func play_at(sound_name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, max_dist: float = 45.0) -> void:
	if not enabled or not SOUNDS.has(sound_name):
		return
	var s := stream(sound_name)
	for q in _pool3d:
		if not q.playing:
			q.stream = s
			q.global_position = pos
			q.volume_db = volume_db
			q.pitch_scale = pitch
			q.max_distance = max_dist
			q.play()
			return


## Fuente fija que suena en bucle desde un objeto del mundo (letrero de neón, generador, radio…).
func loop_at(parent: Node3D, sound_name: String, pos: Vector3, volume_db: float = -12.0, max_dist: float = 22.0, unit: float = 3.0) -> AudioStreamPlayer3D:
	var q := AudioStreamPlayer3D.new()
	q.stream = stream(sound_name)
	q.volume_db = volume_db
	q.unit_size = unit
	q.max_distance = max_dist
	q.autoplay = true
	q.position = pos
	parent.add_child(q)
	return q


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
	if _wind == null:
		_wind = AudioStreamPlayer.new()
		_wind.stream = stream("wind")
		_wind.volume_db = -21.0
		add_child(_wind)
	if not _wind.playing:
		_wind.play()


func stop_ambient() -> void:
	if _ambient != null:
		_ambient.stop()
	if _wind != null:
		_wind.stop()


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


# Pasos: golpe sordo y un poco de grava.
func _f_step(t: float) -> float:
	return sin(TAU * 85.0 * t) * exp(-t * 38.0) * 0.55 + (randf() * 2.0 - 1.0) * exp(-t * 48.0) * 0.28


func _f_dog_step(t: float) -> float:
	return (randf() * 2.0 - 1.0) * exp(-t * 170.0) * 0.18 + sin(TAU * 1700.0 * t) * exp(-t * 110.0) * 0.12


# Los bucles de abajo usan frecuencias enteras (o múltiplos de 1/duración) para empalmar sin «clic».
func _f_neon(t: float) -> float:
	var flick := 0.8 + 0.2 * sin(TAU * 3.0 * t)
	return (sin(TAU * 100.0 * t) * 0.22 + sin(TAU * 200.0 * t) * 0.1 + sin(TAU * 300.0 * t) * 0.06 + sin(TAU * 1500.0 * t) * 0.012) * flick


func _f_generator(t: float) -> float:
	var w := sin(TAU * 2.0 * t)
	return sin(TAU * 46.0 * t) * 0.3 + sin(TAU * 92.0 * t + w) * 0.2 + sin(TAU * 138.0 * t) * 0.08 + sin(TAU * 15.0 * t) * 0.1


func _f_radio(t: float) -> float:
	var notes := [220.0, 261.0, 329.0, 293.0, 246.0, 196.0, 261.0, 220.0]
	var i := int(t * 2.0) % 8
	var local := fmod(t * 2.0, 1.0)
	var voice := sin(TAU * float(notes[i]) * t) * 0.07 * exp(-local * 2.0)
	return voice + (randf() * 2.0 - 1.0) * 0.045


func _f_wind(t: float) -> float:
	var v := 0.0
	for k in range(6, 40, 3):
		v += sin(TAU * float(k) * 0.25 * t + float(k) * 1.7) * (0.5 + 0.5 * sin(TAU * 0.25 * t * float(k % 5 + 1) / 2.0 + float(k)))
	return v * 0.02


func _f_pa_on(t: float) -> float:
	var click := (randf() * 2.0 - 1.0) * exp(-t * 90.0) * 0.4
	var tone := sin(TAU * 760.0 * t) * (0.5 if t > 0.12 and t < 0.4 else 0.0) * exp(-(t - 0.12) * 3.0) * 0.2
	return click + tone + (randf() * 2.0 - 1.0) * 0.03
