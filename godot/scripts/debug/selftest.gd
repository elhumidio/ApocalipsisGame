class_name SelfTest
extends Node
## Pruebas automáticas y capturas. Se activa solo con argumentos de usuario:
##   godot --headless --path godot -- --selftest        (comprobaciones, sin ventana)
##   godot --path godot -- --shots --out=C:/carpeta     (capturas de pantalla)
## Un «piloto automático» contesta los paneles de eventos para recorrer la interfaz real.

const EN_PATRULLA := 0
const EN_INVESTIGA := 1
const EN_PERSIGUE := 2
const MODO_JUEGO := 2
const MODO_FINAL := 3

var main: Node3D
var shots := false
var out_dir := "user://shots"

var _auto := false
var _prefer := ""
var _ok := 0
var _fail := 0
var _drive := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	if shots:
		_run_shots()
	else:
		Engine.time_scale = 3.0
		_run_tests()


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_ok += 1
		print("[TEST] OK     ", label)
	else:
		_fail += 1
		print("[TEST] FALLA  ", label, "  —  ", detail)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return cond.call()


func _poi(where: String) -> Poi:
	for p in main.builder.pois:
		if p.where == where:
			return p
	return null


func _units_of(kind: String) -> Array:
	var out: Array = []
	for u in Game.units:
		if u is Enemy and u.kind == kind:
			out.append(u)
	return out


# ───────────────────────── piloto automático de paneles ─────────────────────────

func _process(delta: float) -> void:
	if not _auto or main.panel == null or not main.panel.visible:
		return
	_drive -= delta
	if _drive > 0.0:
		return
	_drive = 0.12
	var p: EventPanel = main.panel
	match p._phase:
		1, 3:
			if p._tween != null:
				p._tween.kill()
			p._body.visible_ratio = 1.0
			p._on_typed()
		2:
			var idx := _pick(p)
			if idx >= 0:
				p._buttons[idx].pressed.emit()
		4:
			p._next.pressed.emit()


func _pick(p: EventPanel) -> int:
	var enabled: Array = []
	for i in p._buttons.size():
		if not p._buttons[i].disabled:
			enabled.append(i)
	if enabled.is_empty():
		return -1
	if _prefer != "":
		for i in enabled:
			if p._event_choices[i].has(_prefer):
				return i
	for i in enabled:
		if p._event_choices[i].has("leave"):
			return i
	for i in enabled:
		var c: Dictionary = p._event_choices[i]
		if not c.has("end") and not bool(c.get("yield", false)):
			return i
	return enabled[0]


func _run_poi(poi: Poi, done: Array) -> void:
	await main._on_poi(poi)
	done[0] = true


func _use_poi(where: String, timeout: float = 40.0) -> bool:
	var poi := _poi(where)
	if poi == null:
		_check("existe el lugar «%s»" % where, false)
		return false
	_auto = true
	var done := [false]
	_run_poi(poi, done)
	var ok := await _wait_until(func() -> bool: return done[0], timeout)
	_auto = false
	return ok


# ───────────────────────── pruebas ─────────────────────────

func _run_tests() -> void:
	await get_tree().process_frame
	var errs := Content.validate()
	_check("contenido válido (%d eventos)" % Content.list("events").size(), errs.is_empty(), "; ".join(errs))
	main.begin_play()
	await _wait(0.5)
	var player: Player = main.player
	_check("jugador y ciudad creados", Game.player != null and main.builder.buildings.size() > 60, "edificios=%d" % main.builder.buildings.size())
	_check("hay máquinas y centinelas", Game.units.size() >= 20, str(Game.units.size()))

	var farm := _poi("farmacia")
	var path := Game.grid.find_path(main.builder.spawn_player, farm.global_position)
	_check("A*: ruta del sótano a la farmacia", path.size() > 3, "puntos=%d" % path.size())
	var bridge := Game.grid.find_path(main.builder.spawn_player, Vector3(main.builder.bridge_x, 0, main.builder.bridge_z + 10.0))
	_check("A*: ruta del sótano al puente", bridge.size() > 5, "puntos=%d" % bridge.size())

	Game.capturing = true         # que las pruebas de percepción no disparen capturas
	await _test_detection(player)
	await _test_cover(player)
	await _test_line_of_sight(player)
	await _test_satellite(player)
	Game.capturing = false
	await _test_places(player)
	await _test_hide(player)
	await _test_voices_and_people()
	await _test_mobility(player)
	await _test_camp(player)
	await _test_endings()
	await _test_time_and_end(player)
	print("[TEST] RESUMEN: %d bien, %d fallas" % [_ok, _fail])
	get_tree().quit(0 if _fail == 0 else 1)


