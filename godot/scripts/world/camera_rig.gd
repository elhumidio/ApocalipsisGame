class_name CameraRig
extends Node3D
## Cámara del juego. En primera persona (por defecto) va a la altura de los ojos del jugador, con balanceo al
## caminar y manos en pantalla. El modo cenital (`--topdown`) queda para las pruebas y las capturas.

const OFFSET := Vector3(0.0, 21.0, 11.5)
const FOV_FP := 74.0
const REST_X := 0.3              # posición de reposo de los brazos respecto de la cámara
const REST_Y := -0.36
const REST_Z := -0.5

var cam: Camera3D
var target: Player
var zoom := 1.0
var _shake := 0.0
var _hands: Node3D
var _hand_l: Node3D
var _hand_r: Node3D
var _pray_k := 0.0
var _roll := 0.0
var fov_zoom := 0.0                       # >0: encuadre de conversación (cara a cara)


func _ready() -> void:
	cam = Camera3D.new()
	cam.far = 400.0
	cam.current = true
	add_child(cam)
	if Game.first_person:
		cam.fov = FOV_FP
		cam.near = 0.05
		cam.position = Vector3(0.0, Player.EYE_STAND, 0.0)
		_build_hands()
	else:
		cam.fov = 48.0
		cam.position = OFFSET
		cam.look_at_from_position(OFFSET, Vector3(0, 0.6, 0), Vector3.UP)
	_make_dust()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 2.0)
	if Game.first_person:
		_process_first_person(delta)
		return
	if target != null:
		global_position = global_position.lerp(target.global_position, 1.0 - exp(-6.0 * delta))
	var want := 1.0
	if Game.player_stance == Perception.Stance.RUN:
		want = 1.12
	zoom = lerpf(zoom, want, 1.0 - exp(-2.5 * delta))
	cam.position = OFFSET * zoom
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25


func _process_first_person(delta: float) -> void:
	if target == null:
		return
	global_position = target.global_position
	var walking := target.fp_moving
	var amp := 0.0
	if walking:
		amp = 0.018 + 0.03 * clampf(target.fp_speed / Player.RUN, 0.0, 1.0)
	var bob := absf(sin(target.bob_phase)) * amp
	var sway := sin(target.bob_phase) * amp * 0.5
	var want_roll := -sway * 0.35
	_roll = lerpf(_roll, want_roll, clampf(10.0 * delta, 0.0, 1.0))
	cam.position = Vector3(sway, target.eye_height() + bob - target.land_dip, 0.0)
	cam.basis = Basis.from_euler(Vector3(target.look_pitch, target.look_yaw, _roll))
	var want_fov := FOV_FP + (6.0 if Game.player_stance == Perception.Stance.RUN else 0.0)
	if fov_zoom > 0.0:
		want_fov = fov_zoom
	cam.fov = lerpf(cam.fov, want_fov, clampf(5.0 * delta, 0.0, 1.0))
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.05
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.05
	_animate_hands(delta, walking, amp)


## Brazos en primera persona: se balancean al caminar y se juntan al orar.
func _build_hands() -> void:
	_hands = Mk.pivot(cam, Vector3.ZERO)
	var sleeve := Mk.mat(Color(0.2, 0.24, 0.17), 0.9)
	var skin := Mk.mat(Color(0.78, 0.62, 0.5), 0.8)
	for side in [-1.0, 1.0]:
		var arm := Mk.pivot(_hands, Vector3(side * REST_X, REST_Y, REST_Z))
		var a := Mk.box(arm, Vector3(0.065, 0.065, 0.34), Vector3(0, 0, 0.1), sleeve)
		var h := Mk.box(arm, Vector3(0.06, 0.045, 0.1), Vector3(0, 0.0, -0.12), skin)
		a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if side < 0.0:
			_hand_l = arm
		else:
			_hand_r = arm


func _animate_hands(delta: float, walking: bool, amp: float) -> void:
	if _hands == null:
		return
	_pray_k = lerpf(_pray_k, 1.0 if target.praying else 0.0, clampf(8.0 * delta, 0.0, 1.0))
	var swing := sin(target.bob_phase) * amp * 2.2 if walking else 0.0
	var lower := 0.0
	if target.crouched:
		lower = 0.02
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var arm := _hand_l if i == 0 else _hand_r
		var rest := Vector3(side * REST_X, REST_Y - lower, REST_Z + swing * side)
		var pray := Vector3(side * 0.04, -0.22, -0.42)
		arm.position = rest.lerp(pray, _pray_k)
		arm.rotation = Vector3(deg_to_rad(8.0 + 62.0 * _pray_k), side * deg_to_rad(8.0) * (1.0 - _pray_k), 0.0)


## Polvo y cenizas en suspensión: da escala y movimiento a la escena.
func _make_dust() -> void:
	var p := GPUParticles3D.new()
	p.amount = 200
	p.lifetime = 10.0
	p.preprocess = 10.0
	p.visibility_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 20, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(30, 4, 30)
	pm.direction = Vector3(0.4, -0.1, 0.2)
	pm.spread = 40.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3(0.15, -0.04, 0.05)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.albedo_color = Color(0.85, 0.88, 0.95, 0.45)
	qm.material = mt
	p.draw_pass_1 = qm
	p.position = Vector3(0, 4 if not Game.first_person else 2, 0)
	add_child(p)
