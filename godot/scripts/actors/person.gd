class_name Person
extends Node3D
## Persona del mundo con cara: cabeza con mandíbula que se abre al hablar, ojos que parpadean, cejas, pelo, y un
## cuerpo con brazos que gesticulan. Mira al jugador si está cerca. Todo el modelado sale de `spec`.
## `talk_key` es el perfil de `Voice` con el que habla; la boca sigue a `Voice.mouth(talk_key)`.

const DEFAULTS := {
	"skin": Color(0.75, 0.6, 0.5), "hair": Color(0.1, 0.07, 0.06), "cloth": Color(0.3, 0.3, 0.35),
	"pants": Color(0.12, 0.12, 0.16), "shoes": Color(0.06, 0.06, 0.07), "height": 1.0, "head": 1.0,
	"hair_style": "short", "beard": false, "female": false, "robe": false, "apron": false, "phone": false, "jacket": false,
}

var talk_key := ""
var look_range := 7.0
var look_target: Node3D = null          # si no se asigna, mira al jugador cuando está cerca
var face_player := false                # gira todo el cuerpo hacia el jugador (durante una charla)

var _head: Node3D
var _jaw: Node3D
var _mouth: Node3D
var _brows: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _torso: Node3D
var _arm_pivots: Array[Node3D] = []     # hombros
var _fore_pivots: Array[Node3D] = []    # codos
var _t := 0.0
var _blink := 3.0
var _blinking := 0.0
var _seed := 0.0
var _yaw_head := 0.0
var _pitch_head := 0.0
var _jaw_open := 0.0
var _gesture := 0.0
var _phone := false
var _hips: Node3D


func build(spec: Dictionary) -> Person:
	var s: Dictionary = DEFAULTS.duplicate()
	s.merge(spec, true)
	var skin := Mk.mat(s["skin"], 0.75)
	var hair := Mk.mat(s["hair"], 0.9)
	var cloth := Mk.mat(s["cloth"], 0.9)
	var pants := Mk.mat(s["pants"], 0.9)
	var shoes := Mk.mat(s["shoes"], 0.7)
	var female: bool = s["female"]
	_seed = randf() * 10.0
	scale = Vector3.ONE * float(s["height"])
	var sh := 0.21 if female else 0.25                       # medio ancho de hombros
	# piernas (o túnica larga)
	if s["robe"]:
		Mk.cyl(self, 0.2, 0.3, 1.25, Vector3(0, 0.66, 0), cloth)
	else:
		for sx in [-1.0, 1.0]:
			Mk.cyl(self, 0.092, 0.07, 0.46, Vector3(sx * 0.095, 0.7, 0), pants)         # muslo
			Mk.cyl(self, 0.066, 0.05, 0.46, Vector3(sx * 0.095, 0.26, 0.005), pants)     # pantorrilla
			Mk.box(self, Vector3(0.1, 0.08, 0.27), Vector3(sx * 0.095, 0.04, 0.055), shoes)
			Mk.ball(self, 0.05, Vector3(sx * 0.095, 0.075, 0.15), shoes).scale = Vector3(1.0, 0.8, 1.1)   # puntera
	# tronco
	if not s["robe"]:
		_hips = Mk.ball(self, 0.16, Vector3(0, 0.95, 0), pants)
		_hips.scale = Vector3(1.08 if not female else 1.2, 0.7, 0.78)
		Mk.cyl(self, 0.152, 0.152, 0.035, Vector3(0, 1.0, 0), Mk.mat(Color(0.08, 0.07, 0.07), 0.6)).scale = Vector3(1.05, 1.0, 0.72)   # cinturón
	_torso = Mk.pivot(self, Vector3(0, 0.95, 0))
	var chest := Mk.cyl(_torso, sh * 0.82, sh * 0.6, 0.64, Vector3(0, 0.3, 0), cloth)
	chest.scale = Vector3(1.0, 1.0, 0.62)
	Mk.cyl(_torso, sh * 0.66, sh * 0.8, 0.12, Vector3(0, 0.02, 0), cloth).scale = Vector3(1.0, 1.0, 0.64)     # bajo de la prenda
	if s["jacket"]:
		Mk.box(_torso, Vector3(0.012, 0.58, 0.012), Vector3(0, 0.3, sh * 0.5 + 0.005), Mk.mat(Color(0.05, 0.05, 0.05), 0.6))   # cierre
	Mk.ball(_torso, sh * 0.5, Vector3(0, 0.6, 0), cloth).scale = Vector3(1.6, 0.6, 0.9)    # hombros redondeados
	if s["apron"]:
		Mk.box(_torso, Vector3(0.26, 0.4, 0.03), Vector3(0, 0.13, 0.115), Mk.mat(Color(0.88, 0.86, 0.8), 0.9))
	# cuello y cabeza
	Mk.cyl(_torso, 0.05, 0.058, 0.13, Vector3(0, 0.68, 0), skin)
	Mk.cyl(_torso, 0.075, 0.085, 0.05, Vector3(0, 0.63, 0), cloth)                          # cuello de la prenda
	_head = Mk.pivot(_torso, Vector3(0, 0.82, 0))
	_build_head(s, skin, hair)
	# brazos
	for side in [-1.0, 1.0]:
		var shoulder := Mk.pivot(_torso, Vector3(side * (sh + 0.03), 0.58, 0))
		Mk.cyl(shoulder, 0.052, 0.042, 0.3, Vector3(0, -0.14, 0), cloth)
		var elbow := Mk.pivot(shoulder, Vector3(0, -0.29, 0))
		Mk.cyl(elbow, 0.042, 0.034, 0.27, Vector3(0, -0.13, 0), cloth if not s["robe"] else cloth)
		Mk.ball(elbow, 0.04, Vector3(0, -0.29, 0), skin)
		if s["phone"] and side > 0.0:
			Mk.box(elbow, Vector3(0.055, 0.1, 0.01), Vector3(0, -0.31, 0.045), Mk.mat(Color(0.5, 0.8, 1.0), 0.3, 2.2))
		shoulder.rotation.z = side * 0.07
		_arm_pivots.append(shoulder)
		_fore_pivots.append(elbow)
	_phone = s["phone"]
	return self


