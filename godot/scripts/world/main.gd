extends Node3D
## Raíz del juego: arma el mundo, coloca máquinas y centinelas, y conduce el flujo de la partida
## (título → introducción → juego → captura / finales).

enum Mode { TITLE, INTRO, PLAY, ENDING }

const LUCIA_LINES := [
	"Lucía tose y sonríe: «No te preocupes por mí. Vos cuidate de las cámaras.»",
	"«¿Te acordás cuando el único problema era que no pasaba el colectivo?» Se ríe, y se ríe de más, y tose.",
	"«Mamá decía que lo que importa no se compra ni se vende.» Te aprieta la mano con la poca fuerza que le queda.",
	"«Si no volvés, voy a ir a buscarte.» Lo dice en serio. Tiene treinta y nueve de fiebre y lo dice en serio.",
]

var mode: int = Mode.TITLE
var builder: CityBuilder
var daynight: DayNight
var cam_rig: CameraRig
var player: Player
var satellite: Satellite
var hud: Hud
var panel: EventPanel
var dialogue: Dialogue
var screens: Screens

var _sermon_clock := 0.0
var _scav_used: Array = []        # pares [poi, día en que se usó]
var _rng := RandomNumberGenerator.new()
var test_mode := false          # en las pruebas automáticas «reintentar/salir» no recargan ni cierran


func _ready() -> void:
	_rng.randomize()
	Game.reset()
	Content.reset()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--quality="):
			Quality.level = clampi(int(a.substr(10)), 0, Quality.NAMES.size() - 1)
	var testing := "--selftest" in args or "--shots" in args
	Game.first_person = not ("--topdown" in args or (testing and not "--fp" in args))
	_build_world()
	if "--selftest" in args or "--shots" in args:
		test_mode = true
		var st := SelfTest.new()
		st.main = self
		st.shots = "--shots" in args
		add_child(st)
		return
	_flow()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		Quality.cycle()
		Quality.apply(daynight.env, daynight.sun, get_viewport())
		Game.notify(Quality.label(), "info")


func _flow() -> void:
	if not Game.skip_title:
		mode = Mode.TITLE
		await screens.title()
		mode = Mode.INTRO
		await screens.intro(Content.intro())
	begin_play()


func begin_play() -> void:
	mode = Mode.PLAY
	Game.running = true
	screens.clear()
	hud.set_visible_hud(true)
	Sfx.start_ambient()
	hud.fade_to(0.0, 0.6)
	Game.notify("Día 1. Lucía tiene fiebre y vos, un solo día para empezar.", "gold")


# ───────────────────────── construcción del mundo ─────────────────────────

func _build_world() -> void:
	daynight = DayNight.new()
	add_child(daynight)
	daynight.setup(self)

	builder = CityBuilder.new()
	add_child(builder)
	builder.build()
	Game.grid = builder.grid
	daynight.lamp_mats.assign(builder.lamp_mats)
	daynight.lamp_spots.assign(builder.lamp_spots)
	daynight.night_nodes.assign(builder.night_nodes)

	player = Player.new()
	player.position = builder.spawn_player
	add_child(player)
	cam_rig = CameraRig.new()
	add_child(cam_rig)
	cam_rig.target = player
	cam_rig.global_position = player.global_position
	satellite = Satellite.new()
	add_child(satellite)
	_spawn_machines()
	for p in builder.pois:
		p.activated.connect(_on_poi)

	hud = Hud.new()
	hud.builder = builder
	hud.satellite = satellite
	hud.player = player
	add_child(hud)
	panel = EventPanel.new()
	add_child(panel)
	dialogue = Dialogue.new()
	add_child(dialogue)
	screens = Screens.new()
	add_child(screens)
	hud.set_visible_hud(false)

	Game.captured.connect(_on_captured)
	Game.day_changed.connect(_on_day)
	Game.alert_raised.connect(func(_p: Vector3, _s: String) -> void: cam_rig.shake(0.5))


func _unit(e: Enemy, route: Array, start: int = 0) -> void:
	var pts := PackedVector3Array()
	for p in route:
		pts.append(p)
	e.patrol = pts
	e.patrol_i = start
	e.position = route[start] if not route.is_empty() else Vector3.ZERO
	add_child(e)


