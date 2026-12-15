class_name Player
extends CharacterBody3D
## El jugador: se mueve, se agacha, corre (con aguante), reza, tira chatarra para distraer,
## prende la linterna y usa lo que tenga cerca con [E]. Todo lo que hace deja huella sonora y visual
## en `Game` (postura y ruido) para que las máquinas decidan si lo registran.

const WALK := 3.4
const CROUCH := 1.7
const RUN := 6.0
const EYE_STAND := 1.62          # altura de los ojos de pie (primera persona)
const EYE_CROUCH_DROP := 0.55
const MOUSE_SENS := 0.0022
const PITCH_MAX := 1.45
const JUMP_V := 6.2              # impulso del salto: ~0,77 m de altura con la gravedad de abajo
const GRAVITY := 25.0
const COYOTE := 0.12             # se puede saltar un instante después de dejar el borde
const BUFFER := 0.12             # y apretar el salto un instante antes de tocar el piso
const MANTLE_MIN := 0.4          # altura mínima y máxima de lo que se puede trepar
const MANTLE_MAX := 1.35
const SLIDE_TIME := 0.75
const SLIDE_SPEED := 7.0

var stamina := 100.0
var exhausted := false
var crouched := false
var hidden := false
var praying := false
var autopilot := Vector3.ZERO        # solo para pruebas automáticas
var near: Node = null
var sliding := false
var land_dip := 0.0              # la cámara baja un poco al caer de alto
var look_yaw := 0.0              # hacia dónde mira (primera persona); 0 mira hacia -Z
var look_pitch := 0.0
var fp_moving := false
var fp_speed := 0.0
var bob_phase: float:
	get:
		return _bob
var _cursor_free := false        # ESC suelta el mouse para poder salir de la ventana

var _body: Node3D
var _legs: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _flash: SpotLight3D
var _bob := 0.0
var _face := 0.0
var _crouch_k := 0.0
var _verse_t := 0.0
var _bell_t := 0.0
var _shape: CapsuleShape3D
var _shape_node: CollisionShape3D
var _coyote := 0.0
var _buffer := 0.0
var _air_time := 0.0
var _prev_vy := 0.0
var _slide_t := 0.0
var _slide_dir := Vector3.ZERO
var _mantle_t := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _since_active := 0.0         # para no saltar con la tecla que acaba de cerrar la intro


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("player")
	_shape_node = CollisionShape3D.new()
	_shape = CapsuleShape3D.new()
	_shape.radius = 0.38
	_shape.height = 1.7
	_shape_node.shape = _shape
	_shape_node.position.y = 0.85
	add_child(_shape_node)
	_build_model()
	Game.player = self


func _build_model() -> void:
	_body = Mk.pivot(self, Vector3.ZERO)
	var coat := Mk.mat(Color(0.2, 0.24, 0.17), 0.9)
	var dark := Mk.mat(Color(0.09, 0.09, 0.1), 0.9)
	var skin := Mk.mat(Color(0.78, 0.62, 0.5), 0.8)
	var scarf := Mk.mat(Color(0.95, 0.45, 0.12), 0.8, 0.35)
	# Silueta visible a través de paredes (la cámara está alta y las casas tapan).
	var sil := StandardMaterial3D.new()
	sil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sil.albedo_color = Color(1.0, 0.7, 0.3, 0.3)
	sil.no_depth_test = true
	sil.render_priority = 5
	coat.next_pass = sil
	for sx in [-1.0, 1.0]:
		var leg := Mk.pivot(_body, Vector3(sx * 0.14, 0.85, 0))
		Mk.box(leg, Vector3(0.17, 0.85, 0.18), Vector3(0, -0.42, 0), dark)
		_legs.append(leg)
	Mk.box(_body, Vector3(0.52, 0.78, 0.32), Vector3(0, 1.22, 0), coat)
	Mk.box(_body, Vector3(0.4, 0.5, 0.2), Vector3(0, 1.3, -0.26), dark)              # mochila
	Mk.box(_body, Vector3(0.38, 0.12, 0.34), Vector3(0, 1.62, 0.02), scarf)
	Mk.ball(_body, 0.18, Vector3(0, 1.76, 0), skin)
	Mk.ball(_body, 0.2, Vector3(0, 1.8, -0.03), coat).scale = Vector3(1, 0.85, 1)    # capucha
	for sx in [-1.0, 1.0]:
		var arm := Mk.pivot(_body, Vector3(sx * 0.33, 1.52, 0))
		Mk.box(arm, Vector3(0.11, 0.6, 0.12), Vector3(0, -0.3, 0), coat)
		_arms.append(arm)
	_flash = SpotLight3D.new()
	_flash.position = Vector3(0, 1.35, 0.3)
	_flash.rotation_degrees = Vector3(-8, 180, 0)       # SpotLight3D apunta a -Z; el frente del modelo es +Z
	_flash.spot_angle = 30.0
	_flash.spot_range = 15.0
	_flash.light_energy = 4.0
	_flash.light_color = Color(1.0, 0.95, 0.8)
	_flash.visible = false
	if Game.first_person:
		# La linterna sale de los ojos y el cuerpo solo proyecta sombra (no se ve desde adentro).
		add_child(_flash)
		_flash.rotation_degrees = Vector3.ZERO
		_flash.position = Vector3(0, EYE_STAND, 0)
		_shadows_only(_body)
	else:
		_body.add_child(_flash)