func _test_detection(player: Player) -> void:
	var drones := _units_of("drone")
	_check("hay drones", drones.size() == 3, str(drones.size()))
	var drone: Drone = drones[0]
	var street := _w(0, 16)
	drone.patrol = PackedVector3Array()
	drone.global_position = street
	player.global_position = street + Vector3(2, 0, 0)
	_check("la calle está a cielo abierto", not Game.is_covered(player.global_position))
	Game.heat = 0.0
	await _wait(1.8)
	_check("el dron te detecta a cielo abierto", drone.state == EN_PERSIGUE, "estado=%d conciencia=%.2f" % [drone.state, drone.awareness])
	_check("la alarma sube la peligrosidad", Game.heat > 0.0, "heat=%.1f" % Game.heat)
	var reacting := 0
	for u in Game.units:
		if u is Enemy and u != drone and (u.state == EN_INVESTIGA or u.state == EN_PERSIGUE):
			reacting += 1
	_check("otras máquinas acuden al aviso", reacting >= 1, str(reacting))


func _test_cover(player: Player) -> void:
	var drone: Drone = _units_of("drone")[1]
	var rect: Rect2 = Game.cover_rects[0]
	var c := rect.get_center()
	_check("hay zonas de cobertura", Game.cover_rects.size() > 3, str(Game.cover_rects.size()))
	drone.patrol = PackedVector3Array()
	drone.global_position = Vector3(c.x, 0, c.y)
	player.global_position = Vector3(c.x, 0, c.y)
	drone.awareness = 0.0
	drone.state = EN_PATRULLA
	await _wait(1.2)
	_check("bajo techo el dron no te ve", not drone.sees_player and drone.awareness < 0.3, "ve=%s aw=%.2f" % [drone.sees_player, drone.awareness])


func _test_line_of_sight(player: Player) -> void:
	main._reset_machines()
	var dog: Dog = _units_of("dog")[0]
	dog.patrol = PackedVector3Array()
	var house := Rect2()
	for b in main.builder.buildings:
		if b.size.x <= 5.4 and b.size.x >= 3.0:
			house = b
			break
	var cy := house.get_center().y
	dog.global_position = Vector3(house.end.x + 1.2, 0, cy)
	dog.heading = -PI / 2.0
	player.global_position = Vector3(house.position.x - 1.2, 0, cy)
	dog.awareness = 0.0
	dog.state = EN_PATRULLA
	await _wait(0.5)
	_check("una casa entre ambos tapa la línea de visión", not dog.sees_player)
	# Sin casa de por medio, en la calle, sí.
	dog.global_position = _w(0, 16) + Vector3(10, 0, 0)
	dog.heading = -PI / 2.0
	player.global_position = _w(0, 16) + Vector3(5, 0, 0)
	await _wait(0.5)
	var eye := dog.global_position + Vector3(0, dog.eye_height, 0)
	var tp := player.global_position + Vector3(0, 1.0, 0)
	_check("en la calle el sabueso te ve", dog.sees_player,
		"rng=%.1f cono=%s libre=%s hidden=%s ui=%s run=%s h=%.2f" % [dog.eff_range(),
		Perception.in_cone(eye, dog.forward(), tp, dog.fov_deg, dog.eff_range()),
		Perception.line_clear(eye, tp, dog.get_world_3d()), Game.player_hidden, Game.ui_open, Game.running, dog.heading])
	player.crouched = true
	Game.player_stance = Perception.Stance.CROUCH
	_check("la tasa de exposición agachado < de pie",
		Perception.exposure_rate(5.0, 9.0, Perception.Stance.CROUCH, 0.0) < Perception.exposure_rate(5.0, 9.0, Perception.Stance.STAND, 0.0))
	player.crouched = false