func _sentry(sentry_mode: String, pos: Vector3, yaw_deg: float = 0.0, sweep: float = 55.0) -> void:
	var s := Sentry.new()
	s.mode = sentry_mode
	s.position = pos
	s.base_yaw_deg = yaw_deg
	s.sweep_deg = sweep
	add_child(s)


## Del diseño original (3×3 manzanas) a la retícula real de La Boca: sobre calles, sobre un sitio o junto al puente.
func _w(x: float, z: float) -> Vector3:
	return CityBuilder.to_world(Vector3(x, 0.0, z))


func _s(kind: String, x: float, z: float) -> Vector3:
	return Vector3(x, 0.0, z) + (builder.site_offsets[kind] as Vector3)


func _b(x: float, z: float) -> Vector3:
	return Vector3(builder.bridge_x + (x - 20.0), 0.0, builder.bridge_z + (z + 70.0))


func _spawn_machines() -> void:
	# Drones térmicos: sobrevuelan las avenidas principales.
	_unit(Drone.new(), [_w(-60, -24), _w(60, -24), _w(60, 56), _w(-60, 56)])
	_unit(Drone.new(), [_w(-60, -64), _w(60, -64), _w(20, -24), _w(-20, 16)])
	_unit(Drone.new(), [_w(20, 16), _w(60, 16), _w(60, -24), _w(20, -24)], 1)
	# Sabuesos: manada que da vueltas a la plaza + uno que vigila el Riachuelo.
	var loop := [_w(-20, -24), _w(20, -24), _w(20, 16), _w(-20, 16)]
	_unit(Dog.new(), loop, 0)
	_unit(Dog.new(), loop, 2)
	_unit(Dog.new(), [_w(-60, -64), _w(-60, -24), _w(-20, -24), _w(-20, -64)])
	# Operarios: puente, farmacia y Centro de Sellado.
	_unit(Operario.new(), [_b(12, -64), _b(28, -64)])
	_unit(Operario.new(), [_b(20, -58), _b(20, -30)])
	_unit(Operario.new(), [_b(20, -62)])
	_unit(Operario.new(), [_s("farmacia", -10, 44), _s("farmacia", 10, 44)])
	_unit(Operario.new(), [_s("quiosco", 30, 4), _s("quiosco", 50, 4)])
	# Delatores: vecinos que ganan puntos denunciando.
	_unit(Delator.new(), [_w(-20, -20), _w(-20, 14)])
	_unit(Delator.new(), [_w(20, -20), _w(20, 14)])
	_unit(Delator.new(), [_w(-60, 16), _w(-24, 16)])
	# Cámaras de reconocimiento facial y postes de escucha.
	_sentry("camera", _b(14, -58), 0.0, 50.0)
	_sentry("camera", _b(26, -58), 0.0, 50.0)
	_sentry("camera", _s("quiosco", 34, -2), 70.0, 40.0)
	_sentry("camera", _s("farmacia", -9, 41), 20.0, 45.0)
	_sentry("camera", _s("plaza", -8, -14), 0.0, 60.0)
	_sentry("acoustic", _w(-20, -28))
	_sentry("acoustic", _w(24, 16))
	_sentry("acoustic", _w(-60, 20))
	_sentry("acoustic", _w(60, -28))


# ───────────────────────── bucle principal ─────────────────────────

func _process(delta: float) -> void:
	if mode != Mode.PLAY or not Game.running:
		return
	Game.tick(delta)
	_loudspeakers(delta)
	if Game.get_res("health") <= 0.0:
		_on_ending("muerte")


