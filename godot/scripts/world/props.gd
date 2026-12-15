class_name Props
extends RefCounted
## Modelos 3D reales (Poly Haven, CC0, en res://assets/models/<nombre>/<nombre>.gltf).
## Se instancian sueltos y no en MultiMesh: son muy detallados (hasta decenas de miles de triángulos) y así el
## motor descarta por frustum los que no se ven. Si falta el archivo `place` devuelve null y quien llama
## dibuja su primitiva de siempre, así el juego nunca se rompe.

## Distancia a la cámara más allá de la cual un prop deja de dibujarse (también en sombras). La cámara
## cenital mira a unos 25 m, así que 60 m cubre toda la pantalla con margen.
const RANGE_END := 60.0

static var _scenes := {}


static func scene(model: String) -> PackedScene:
	if _scenes.has(model):
		return _scenes[model]
	var path := "res://assets/models/%s/%s.gltf" % [model, model]
	var ps: PackedScene = load(path) if ResourceLoader.exists(path) else null
	_scenes[model] = ps
	return ps


static func available(model: String) -> bool:
	return scene(model) != null


## Instancia `model` bajo `parent`. `pos` es la posición del origen del modelo (los de Poly Haven apoyan
## su base en y = 0, salvo los que se indican al usarlos). `shadows` = false para el desorden chico, que a esa
## escala no necesita proyectar sombra (lo asienta la oclusión ambiental) y así no se multiplica el costo.
## Devuelve null si el modelo no está.
static func place(parent: Node, model: String, pos: Vector3, yaw: float = 0.0, scale: float = 1.0,
		shadows: bool = true) -> Node3D:
	var ps := scene(model)
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * scale
	parent.add_child(n)
	_limit_range(n, shadows)
	return n


static func _limit_range(n: Node, shadows: bool) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		g.visibility_range_end = RANGE_END
		if not shadows:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_limit_range(c, shadows)