func _test_satellite(player: Player) -> void:
	var sat: Satellite = main.satellite
	sat.timer = 0.01
	await _wait(0.3)
	_check("el satélite avisa antes de barrer", sat.phase == Satellite.Phase.WARN, "fase=%d" % sat.phase)
	sat.timer = 0.01
	await _wait(0.3)
	_check("el barrido empieza", sat.phase == Satellite.Phase.SWEEP, "fase=%d" % sat.phase)
	var spot := _w(0, 16)
	var px := spot.x
	player.global_position = spot
	var k := (px / (Satellite.SPAN * sat.dir) + 1.0) * 0.5
	sat.timer = Satellite.SWEEP_TIME * (1.0 - k) + 0.25
	Game.heat = 0.0
	Game.player_stance = Perception.Stance.STAND
	await _wait(1.2)
	_check("la franja te registra a cielo abierto", Game.heat >= 8.0, "heat=%.1f exp=%.2f" % [Game.heat, sat.exposure])
	sat.timer = 0.01
	await _wait(0.4)
	_check("el barrido termina y se reprograma", sat.phase == Satellite.Phase.IDLE)


func _test_places(player: Player) -> void:
	Game.heat = 0.0
	main._reset_machines()
	for where in ["farmacia", "comedor", "capilla", "quiosco", "trueque", "puente"]:
		var ok := await _use_poi(where)
		_check("el lugar «%s» abre y cierra su evento" % where, ok and not Game.ui_open and main.mode == MODO_JUEGO)
	# Saqueo
	var scav := _poi("scav")
	var scrap0 := Game.get_res("scrap")
	await _use_poi("scav")
	_check("saquear deshabilita el cajón y no deja la interfaz abierta", not scav.enabled and not Game.ui_open)
	# Base: entregar medicinas y dormir
	Game.res["meds"] = 3.0
	_prefer = "deliver"
	await _use_poi("base")
	_prefer = ""
	_check("entregar medicinas a Lucía", Game.meds_delivered == 3 and Game.get_res("meds") == 0.0, "entregadas=%d" % Game.meds_delivered)
	var day0 := Game.day
	Game.hour = 22.0
	_prefer = "rest"
	await _use_poi("base")
	_prefer = ""
	_check("dormir salta hasta el amanecer", Game.day == day0 + 1 and Game.hour >= 5.9 and Game.hour < 7.0, "día=%d hora=%.1f" % [Game.day, Game.hour])
	# Cruzar el puente con Lucía curada termina en la fuga
	_prefer = "end"
	_prefer = "leave"
	_auto = true
	await _wait_until(func() -> bool: return not Game.ui_open, 10.0)
	_auto = false
	_prefer = "end"
	var done := [false]
	_run_poi(_poi("puente"), done)
	_auto = true
	await _wait_until(func() -> bool: return main.mode == MODO_FINAL, 20.0)
	_auto = false
	_prefer = ""
	_check("cruzar el puente con Lucía a salvo da el final «fuga»", main.mode == MODO_FINAL)
	main.mode = MODO_JUEGO
	Game.running = true
	main.screens.clear()
	await _wait(0.3)


func _test_hide(player: Player) -> void:
	Game.capturing = true
	for u in Game.units:
		if u is Enemy:
			u.sees_player = false
	var poi := _poi("hide")
	player.global_position = poi.global_position
	main._toggle_hide(poi)
	_check("esconderse en un contenedor", player.hidden)
	main._toggle_hide(poi)
	_check("salir del contenedor", not player.hidden)
	Game.capturing = false


func _camp_probe() -> void:
	Game.capture("Prueba")


func _test_camp(player: Player) -> void:
	Game.heat = 0.0
	Game.res["faith"] = 60.0
	_auto = true
	_prefer = ""
	var caps := Game.captures
	_camp_probe()
	var ok := await _wait_until(func() -> bool: return not Game.capturing and Game.captures > caps, 60.0)
	_auto = false
	_check("captura → Campo de Armonía → regreso al sótano", ok and main.mode == MODO_JUEGO and not Game.ui_open, "mode=%d capturing=%s" % [main.mode, Game.capturing])
	_check("tras el Campo volvés al sótano", player.global_position.distance_to(main.builder.spawn_player) < 3.0)


