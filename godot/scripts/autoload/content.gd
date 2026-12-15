extends Node
## Carga el contenido narrativo (eventos, versículos, sermones, frases de las máquinas…) desde
## data/content.json. Si el archivo falta o está roto, usa un contenido mínimo para no romper el juego.

const PATH := "res://data/content.json"

var data: Dictionary = {}
var _used: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	data = _load()


func _load() -> Dictionary:
	if FileAccess.file_exists(PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			return parsed
		push_warning("content.json no se pudo interpretar; uso contenido de emergencia.")
	else:
		push_warning("Falta data/content.json; uso contenido de emergencia.")
	return _fallback()


func reset() -> void:
	_used.clear()


# ───────────────────────── acceso ─────────────────────────

func list(key: String) -> Array:
	var v = data.get(key, [])
	return v if v is Array else []


func verse(id: String) -> Dictionary:
	for v in list("verses"):
		if v is Dictionary and v.get("id", "") == id:
			return v
	return {}


func random_verse(tag: String = "") -> Dictionary:
	var pool: Array = []
	for v in list("verses"):
		if v is Dictionary and (tag == "" or tag in v.get("tags", [])):
			pool.append(v)
	return pool[_rng.randi() % pool.size()] if not pool.is_empty() else {}


func verse_text(id: String) -> String:
	var v := verse(id)
	return "«%s» — %s" % [v.get("text", ""), v.get("ref", "")] if not v.is_empty() else ""


func bark(kind: String) -> String:
	var b = data.get("barks", {})
	var lines = b.get(kind, []) if b is Dictionary else []
	return str(lines[_rng.randi() % lines.size()]) if lines is Array and not lines.is_empty() else ""


func sermon() -> Dictionary:
	var s := list("sermons")
	return s[_rng.randi() % s.size()] if not s.is_empty() else {}


func npc_line(who: String) -> String:
	var n = data.get("npc", {})
	var lines = n.get(who, []) if n is Dictionary else []
	return str(lines[_rng.randi() % lines.size()]) if lines is Array and not lines.is_empty() else ""


func ending(id: String) -> Dictionary:
	var e = data.get("endings", {})
	return e.get(id, {"title": id.to_upper(), "body": "", "verse_id": ""}) if e is Dictionary else {}


func intro() -> Array:
	return list("intro")


func interrogation() -> Array:
	return list("interrogation")


## Elige un evento aún no visto para ese lugar (respeta min_day, once y peso). {} si no queda ninguno.
func pick_event(where: String) -> Dictionary:
	var pool: Array = []
	var weights: Array = []
	for e in list("events"):
		if not (e is Dictionary) or e.get("where", "") != where:
			continue
		var id := str(e.get("id", ""))
		if bool(e.get("once", true)) and _used.has(id):
			continue
		if int(e.get("min_day", 1)) > Game.day:
			continue
		pool.append(e)
		weights.append(maxf(0.1, float(e.get("weight", 1.0))))
	if pool.is_empty():
		return {}
	var total := 0.0
	for w in weights:
		total += float(w)
	var roll := _rng.randf() * total
	for i in pool.size():
		roll -= float(weights[i])
		if roll <= 0.0:
			_used[str(pool[i].get("id", ""))] = true
			return pool[i]
	return pool[0]


# ───────────────────────── validación (la usa la prueba automática) ─────────────────────────

func validate() -> PackedStringArray:
	var errs: PackedStringArray = []
	var ids := {}
	for v in list("verses"):
		ids[str(v.get("id", ""))] = true
		if str(v.get("text", "")).strip_edges() == "":
			errs.append("verso sin texto: %s" % v.get("id", "?"))
	var seen := {}
	for e in list("events"):
		var id := str(e.get("id", ""))
		if seen.has(id):
			errs.append("evento repetido: %s" % id)
		seen[id] = true
		if (e.get("choices", []) as Array).is_empty():
			errs.append("evento sin opciones: %s" % id)
		for c in e.get("choices", []):
			if str(c.get("text", "")) == "" or str(c.get("outcome", "")) == "":
				errs.append("opción incompleta en %s" % id)
			var vid := str(c.get("verse", ""))
			if vid != "" and not ids.has(vid):
				errs.append("%s cita un versículo inexistente: %s" % [id, vid])
	for key in ["drone_spot", "dog_spot", "operario_challenge", "delator_spot", "satellite_warn"]:
		if bark(key) == "":
			errs.append("faltan frases de «%s»" % key)
	if interrogation().size() < 3:
		errs.append("el interrogatorio necesita 3 rondas")
	for id in ["perdicion", "testimonio", "muerte", "tarde", "fuga"]:
		if str((data.get("endings", {}) as Dictionary).get(id, {}).get("body", "")) == "":
			errs.append("final sin texto: %s" % id)
	return errs


# ───────────────────────── contenido de emergencia ─────────────────────────

func _fallback() -> Dictionary:
	return {
		"verses": [],
		"events": [
			{"id": "fb_calle", "where": "calle", "title": "Un medidor inteligente", "text": "Un medidor parpadea en la pared. Te está escuchando.",
			"once": false, "choices": [
				{"text": "Taparlo con cinta", "effects": {"heat": 4}, "outcome": "El LED se apaga. Alguien, en algún lado, lo nota."},
				{"text": "Seguir de largo", "effects": {}, "outcome": "No pasa nada. Por ahora."}]},
		],
		"sermons": [{"speaker": "Damian.NET", "text": "La fricción es el único pecado. Dejá que te cuidemos."}],
		"barks": {
			"drone_spot": ["Sujeto sin Sello detectado."], "dog_spot": ["Contacto."], "operario_challenge": ["Presente su Sello."],
			"delator_spot": ["¡Ahí está!"], "satellite_warn": ["Barrido orbital inminente."], "drone_lost": ["Contacto perdido."],
			"dog_growl": ["…"], "operario_spot": ["Alto."], "operario_lost": ["Retomando patrulla."], "camera_alert": ["Rostro no identificado."],
			"acoustic_alert": ["Fuente sonora localizada."], "delator_flee": ["¡Lo vi! ¡Lo vi!"], "satellite_sweep": ["Barrido en curso."],
			"bribe_ok": ["No vi nada."], "checkpoint": ["Puesto de control."],
		},
		"interrogation": [],
		"endings": {
			"perdicion": {"title": "PERDICIÓN", "body": "Aceptaste el Sello.", "verse_id": ""},
			"testimonio": {"title": "TESTIMONIO", "body": "No cediste.", "verse_id": ""},
			"muerte": {"title": "MUERTE", "body": "No sobreviviste.", "verse_id": ""},
			"tarde": {"title": "LLEGASTE TARDE", "body": "Lucía no llegó al día 7.", "verse_id": ""},
			"fuga": {"title": "FUGA", "body": "Cruzaste el puente.", "verse_id": ""},
		},
		"intro": ["Buenos Aires, 2037. Damian.NET gobierna el mundo.", "Sin el Sello no se compra ni se vende.", "Tu hermana Lucía tiene fiebre."],
		"npc": {},
	}
