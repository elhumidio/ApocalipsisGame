class_name Operario
extends Enemy
## Operario: robot humanoide de trabajo reconvertido en guardia. Lento, ve lejos con cono angosto
## (mal de noche) y no necesita alcanzarte: te apunta con un fusil de dardos y te captura a distancia
## si lo dejás mirarte demasiado tiempo.

var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _visor: StandardMaterial3D
var _phase := 0.0


func _init() -> void:
	unit_name = "Operario"
	kind = "operario"
	vision_range = 15.0
	fov_deg = 75.0
	hearing = 0.8
	walk_speed = 1.5
	chase_speed = 3.7
	turn_speed = 3.5
	night_vision = 0.65
	ranged_range = 7.5
	aim_time = 1.3
	capture_dist = 1.4
	eye_height = 1.8
	cone_tint = Color(1.0, 0.85, 0.3)


func _build_body() -> void:
	_add_collider(0.45, 1.9)
	var shell := Mk.mat(Color(0.2, 0.22, 0.25), 0.45, 0.0, 0.6)
	var dark := Mk.mat(Color(0.07, 0.07, 0.08), 0.7)
	var stripe := Mk.mat(Color(1.0, 0.8, 0.2), 0.5)
	for sx in [-1.0, 1.0]:
		var leg := Mk.pivot(self, Vector3(sx * 0.18, 0.95, 0))
		Mk.box(leg, Vector3(0.18, 0.95, 0.2), Vector3(0, -0.47, 0), dark)
		_legs.append(leg)
	Mk.box(self, Vector3(0.7, 0.8, 0.38), Vector3(0, 1.4, 0), shell)               # torso
	Mk.box(self, Vector3(0.72, 0.1, 0.4), Vector3(0, 1.15, 0), stripe)
	Mk.box(self, Vector3(0.34, 0.3, 0.32), Vector3(0, 1.98, 0), shell)              # cabeza
	_visor = Mk.mat(Color(1.0, 0.7, 0.15), 0.3, 3.0)
	Mk.box(self, Vector3(0.28, 0.07, 0.04), Vector3(0, 1.99, 0.17), _visor)
	for sx in [-1.0, 1.0]:
		var arm := Mk.pivot(self, Vector3(sx * 0.46, 1.75, 0))
		Mk.box(arm, Vector3(0.14, 0.7, 0.14), Vector3(0, -0.35, 0), shell)
		_arms.append(arm)
	Mk.box(_arms[1], Vector3(0.1, 0.1, 0.85), Vector3(0, -0.65, 0.35), dark)         # fusil de dardos


func _process(delta: float) -> void:
	var sp := Vector2(velocity.x, velocity.z).length()
	_phase += delta * (2.0 + sp * 2.2)
	var amp := 0.6 * clampf(sp / 2.5, 0.0, 1.0)
	_legs[0].rotation.x = sin(_phase) * amp
	_legs[1].rotation.x = -sin(_phase) * amp
	var aiming := state == State.CHASE and aim_clock > 0.0
	_arms[0].rotation.x = -sin(_phase) * amp * 0.8
	_arms[1].rotation.x = lerpf(_arms[1].rotation.x, -1.45 if aiming else sin(_phase) * amp * 0.8, clampf(delta * 8.0, 0, 1))
	var col := Color(1.0, 0.15, 0.1) if state == State.CHASE else Color(1.0, 0.7, 0.15)
	_visor.albedo_color = col
	_visor.emission = col