## Cerca de los altavoces de la Iglesia la Fe se erosiona y suena un sermón.
func _loudspeakers(delta: float) -> void:
	var near := false
	for sp in builder.speakers:
		if player.global_position.distance_to(sp) < 14.0:
			near = true
	if not near or Game.ui_open:
		_sermon_clock = minf(_sermon_clock, 3.0)
		return
	Game.add("faith", -0.7 * delta)
	_sermon_clock -= delta
	if _sermon_clock <= 0.0:
		_sermon_clock = 12.0
		var s := Content.sermon()
		if not s.is_empty():
			var line := str(s.get("text", ""))
			var vt := Content.verse_text(str(s.get("verse_id", "")))
			if vt != "":
				line += "  " + vt
			Game.say(line, str(s.get("speaker", "Damian.NET")))
			var best := Vector3.ZERO
			var best_d := INF
			for sp in builder.speakers:
				var dd := player.global_position.distance_to(sp)
				if dd < best_d:
					best_d = dd
					best = sp
			Sfx.play_at("pa_on", best + Vector3(0, 5.3, 0), 3.0, 1.0, 70.0)


func _on_day(d: int) -> void:
	Game.notify("Amanece. Día %d de %d." % [d, Game.DEADLINE_DAY], "gold")
	for pair in _scav_used.duplicate():
		if d - int(pair[1]) >= 2:
			(pair[0] as Poi).enabled = true
			_scav_used.erase(pair)
	if d > Game.DEADLINE_DAY and Game.meds_delivered < Game.MEDS_NEEDED:
		_on_ending("tarde")


# ───────────────────────── interacciones ─────────────────────────

func _ask(ev: Dictionary, kicker: String, color: Color = Color(0.35, 0.9, 1.0)) -> Dictionary:
	var c: Dictionary = await panel.ask(ev, kicker, color)
	var end_id := str(c.get("end", ""))
	if end_id != "":
		_on_ending(end_id)
	return c


func _on_poi(poi: Poi) -> void:
	if mode != Mode.PLAY or Game.ui_open or Game.capturing:
		return
	match poi.where:
		"scav":
			await _scavenge(poi)
		"hide":
			_toggle_hide(poi)
		"base":
			await _base_menu()
		"trueque":
			await _trueque()
		"puente":
			await _puente()
		_:
			if poi.where.begins_with("npc_"):
				await _talk(poi)
			else:
				await _place(poi)


## Charla cara a cara. La primera vez abre con la primera línea del personaje; después elige otras al azar.
func _talk(poi: Poi) -> void:
	var who := poi.where.substr(4)
	var pool: Array = Content.data.get("npc", {}).get(who, [])
	if pool.is_empty():
		return
	var lines: Array = []
	if not Game.npc_talks.has(who):
		lines.append(pool[0])
	var rest := pool.slice(1)
	rest.shuffle()
	while lines.size() < 3 and not rest.is_empty():
		lines.append(rest.pop_back())
	Game.npc_talks[who] = int(Game.npc_talks.get(who, 0)) + 1
	var person := poi.get_meta("person") as Person
	await dialogue.talk(person, who, str(poi.get_meta("display")), poi.tint, lines)


func _place(poi: Poi) -> void:
	var ev := Content.pick_event(poi.where)
	if ev.is_empty():
		ev = _fallback_event(poi.where)
	await _ask(ev, poi.label_text, poi.tint)


func _fallback_event(where: String) -> Dictionary:
	var today := "%s_%d" % [where, Game.day]
	match where:
		"comedor":
			if Game.has_flag(today):
				return _info("Merendero Los Pibes", "Hoy ya comiste. Rosa te guiña un ojo y sigue revolviendo la olla: mañana hay más, si hay.")
			Game.flags[today] = true
			return {"title": "Merendero Los Pibes", "text": "Rosa te sirve un plato de guiso sin preguntar si tenés Sello. Nadie acá lo pregunta.",
				"choices": [{"text": "Aceptar el plato", "effects": {"food": 20, "water": 6, "faith": 2}, "outcome": "Comés despacio. Por unos minutos el mundo es solamente esto: una olla, una cuchara, gente que no te delata."}]}
		"capilla":
			if Game.has_flag(today):
				return _info("Casa de Don Ernesto", "Ya rezaron hoy. Ernesto te acerca un mate frío y se queda en silencio. A veces eso alcanza.")
			Game.flags[today] = true
			return {"title": "Casa de Don Ernesto", "text": "En el fondo, detrás de un ropero, hay una mesa con una vela. Ernesto abre un libro de papel que está prohibido. Rezan en voz baja.",
				"choices": [{"text": "Arrodillarte y rezar con ellos", "effects": {"faith": 20, "heat": -3}, "outcome": "No sabés si alguien escucha. Pero se te afloja algo en el pecho, y eso ya es una respuesta."}]}
		"quiosco":
			return {"title": "Centro de Sellado", "text": "La fila avanza. Una voz amable te llama por tu nombre completo. Sabe cuándo naciste. Sabe lo de Lucía. «Ración completa. Medicina. Hoy mismo. Solo tenés que extender la mano.»",
				"choices": [
					{"text": "Extender la mano derecha", "effects": {}, "outcome": "El escáner te acaricia la muñeca. Es tibio. Es lo más amable que te pasó en meses.", "end": "perdicion"},
					{"text": "Retroceder y negar con la cabeza", "effects": {"faith": 6, "heat": 5}, "outcome": "Alguien de la fila te mira con pena. Alguien más ya está sacando el celular."},
				]}
		"farmacia":
			return _info("Farmacia", "La persiana está abierta y los estantes, vacíos. Ya te llevaste lo que se podía llevar.")
	return _info("Nada nuevo", "Por ahora no hay nada más para hacer acá.")


