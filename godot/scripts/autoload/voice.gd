extends Node
## Voces provisorias: usa el texto a voz del sistema (DisplayServer.tts_*), sin archivos de audio.
## Cada personaje tiene un perfil (voz, tono, velocidad); si el sistema no tiene voces o se apagan con [V],
## la boca de los personajes se mueve igual mientras dura el texto. Las voces definitivas se grabarán aparte.

signal finished(who: String)

# voz: parte del nombre de la voz del sistema; pitch 0-2; rate 1 = normal; vol 0-100
const PROFILES := {
	"narrador": {"voice": "Laura", "pitch": 0.9, "rate": 1.0, "vol": 60},
	"nina": {"voice": "Helena", "pitch": 1.15, "rate": 1.2, "vol": 80},
	"ernesto": {"voice": "Pablo", "pitch": 0.8, "rate": 0.85, "vol": 80},
	"rosa": {"voice": "Laura", "pitch": 1.0, "rate": 0.95, "vol": 80},
	"chiqui": {"voice": "Helena", "pitch": 1.75, "rate": 1.25, "vol": 80},
	"profeta": {"voice": "Pablo", "pitch": 0.7, "rate": 0.82, "vol": 80},
	"damian": {"voice": "Helena", "pitch": 0.5, "rate": 0.95, "vol": 75},
	"operario": {"voice": "Pablo", "pitch": 0.55, "rate": 1.15, "vol": 75},
	"dron": {"voice": "Laura", "pitch": 1.5, "rate": 1.3, "vol": 70},
	"sabueso": {"voice": "Pablo", "pitch": 0.4, "rate": 1.2, "vol": 75},
	"delator": {"voice": "Pablo", "pitch": 1.1, "rate": 1.1, "vol": 75},
}

var enabled := true
var speaking := false
var current_who := ""
var supported := false

var _voice_ids: Dictionary = {}       # clave de perfil -> id de voz del sistema
var _fallback_voice := ""
var _id := 0
var _t := 0.0
var _kick := 0.0
var _fake_left := 0.0                 # sin voz del sistema: cuánto falta de «hablar» (solo para la boca)
var _real_started := false
var _start_clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var all := DisplayServer.tts_get_voices()          # vacío en headless o sin voces instaladas
	supported = not all.is_empty()
	if not supported:
		return
	var spanish := DisplayServer.tts_get_voices_for_language("es")
	if not spanish.is_empty():
		_fallback_voice = str(spanish[0])
	elif not all.is_empty():
		_fallback_voice = str((all[0] as Dictionary).get("id", ""))
	for key in PROFILES:
		var want := str(PROFILES[key]["voice"])
		var found := ""
		for v in all:
			var d: Dictionary = v
			if str(d.get("name", "")).contains(want) and str(d.get("language", "")).begins_with("es"):
				found = str(d.get("id", ""))
		_voice_ids[key] = found if found != "" else _fallback_voice
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_STARTED, _on_started)
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _on_ended)
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _on_ended)
	DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_BOUNDARY, _on_boundary)


func _process(delta: float) -> void:
	_t += delta
	_kick = maxf(0.0, _kick - delta * 6.0)
	if _fake_left > 0.0:
		_fake_left -= delta
		if _fake_left <= 0.0:
			_end(current_who)
	elif speaking and not _real_started:
		# si el sistema nunca avisó que empezó, no se queda la boca abierta para siempre
		_start_clock += delta
		if _start_clock > 2.5:
			_end(current_who)


## Qué perfil le toca a un nombre que se muestra en pantalla («Dron», «Profeta Varga», «Damian.NET»…).
static func key_for(speaker: String) -> String:
	var s := speaker.to_lower()
	for k in ["dron", "sabueso", "operario", "delator", "nina", "ernesto", "rosa", "chiqui"]:
		if s.contains(k):
			return k
	if s.contains("varga") or s.contains("profeta") or s.contains("consejero"):
		return "profeta"
	if s.contains("damian") or s.contains("central") or s.contains("vig") or s.contains("cámara") or s.contains("camara") or s.contains("poste"):
		return "damian"
	if PROFILES.has(s):
		return s
	return "narrador"


## Habla `text` con la voz de `who`. Devuelve la duración estimada en segundos (sirve para animar la boca).
## `loud` es de 0 a 1: los que están lejos se oyen bajito.
func speak(text: String, who: String, loud: float = 1.0, interrupt: bool = true) -> float:
	var key := key_for(who)
	var clean := _clean(text)
	if clean == "" or text.strip_edges().begins_with("["):
		return 0.0
	var prof: Dictionary = PROFILES[key]
	var rate := float(prof["rate"])
	var est := clampf(float(clean.length()) / (10.5 * rate), 0.6, 60.0)     # ~10 letras por segundo a ritmo normal
	if speaking:
		if not interrupt:
			return 0.0           # los avisos sueltos no pisan lo que ya se está diciendo
		stop()
	current_who = key
	speaking = true
	_real_started = false
	_start_clock = 0.0
	if enabled and supported and _voice_ids.get(key, "") != "" and loud > 0.02:
		_id += 1
		_fake_left = 0.0
		DisplayServer.tts_speak(clean, str(_voice_ids[key]), int(float(prof["vol"]) * clampf(loud, 0.0, 1.0)),
			float(prof["pitch"]), rate, _id, false)
	else:
		_fake_left = est
	return est


func stop() -> void:
	if supported:
		DisplayServer.tts_stop()
	_fake_left = 0.0
	if speaking:
		_end(current_who)


## 0 a 1: cuánto abre la boca `who` en este instante (0 si no está hablando).
func mouth(who: String) -> float:
	if not speaking or key_for(who) != current_who:
		return 0.0
	var syl := absf(sin(_t * 9.0)) * 0.55 + absf(sin(_t * 5.3 + 1.0)) * 0.25
	return clampf(syl + _kick * 0.5, 0.0, 1.0)


func is_speaking_as(who: String) -> bool:
	return speaking and key_for(who) == current_who


func toggle() -> void:
	enabled = not enabled
	if not enabled:
		stop()
	Game.notify("Voces: %s" % ("sí" if enabled else "no"), "info")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		toggle()


func _end(who: String) -> void:
	if not speaking:
		return
	speaking = false
	_fake_left = 0.0
	finished.emit(who)


func _on_started(_uid: int) -> void:
	_real_started = true


func _on_ended(uid: int) -> void:
	if uid == _id:
		_end(current_who)


func _on_boundary(_pos: int, uid: int) -> void:
	if uid == _id:
		_kick = 1.0


## Lo que el sistema lee bien: sin comillas angulares, sin «13:13-14» (que lee como hora) y con «Damian punto net».
func _clean(text: String) -> String:
	var s := text.replace("«", "").replace("»", "").replace("Damian.NET", "Damian punto net").replace("—", ", ")
	var re := RegEx.new()
	re.compile("(\\d+):(\\d+)(?:-(\\d+))?")
	var out := ""
	var last := 0
	for m in re.search_all(s):
		out += s.substr(last, m.get_start() - last)
		out += "capítulo %s, versículo %s" % [m.get_string(1), m.get_string(2)]
		if m.get_string(3) != "":
			out += " al %s" % m.get_string(3)
		last = m.get_end()
	out += s.substr(last)
	return out.strip_edges()