func _build_head(s: Dictionary, skin: Material, hair: Material) -> void:
	var k: float = s["head"]
	var cranium := Mk.ball(_head, 0.115 * k, Vector3.ZERO, skin)
	cranium.scale = Vector3(0.92, 1.1, 1.0)
	Mk.ball(_head, 0.017 * k, Vector3(0, -0.024 * k, 0.112 * k), skin).scale = Vector3(0.75, 1.2, 1.2)     # nariz
	for side in [-1.0, 1.0]:
		Mk.ball(_head, 0.03 * k, Vector3(side * 0.108 * k, -0.005 * k, 0.0), skin).scale = Vector3(0.45, 1.0, 0.8)   # orejas
		var eye := Mk.pivot(_head, Vector3(side * 0.038 * k, 0.024 * k, 0.1 * k))
		Mk.ball(eye, 0.0135 * k, Vector3.ZERO, Mk.mat(Color(0.9, 0.89, 0.86), 0.4))
		Mk.ball(eye, 0.0085 * k, Vector3(0, 0, 0.007 * k), Mk.mat(Color(0.1, 0.06, 0.035), 0.3))
		var lid := Mk.ball(eye, 0.0145 * k, Vector3(0, 0.0045 * k, 0.001 * k), skin)      # párpado: tapa la parte de arriba
		lid.scale = Vector3(1.0, 0.55, 1.0)
		_eyes.append(eye)
		var brow := Mk.pivot(_head, Vector3(side * 0.04 * k, 0.05 * k, 0.1 * k))
		Mk.box(brow, Vector3(0.05 * k, 0.012 * k, 0.014 * k), Vector3.ZERO, hair)
		brow.rotation.z = -side * 0.12
		_brows.append(brow)
	# boca: una línea oscura que se abre en una elipse al hablar; el labio de arriba queda en la cabeza y el de abajo baja con la mandíbula
	var lip := Mk.mat(Color(0.52, 0.27, 0.25), 0.7)
	_mouth = Mk.pivot(_head, Vector3(0, -0.063 * k, 0.1125 * k))
	Mk.ball(_mouth, 0.026 * k, Vector3.ZERO, Mk.mat(Color(0.09, 0.02, 0.02), 0.9)).scale = Vector3(1.0, 1.0, 0.25)
	Mk.box(_head, Vector3(0.042 * k, 0.007 * k, 0.012 * k), Vector3(0, -0.057 * k, 0.1115 * k), lip)
	_jaw = Mk.pivot(_head, Vector3(0, -0.035 * k, -0.01 * k))
	var jaw_shape := Mk.ball(_jaw, 0.072 * k, Vector3(0, -0.056 * k, 0.036 * k), skin)
	jaw_shape.scale = Vector3(1.0, 0.62, 0.95)
	Mk.box(_jaw, Vector3(0.04 * k, 0.008 * k, 0.012 * k), Vector3(0, -0.0285 * k, 0.1115 * k), lip)
	if s["beard"]:
		var b := Mk.ball(_jaw, 0.08 * k, Vector3(0, -0.062 * k, 0.045 * k), hair)
		b.scale = Vector3(1.02, 0.6, 1.0)
	# pelo
	match str(s["hair_style"]):
		"short":
			Mk.ball(_head, 0.12 * k, Vector3(0, 0.03 * k, -0.012 * k), hair).scale = Vector3(0.95, 0.86, 1.0)
		"long":
			Mk.ball(_head, 0.122 * k, Vector3(0, 0.03 * k, -0.015 * k), hair).scale = Vector3(0.97, 0.9, 1.02)
			Mk.box(_head, Vector3(0.2 * k, 0.34 * k, 0.07 * k), Vector3(0, -0.15 * k, -0.075 * k), hair)
		"bun":
			Mk.ball(_head, 0.12 * k, Vector3(0, 0.03 * k, -0.012 * k), hair).scale = Vector3(0.95, 0.85, 1.0)
			Mk.ball(_head, 0.055 * k, Vector3(0, 0.1 * k, -0.07 * k), hair)
		"cap":
			Mk.ball(_head, 0.12 * k, Vector3(0, 0.03 * k, -0.01 * k), hair).scale = Vector3(0.95, 0.5, 1.0)
			var cap := Mk.mat(Color(0.14, 0.16, 0.22), 0.8)
			Mk.cyl(_head, 0.118 * k, 0.122 * k, 0.07 * k, Vector3(0, 0.085 * k, 0), cap)
			Mk.box(_head, Vector3(0.16 * k, 0.012 * k, 0.1 * k), Vector3(0, 0.07 * k, 0.12 * k), cap)
		_:
			pass