func _info(title: String, text: String) -> Dictionary:
	return {"title": title, "text": text, "choices": [{"text": "Seguir", "effects": {}, "outcome": "Seguís tu camino."}]}


func _scavenge(poi: Poi) -> void:
	poi.enabled = false
	_scav_used.append([poi, Game.day])
	Game.make_noise(poi.global_position, 7.0, "revolver")
	Sfx.play("pickup")
	var found: PackedStringArray = []
	if _rng.randf() < 0.55:
		var v := _rng.randi_range(4, 14)
		Game.add("food", v)
		found.append("+%d comida" % v)
	if _rng.randf() < 0.55:
		var v := _rng.randi_range(4, 14)
		Game.add("water", v)
		found.append("+%d agua" % v)
	if _rng.randf() < 0.75:
		var v := _rng.randi_range(1, 3)
		Game.add("scrap", v)
		found.append("+%d chatarra" % v)
	if _rng.randf() < 0.07:
		Game.add("meds", 1)
		found.append("+1 medicina")
	if found.is_empty():
		Game.notify("No había nada útil.", "info")
	else:
		Game.notify("Encontraste: " + ", ".join(found), "good")
	if _rng.randf() < 0.3:
		var ev := Content.pick_event("calle")
		if not ev.is_empty():
			await _ask(ev, "En la calle", Color(0.95, 0.85, 0.4))


func _toggle_hide(poi: Poi) -> void:
	if player.hidden:
		player.set_hidden(false)
		poi.prompt = "Esconderte en el contenedor"
		Sfx.play("select", -6.0)
		return
	for u in Game.units:
		if u is Enemy and u.sees_player:
			Game.notify("Te están viendo: no podés esconderte ahora.", "bad")
			return
	player.global_position = Vector3(poi.global_position.x, 0.0, poi.global_position.z - 0.9)
	player.set_hidden(true)
	poi.prompt = "Salir del contenedor"
	Sfx.play("select", -6.0)


func _trueque() -> void:
	var ev := Content.pick_event("trueque")
	if not ev.is_empty():
		await _ask(ev, "El Trueque", Color(1.0, 0.6, 0.25))
	while mode == Mode.PLAY:
		var menu := {"title": "Puesto de trueque",
			"text": "Chiqui acomoda la mercadería sobre una lona. «Acá todo se paga con chatarra. Sin Sello, sin cuenta, sin preguntas.»  Tenés %d de chatarra." % int(Game.get_res("scrap")),
			"choices": [
				{"text": "Una medicina  (6 de chatarra)", "requires": {"scrap": 6}, "effects": {"scrap": -6, "meds": 1},
					"outcome": "Te la pasa envuelta en un trapo. «Cuidala. Después de esta no queda ninguna.»"},
				{"text": "Un guiso en lata  (2 de chatarra)", "requires": {"scrap": 2}, "effects": {"scrap": -2, "food": 18},
					"outcome": "Está tibio todavía. No preguntás de qué es."},
				{"text": "Agua filtrada  (2 de chatarra)", "requires": {"scrap": 2}, "effects": {"scrap": -2, "water": 20},
					"outcome": "Filtrada tres veces, dice Chiqui. A vos te alcanza con que sea transparente."},
				{"text": "Irte", "effects": {}, "outcome": "Levantás una mano a modo de saludo.", "leave": true},
			]}
		var c := await _ask(menu, "El Trueque", Color(1.0, 0.6, 0.25))
		if bool(c.get("leave", false)):
			break


