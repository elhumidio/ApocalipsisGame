class_name Drone
extends Enemy
## Dron térmico de patrulla. Vuela a 8 m, ve en un disco bajo su cuerpo y NO lo tapan las casas, pero
## sí el follaje, los tinglados y los techos. No captura: te «marca», te sigue y llama a las unidades
## de tierra con tu posición. La única forma de soltarlo es meterte bajo techo y alejarte.

const ALT := 8.0
const MESH := "res://assets/robots/skydio_x2/game/%s.obj"
const SCALE := 3.0                 # el X2 mide ~0,4 m entre hélices; el del juego, más de un metro
# Centro de cada hélice en el sistema del modelo (metros): X derecha, Y arriba, Z adelante.
const PROP_AT := [Vector3(-0.1886, -0.0161, -0.1435), Vector3(-0.1766, 0.0153, 0.1417),
		Vector3(0.1764, 0.0153, 0.1417), Vector3(0.1879, -0.0161, -0.1435)]

var _model: Node3D
var _rotors: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _spot: SpotLight3D
var _t := 0.0
var _ping := 0.0


func _init() -> void:
	unit_name = "Dron"
	kind = "drone"
	aerial = true
	fov_deg = 360.0
	vision_range = 9.5
	night_vision = 1.35        # la cámara térmica ve mejor de noche
	hearing = 0.0
	walk_speed = 3.6
	chase_speed = 5.4
	turn_speed = 3.0
	capture_dist = 0.0
	cone_tint = Color(0.25, 0.85, 1.0)


func _build_body() -> void:
	collision_mask = 0
	_model = Mk.pivot(self, Vector3(0, ALT, 0))
	_eye_mat = Mk.mat(Color(0.25, 0.9, 1.0), 0.3, 3.0)
	if ResourceLoader.exists(MESH % "body"):
		_build_x2()
	else:
		_build_boxes()
	_spot = SpotLight3D.new()
	_spot.rotation_degrees = Vector3(-90, 0, 0)
	_spot.spot_angle = rad_to_deg(atan(vision_range / ALT))
	_spot.spot_range = ALT * 2.2
	_spot.light_energy = 3.5
	_spot.light_color = Color(0.4, 0.9, 1.0)
	_spot.shadow_enabled = false
	_model.add_child(_spot)
	var hum := AudioStreamPlayer3D.new()
	hum.stream = Sfx.stream("hum")
	hum.volume_db = -14.0
	hum.unit_size = 5.0
	hum.max_distance = 45.0
	hum.autoplay = true
	_model.add_child(hum)


## Cuerpo y hélices del X2 (assets/robots/skydio_x2/game/), ya en metros y con el frente en +Z.
func _build_x2() -> void:
	var skin := Mk.mat(Color.WHITE, 0.45, 0.0, 0.3)
	skin.albedo_texture = load("res://assets/robots/skydio_x2/assets/X2_lowpoly_texture_SpinningProps_1024.png")
	var rig := Node3D.new()
	rig.scale = Vector3.ONE * SCALE
	_model.add_child(rig)
	var body := MeshInstance3D.new()
	body.mesh = load(MESH % "body")
	body.material_override = skin
	rig.add_child(body)
	var blur := Mk.glow(Color(0.7, 0.75, 0.8), 0.04)
	for i in PROP_AT.size():
		var rotor := Mk.pivot(rig, PROP_AT[i])
		var mi := MeshInstance3D.new()
		mi.mesh = load(MESH % ("prop_%d" % i))
		mi.material_override = skin
		rotor.add_child(mi)
		Mk.cyl(rotor, 0.13, 0.13, 0.002, Vector3.ZERO, blur)     # estela de las aspas al girar
		_rotors.append(rotor)
	Mk.ball(_model, 0.05, Vector3(0, -0.12, 0.3), _eye_mat)


## Respaldo si faltan las mallas: el dron de cajas original.
func _build_boxes() -> void:
	var shell := Mk.mat(Color(0.1, 0.11, 0.13), 0.35, 0.0, 0.8)
	var core := Mk.ball(_model, 0.34, Vector3.ZERO, shell)
	core.scale = Vector3(1.0, 0.6, 1.25)
	Mk.ball(_model, 0.11, Vector3(0, -0.07, 0.38), _eye_mat)
	for yaw in [45.0, -45.0]:
		var arm := Mk.box(_model, Vector3(1.5, 0.05, 0.07), Vector3(0, 0.03, 0), shell)
		arm.rotation_degrees.y = yaw
	var disc := Mk.glow(Color(0.8, 0.9, 1.0), 0.22)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var rotor := Mk.pivot(_model, Vector3(sx * 0.53, 0.1, sz * 0.53))
			Mk.cyl(rotor, 0.3, 0.3, 0.012, Vector3.ZERO, disc)
			Mk.box(rotor, Vector3(0.58, 0.012, 0.04), Vector3.ZERO, shell)
			_rotors.append(rotor)


func _process(delta: float) -> void:
	_t += delta
	for r in _rotors:
		r.rotation.y += delta * 42.0
	_model.position.y = ALT + sin(_t * 1.8 + float(get_instance_id() % 7)) * 0.12
	var col := Color(0.25, 0.9, 1.0)
	if state == State.CHASE:
		col = Color(1.0, 0.15, 0.1)
	elif state == State.INVESTIGATE:
		col = Color(1.0, 0.7, 0.2)
	_eye_mat.albedo_color = col
	_eye_mat.emission = col
	_spot.light_color = col


func _path_to(dest: Vector3) -> void:
	path = PackedVector3Array([dest])      # vuela en línea recta: no necesita calles
	path_i = 0


func _apply_motion(_delta: float) -> void:
	global_position += Vector3(_move.x, 0.0, _move.z) * _delta
	rotation.y = heading


## Seguimiento: no captura; avisa tu posición cada pocos segundos mientras te ve.
func _do_chase(delta: float) -> void:
	var p: Node3D = Game.player
	_ping -= delta
	if sees_player and _ping <= 0.0:
		_ping = 2.5
		Game.raise_alert(p.global_position, unit_name, 1.5)
	_path_to(p.global_position if sees_player else last_seen)
	_follow(chase_speed, delta)
	if lost_timer > 4.5:
		_say("drone_lost")
		state = State.PATROL
		awareness = 0.0
		path = PackedVector3Array()
		path_i = 0
		_nearest_patrol()
