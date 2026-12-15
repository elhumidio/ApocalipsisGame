extends Node
## Estado global de la partida: recursos, reloj, peligrosidad, banderas y el «bus» de
## señales por el que hablan entre sí los sistemas (máquinas, HUD, eventos).

signal resources_changed
signal toast(text: String, tone: String)
signal subtitle(text: String, speaker: String)
signal day_changed(day: int)
signal alert_raised(pos: Vector3, source: String)
signal noise_made(pos: Vector3, radius: float)
signal captured(by: String)
signal ending_requested(id: String)

const DAY_SECONDS := 240.0   # segundos reales por día de juego
const START_HOUR := 7.0
const MEDS_NEEDED := 3
const DEADLINE_DAY := 7
const RES_KEYS := ["food", "water", "health", "faith", "scrap", "meds"]
const RES_LABEL := {
	"food": "Comida", "water": "Agua", "health": "Salud", "faith": "Fe",
	"scrap": "Chatarra", "meds": "Medicina", "heat": "Peligrosidad",
}

var res: Dictionary = {}
var heat := 0.0                    # «expediente» del sistema sobre vos (0-100)
var flags: Dictionary = {}
var day := 1
var hour := START_HOUR
var meds_delivered := 0
var captures := 0
var pages_found := 0
var verses_seen: Array = []
var npc_talks: Dictionary = {}      # quién ya habló con vos (para no repetir la primera línea)
var cover_rects: Array[Rect2] = []  # techos, tinglados y follaje (plano XZ): ocultan de lo aéreo
var units: Array = []               # máquinas y centinelas registrados
var player: Node3D = null
var grid: CityGrid = null
var player_noise := 0.0
var player_hidden := false
var player_stance := 0              # 0 de pie, 1 agachado, 2 corriendo
var flashlight := false
var running := false
var capturing := false
var ui_open := false
var time_scale := 1.0
var skip_title := false
var first_person := true          # cámara en primera persona; `--topdown` vuelve a la cenital


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_register_inputs()
	reset()


func reset() -> void:
	res = {"food": 60.0, "water": 60.0, "health": 100.0, "faith": 60.0, "scrap": 4.0, "meds": 0.0}
	heat = 0.0
	flags = {}
	day = 1
	hour = START_HOUR
	meds_delivered = 0
	captures = 0
	pages_found = 0
	verses_seen = []
	npc_talks = {}
	cover_rects = []
	units = []
	player = null
	grid = null
	player_noise = 0.0
	player_hidden = false
	player_stance = 0
	flashlight = false
	running = false
	capturing = false
	ui_open = false
	time_scale = 1.0


# ───────────────────────── recursos ─────────────────────────

func add(key: String, amount: float) -> void:
	if not res.has(key):
		return
	var top := 100.0 if key in ["food", "water", "health", "faith"] else 99.0
	res[key] = clampf(float(res[key]) + amount, 0.0, top)
	resources_changed.emit()


func add_heat(amount: float) -> void:
	heat = clampf(heat + amount, 0.0, 100.0)


func get_res(key: String) -> float:
	return float(res.get(key, 0.0))


func has_flag(f: String) -> bool:
	return flags.has(f)


## ¿Se cumplen los requisitos de una opción? (faith_min, scrap, flag, …)
func meets(req: Dictionary) -> bool:
	for k in req:
		var v = req[k]
		match k:
			"faith_min":
				if get_res("faith") < float(v): return false
			"faith_max":
				if get_res("faith") > float(v): return false
			"flag":
				if not has_flag(str(v)): return false
			"no_flag":
				if has_flag(str(v)): return false
			"day_min":
				if day < int(v): return false
			_:
				if res.has(k) and get_res(k) < float(v): return false
	return true


