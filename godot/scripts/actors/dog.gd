class_name Dog
extends Enemy
## Sabueso: perro robot con LIDAR y micrófonos. Oye mejor que nadie y es el más rápido en persecución,
## pero de día patrulla lento y con poco alcance. De noche, con sensor infrarrojo, ve bastante más.

var _legs: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _phase := 0.0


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
	var shell := Mk.mat(Color(0.13, 0.14, 0.16), 0.4, 0.0, 0.7)
	var dark := Mk.mat(Color(0.05, 0.05, 0.06), 0.6)
	Mk.box(self, Vector3(0.46, 0.34, 1.0), Vector3(0, 0.62, 0), shell)
	Mk.box(self, Vector3(0.3, 0.12, 0.5), Vector3(0, 0.84, -0.05), dark)            # lomo con el LIDAR
	Mk.cyl(self, 0.06, 0.06, 0.1, Vector3(0, 0.95, -0.05), Mk.mat(Color(0.9, 0.3, 0.1), 0.4, 1.5))
	Mk.box(self, Vector3(0.28, 0.24, 0.34), Vector3(0, 0.74, 0.62), shell)           # cabeza
	_eye_mat = Mk.mat(Color(1.0, 0.35, 0.1), 0.3, 3.0)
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
	for i in _legs.size():
		var opposite := PI if i == 1 or i == 2 else 0.0   # trote: patas en diagonal
		_legs[i].rotation.x = sin(_phase + opposite) * amp
	var col := Color(1.0, 0.1, 0.08) if state == State.CHASE else Color(1.0, 0.45, 0.1)
	_eye_mat.albedo_color = col
	_eye_mat.emission = col