## Voces y personajes: perfiles, limpieza del texto, cinco personas con cara y la mandíbula que sigue a la voz.
func _test_voices_and_people() -> void:
	_check("voz: perfiles por nombre", Voice.key_for("Profeta Varga") == "profeta" and Voice.key_for("Dron") == "dron" \
		and Voice.key_for("Damian.NET") == "damian" and Voice.key_for("Oración") == "narrador")
	var clean: String = Voice._clean("«Y engaña» — Apocalipsis 13:13-14 y Damian.NET")
	_check("voz: texto limpio para leer", clean.contains("capítulo 13, versículo 13 al 14") and clean.contains("punto net") and not clean.contains("«"), clean)
	var people := 0
	var person: Person = null
	for poi in main.builder.pois:
		if poi.where.begins_with("npc_") and poi.has_meta("person"):
			people += 1
			person = poi.get_meta("person")
	_check("hay cinco personajes con los que hablar", people == 5, str(people))
	var was := Voice.enabled
	Voice.enabled = false
	person.talk_key = "rosa"
	Voice.speak("Una frase larga para que la boca tenga tiempo de moverse mientras habla.", "rosa")
	var open_max := 0.0
	for i in 30:
		await get_tree().process_frame
		open_max = maxf(open_max, person._jaw.rotation.x)
	_check("la mandíbula se abre al hablar", open_max > 0.05, "%.3f" % open_max)
	Voice.stop()
	person.talk_key = ""
	Voice.enabled = was


## Movilidad: salto, trepar un cajón, deslizarse y achicar la cápsula agachado.
func _test_mobility(player: Player) -> void:
	Game.capturing = false
	for u in Game.units:
		u.process_mode = Node.PROCESS_MODE_DISABLED      # que nadie lo atrape mientras se prueba el movimiento
	player.set_hidden(false)
	player.look_yaw = PI                              # mira hacia +Z
	player.crouched = false
	player.stamina = 100.0
	player.exhausted = false
	_teleport(_s("plaza", 0, 8))
	await _wait(0.4)
	var y0 := player.global_position.y
	player.request_jump()
	var apex := 0.0
	for i in 40:
		await get_tree().physics_frame
		apex = maxf(apex, player.global_position.y - y0)
	await _wait(0.6)
	_check("salto: sube y vuelve al piso", apex > 0.5 and apex < 1.1 and absf(player.global_position.y - y0) < 0.05, "altura máxima %.2f" % apex)
	# trepar: algún cajón de los patios
	var climbed := false
	var tries := 0
	for poi in main.builder.pois:
		if poi.where != "scav" or tries >= 8:
			continue
		tries += 1
		var box: Vector3 = poi.global_position - Vector3(0, 0, 1.0)  # el cajón está 1 m detrás de su punto
		player.global_position = box + Vector3(0, 0.05, -1.05)
		player.velocity = Vector3.ZERO
		await _wait(0.3)
		player.autopilot = Vector3(0, 0, 1)
		player.request_jump()
		for i in 90:
			await get_tree().physics_frame
			if player.global_position.y > 0.6 and player._mantle_t <= 0.0:
				break
		player.autopilot = Vector3.ZERO
		await _wait(0.2)
		if player.global_position.y > 0.6 and Vector2(player.global_position.x - box.x, player.global_position.z - box.z).length() < 0.8:
			climbed = true
			break
	_check("trepar: sube a un cajón bajo", climbed, "intentos=%d" % tries)
	# deslizarse y achicar la cápsula
	_teleport(_s("plaza", 0, 8))
	await _wait(0.5)
	player.velocity = Vector3(player.RUN, 0, 0)
	player._start_slide()
	_check("deslizarse: se activa con aire de carrera", player.sliding)
	await _wait(0.4)
	var h_mid := player._shape.height
	await _wait(0.7)
	_check("deslizarse: termina agachado y con la cápsula chica", not player.sliding and player.crouched and h_mid < 1.6, "h=%.2f" % h_mid)
	await _wait(0.6)
	_check("agachado: la cápsula mide ~1,1 m", absf(player._shape.height - 1.1) < 0.05, "%.2f" % player._shape.height)
	player.crouched = false
	await _wait(0.8)
	_check("de pie: la cápsula vuelve a 1,7 m", absf(player._shape.height - 1.7) < 0.05, "%.2f" % player._shape.height)
	player.look_yaw = 0.0
	for u in Game.units:
		u.process_mode = Node.PROCESS_MODE_INHERIT


func _test_endings() -> void:
	for id in ["perdicion", "testimonio", "muerte", "tarde", "fuga"]:
		var box := [""]
		_end_probe(id, box)
		await _wait(0.9)
		var b := _find_button(main.screens)
		_check("pantalla de final «%s»" % id, b != null and Content.ending(id).get("body", "") != "")
		if b != null:
			b.pressed.emit()
		await _wait_until(func() -> bool: return box[0] != "", 3.0)
		_check("el final «%s» devuelve una elección" % id, box[0] == "retry", str(box[0]))


