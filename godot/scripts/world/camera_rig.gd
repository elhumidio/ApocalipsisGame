class_name CameraRig
extends Node3D
## Cámara en picada, suave, que sigue al jugador. Se abre un poco al correr y vibra con las alarmas.

const OFFSET := Vector3(0.0, 21.0, 11.5)

var cam: Camera3D
var target: Node3D
var zoom := 1.0
var _shake := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 48.0
	cam.far = 400.0
	cam.current = true
	add_child(cam)
	cam.position = OFFSET
	cam.look_at_from_position(OFFSET, Vector3(0, 0.6, 0), Vector3.UP)
	_make_dust()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _process(delta: float) -> void:
	if target != null:
		global_position = global_position.lerp(target.global_position, 1.0 - exp(-6.0 * delta))
	var want := 1.0
	if Game.player_stance == Perception.Stance.RUN:
		want = 1.12
	zoom = lerpf(zoom, want, 1.0 - exp(-2.5 * delta))
	cam.position = OFFSET * zoom
	_shake = maxf(0.0, _shake - delta * 2.0)
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25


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
	p.position = Vector3(0, 4, 0)
	add_child(p)
