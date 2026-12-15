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

var stamina := 100.0
var exhausted := false
var crouched := false
var hidden := false
var praying := false
var autopilot := Vector3.ZERO        # solo para pruebas automáticas
var near: Node = null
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


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	add_to_group("player")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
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
		_gravity(delta)
		move_and_slide()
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
		crouched = not crouched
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

	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(14.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(14.0 * delta, 0.0, 1.0))
	_gravity(delta)
	move_and_slide()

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
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= 25.0 * delta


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
	var k := 1.0 if (crouched or praying) else 0.0
	_crouch_k = lerpf(_crouch_k, k, clampf(10.0 * delta, 0.0, 1.0))
	_body.scale.y = 1.0 - 0.3 * _crouch_k
	_body.position.y = absf(sin(_bob)) * 0.05 if moving else 0.0
	if praying:
		_arms[0].rotation.x = -1.2
		_arms[1].rotation.x = -1.2