func _end_probe(id: String, box: Array) -> void:
	box[0] = await main.screens.ending(id)


func _find_button(n: Node) -> Button:
	if n is Button:
		return n
	for c in n.get_children():
		var r := _find_button(c)
		if r != null:
			return r
	return null


func _test_time_and_end(player: Player) -> void:
	main.mode = MODO_JUEGO
	Game.running = true
	Game.capturing = false
	main.screens.clear()
	Game.res["food"] = 0.0
	Game.res["health"] = 90.0
	Game.advance_hours(2.0)
	_check("sin comida baja la salud", Game.get_res("health") < 90.0, "salud=%.1f" % Game.get_res("health"))
	# Testimonio: fe alta + peligrosidad alta → el sistema mata en lugar de quebrar.
	Game.res["food"] = 60.0
	Game.res["health"] = 100.0
	Game.res["faith"] = 100.0
	Game.heat = 100.0
	Game.capture("Prueba")
	await _wait_until(func() -> bool: return main.mode == MODO_FINAL, 6.0)
	_check("fe y peligrosidad altas → final «testimonio»", main.mode == MODO_FINAL)
	# Llegar tarde: día límite sin medicinas.
	main.mode = MODO_JUEGO
	Game.running = true
	Game.capturing = false
	Game.meds_delivered = 0
	Game.day = Game.DEADLINE_DAY
	Game.hour = 23.0
	Game.advance_hours(2.0)
	await _wait_until(func() -> bool: return main.mode == MODO_FINAL, 6.0)
	_check("pasado el día límite sin medicinas → final «tarde»", main.mode == MODO_FINAL)


