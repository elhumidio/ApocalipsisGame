class_name Dog
extends Enemy
## Sabueso: perro robot con LIDAR y micrófonos. Oye mejor que nadie y es el más rápido en persecución,
## pero de día patrulla lento y con poco alcance. De noche, con sensor infrarrojo, ve bastante más.
##
## El cuerpo usa las mallas del Go2 decimadas a ~19 mil triángulos (assets/robots/unitree_go2/low/), con la
## jerarquía de articulaciones de go2.xml. Se omite base_1 (logo). El «GO2» del lomo es un calado del casco que
## llena base_3: se pinta con el mismo material para que no se lea (las marcas de terceros no se usan en el juego).
## Si faltan los archivos, cae al perro de cajas.

const LOW := "res://assets/robots/unitree_go2/low/%s.obj"
const SCALE := 1.9                 # el Go2 mide ~0,7 m; el Sabueso es bastante más grande
const STAND_H := 0.287             # altura de la base con las patas de pie (en metros del Go2)
const THIGH_REST := 0.9            # pose de pie: muslo y pantorrilla (rad, eje Y local)
const CALF_REST := -1.8
const HIP_X := 0.1934
const HIP_Y := 0.0465
const THIGH_Y := 0.0955
const THIGH_LEN := 0.213

var _legs: Array[Node3D] = []        # solo en la versión de cajas
var _thighs: Array[Node3D] = []
var _calves: Array[Node3D] = []
var _rig: Node3D
var _eye_mat: StandardMaterial3D
var _phase := 0.0
var force_amp := -1.0                # solo pruebas: fija la amplitud del trote (>= 0)


func _init() -> void:
	unit_name = "Sabueso"
	kind = "dog"
	vision_range = 9.0
	fov_deg = 115.0
	hearing = 1.5
	walk_speed = 2.2
	chase_speed = 6.0
	turn_speed = 7.0
	night_vision = 1.4
	day_speed = 0.75
	capture_dist = 1.1
	eye_height = 0.8
	cone_tint = Color(1.0, 0.55, 0.15)


func _build_body() -> void:
	_add_collider(0.35, 0.9)
	_eye_mat = Mk.mat(Color(1.0, 0.35, 0.1), 0.3, 3.0)
	if ResourceLoader.exists(LOW % "base_4"):
		_build_go2()
	else:
		_build_boxes()


## Perro armado con las piezas del Go2. El nodo raíz pasa del sistema de MuJoCo (x adelante, y izquierda,
## z arriba) al de Godot con el frente del juego en +Z; las articulaciones rotan en sus ejes locales.
func _build_go2() -> void:
	var shell := Mk.mat(Color(0.14, 0.15, 0.17), 0.38, 0.0, 0.8)
	var metal := Mk.mat(Color(0.3, 0.31, 0.34), 0.35, 0.0, 0.95)
	var rubber := Mk.mat(Color(0.03, 0.03, 0.035), 0.85)
	_rig = Node3D.new()
	var basis := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)).scaled(Vector3.ONE * SCALE)
	_rig.transform = Transform3D(basis, Vector3(0, STAND_H * SCALE, 0))
	add_child(_rig)
	_part(_rig, "base_4", shell)
	_part(_rig, "base_3", shell)         # rellena los calados del lomo; sin esto se vería el fondo a través
	Mk.box(_rig, Vector3(0.24, 0.14, 0.05), Vector3(0, 0, 0.025), rubber)   # núcleo oscuro detrás de los calados
	_part(_rig, "base_0", rubber)
	_part(_rig, "base_2", _eye_mat)       # la placa fina del frente hace de ojo
	# Orden: FL, FR, RL, RR. Cada cadera viene girada 180° según el lado (go2.xml).
	var legs := [
		[Vector3(HIP_X, HIP_Y, 0), 1.0, Basis()],
		[Vector3(HIP_X, -HIP_Y, 0), -1.0, Basis(Vector3.RIGHT, PI)],
		[Vector3(-HIP_X, HIP_Y, 0), 1.0, Basis(Vector3.UP, PI)],
		[Vector3(-HIP_X, -HIP_Y, 0), -1.0, Basis(Vector3.BACK, PI)],
	]
	for leg in legs:
		var side: float = leg[1]
		var mirror := "" if side > 0.0 else "_mirror"
		var hip := Mk.pivot(_rig, leg[0])
		_part(hip, "hip_0", metal, Transform3D(leg[2], Vector3.ZERO))
		_part(hip, "hip_1", shell, Transform3D(leg[2], Vector3.ZERO))
		var thigh := Mk.pivot(hip, Vector3(0, side * THIGH_Y, 0))
		_part(thigh, "thigh%s_0" % mirror, metal)
		_part(thigh, "thigh%s_1" % mirror, shell)
		var calf := Mk.pivot(thigh, Vector3(0, 0, -THIGH_LEN))
		_part(calf, "calf%s_0" % mirror, shell)
		_part(calf, "calf%s_1" % mirror, rubber)
		_part(calf, "foot", rubber, Transform3D(Basis(), Vector3(0, 0, -THIGH_LEN)))
		thigh.rotation.y = THIGH_REST
		calf.rotation.y = CALF_REST
		_thighs.append(thigh)
		_calves.append(calf)