func _puente() -> void:
	if Game.meds_delivered < Game.MEDS_NEEDED:
		var ev := Content.pick_event("puente")
		if ev.is_empty():
			ev = _info("Puente de la Concordia", "Del otro lado del agua brilla la Zona Verde. No te vas sin Lucía curada, y Lucía sigue con fiebre en el sótano.")
		await _ask(ev, "Puente de la Concordia", Color(0.5, 0.9, 0.7))
		return
	var cross := {"title": "La Ruta del Remanente",
		"text": "Lucía ya camina sola, flaca y terca, agarrada de tu campera. La ruta del norte empieza del otro lado del puente. Nadie dijo que fuera fácil: nadie dijo que fuera segura.",
		"choices": [
			{"text": "Cruzar el puente con Lucía", "effects": {}, "outcome": "Caminan sin correr. Correr es de culpables.", "end": "fuga"},
			{"text": "Esperar un poco más", "effects": {}, "outcome": "Todavía hay cosas que arreglar de este lado."},
		]}
	await _ask(cross, "Puente de la Concordia", Color(0.5, 1.0, 0.7))


func _any_chasing() -> bool:
	for u in Game.units:
		if u is Enemy and u.state == Enemy.State.CHASE:
			return true
	return false


func _base_menu() -> void:
	while mode == Mode.PLAY:
		var n := int(Game.get_res("meds"))
		var choices: Array = []
		if n > 0:
			choices.append({"text": "Darle %d medicina%s a Lucía" % [n, "s" if n > 1 else ""],
				"effects": {"meds": -n, "faith": 6}, "deliver": n,
				"outcome": "Lucía traga las pastillas sin discutir. Al rato la fiebre empieza a ceder."})
		choices.append({"text": "Hablar con Lucía", "effects": {"faith": 4}, "outcome": LUCIA_LINES[_rng.randi() % LUCIA_LINES.size()]})
		if _any_chasing():
			choices.append({"text": "Descansar hasta el amanecer", "requires": {"faith_min": 999},
				"effects": {}, "outcome": ""})
		else:
			choices.append({"text": "Descansar hasta el amanecer", "effects": {"health": 25, "faith": -2}, "rest": true,
				"outcome": "Dormís a ratos, con un ojo en la escalera. Cuando abrís los ojos, entra luz por la rendija."})
		choices.append({"text": "Volver arriba", "effects": {}, "outcome": "Subís los escalones de a uno, sin hacer ruido.", "leave": true})
		var status := "Lucía respira con dificultad. Medicinas entregadas: %d de %d. Día %d de %d." % [
			Game.meds_delivered, Game.MEDS_NEEDED, Game.day, Game.DEADLINE_DAY]
		if _any_chasing():
			status += " Hay máquinas rondando afuera: no es momento de dormir."
		var c := await _ask({"title": "El sótano", "text": status, "choices": choices}, "Club Sin Nombre", Color(1.0, 0.7, 0.3))
		if mode != Mode.PLAY:
			return
		var delivered := int(c.get("deliver", 0))
		if delivered > 0:
			Game.meds_delivered += delivered
			Game.notify("Medicinas entregadas: %d/%d" % [Game.meds_delivered, Game.MEDS_NEEDED], "good")
			if Game.meds_delivered >= Game.MEDS_NEEDED:
				Game.notify("Lucía va a salir adelante. Ahora, el puente.", "gold")
		if bool(c.get("rest", false)):
			Game.advance_hours(fmod(6.0 - Game.hour + 24.0, 24.0))
		if bool(c.get("leave", false)):
			break


