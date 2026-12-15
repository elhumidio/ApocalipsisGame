class_name Poi
extends Node3D
## Punto de interacción del mundo (farmacia, capilla, contenedor, escondite…). El jugador lo activa con [E].

signal activated(poi: Poi)

var where := ""
var prompt := "Interactuar"
var reach := 2.8
var enabled := true
var label_text := ""
var tint := Color(1.0, 0.8, 0.3)
var _ring: MeshInstance3D
var _gem: MeshInstance3D
var marker := true               # los personajes no llevan aro ni gema: se los reconoce por sí mismos
var _t := 0.0

const GEM_Y := 2.35              # sobre la altura de los ojos (1,62 m): no tapa la vista ni la mira


func setup(w: String, label: String, prompt_s: String, color: Color, reach_m: float = 2.8, show_label: bool = true) -> Poi:
	where = w
	label_text = label
	prompt = prompt_s
	tint = color
	reach = reach_m
	add_to_group("interactable")
	var tm := TorusMesh.new()
	tm.inner_radius = 0.7
	tm.outer_radius = 0.82
	_ring = MeshInstance3D.new()
	_ring.mesh = tm
	_ring.material_override = Mk.glow(color, 0.55)
	_ring.position.y = 0.08
	add_child(_ring)
	_gem = Mk.box(self, Vector3(0.2, 0.2, 0.2), Vector3(0, GEM_Y, 0), Mk.mat(color, 0.3, 2.0))
	_gem.rotation_degrees = Vector3(45, 0, 45)
	if show_label and label != "":
		var l := Mk.text(self, label, Vector3(0, GEM_Y + 0.4, 0), 36, color, 0.006)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.outline_size = 6
		l.visibility_range_end = 16.0                       # de lejos no se lee: se desvanece
		l.visibility_range_end_margin = 4.0
		l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return self


func _process(delta: float) -> void:
	_t += delta
	if _gem != null:
		_gem.position.y = GEM_Y + sin(_t * 2.0) * 0.08
		_gem.rotation.y += delta * 1.4
		_ring.scale = Vector3.ONE * (1.0 + 0.08 * sin(_t * 3.0))
		_gem.visible = enabled and marker
		_ring.visible = enabled and marker


func can_interact() -> bool:
	return enabled


func prompt_text() -> String:
	return prompt


func activate() -> void:
	activated.emit(self)