func _process(delta: float) -> void:
	if _head == null:
		return
	_t += delta
	var pl: Node3D = look_target if look_target != null else Game.player
	var dist := 999.0
	var to := Vector3.ZERO
	if pl != null:
		to = pl.global_position + Vector3(0, 1.55, 0) - _head.global_position
		dist = to.length()
	# mirada: cabeza hacia el jugador si está a mano
	var want_yaw := 0.0
	var want_pitch := 0.0
	if dist < look_range:
		var local := global_transform.basis.inverse() * to
		want_yaw = clampf(atan2(local.x, local.z), -1.0, 1.0)
		want_pitch = clampf(-atan2(local.y, Vector2(local.x, local.z).length()), -0.4, 0.4)
		if face_player:
			rotation.y += clampf(wrapf(atan2(to.x, to.z) - rotation.y, -PI, PI), -1.0, 1.0) * minf(1.0, 1.6 * delta)
	if _phone and dist > look_range * 0.6:
		want_yaw = sin(_t * 0.3 + _seed) * 0.15                  # con el celular: cabeza baja
		want_pitch = 0.42
	_yaw_head = lerpf(_yaw_head, want_yaw, clampf(5.0 * delta, 0.0, 1.0))
	_pitch_head = lerpf(_pitch_head, want_pitch, clampf(5.0 * delta, 0.0, 1.0))
	_head.rotation = Vector3(_pitch_head, _yaw_head, sin(_t * 0.7 + _seed) * 0.02)
	# respiración y balanceo
	_torso.scale.y = 1.0 + sin(_t * 1.7 + _seed) * 0.012
	_torso.rotation.z = sin(_t * 0.5 + _seed) * 0.012
	# parpadeo
	_blink -= delta
	if _blink <= 0.0:
		_blinking = 0.12
		_blink = randf_range(2.5, 6.0)
	_blinking = maxf(0.0, _blinking - delta)
	for e in _eyes:
		e.scale.y = 0.08 if _blinking > 0.0 else 1.0
	# boca y gestos
	var talking := talk_key != "" and Voice.is_speaking_as(talk_key)
	var m := Voice.mouth(talk_key) if talking else 0.0
	_jaw_open = lerpf(_jaw_open, m * 0.34, clampf(28.0 * delta, 0.0, 1.0))
	_jaw.rotation.x = _jaw_open
	_mouth.scale = Vector3(0.9, 0.07 + _jaw_open * 1.3, 1.0)
	for b in _brows:
		b.position.y = lerpf(b.position.y, 0.0625 + m * 0.008, clampf(12.0 * delta, 0.0, 1.0))
	_gesture = lerpf(_gesture, 1.0 if talking else 0.0, clampf(4.0 * delta, 0.0, 1.0))
	for i in _arm_pivots.size():
		var side := -1.0 if i == 0 else 1.0
		var swing := sin(_t * 2.1 + float(i) * 1.9 + _seed) * 0.35
		_arm_pivots[i].rotation.x = -0.35 * _gesture + swing * _gesture * 0.7
		_arm_pivots[i].rotation.z = side * (0.07 + 0.12 * _gesture)
		_fore_pivots[i].rotation.x = -0.9 * _gesture - absf(swing) * 0.3 * _gesture
		if _phone and i == 1:
			var hold := 1.0 - _gesture
			_arm_pivots[i].rotation.x = lerpf(_arm_pivots[i].rotation.x, -0.55, hold)
			_arm_pivots[i].rotation.z = lerpf(_arm_pivots[i].rotation.z, 0.02, hold)
			_fore_pivots[i].rotation.x = lerpf(_fore_pivots[i].rotation.x, -1.55 + sin(_t * 0.9 + _seed) * 0.04, hold)
	# peso: la cadera se desplaza apenas y el tronco compensa
	var sway := sin(_t * 0.45 + _seed)
	if _hips != null:
		_hips.position.x = sway * 0.012
	_torso.position.x = -sway * 0.008