func requirement_text(req: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in req:
		match k:
			"faith_min": parts.append("Fe ≥ %d" % int(req[k]))
			"faith_max": parts.append("Fe ≤ %d" % int(req[k]))
			"flag", "no_flag", "day_min": pass
			_:
				if RES_LABEL.has(k): parts.append("%s %d" % [RES_LABEL[k], int(req[k])])
	return ", ".join(parts)


## Aplica los efectos de una opción y devuelve el cambio neto de cada recurso.
func apply_choice(choice: Dictionary) -> Dictionary:
	var before := res.duplicate()
	var fx: Dictionary = choice.get("effects", {})
	for k in fx:
		if k == "heat":
			add_heat(float(fx[k]))
		elif k == "noise":
			if player != null:
				make_noise(player.global_position, float(fx[k]), "evento")
		else:
			add(str(k), float(fx[k]))
	for f in choice.get("flags", []):
		flags[str(f)] = true
	var deltas := {}
	for k in RES_KEYS:
		var d := float(res[k]) - float(before[k])
		if absf(d) >= 0.5:
			deltas[k] = d
	if fx.has("heat") and float(fx["heat"]) != 0.0:
		deltas["heat"] = float(fx["heat"])
	return deltas


# ───────────────────────── tiempo ─────────────────────────

func daylight() -> float:
	return smoothstep(5.0, 7.5, hour) * (1.0 - smoothstep(19.0, 21.5, hour))


func night_factor() -> float:
	return 1.0 - daylight()


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - float(h)) * 60.0)
	return "%02d:%02d" % [h, m]


func tick(delta: float) -> void:
	if not running or ui_open:
		return
	advance_hours(delta * 24.0 / DAY_SECONDS * time_scale)


func advance_hours(dh: float) -> void:
	hour += dh
	add("food", -0.9 * dh)
	add("water", -1.2 * dh)
	if get_res("food") <= 0.0 or get_res("water") <= 0.0:
		add("health", -3.0 * dh)
	if night_factor() > 0.5:
		add("faith", -0.25 * dh)
	add_heat(-1.2 * dh)
	if hour >= 24.0:
		hour -= 24.0
		day += 1
		day_changed.emit(day)


# ───────────────────────── señales de juego ─────────────────────────

func make_noise(pos: Vector3, radius: float, _source: String = "") -> void:
	noise_made.emit(pos, radius)


func raise_alert(pos: Vector3, source: String, heat_gain: float = 3.0) -> void:
	add_heat(heat_gain)
	alert_raised.emit(pos, source)


func capture(by: String) -> void:
	if capturing or not running:
		return
	capturing = true
	captured.emit(by)


## Subtítulo con voz. `from` es de dónde viene (si se da, se oye más bajo cuanto más lejos).
func say(text: String, speaker: String = "", from: Vector3 = Vector3.INF) -> void:
	if text == "":
		return
	subtitle.emit(text, speaker)
	if ui_open:
		return                               # no se pisa una conversación ni un evento
	var loud := 1.0
	if from != Vector3.INF and player != null:
		loud = clampf(1.0 - (from as Vector3).distance_to(player.global_position) / 50.0, 0.0, 1.0)
	Voice.speak(text, speaker, loud, false)


func notify(text: String, tone: String = "info") -> void:
	toast.emit(text, tone)


func is_covered(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z)
	for r in cover_rects:
		if r.has_point(q):
			return true
	return false


# ───────────────────────── entradas ─────────────────────────

func _register_inputs() -> void:
	_action("move_up", [KEY_W, KEY_UP], [], [[JOY_AXIS_LEFT_Y, -1.0]])
	_action("move_down", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_LEFT_Y, 1.0]])
	_action("move_left", [KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("move_right", [KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("look_left", [], [], [[JOY_AXIS_RIGHT_X, -1.0]])
	_action("look_right", [], [], [[JOY_AXIS_RIGHT_X, 1.0]])
	_action("look_up", [], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_action("look_down", [], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_action("run", [KEY_SHIFT], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("crouch", [KEY_C, KEY_CTRL], [JOY_BUTTON_B])
	_action("jump", [KEY_SPACE], [JOY_BUTTON_LEFT_STICK])
	_action("interact", [KEY_E], [JOY_BUTTON_A])
	_action("pray", [KEY_Q], [JOY_BUTTON_X])
	_action("throw", [KEY_G], [JOY_BUTTON_Y])
	_action("flash", [KEY_F], [JOY_BUTTON_LEFT_SHOULDER])
	_action("start", [KEY_SPACE, KEY_ENTER], [JOY_BUTTON_A])


func _action(action_name: String, keys: Array, buttons: Array = [], axes: Array = []) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, 0.3)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action_name, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action_name, j)
	for a in axes:
		var m := InputEventJoypadMotion.new()
		m.axis = a[0]
		m.axis_value = a[1]
		InputMap.action_add_event(action_name, m)
