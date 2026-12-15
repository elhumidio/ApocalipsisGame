class_name Delator
extends Enemy
## Delator: un vecino que gana puntos de Concordia por cada sin-Sello que denuncia. No te persigue:
## si te ve el tiempo suficiente da la alarma y sale corriendo. Se lo puede sobornar (hasta mañana).

var reach := 2.6
var bribed_day := -1
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _phase := 0.0


func _init() -> void:
	unit_name = "Delator"
	kind = "delator"
	vision_range = 9.0
	fov_deg = 100.0
	hearing = 0.6
	walk_speed = 1.3
	chase_speed = 3.6
	turn_speed = 4.0
	night_vision = 0.6
	capture_dist = 0.0
	eye_height = 1.55
	cone_tint = Color(0.65, 0.5, 1.0)


func _ready() -> void:
	super._ready()
	add_to_group("interactable")


func _build_body() -> void:
	_add_collider(0.35, 1.7)
	var coat := Mk.mat(Color(0.28, 0.3, 0.42), 0.9)
	var skin := Mk.mat(Color(0.75, 0.6, 0.5), 0.8)
	var dark := Mk.mat(Color(0.1, 0.1, 0.12), 0.9)
	for sx in [-1.0, 1.0]:
		var leg := Mk.pivot(self, Vector3(sx * 0.12, 0.85, 0))
		Mk.box(leg, Vector3(0.15, 0.85, 0.16), Vector3(0, -0.42, 0), dark)
		_legs.append(leg)
	Mk.box(self, Vector3(0.5, 0.7, 0.3), Vector3(0, 1.2, 0), coat)
	Mk.ball(self, 0.17, Vector3(0, 1.72, 0), skin)
	for sx in [-1.0, 1.0]:
		var arm := Mk.pivot(self, Vector3(sx * 0.32, 1.5, 0))
		Mk.box(arm, Vector3(0.11, 0.6, 0.11), Vector3(0, -0.3, 0), coat)
		_arms.append(arm)
	# El celular encendido en la mano: es el objeto que lo delata.
	Mk.box(_arms[1], Vector3(0.1, 0.16, 0.02), Vector3(0, -0.6, 0.08), Mk.mat(Color(0.5, 0.8, 1.0), 0.3, 2.5))


func _process(delta: float) -> void:
	var sp := Vector2(velocity.x, velocity.z).length()
	_phase += delta * (2.0 + sp * 2.0)
	var amp := 0.5 * clampf(sp / 2.0, 0.0, 1.0)
	_legs[0].rotation.x = sin(_phase) * amp
	_legs[1].rotation.x = -sin(_phase) * amp
	_arms[0].rotation.x = -sin(_phase) * amp
	_arms[1].rotation.x = -1.1 if state != State.FLEE else sin(_phase * 1.5) * 0.9   # mira el celular


func _can_sense() -> bool:
	return bribed_day != Game.day


func _on_full_awareness() -> void:
	state = State.FLEE
	flee_timer = 9.0
	_say("delator_spot")
	Sfx.play("spotted", -4.0, 0.8)
	Game.raise_alert(Game.player.global_position, unit_name, 8.0)


func can_interact() -> bool:
	return bribed_day != Game.day and state != State.FLEE and Game.get_res("scrap") >= 2.0


func prompt_text() -> String:
	return "Sobornar al Delator (2 chatarra)"


func activate() -> void:
	Game.add("scrap", -2.0)
	bribed_day = Game.day
	awareness = 0.0
	Sfx.play("clink")
	Game.say(Content.bark("bribe_ok"), unit_name)
	Game.notify("Se hace el distraído hasta mañana.", "good")