func _part(parent: Node3D, mesh_name: String, m: Material, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = load(LOW % mesh_name)
	mi.material_override = m
	mi.transform = xf
	parent.add_child(mi)
	return mi


func _build_boxes() -> void:
	var shell := Mk.mat(Color(0.13, 0.14, 0.16), 0.4, 0.0, 0.7)
	var dark := Mk.mat(Color(0.05, 0.05, 0.06), 0.6)
	Mk.box(self, Vector3(0.46, 0.34, 1.0), Vector3(0, 0.62, 0), shell)
	Mk.box(self, Vector3(0.3, 0.12, 0.5), Vector3(0, 0.84, -0.05), dark)            # lomo con el LIDAR
	Mk.cyl(self, 0.06, 0.06, 0.1, Vector3(0, 0.95, -0.05), Mk.mat(Color(0.9, 0.3, 0.1), 0.4, 1.5))
	Mk.box(self, Vector3(0.28, 0.24, 0.34), Vector3(0, 0.74, 0.62), shell)           # cabeza
	Mk.box(self, Vector3(0.2, 0.05, 0.04), Vector3(0, 0.78, 0.8), _eye_mat)
	Mk.cyl(self, 0.015, 0.015, 0.45, Vector3(-0.16, 1.0, -0.4), dark)               # antena
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Mk.pivot(self, Vector3(sx * 0.2, 0.55, sz * 0.36))
			Mk.box(leg, Vector3(0.09, 0.55, 0.09), Vector3(0, -0.27, 0), dark)
			_legs.append(leg)


func _process(delta: float) -> void:
	var sp := Vector2(velocity.x, velocity.z).length()
	_phase += delta * (3.0 + sp * 1.8)
	var amp := 0.8 * clampf(sp / 3.5, 0.0, 1.0)
	if force_amp >= 0.0:
		amp = force_amp
	if _rig != null:
		_trot(amp)
	else:
		for i in _legs.size():
			var opposite := PI if i == 1 or i == 2 else 0.0   # trote: patas en diagonal
			_legs[i].rotation.x = sin(_phase + opposite) * amp
	var col := Color(1.0, 0.1, 0.08) if state == State.CHASE else Color(1.0, 0.45, 0.1)
	_eye_mat.albedo_color = col
	_eye_mat.emission = col


## Trote: las patas en diagonal van a la par. Al adelantar la pierna (el muslo vuelve) la pantorrilla se
## pliega para que el pie no arrastre; el cuerpo rebota apenas.
func _trot(amp: float) -> void:
	for i in 4:
		var ph := _phase + (PI if i == 1 or i == 2 else 0.0)
		_thighs[i].rotation.y = THIGH_REST + 0.5 * amp * sin(ph)
		_calves[i].rotation.y = CALF_REST - 0.9 * amp * maxf(0.0, -cos(ph))
	_rig.position.y = STAND_H * SCALE + 0.02 * amp * absf(sin(_phase * 2.0))