func _shadows_only(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for c in n.get_children():
		_shadows_only(c)


func eye_height() -> float:
	return EYE_STAND - EYE_CROUCH_DROP * _crouch_k


func _unhandled_input(event: InputEvent) -> void:
	if not Game.first_person:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_cursor_free = not _cursor_free
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_yaw -= event.relative.x * MOUSE_SENS
		look_pitch = clampf(look_pitch - event.relative.y * MOUSE_SENS, -PITCH_MAX, PITCH_MAX)


func _apply_mouse(active: bool) -> void:
	if not Game.first_person:
		return
	var want := Input.MOUSE_MODE_CAPTURED if (active and not _cursor_free) else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _physics_process(delta: float) -> void:
	var active := Game.running and not Game.ui_open and not Game.capturing
	_apply_mouse(active)
	if not active:
		fp_moving = false
		velocity.x = 0.0
		velocity.z = 0.0
		Game.player_noise = 0.0
		_since_active = 0.0
		_gravity(delta)
		move_and_slide()
		return
	_since_active += delta
	land_dip = maxf(0.0, land_dip - delta * 1.4)
	if _mantle_t > 0.0:
		_mantling(delta)
		return

	var dir := Vector3(Input.get_axis("move_left", "move_right"), 0.0, Input.get_axis("move_up", "move_down"))
	if autopilot != Vector3.ZERO:
		dir = autopilot
	if Game.first_person:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		look_yaw -= look.x * 2.6 * delta
		look_pitch = clampf(look_pitch - look.y * 2.0 * delta, -PITCH_MAX, PITCH_MAX)
		if autopilot == Vector3.ZERO:
			dir = Basis(Vector3.UP, look_yaw) * dir
	if dir.length() > 1.0:
		dir = dir.normalized()
	if hidden:
		dir = Vector3.ZERO
	var moving := dir.length() > 0.1

	if Input.is_action_just_pressed("crouch") and not hidden:
		if not crouched and not sliding and is_on_floor() and Vector2(velocity.x, velocity.z).length() > RUN * 0.8 and stamina >= 10.0:
			_start_slide()
		elif crouched:
			if not _ceiling_close():
				crouched = false
		else:
			crouched = true
	if Input.is_action_just_pressed("flash"):
		Game.flashlight = not Game.flashlight
		_flash.visible = Game.flashlight
		Sfx.play("blip", -6.0, 0.7)
	praying = Input.is_action_pressed("pray") and not moving and not hidden
	var want_run := Input.is_action_pressed("run") and moving and not crouched and not exhausted
	if want_run:
		stamina = maxf(0.0, stamina - 30.0 * delta)
		if stamina <= 0.0:
			exhausted = true
	else:
		stamina = minf(100.0, stamina + (14.0 if moving else 24.0) * delta)
		if exhausted and stamina >= 30.0:
			exhausted = false

	var stance := Perception.Stance.STAND
	var speed := WALK
	if hidden or praying or crouched:
		stance = Perception.Stance.CROUCH
		speed = CROUCH
	if want_run:
		stance = Perception.Stance.RUN
		speed = RUN
	Game.player_stance = stance
	Game.player_hidden = hidden
	Game.player_noise = [6.0, 2.0, 14.0][stance] if moving else 0.0

	if sliding:
		_slide_t -= delta
		var k := clampf(_slide_t / SLIDE_TIME, 0.0, 1.0)
		var v := _slide_dir * lerpf(2.2, SLIDE_SPEED, k * k)
		velocity.x = v.x
		velocity.z = v.z
		Game.player_stance = Perception.Stance.CROUCH
		Game.player_noise = 8.0
		speed = CROUCH
		if _slide_t <= 0.0:
			sliding = false
			crouched = true
	else:
		# aceleración con peso: arranca rápido pero no instantáneo; frena más rápido de lo que acelera; en el aire casi no se dirige
		var floor_now := is_on_floor()
		var want := Vector2(dir.x * speed, dir.z * speed)
		var cur := Vector2(velocity.x, velocity.z)
		var rate := (30.0 if want.length() >= cur.length() - 0.05 else 42.0) if floor_now else 5.0
		cur = cur.move_toward(want, rate * delta)
		velocity.x = cur.x
		velocity.z = cur.y
	_jump_logic(delta, dir)
	if _mantle_t > 0.0:
		return
	_prev_vy = velocity.y
	_gravity(delta)
	move_and_slide()
	_landing()
	_update_shape(delta)

	if Game.first_person:
		_face = look_yaw + PI
		_body.rotation.y = _face
	if moving and not Game.first_person:
		_face = lerp_angle(_face, atan2(dir.x, dir.z), clampf(12.0 * delta, 0.0, 1.0))
		_body.rotation.y = _face

	_pray(delta)
	_find_near()
	if Input.is_action_just_pressed("interact") and near != null:
		near.activate()
	if Input.is_action_just_pressed("throw") and Game.get_res("scrap") >= 1.0 and not hidden:
		_throw()
	_animate(delta, moving, speed)


func _gravity(delta: float) -> void:
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta


## Pedido de salto desde fuera del teclado (las pruebas automáticas lo usan).
func request_jump() -> void:
	_buffer = BUFFER


func _jump_logic(delta: float, dir: Vector3) -> void:
	if is_on_floor():
		_coyote = COYOTE
		_air_time = 0.0
	else:
		_coyote -= delta
		_air_time += delta
	if Input.is_action_just_pressed("jump") and _since_active > 0.5:
		_buffer = BUFFER
	_buffer -= delta
	if _buffer <= 0.0 or hidden or praying:
		return
	var fwd := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw)) if Game.first_person else dir
	if fwd.length() > 0.1 and _try_mantle(fwd.normalized()):
		_buffer = 0.0
		return
	if _coyote > 0.0 and stamina >= 8.0 and not sliding:
		if crouched:
			if _ceiling_close():
				return
			crouched = false
		velocity.y = JUMP_V
		_coyote = 0.0
		_buffer = 0.0
		stamina -= 8.0
		Game.make_noise(global_position, 4.0, "salto")
		Sfx.play("step", -8.0, 1.2)


