class_name Sentry
extends Node3D
## Centinelas fijos de la red de vigilancia.
##   "camera"   : cámara de reconocimiento facial en un poste, barre un abanico y avisa tu posición.
##   "acoustic" : poste de escucha; triangula tus pasos y cualquier ruido fuerte dentro de su radio.

@export var mode := "camera"
@export var sweep_deg := 55.0
@export var base_yaw_deg := 0.0        # 0 mira hacia +Z (el sur del mapa)
@export var vision_range := 16.0
@export var fov_deg := 60.0
@export var listen_range := 20.0

var unit_name := "Cámara"
var awareness := 0.0
var sees_player := false
var _t := 0.0
var _cool := 0.0
var _pivot: Node3D
var _head: Node3D
var _cone_mat: StandardMaterial3D
var _led: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _yaw := 0.0


func _ready() -> void:
	Game.units.append(self)
	_t = randf() * 10.0
	_build()
	if mode == "acoustic":
		unit_name = "Poste acústico"
		Game.noise_made.connect(_on_noise)


func _build() -> void:
	var dark := Mk.mat(Color(0.09, 0.1, 0.11), 0.5, 0.0, 0.6)
	Mk.cyl(self, 0.07, 0.1, 4.6, Vector3(0, 2.3, 0), Mk.pbr("Metal032", Color(0.3, 0.32, 0.36), 0.8, 1.0, 1.0))
	_led = Mk.mat(Color(1.0, 0.15, 0.1), 0.3, 3.0)
	if mode == "camera":
		_head = Mk.pivot(self, Vector3(0, 4.5, 0))
		# Cámara de seguridad real (el origen del modelo queda en la base de su soporte); si falta, una caja.
		var cam := Props.place(_head, "security_camera_02", Vector3(0, -0.12, -0.05), 0.0, 2.6)
		if cam == null:
			Mk.box(_head, Vector3(0.34, 0.3, 0.62), Vector3(0, 0, 0.18), dark)
		Mk.ball(_head, 0.08 if cam != null else 0.1, Vector3(0, 0.02, 0.62) if cam != null else Vector3(0, 0, 0.5), _led)
		_pivot = Mk.pivot(self, Vector3(0, 0.07, 0))
		var cone := MeshInstance3D.new()
		cone.mesh = Perception.sector_mesh(vision_range, fov_deg)
		_cone_mat = StandardMaterial3D.new()
		_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cone_mat.vertex_color_use_as_albedo = true
		_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cone.material_override = _cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(cone)
	else:
		for i in 3:
			var horn := Mk.cyl(self, 0.16, 0.04, 0.3, Vector3(0, 4.5 - i * 0.22, 0), dark)
			horn.rotation_degrees.y = i * 40.0
		Mk.ball(self, 0.07, Vector3(0, 4.85, 0), _led)
		var tm := TorusMesh.new()
		tm.inner_radius = 0.96
		tm.outer_radius = 1.0
		_ring = MeshInstance3D.new()
		_ring.mesh = tm
		_ring_mat = Mk.glow(Color(0.3, 1.0, 0.6), 0.4)
		_ring.material_override = _ring_mat
		_ring.position.y = 0.08
		add_child(_ring)


func _physics_process(delta: float) -> void:
	if Game.ui_open or not Game.running or Game.player == null:
		return
	_cool = maxf(0.0, _cool - delta)
	_t += delta
	if mode == "camera":
		_camera_tick(delta)
	else:
		_acoustic_tick(delta)
	var armed := _cool <= 0.0
	_led.albedo_color = Color(1.0, 0.15, 0.1) if armed else Color(0.3, 0.3, 0.3)
	_led.emission = _led.albedo_color


func _camera_tick(delta: float) -> void:
	_yaw = deg_to_rad(base_yaw_deg) + sin(_t * 0.55) * deg_to_rad(sweep_deg)
	_pivot.rotation.y = _yaw
	_head.rotation.y = _yaw
	var p: Node3D = Game.player
	var eye := global_position + Vector3(0, 4.4, 0)
	var tp := p.global_position + Vector3(0, 1.0, 0)
	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	sees_player = not Game.player_hidden and _cool <= 0.0 \
		and Perception.in_cone(eye, fwd, tp, fov_deg, vision_range) \
		and Perception.line_clear(eye, tp, get_world_3d())
	if sees_player:
		var d := Vector2(tp.x - eye.x, tp.z - eye.z).length()
		awareness = minf(1.0, awareness + Perception.exposure_rate(d, vision_range, Game.player_stance, Game.night_factor()) * delta * 0.8)
		if awareness >= 1.0:
			_trigger("camera_alert", p.global_position)
	else:
		awareness = maxf(0.0, awareness - delta * 0.4)
	var tint := Color(1.0, 0.2, 0.15).lerp(Color(0.4, 0.4, 0.45), 1.0 if _cool > 0.0 else 0.0) \
		if awareness > 0.01 or _cool > 0.0 else Color(0.35, 0.9, 1.0)
	_cone_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.55 + 0.4 * awareness)
	_cone_mat.albedo_color.a *= 0.4 if _cool > 0.0 else 1.0
	_cone_mat.albedo_color.a = clampf(_cone_mat.albedo_color.a, 0.0, 1.0)


func _acoustic_tick(delta: float) -> void:
	var pulse := fmod(_t, 2.4) / 2.4
	_ring.scale = Vector3(listen_range * pulse, 1.0, listen_range * pulse)
	_ring_mat.albedo_color.a = (1.0 - pulse) * 0.45 * (0.3 if _cool > 0.0 else 1.0)
	var p: Node3D = Game.player
	var d := global_position.distance_to(p.global_position)
	var heard := _cool <= 0.0 and not Game.player_hidden and Game.player_noise * 1.3 > d and d < listen_range
	sees_player = heard
	if heard:
		awareness = minf(1.0, awareness + delta * 0.9)
		if awareness >= 1.0:
			_trigger("acoustic_alert", p.global_position)
	else:
		awareness = maxf(0.0, awareness - delta * 0.5)


func _on_noise(pos: Vector3, radius: float) -> void:
	if _cool > 0.0 or global_position.distance_to(pos) > minf(radius, listen_range):
		return
	_trigger("acoustic_alert", pos)


func _trigger(bark_key: String, at: Vector3) -> void:
	_cool = 9.0
	awareness = 0.0
	Game.raise_alert(at, unit_name, 6.0)
	Game.say(Content.bark(bark_key), unit_name, global_position)
	Sfx.play("alert", -8.0)