# ───────────────────────── capturas de pantalla ─────────────────────────

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(file_name + ".png"))
	print("[SHOT] ", file_name, "  fps=", Engine.get_frames_per_second(), "  draw_calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


## Puntos del diseño original llevados a La Boca real: sobre una calle, dentro de un sitio o junto al puente.
func _w(x: float, z: float) -> Vector3:
	return CityBuilder.to_world(Vector3(x, 0.0, z))


func _s(kind: String, x: float, z: float) -> Vector3:
	return Vector3(x, 0.0, z) + (main.builder.site_offsets[kind] as Vector3)


func _teleport(pos: Vector3) -> void:
	main.player.global_position = pos
	main.cam_rig.global_position = pos


func _run_shots() -> void:
	await get_tree().process_frame
	main.screens.title()
	await _wait(1.6)
	await _shot("01_titulo")
	main.screens.clear()
	main.begin_play()
	Game.capturing = false
	await _wait(1.2)
	await _shot("02_sotano_dia")
	_teleport(_s("plaza", 0, 8))
	Game.hour = 12.0
	await _wait(1.0)
	await _shot("03_plaza_dia")
	_teleport(_s("quiosco", 40, 8))
	Game.hour = 22.0
	await _wait(1.2)
	await _shot("04_quiosco_noche")
	_teleport(Vector3(main.builder.bridge_x, 0, main.builder.bridge_z + 18.0))
	await _wait(1.0)
	await _shot("05_puente_noche")
	var drone: Drone = _units_of("drone")[0]
	drone.patrol = PackedVector3Array()
	drone.global_position = Vector3(main.builder.bridge_x, 0, main.builder.bridge_z + 26.0)
	_teleport(Vector3(main.builder.bridge_x + 1.0, 0, main.builder.bridge_z + 26.0))
	main.player.crouched = false
	Game.capturing = true
	await _wait(0.7)
	await _shot("06_detectado")
	Game.capturing = false
	for u in Game.units:
		if is_instance_valid(u):
			u.awareness = 0.0
			if u is Enemy:
				u.state = EN_PATRULLA
	main.satellite.timer = 0.01
	await _wait(0.2)
	main.satellite.timer = 0.01
	await _wait(1.0)
	_teleport(_s("base", -40, 44))
	main.satellite.timer = 6.0
	await _wait(1.0)
	await _shot("07_barrido_satelite")
	Game.hour = 14.0
	_teleport(_s("farmacia", 0, 38))
	var ev := Content.pick_event("farmacia")
	if ev.is_empty():
		ev = main._fallback_event("farmacia")
	main.panel.ask(ev, "Farmacia", Color(0.3, 1.0, 0.55))
	await _wait(2.2)
	await _shot("08_evento")
	main.panel.visible = false
	await _closeups()
	print("[SHOT] listo")
	get_tree().quit(0)


## Primeros planos de los modelos 3D reales (auto, barriles, gomas, bolsas, cámara), con una cámara aparte,
## para revisar de cerca escala, orientación y materiales.
func _closeups() -> void:
	Game.hour = 12.0
	_teleport(_s("plaza", 0, 8))
	var plan := [
		["covered_car", "09_auto", Vector3(4.5, 2.6, 6.0)],
		["Barrel_01", "10_barriles", Vector3(1.6, 1.2, 2.2)],
		["old_tyre", "11_gomas", Vector3(1.2, 1.0, 1.6)],
		["trashbag", "12_bolsas", Vector3(1.8, 1.4, 2.4)],
		["security_camera_02", "13_camara", Vector3(1.0, 0.5, 1.6)],
		["Megaphone_01", "14_altavoz", Vector3(1.6, 0.8, 2.4)],
	]
	var cam := Camera3D.new()
	cam.fov = 50.0
	main.add_child(cam)
	for entry in plan:
		var node := _find_model(main, entry[0])
		if node == null:
			print("[SHOT] sin instancia de ", entry[0])
			continue
		var c := node.global_position + Vector3(0, 0.4, 0)
		cam.global_position = c + (entry[2] as Vector3)
		cam.look_at(c, Vector3.UP)
		cam.make_current()
		await _wait(0.6)
		await _shot(entry[1])
	await _dog_closeups(cam)
	await _drone_closeups(cam)
	await _street_views(cam)
	await _npc_faces(cam)
	cam.queue_free()
	await _dialogue_shot()


## El perro: de pie y a medio trote, de costado y de tres cuartos.
func _dog_closeups(cam: Camera3D) -> void:
	var dogs := _units_of("dog")
	if dogs.is_empty():
		return
	var d: Dog = dogs[0]
	d.patrol = PackedVector3Array()
	d.set_physics_process(false)
	d.global_position = _s("plaza", 0, 8)
	var views := [
		["15_perro_costado", 0.0, Vector3(3.4, 0.8, 0.0)],
		["16_perro_trote", 0.8, Vector3(2.6, 0.7, 2.0)],
		["17_perro_frente", 0.0, Vector3(0.0, 0.9, 3.0)],
	]
	for v in views:
		d.force_amp = v[1]
		cam.global_position = d.global_position + (v[2] as Vector3)
		cam.look_at(d.global_position + Vector3(0, 0.45, 0), Vector3.UP)
		cam.make_current()
		await _wait(0.5)
		await _shot(v[0])
	d.force_amp = -1.0


## El dron: de costado, de tres cuartos desde abajo y de frente.
func _drone_closeups(cam: Camera3D) -> void:
	var drones := _units_of("drone")
	if drones.is_empty():
		return
	var d: Drone = drones[0]
	d.patrol = PackedVector3Array()
	d.set_physics_process(false)
	d.global_position = _s("plaza", 0, 8)
	d.rotation.y = 0.0
	var views := [
		["18_dron_costado", Vector3(2.6, 0.3, 0.0)],
		["19_dron_tres_cuartos", Vector3(1.8, -0.9, 2.0)],
		["20_dron_frente", Vector3(0.0, 0.5, 2.8)],
	]
	for v in views:
		cam.global_position = d.global_position + Vector3(0, Drone.ALT, 0) + (v[1] as Vector3)
		cam.look_at(d.global_position + Vector3(0, Drone.ALT, 0), Vector3.UP)
		cam.make_current()
		await _wait(0.5)
		await _shot(v[0])


## La calle a la altura de los ojos (1,62 m): fachadas, puertas, ventanas y carteles de cerca.
func _street_views(cam: Camera3D) -> void:
	var views := [
		["21_fachadas_dia", 12.0, _s("base", -44, 57.5) + Vector3(0, 1.62, 0), _s("base", -44, 48) + Vector3(0, 1.8, 0)],
		["22_fachadas_noche", 22.0, _s("base", -44, 57.5) + Vector3(0, 1.62, 0), _s("base", -44, 48) + Vector3(0, 1.8, 0)],
		["23_farmacia_calle", 15.0, _s("farmacia", 4, 49) + Vector3(0, 1.62, 0), _s("farmacia", 0, 38) + Vector3(0, 2.4, 0)],
		["24_sellado_calle", 21.5, _s("quiosco", 40, 9) + Vector3(0, 1.62, 0), _s("quiosco", 40, -2) + Vector3(0, 2.6, 0)],
		["27_plaza_arboles", 15.0, _s("plaza", 0, 9) + Vector3(0, 1.62, 0), _s("plaza", -3, -8) + Vector3(0, 4.0, 0)],
		["28_arbol_cerca", 13.0, _s("plaza", -9.5, 3.5) + Vector3(0, 1.62, 0), _s("plaza", -9.5, -3.0) + Vector3(0, 3.5, 0)],
		["29_fila_sellado", 15.0, _s("quiosco", 32.0, 11.5) + Vector3(0, 1.62, 0), _s("quiosco", 38.0, 6.0) + Vector3(0, 1.4, 0)],
		["30_fila_cerca", 15.0, _s("quiosco", 36.0, 9.0) + Vector3(0, 1.5, 0), _s("quiosco", 37.0, 6.0) + Vector3(0, 1.3, 0)],
		["31_rosa_lejos", 15.0, _s("comedor", -37.6, 6.0) + Vector3(0, 1.62, 0), _s("comedor", -37.6, 0.2) + Vector3(0, 1.3, 0)],
		["32_calle_dia", 15.0, Vector3(-60, 1.7, 40), Vector3(-60, 3.0, -30)],
		["33_calle_noche", 22.5, Vector3(-60, 1.7, 40), Vector3(-60, 3.0, -30)],
		["34_costa", 16.0, Vector3(0, 1.7, -130), Vector3(-30, 1.0, -190)],
		["35_puente_lejos", 17.0, Vector3(-30, 6.0, -120), Vector3(-60, 2.0, -200)],
		["36_cruce", 14.0, Vector3(82, 1.7, 100), Vector3(30, 3.0, 40)],
		["37_vias", 11.0, Vector3(200, 1.7, 0), Vector3(240, 2.0, 60)],
		["38_fachada_oeste", 15.0, Vector3(-60, 1.7, 0), Vector3(-90, 3.0, 0)],
		["39_fachada_este", 15.0, Vector3(-60, 1.7, 0), Vector3(-30, 3.0, 0)],
	]
	for v in views:
		Game.hour = v[1]
		cam.global_position = v[2]
		cam.look_at(v[3], Vector3.UP)
		cam.make_current()
		await _wait(0.8)
		await _shot(v[0])


## Las caras de los cinco personajes, hablando (la voz se apaga: solo se mueve la boca).
func _npc_faces(cam: Camera3D) -> void:
	Voice.enabled = false
	for poi in main.builder.pois:
		if not poi.has_meta("person"):
			continue
		var person := poi.get_meta("person") as Person
		var who := str(poi.where).substr(4)
		person.talk_key = who
		Voice.speak("Eso que me preguntás no se contesta en un minuto, pero te lo cuento igual.", who)
		var face := person.global_position + Vector3(0, 1.64 * person.scale.y, 0)
		var fwd := person.global_transform.basis * Vector3(0, 0, 1)
		cam.global_position = face + fwd * 0.85 + Vector3(0, 0.05, 0)
		cam.look_at(face, Vector3.UP)
		cam.make_current()
		await _wait(0.7)
		await _shot("25_cara_" + who)
		Voice.stop()
		person.talk_key = ""
	Voice.enabled = true


## La charla vista desde los ojos del jugador: cámara acercada, texto abajo y la boca del personaje en movimiento.
func _dialogue_shot() -> void:
	Voice.enabled = false
	Game.hour = 14.0
	_teleport(Vector3(-37.6, 0, 3.2))
	await _wait(0.5)
	var rosa: Poi = null
	for poi in main.builder.pois:
		if poi.where == "npc_rosa":
			rosa = poi
	if rosa == null:
		print("[SHOT] sin Rosa")
		return
	main.player.look_yaw = 0.0
	main._talk(rosa)
	await _wait(1.6)
	await _shot("26_dialogo_rosa")
	main.dialogue._advance.emit()
	await _wait(0.5)
	main.dialogue._advance.emit()
	await _wait(0.5)
	main.dialogue._advance.emit()
	await _wait(0.5)
	Voice.enabled = true


func _find_model(n: Node, model: String) -> Node3D:
	if n is Node3D and n.scene_file_path.ends_with("/%s.gltf" % model):
		return n
	for c in n.get_children():
		var r := _find_model(c, model)
		if r != null:
			return r
	return null