func _landing() -> void:
	if is_on_floor() and _prev_vy < -3.0:
		var fall := -_prev_vy
		land_dip = clampf(fall / 18.0, 0.04, 0.35)
		Game.make_noise(global_position, 4.0 + fall * 0.9, "caída")
		Sfx.play("step", clampf(-8.0 + fall, -8.0, 2.0), 0.7)
		_prev_vy = 0.0


func _start_slide() -> void:
	var h := Vector3(velocity.x, 0.0, velocity.z)
	if h.length() < 0.1:
		return
	sliding = true
	_slide_t = SLIDE_TIME
	_slide_dir = h.normalized()
	stamina = maxf(0.0, stamina - 12.0)
	Sfx.play("step", -5.0, 0.6)


## ¿Hay techo a menos de lo que hace falta para pararse? (Agachado la cápsula mide 1,1 m; de pie, 1,7 m.)
func _ceiling_close() -> bool:
	return test_move(global_transform, Vector3(0, 0.62, 0))


## La cápsula se achica agachado, en el deslizamiento y escondido: se pasa por huecos bajos y no queda la cabeza trabada.
func _update_shape(delta: float) -> void:
	var want := 1.1 if (crouched or sliding or hidden) else 1.7
	_shape.height = move_toward(_shape.height, want, 5.0 * delta)
	_shape_node.position.y = _shape.height * 0.5


## Trepar: si hay un obstáculo bajo adelante (entre 0,4 y 1,35 m) con la parte de arriba libre, sube a él.
func _try_mantle(fwd: Vector3) -> bool:
	if hidden or sliding:
		return false
	var space := get_world_3d().direct_space_state
	var base := global_position
	var low := PhysicsRayQueryParameters3D.create(base + Vector3(0, 0.35, 0), base + Vector3(0, 0.35, 0) + fwd * 0.9, 1)
	var hit_low := space.intersect_ray(low)
	if hit_low.is_empty():
		return false
	var high := PhysicsRayQueryParameters3D.create(base + Vector3(0, 1.55, 0), base + Vector3(0, 1.55, 0) + fwd * 0.9, 1)
	if not space.intersect_ray(high).is_empty():
		return false                                 # es una pared alta: no se trepa
	var over: Vector3 = (hit_low["position"] as Vector3) + fwd * 0.5
	var down := PhysicsRayQueryParameters3D.create(over + Vector3(0, 1.8, 0), over - Vector3(0, 0.2, 0), 1)
	var top := space.intersect_ray(down)
	if top.is_empty():
		return false
	var h: float = (top["position"] as Vector3).y - base.y
	if h < MANTLE_MIN or h > MANTLE_MAX:
		return false
	var dest: Vector3 = Vector3(over.x, (top["position"] as Vector3).y + 0.04, over.z)
	var at := Transform3D(global_transform.basis, dest)
	if test_move(at, Vector3(0, 0.1, 0)):
		return false                                 # no entra de pie arriba
	_mantle_from = base
	_mantle_to = dest
	_mantle_t = 0.5
	velocity = Vector3.ZERO
	crouched = false
	Game.make_noise(base, 5.0, "trepar")
	Sfx.play("step", -6.0, 0.8)
	return true