# ───────────────────────── captura y Campo de Armonía ─────────────────────────

func _on_captured(by: String) -> void:
	if mode != Mode.PLAY:
		return
	Sfx.play("capture")
	cam_rig.shake(1.6)
	Game.captures += 1
	await hud.fade_to(1.0, 0.6).finished
	# El sistema mata a quienes son firmes y peligrosos; al resto intenta quebrarlos.
	var score := Game.get_res("faith") * 0.5 + Game.heat * 0.5
	if score >= 65.0:
		_on_ending("testimonio")
		return
	await _camp(by)


func _camp(by: String) -> void:
	var rounds: Array = Content.interrogation()
	if rounds.is_empty():
		rounds = _fallback_rounds()
	for i in rounds.size():
		var r: Dictionary = rounds[i]
		var choices: Array = []
		for raw in r.get("choices", []):
			var cc: Dictionary = (raw as Dictionary).duplicate(true)
			if not cc.has("effects"):
				cc["effects"] = {"faith": int(cc.get("faith", 0))}
			if Game.get_res("faith") <= 0.0 and not bool(cc.get("yield", false)):
				var rq: Dictionary = cc.get("requires", {}).duplicate()
				rq["faith_min"] = 1
				cc["requires"] = rq
			choices.append(cc)
		var text := str(r.get("text", ""))
		if i == 0:
			text = "%s te entrega a los Custodios. Te sueltan en una sala blanca, sin ventanas.\n\n%s" % [by, text]
		var c: Dictionary = await panel.ask({"title": r.get("title", ""), "text": text, "choices": choices},
			"Campo de Armonía · ronda %d de %d" % [i + 1, rounds.size()], Color(1.0, 0.3, 0.25))
		if bool(c.get("yield", false)):
			_on_ending("perdicion")
			return
	var out := {"title": "Te dejan junto al Riachuelo",
		"text": "No firmaste. Cuando entienden que no van a conseguir tu «sí», te vacían los bolsillos y te tiran en la costa, cerca de las villas. Alguien del Remanente te encuentra antes del amanecer.",
		"choices": [{"text": "Levantarte", "effects": {"health": -20, "food": -15, "water": -15, "heat": -30, "faith": 8, "scrap": -99},
			"outcome": "Caminás hasta reconocer la fachada del club. Lucía te abre la puerta del sótano y no hace preguntas."}]}
	await panel.ask(out, "Campo de Armonía", Color(1.0, 0.3, 0.25))
	Game.advance_hours(8.0)
	player.global_position = builder.spawn_player
	player.set_hidden(false)
	_reset_machines()
	Game.capturing = false
	Game.player_hidden = false
	cam_rig.global_position = player.global_position
	await hud.fade_to(0.0, 0.9).finished


func _fallback_rounds() -> Array:
	var rounds: Array = []
	for i in 3:
		rounds.append({"title": "Ronda %d" % (i + 1), "text": "Una voz amable repite que firmar es lo más fácil. Que ya todos firmaron.",
			"choices": [
				{"text": "Callarte y resistir", "faith": 3, "requires": {"faith_min": 0}, "outcome": "El silencio también es una respuesta."},
				{"text": "Aceptar el Sello", "yield": true, "faith": 0, "outcome": "Extendés la mano."},
			]})
	return rounds


func _reset_machines() -> void:
	for u in Game.units:
		if not is_instance_valid(u):
			continue
		u.awareness = 0.0
		if u is Enemy:
			u.state = Enemy.State.PATROL
			u.sees_player = false
			u.path = PackedVector3Array()
			u.path_i = 0
			u.lost_timer = 0.0


# ───────────────────────── finales ─────────────────────────

func _on_ending(id: String) -> void:
	if mode == Mode.ENDING:
		return
	mode = Mode.ENDING
	Game.running = false
	Sfx.stop_ambient()
	Game.ui_open = false
	await hud.fade_to(1.0, 0.8).finished
	hud.set_visible_hud(false)
	var result := await screens.ending(id)
	if test_mode:
		return
	if result == "retry":
		Game.skip_title = true
		get_tree().reload_current_scene()
	else:
		get_tree().quit()