func _mantling(delta: float) -> void:
	_mantle_t = maxf(0.0, _mantle_t - delta)
	var k := 1.0 - _mantle_t / 0.5
	var up := Vector3(_mantle_from.x, _mantle_to.y, _mantle_from.z)
	if k < 0.55:
		global_position = _mantle_from.lerp(up, ease(k / 0.55, 0.6))
	else:
		global_position = up.lerp(_mantle_to, ease((k - 0.55) / 0.45, 0.8))
	if _mantle_t <= 0.0:
		global_position = _mantle_to
		Sfx.play("step", -8.0)
	_animate(delta, true, CROUCH)


func _pray(delta: float) -> void:
	if not praying:
		_verse_t = 0.0
		_bell_t = 0.0
		return
	if Game.get_res("faith") < 100.0:
		Game.add("faith", 2.2 * delta)
	_bell_t -= delta
	if _bell_t <= 0.0:
		_bell_t = 5.0
		Sfx.play("bell", -10.0)
	_verse_t -= delta
	if _verse_t <= 0.0:
		_verse_t = 7.0
		var v := Content.random_verse("prayer")
		if not v.is_empty():
			Game.say("«%s» — %s" % [v.get("text", ""), v.get("ref", "")], "Oración")


func _find_near() -> void:
	near = null
	var best := 1e9
	for n in get_tree().get_nodes_in_group("interactable"):
		if not n.can_interact():
			continue
		var d := global_position.distance_to(n.global_position)
		if Game.first_person and d > 1.2:
			var to: Vector3 = n.global_position - global_position
			to.y = 0.0
			if to.normalized().dot(Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))) < 0.35:
				continue
		if d < float(n.reach) and d < best:
			best = d
			near = n


func _throw() -> void:
	Game.add("scrap", -1.0)
	var start := global_position + Vector3(0, 1.4, 0)
	var target := global_position + Vector3(sin(_face), 0.0, cos(_face)) * 10.0
	target.y = 0.1
	var rock := Mk.ball(get_parent(), 0.12, start, Mk.mat(Color(0.75, 0.75, 0.8), 0.4, 0.0, 0.8))
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: rock.global_position = start.lerp(target, t) + Vector3(0, 12.0 * t * (1.0 - t), 0), 0.0, 1.0, 0.6)
	tw.tween_callback(_land_rock.bind(rock, target))


func _land_rock(rock: Node3D, target: Vector3) -> void:
	Game.make_noise(target, 18.0, "chatarra")
	Sfx.play("clink")
	rock.queue_free()


func set_hidden(v: bool) -> void:
	hidden = v
	_body.visible = not v
	if v:
		velocity = Vector3.ZERO


func _animate(delta: float, moving: bool, speed: float) -> void:
	fp_moving = moving
	fp_speed = speed
	var half_prev := floorf(_bob / PI)
	_bob += delta * (speed * 2.4 if moving else 0.0)
	if moving and not hidden and floorf(_bob / PI) != half_prev:
		# un paso por cada apoyo; agachado casi no suena y corriendo suena más
		var vol := -17.0 if crouched else (-5.0 if speed > RUN * 0.85 else -10.0)
		Sfx.play("step", vol, randf_range(0.9, 1.1))
	var amp := 0.7 * clampf(speed / RUN, 0.2, 1.0) if moving else 0.0
	_legs[0].rotation.x = sin(_bob) * amp
	_legs[1].rotation.x = -sin(_bob) * amp
	_arms[0].rotation.x = -sin(_bob) * amp * 0.9
	_arms[1].rotation.x = sin(_bob) * amp * 0.9
	var k := 1.3 if sliding else (1.0 if (crouched or praying) else 0.0)
	_crouch_k = lerpf(_crouch_k, k, clampf(10.0 * delta, 0.0, 1.0))
	_body.scale.y = 1.0 - 0.3 * _crouch_k
	_body.position.y = absf(sin(_bob)) * 0.05 if moving else 0.0
	if praying:
		_arms[0].rotation.x = -1.2
		_arms[1].rotation.x = -1.2
