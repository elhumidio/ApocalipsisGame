class_name CityBuilder
extends Node3D
## Arma el mundo: La Boca real (calles, manzanas y edificios de OpenStreetMap, ver BocaBuilder) con el Riachuelo
## al norte, el Puente de la Concordia y la silueta luminosa de la Zona Verde al otro lado del agua. Los lugares de
## juego (Centro de Sellado, farmacia, sótano...) se arman como "sitios" sueltos y se apoyan sobre manzanas reales.
## Todo es determinista (semilla fija) y usa MultiMesh donde puede, así corre bien en gráfica integrada.

## Calles reales de La Boca que forman la retícula de juego (coordenadas del mapa: X al este, Z al sur).
const REAL_X := [-205.0, -60.0, 82.0, 240.0]
const REAL_Z := [-145.0, -40.0, 60.0, 160.0]
## Las calles del diseño original (3×3 manzanas de 32 m); sirven para trasladar rutas y sitios a las calles reales.
const OLD_X := [-60.0, -20.0, 20.0, 60.0]
const OLD_Z := [-64.0, -24.0, 16.0, 56.0]
## Sitios de juego: tipo, columna y fila de manzana real, centro del bloque original y rectángulo que despeja.
const SITES := [
	["base", 0, 2, Vector2(-40, 36), [Rect2(-48, 28, 16, 24)]],
	["farmacia", 1, 2, Vector2(0, 36), [Rect2(-16, 36, 32, 16), Rect2(-8, 28, 16, 8)]],
	["capilla", 2, 2, Vector2(40, 36), [Rect2(32, 28, 16, 16)]],
	["comedor", 0, 1, Vector2(-40, -4), [Rect2(-48, -12, 16, 24)]],
	["plaza", 1, 1, Vector2(0, -4), [Rect2(-16, -20, 32, 32)]],
	["quiosco", 2, 1, Vector2(40, -4), [Rect2(32, -12, 16, 24)]],
	["trueque", 0, 0, Vector2(-40, -44), [Rect2(-48, -60, 16, 32)]],
	["control", 1, 0, Vector2(40, -44), [Rect2(32, -52, 16, 16)]],
]

const PALETTE := [
	Color(0.34, 0.32, 0.28), Color(0.38, 0.28, 0.22), Color(0.26, 0.31, 0.30),
	Color(0.40, 0.37, 0.30), Color(0.30, 0.26, 0.27), Color(0.32, 0.35, 0.37),
]
const POSTERS := [
	["UN SELLO · UN MUNDO", Color(0.35, 0.95, 1.0)],
	["DENUNCIÁ · SUMÁ PUNTOS", Color(0.35, 0.95, 1.0)],
	["LA FRICCIÓN ES EL PECADO", Color(0.35, 0.95, 1.0)],
	["NO RECIBAS", Color(1.0, 0.25, 0.2)],
	["ELLOS ESCUCHAN", Color(1.0, 0.25, 0.2)],
]

const WATER_SHADER := """
shader_type spatial;
uniform vec4 deep : source_color = vec4(0.04, 0.06, 0.05, 1.0);
uniform vec4 glint : source_color = vec4(0.30, 0.42, 0.30, 1.0);
void fragment() {
	vec2 p = UV * vec2(60.0, 4.0);
	float w = sin(p.x * 1.7 + TIME * 0.8) * 0.5 + sin(p.x * 0.9 - TIME * 0.5 + p.y * 3.0) * 0.5;
	float v = smoothstep(0.55, 1.0, w * 0.5 + 0.5);
	ALBEDO = mix(deep.rgb, glint.rgb, v * 0.5);
	ROUGHNESS = 0.12;
	METALLIC = 0.55;
	EMISSION = glint.rgb * v * 0.07;
}
"""

const TOWER_SHADER := """
shader_type spatial;
varying vec3 wpos;
varying vec3 wnorm;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	ALBEDO = vec3(0.035, 0.045, 0.06);
	ROUGHNESS = 0.6;
	METALLIC = 0.4;
	float side = 1.0 - step(0.5, abs(wnorm.y));
	vec2 cell = vec2((wpos.x + wpos.z) * 0.35, wpos.y * 0.28);
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
	float on = step(0.55, hash(id));
	vec3 c = mix(vec3(0.35, 0.85, 1.0), vec3(1.0, 0.75, 0.4), step(0.5, hash(id + 7.0)));
	EMISSION = c * win * on * side * 1.5;
}
"""

var grid: CityGrid
var site_mode := false                      # este constructor arma un solo sitio y lo traslada
var bridge_x := -60.0                       # calle real desde donde sale el puente
var bridge_z := -150.0                      # dónde empieza el puente (orilla)
var building_polys: Array[PackedVector2Array] = []   # para el minimapa
var water_polys: Array[PackedVector2Array] = []
var map: BocaBuilder
var site_offsets: Dictionary = {}           # tipo de sitio -> traslado desde el diseño original
var rng := RandomNumberGenerator.new()
var pois: Array[Poi] = []
var buildings: Array[Rect2] = []            # huellas de edificios (para el minimapa)
var speakers: Array[Vector3] = []           # altavoces de la Iglesia (presión de fe)
var lamp_mats: Array[StandardMaterial3D] = []
var lamp_spots: Array[Vector3] = []          # posición (suelo) de cada farola
var night_nodes: Array[Node3D] = []
var spawn_player := Vector3(-40.0, 0.0, 46.5)

var _body := StaticBody3D.new()
var _wall_xf: Array = []
var _wall_col: Array = []
var _brick_xf: Array = []                  # casas de ladrillo a la vista
var _brick_col: Array = []
var _roof_xf: Array = []
var _win_xf: Array = []
var _lamp_xf: Array = []
var _door_xf: Array = []                   # detalles de fachada a la altura de los ojos
var _door_col: Array = []
var _frame_xf: Array = []
var _glass_xf: Array = []
var _sill_xf: Array = []
var _ac_xf: Array = []
var _wlamp_xf: Array = []
var _tree_xf: Array = []                   # por variante de TreeFactory


func build() -> void:
	rng.seed = 1987
	grid = CityGrid.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	add_child(_body)
	map = BocaBuilder.new(self)
	map.load_map()
	bridge_z = map.shore_z(bridge_x) + 4.0
	var clears: Array[Rect2] = []
	var k := 0
	for site in SITES:
		clears.append_array(_site(site, k))
		k += 1
	map.build(clears)
	_checkpoint()
	_skyline()
	_flush()


## Traslada un punto del diseño original a la retícula real (interpolando entre calles).
static func to_world(old: Vector3) -> Vector3:
	return Vector3(_lerp_axis(old.x, OLD_X, REAL_X), old.y, _lerp_axis(old.z, OLD_Z, REAL_Z))


static func _lerp_axis(v: float, from: Array, to: Array) -> float:
	var i := 0
	while i < from.size() - 2 and v > float(from[i + 1]):
		i += 1
	var t := (v - float(from[i])) / (float(from[i + 1]) - float(from[i]))
	return lerpf(float(to[i]), float(to[i + 1]), t)


## Arma un sitio en un constructor aparte (en coordenadas del diseño original) y lo apoya sobre su manzana real.
## Devuelve los rectángulos del mapa real donde hay que sacar edificios.
func _site(def: Array, index: int) -> Array[Rect2]:
	var col: int = def[1]
	var row: int = def[2]
	var old_c: Vector2 = def[3]
	var south := float(REAL_Z[row + 1])
	var new_c := Vector2((float(REAL_X[col]) + float(REAL_X[col + 1])) * 0.5, south - 20.0)   # pegado a la calle del sur
	var off := new_c - old_c
	site_offsets[str(def[0])] = Vector3(off.x, 0.0, off.y)
	var sb := CityBuilder.new()
	sb.site_mode = true
	sb.grid = grid
	sb.rng.seed = 1987 + index * 7919
	sb.position = Vector3(off.x, 0.0, off.y)
	add_child(sb)
	sb._body.collision_layer = 1
	sb._body.collision_mask = 0
	sb.add_child(sb._body)
	var old_rect := Rect2(old_c - Vector2(16, 16), Vector2(32, 32))
	match str(def[0]):
		"base":
			sb._base()
			spawn_player = sb.position + Vector3(-40.0, 0.0, 46.5)
		"farmacia": sb._farmacia()
		"quiosco": sb._quiosco()
		"comedor": sb._comedor()
		"plaza": sb._plaza(old_rect)
		"trueque": sb._trueque()
		"capilla": sb._capilla()
		"control": sb._control()
	sb._npcs(old_rect)
	sb._sound_sources(old_rect)
	sb._flush()
	pois.append_array(sb.pois)
	lamp_mats.append_array(sb.lamp_mats)
	night_nodes.append_array(sb.night_nodes)
	var out: Array[Rect2] = []
	for r in def[4]:
		var w := Rect2((r as Rect2).position + off, (r as Rect2).size).grow(3.0)
		out.append(w)
		out.append(Rect2(w.position.x + w.size.x * 0.5 - 8.0, w.end.y, 16.0, south - w.end.y + 2.0))   # pasillo hasta la calle
	return out


# ───────────────────────── suelo, río, cielo ─────────────────────────

func _skyline() -> void:
	var sh := Shader.new()
	sh.code = TOWER_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var xf: Array = []
	var beacons: Array = []
	for i in 110:
		var w := rng.randf_range(14.0, 34.0)
		var d := rng.randf_range(14.0, 34.0)
		var h := rng.randf_range(40.0, 150.0)
		var pos := Vector3(rng.randf_range(-420.0, 420.0), h * 0.5, rng.randf_range(-520.0, -380.0))
		xf.append(Transform3D(Basis.from_scale(Vector3(w, h, d)), pos))
		if h > 60.0:
			beacons.append(Transform3D(Basis.from_scale(Vector3(1.4, 1.4, 1.4)), Vector3(pos.x, h + 1.0, pos.z)))
	_mm(_unit_box(), xf, [], sm)
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 8
	sphere.rings = 4
	_mm(sphere, beacons, [], Mk.mat(Color(1.0, 0.1, 0.08), 0.3, 4.0))
	# Cartel gigante de la Concordia
	Mk.text(self, "CONCORDIA", Vector3(bridge_x, 78, -370), 220, Color(0.45, 1.0, 1.0), 0.07)
	Mk.text(self, "DAMIAN.NET", Vector3(bridge_x, 62, -370), 120, Color(1.0, 1.0, 1.0), 0.07)


## Farolas sobre los puntos dados (el mapa real las reparte a lo largo de las calles).
func make_lamps(points: Array) -> void:
	var lamp_poles: Array = []
	var lamp_cones: Array = []
	for p in points:
		_add_lamp(p, lamp_poles, lamp_cones)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.09
	pole_mesh.height = 5.0
	pole_mesh.radial_segments = 6
	_mm(pole_mesh, lamp_poles, [], Mk.mat(Color(0.12, 0.12, 0.13), 0.6, 0.0, 0.5))
	var head_mat := Mk.mat(Color(1.0, 0.82, 0.5), 0.4, 0.0)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.8, 0.45)
	head_mat.emission_energy_multiplier = 0.0
	lamp_mats.append(head_mat)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.22
	head_mesh.height = 0.44
	head_mesh.radial_segments = 8
	head_mesh.rings = 4
	var heads: Array = []
	for t in lamp_poles:
		heads.append(Transform3D(Basis(), t.origin + Vector3(0, 2.5, 0)))
	_mm(head_mesh, heads, [], head_mat)
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.2
	cone_mesh.bottom_radius = 3.2
	cone_mesh.height = 5.4
	cone_mesh.radial_segments = 10
	cone_mesh.rings = 1
	var cones := _mm(cone_mesh, lamp_cones, [], Mk.glow(Color(1.0, 0.85, 0.55), 0.04))
	cones.set_meta("low_only", true)          # con niebla volumétrica y luces reales ya no hace falta el cono falso
	night_nodes.append(cones)


## Barriles, gomas y bolsas de basura junto a los cordones. Puro adorno: sin colisión ni grilla. `slots` son
## [posición, true si la calle corre a lo largo de Z]; usa su propio generador aleatorio para no alterar el trazado.
func street_props(slots: Array) -> void:
	if not Props.available("Barrel_01"):
		return
	var prng := RandomNumberGenerator.new()
	prng.seed = 4242
	for slot in slots:
		var c: Vector3 = slot[0]
		var along_z: bool = slot[1]
		var roll := prng.randf()
		var jitter := prng.randf_range(-3.0, 3.0)
		var off := prng.randf_range(2.7, 3.7) * (1.0 if prng.randf() < 0.5 else -1.0)
		var yaw := prng.randf() * TAU
		if roll > 0.42:
			continue
		var p := c + (Vector3(off, 0.0, jitter) if along_z else Vector3(jitter, 0.0, off))
		if roll < 0.14:
			for k in 2:
				Props.place(self, "Barrel_01", p + Vector3(k * 0.62, 0.0, prng.randf_range(-0.1, 0.1)), prng.randf() * TAU, 1.0, false)
		elif roll < 0.26:
			for k in 2:
				var tyre := Props.place(self, "old_tyre", p + Vector3(0.0, 0.08 + k * 0.17, 0.0), yaw, 1.0, false)
				tyre.rotation.x = PI * 0.5
		else:
			for k in 3:
				Props.place(self, "trashbag", p + Vector3(prng.randf_range(-0.5, 0.5), 0.0, prng.randf_range(-0.5, 0.5)), prng.randf() * TAU, prng.randf_range(0.85, 1.2), false)


func _add_lamp(p: Vector3, poles: Array, cones: Array) -> void:
	lamp_spots.append(p)
	poles.append(Transform3D(Basis(), p + Vector3(0, 2.5, 0)))
	cones.append(Transform3D(Basis(), p + Vector3(0, 2.7, 0)))


# ───────────────────────── manzanas ─────────────────────────

func _block(r: Rect2, pad: float = 0.0) -> void:
	grid.block_rect(Rect2(r.position + Vector2(position.x, position.z), r.size), pad)


func _cover(r: Rect2) -> void:
	Game.cover_rects.append(Rect2(r.position + Vector2(position.x, position.z), r.size))


func _footprint(r: Rect2) -> void:
	buildings.append(Rect2(r.position + Vector2(position.x, position.z), r.size))
	building_polys.append(PackedVector2Array([r.position + Vector2(position.x, position.z), Vector2(r.end.x, r.position.y) + Vector2(position.x, position.z),
		r.end + Vector2(position.x, position.z), Vector2(r.position.x, r.end.y) + Vector2(position.x, position.z)]))


func _block_poly(pts: PackedVector2Array) -> void:
	for q in Geometry2D.offset_polygon(pts, 1.0):
		grid.block_polygon(q)


func _speaker(p: Vector3) -> void:
	speakers.append(p + position)
	_speaker_pole(p)


func _house(cx: float, cz: float, w: float, d: float, h: float, col: Color) -> void:
	var wall_xf := Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(cx, h * 0.5, cz))
	if int(absf(cx) * 3.0 + absf(cz) * 5.0) % 3 == 0:
		_brick_xf.append(wall_xf)
		_brick_col.append(col.lerp(Color(0.8, 0.78, 0.76), 0.6))
	else:
		_wall_xf.append(wall_xf)
		_wall_col.append(col)
	_roof_xf.append(Transform3D(Basis.from_scale(Vector3(w + 0.5, 0.25, d + 0.5)), Vector3(cx, h + 0.12, cz)))
	_collider(cx, cz, w, d, h + 0.4)
	_footprint(Rect2(cx - w * 0.5, cz - d * 0.5, w, d))
	_block(Rect2(cx - w * 0.5, cz - d * 0.5, w, d), 0.5)
	var fz := cz + d * 0.5                       # frente (el que mira a +Z)
	var door_x := cx + (-1.0 if rng.randf() < 0.5 else 1.0) * w * 0.22
	_facade_details(cx, fz, w, h, door_x)
	for k in 2:
		var wx := cx + (float(k) - 0.5) * w * 0.5
		if absf(wx - door_x) < 1.3:
			continue                                # no se pisa con la puerta
		if rng.randf() < 0.6:
			_win_xf.append(Transform3D(Basis(), Vector3(wx, 1.7, fz + 0.02)))
		_frame_xf.append(Transform3D(Basis(), Vector3(wx, 1.7, fz)))
		_glass_xf.append(Transform3D(Basis(), Vector3(wx, 1.7, fz)))
		_sill_xf.append(Transform3D(Basis(), Vector3(wx, 1.28, fz + 0.1)))
	if rng.randf() < 0.18:
		var p: Array = POSTERS[rng.randi() % POSTERS.size()]
		Mk.text(self, str(p[0]), Vector3(cx, 2.5, cz + d * 0.5 + 0.06), 34, p[1], 0.007)


## Puerta con umbral, farol de pared y, a veces, un aire acondicionado: lo que se ve al caminar por la vereda.
func _facade_details(cx: float, fz: float, w: float, h: float, door_x: float) -> void:
	var tones := [Color(0.16, 0.1, 0.07), Color(0.12, 0.15, 0.14), Color(0.2, 0.17, 0.12), Color(0.08, 0.1, 0.16)]
	_door_xf.append(Transform3D(Basis.from_scale(Vector3(1.0, 2.1, 0.1)), Vector3(door_x, 1.05, fz + 0.03)))
	_door_col.append(tones[rng.randi() % tones.size()])
	_door_xf.append(Transform3D(Basis.from_scale(Vector3(1.5, 0.14, 0.55)), Vector3(door_x, 0.07, fz + 0.27)))      # umbral
	_door_col.append(Color(0.34, 0.33, 0.31))
	_wlamp_xf.append(Transform3D(Basis(), Vector3(door_x + 0.8, 2.3, fz + 0.1)))
	if rng.randf() < 0.3 and h > 3.2:
		_ac_xf.append(Transform3D(Basis(), Vector3(door_x + (-1.0 if rng.randf() < 0.5 else 1.0) * w * 0.3, h - 0.7, fz + 0.2)))


## Tinglado abierto: te oculta de lo aéreo (drones y satélite).
func _shed(c: Vector2, w: float, d: float) -> void:
	var rust := Mk.pbr("Rust004", Color(0.85, 0.8, 0.78), 1.6, 1.0, 1.0)
	Mk.box(self, Vector3(w, 0.14, d), Vector3(c.x, 3.0, c.y), rust)
	var post := Mk.mat(Color(0.2, 0.2, 0.22), 0.7)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			Mk.box(self, Vector3(0.14, 3.0, 0.14), Vector3(c.x + sx * (w * 0.5 - 0.2), 1.5, c.y + sz * (d * 0.5 - 0.2)), post)
	_cover(Rect2(c.x - w * 0.5, c.y - d * 0.5, w, d))


func _tree(c: Vector2) -> void:
	if _tree_xf.is_empty():
		for i in TreeFactory.COUNT:
			_tree_xf.append([])
	var variant := TreeFactory.pick(rng.randf())
	var yaw := rng.randf() * TAU
	var k := rng.randf_range(0.85, 1.2)
	(_tree_xf[variant] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(k, k * rng.randf_range(0.92, 1.1), k)), Vector3(c.x, 0.0, c.y)))
	_collider(c.x, c.y, 0.6, 0.6, 3.0)
	_cover(Rect2(c.x - 2.4, c.y - 2.4, 4.8, 4.8))
	_block(Rect2(c.x - 0.4, c.y - 0.4, 0.8, 0.8), 0.3)


func _yard(c: Vector2) -> void:
	var roll := rng.randf()
	if roll < 0.35:
		_scav(Vector3(c.x + rng.randf_range(-2.0, 2.0), 0.0, c.y + rng.randf_range(-2.0, 2.0)))
	elif roll < 0.55:
		_hideout(Vector3(c.x + rng.randf_range(-2.0, 2.0), 0.0, c.y + rng.randf_range(-2.0, 2.0)))
	elif roll < 0.8:
		Mk.box(self, Vector3(1.4, 0.9, 1.0), Vector3(c.x, 0.45, c.y), Mk.mat(Color(0.3, 0.26, 0.2), 0.9))


func _scav(p: Vector3) -> void:
	Mk.box(self, Vector3(1.1, 0.8, 0.8), p + Vector3(0, 0.4, 0), Mk.mat(Color(0.45, 0.33, 0.18), 0.8, 0.0, 0.2))
	_collider(p.x, p.z, 1.1, 0.8, 0.8)
	_poi("scav", p + Vector3(0, 0, 1.0), "", "Revolver cajones", Color(0.95, 0.85, 0.35), 2.2, false)


func _hideout(p: Vector3) -> void:
	Mk.box(self, Vector3(1.9, 1.3, 1.0), p + Vector3(0, 0.65, 0), Mk.pbr("Metal032", Color(0.3, 0.55, 0.42), 1.4, 1.2, 1.0))
	_collider(p.x, p.z, 1.9, 1.0, 1.3)
	_poi("hide", p + Vector3(0, 0, 1.1), "", "Esconderte en el contenedor", Color(0.4, 0.9, 0.7), 2.0, false)


func _wreck(p: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = yaw
	add_child(n)
	# Auto tapado con una lona (modelo real, base 0,3 m bajo su origen); si falta, la carrocería de cajas.
	if Props.place(n, "covered_car", Vector3(0, 0.3, 0), 0.0, 0.92) == null:
		var rust := Mk.pbr("Rust004", Color(0.7, 0.62, 0.58), 1.2, 1.0, 1.0)
		Mk.box(n, Vector3(1.8, 0.7, 4.0), Vector3(0, 0.55, 0), rust)
		Mk.box(n, Vector3(1.6, 0.6, 2.0), Vector3(0, 1.15, -0.2), rust)
	_collider(p.x, p.z, 1.9 if absf(sin(yaw)) < 0.5 else 4.0, 4.0 if absf(sin(yaw)) < 0.5 else 1.9, 1.5)
	var half := Vector2(1.0, 2.1) if absf(sin(yaw)) < 0.5 else Vector2(2.1, 1.0)
	_block(Rect2(p.x - half.x, p.z - half.y, half.x * 2.0, half.y * 2.0), 0.2)


# ───────────────────────── manzanas especiales ─────────────────────────

func _base() -> void:
	var c := Vector2(-40.0, 34.0)
	_house(c.x, c.y, 16.0, 10.0, 4.6, Color(0.36, 0.34, 0.31))
	Mk.text(self, "CLUB SIN NOMBRE", Vector3(c.x, 3.4, c.y + 5.1), 56, Color(0.8, 0.75, 0.6), 0.012)
	Mk.box(self, Vector3(3.2, 0.06, 2.6), Vector3(c.x, 0.1, 41.7), Mk.mat(Color(0.02, 0.02, 0.025), 1.0))   # escalera al sótano
	for sx in [-1.6, 1.6]:
		Mk.box(self, Vector3(0.08, 0.9, 2.6), Vector3(c.x + sx, 0.5, 41.7), Mk.mat(Color(0.25, 0.25, 0.27), 0.6, 0.0, 0.5))
	_poi("base", Vector3(c.x, 0.0, 43.4), "SÓTANO · LUCÍA", "Bajar al sótano", Color(1.0, 0.7, 0.3), 3.0)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(c.x, 2.2, 43.0)
	lamp.light_color = Color(1.0, 0.65, 0.3)
	lamp.light_energy = 1.4
	lamp.omni_range = 9.0
	add_child(lamp)
	_hideout(Vector3(-46.0, 0.0, 49.0))
	_scav(Vector3(-34.0, 0.0, 49.0))


func _farmacia() -> void:
	var c := Vector2(0.0, 34.0)
	_house(c.x, c.y, 14.0, 9.0, 4.2, Color(0.3, 0.34, 0.36))
	Mk.text(self, "FARMACIA", Vector3(c.x, 3.5, c.y + 4.6), 80, Color(0.3, 1.0, 0.55), 0.014)
	Mk.box(self, Vector3(3.2, 2.4, 0.12), Vector3(c.x, 1.2, c.y + 4.56), Mk.mat(Color(0.2, 0.21, 0.23), 0.5, 0.0, 0.7))   # persiana
	_poi("farmacia", Vector3(c.x, 0.0, 40.4), "", "Revisar la farmacia", Color(0.3, 1.0, 0.55), 3.0)
	_hideout(Vector3(-11.0, 0.0, 46.0))
	_scav(Vector3(11.0, 0.0, 45.0))
	_wreck(Vector3(-6.0, 0.0, 48.5), PI * 0.5)


func _quiosco() -> void:
	var white := Mk.mat(Color(0.72, 0.8, 0.86), 0.5, 0.0, 0.25)
	Mk.box(self, Vector3(6.0, 3.4, 4.0), Vector3(40, 1.7, -5), white)
	_collider(40, -5, 6.0, 4.0, 3.4)
	_footprint(Rect2(37, -7, 6, 4))
	_block(Rect2(37, -7, 6, 4), 0.5)
	Mk.text(self, "CENTRO DE SELLADO", Vector3(40, 4.3, -2.9), 62, Color(0.35, 0.95, 1.0), 0.012)
	Mk.text(self, "RACIÓN COMPLETA GRATIS", Vector3(40, 2.6, -2.9), 38, Color(0.04, 0.22, 0.3), 0.009)
	var cy := Mk.mat(Color(0.3, 0.95, 1.0), 0.3, 2.5)
	for sx in [-1.6, 1.6]:
		Mk.box(self, Vector3(0.2, 3.0, 0.2), Vector3(40 + sx, 1.5, 0.5), cy)
	Mk.box(self, Vector3(3.4, 0.2, 0.2), Vector3(40, 3.0, 0.5), cy)        # arco escáner
	var light := OmniLight3D.new()
	light.position = Vector3(40, 3.0, 0.0)
	light.light_color = Color(0.45, 0.95, 1.0)
	light.light_energy = 0.7
	light.omni_range = 14.0
	add_child(light)
	# La fila de gente esperando su Sello
	for i in 6:
		_queue_person(Vector3(34.0 + i * 1.5, 0.0, 6.0 + sin(i * 1.7) * 0.3))
	_poi("quiosco", Vector3(40, 0.0, 2.5), "", "Acercarte al Centro de Sellado", Color(0.35, 0.95, 1.0), 3.2)
	_speaker(Vector3(44, 0, 3))
	_scav(Vector3(46.0, 0.0, 9.5))


func _queue_person(p: Vector3) -> void:
	var skins := [Color(0.78, 0.62, 0.52), Color(0.66, 0.5, 0.4), Color(0.55, 0.4, 0.32), Color(0.85, 0.7, 0.6), Color(0.42, 0.3, 0.24)]
	var hairs := [Color(0.08, 0.06, 0.05), Color(0.2, 0.13, 0.09), Color(0.4, 0.3, 0.2), Color(0.6, 0.6, 0.62), Color(0.05, 0.05, 0.06)]
	var cloths := [Color(0.3, 0.32, 0.4), Color(0.42, 0.26, 0.22), Color(0.22, 0.33, 0.3), Color(0.5, 0.45, 0.32), Color(0.28, 0.22, 0.3), Color(0.35, 0.36, 0.38)]
	var female := rng.randf() < 0.5
	var person := Person.new()
	person.position = p
	person.rotation.y = PI * 0.5 + rng.randf_range(-0.12, 0.12)       # miran hacia el arco del escáner
	add_child(person)
	var styles: Array = ["short", "long", "bun", "short"] if female else ["short", "cap", "short"]
	person.build({
		"female": female, "skin": skins[rng.randi() % skins.size()], "hair": hairs[rng.randi() % hairs.size()],
		"hair_style": styles[rng.randi() % styles.size()],
		"beard": not female and rng.randf() < 0.25, "cloth": cloths[rng.randi() % cloths.size()],
		"pants": [Color(0.12, 0.13, 0.18), Color(0.2, 0.2, 0.22), Color(0.26, 0.22, 0.17)][rng.randi() % 3],
		"jacket": rng.randf() < 0.5, "phone": rng.randf() < 0.5, "height": rng.randf_range(0.92, 1.03) * (0.95 if female else 1.0)})


func _comedor() -> void:
	_house(-40.0, -9.0, 13.0, 7.0, 3.4, Color(0.42, 0.34, 0.24))
	Mk.text(self, "MERENDERO LOS PIBES", Vector3(-40, 2.7, -5.4), 48, Color(1.0, 0.85, 0.5), 0.011)
	_shed(Vector2(-40.0, 2.0), 14.0, 6.0)
	for i in 3:
		Mk.box(self, Vector3(3.6, 0.8, 0.8), Vector3(-45.0 + i * 5.0, 0.4, 2.0), Mk.mat(Color(0.35, 0.25, 0.17), 0.9))
	_poi("comedor", Vector3(-40, 0.0, 5.6), "MERENDERO", "Hablar en el merendero", Color(1.0, 0.85, 0.5), 3.2)
	_hideout(Vector3(-44.0, 0.0, 9.0))


func _plaza(r: Rect2) -> void:
	var c := r.get_center()
	for i in 10:
		var a := TAU * float(i) / 10.0
		_tree(Vector2(c.x + cos(a) * 11.0, c.y + sin(a) * 9.0))
	for a in [-1.0, 1.0]:
		_tree(Vector2(c.x + a * 5.0, c.y - 6.0))
	Mk.cyl(self, 2.4, 2.6, 0.5, Vector3(c.x, 0.3, c.y), Mk.mat(Color(0.25, 0.25, 0.27), 0.8))      # fuente seca
	Mk.cyl(self, 0.4, 0.5, 1.6, Vector3(c.x, 1.0, c.y), Mk.mat(Color(0.22, 0.22, 0.24), 0.8))
	_collider(c.x, c.y, 5.0, 5.0, 1.0)
	_block(Rect2(c.x - 2.6, c.y - 2.6, 5.2, 5.2), 0.2)
	for bx in [-5.0, 5.0]:
		Mk.box(self, Vector3(2.0, 0.5, 0.6), Vector3(c.x + bx, 0.3, c.y + 4.0), Mk.mat(Color(0.3, 0.22, 0.15), 0.9))
	_speaker(Vector3(c.x, 0.0, c.y + 2.5))
	_hideout(Vector3(c.x - 13.0, 0.0, c.y + 8.0))
	_scav(Vector3(c.x + 13.0, 0.0, c.y + 8.0))


func _trueque() -> void:
	var rust := Mk.mat(Color(0.4, 0.28, 0.2), 0.85, 0.0, 0.3)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var p := Vector2(-40.0 + cos(a) * 8.0, -44.0 + sin(a) * 7.0)
		_house(p.x, p.y, rng.randf_range(3.2, 4.4), rng.randf_range(3.0, 4.2), 2.4, Color(0.36, 0.26, 0.2))
	_shed(Vector2(-46.0, -38.0), 6.0, 4.0)
	_shed(Vector2(-34.0, -38.0), 6.0, 4.0)
	Mk.cyl(self, 0.5, 0.6, 0.7, Vector3(-40, 0.45, -44), Mk.mat(Color(0.1, 0.08, 0.07), 1.0))
	Mk.ball(self, 0.4, Vector3(-40, 0.9, -44), Mk.mat(Color(1.0, 0.5, 0.15), 0.5, 4.0))
	var fire := OmniLight3D.new()
	fire.position = Vector3(-40, 1.2, -44)
	fire.light_color = Color(1.0, 0.55, 0.2)
	fire.light_energy = 1.8
	fire.omni_range = 11.0
	add_child(fire)
	var tw := create_tween().set_loops()
	tw.tween_property(fire, "light_energy", 2.4, 0.18)
	tw.tween_property(fire, "light_energy", 1.4, 0.23)
	tw.tween_property(fire, "light_energy", 2.1, 0.15)
	_poi("trueque", Vector3(-40, 0.0, -39.5), "EL TRUEQUE", "Comerciar con los cartoneros", Color(1.0, 0.6, 0.25), 3.4)
	_hideout(Vector3(-44.0, 0.0, -31.0))


func _capilla() -> void:
	_house(40.0, 34.0, 8.0, 7.0, 3.5, Color(0.33, 0.3, 0.27))
	Mk.text(self, "Casa de Don Ernesto", Vector3(40, 2.5, 37.55), 30, Color(0.75, 0.7, 0.6), 0.007)
	var candle := OmniLight3D.new()
	candle.position = Vector3(40, 1.6, 38.6)
	candle.light_color = Color(1.0, 0.75, 0.35)
	candle.light_energy = 0.7
	candle.omni_range = 6.0
	add_child(candle)
	_poi("capilla", Vector3(40, 0.0, 39.8), "CASA DE ERNESTO", "Entrar sin hacer ruido", Color(1.0, 0.85, 0.4), 3.0)
	_hideout(Vector3(46.0, 0.0, 42.0))


func _control() -> void:
	_house(40.0, -44.0, 12.0, 7.0, 3.8, Color(0.25, 0.28, 0.32))
	Mk.text(self, "PUESTO DE CONTROL 7", Vector3(40, 3.0, -40.4), 40, Color(1.0, 0.9, 0.4), 0.01)


## Barrera y arco de escaneo al comienzo del puente (sobre la orilla real, ver `bridge_x` y `bridge_z`).
func _checkpoint() -> void:
	var bx := bridge_x
	var bz := bridge_z
	var stripe := Mk.mat(Color(0.9, 0.3, 0.15), 0.7, 0.4)
	Mk.box(self, Vector3(7.0, 0.22, 0.22), Vector3(bx, 1.0, bz + 3.5), stripe)
	for sx in [-3.5, 3.5]:
		Mk.box(self, Vector3(0.4, 1.2, 0.4), Vector3(bx + sx, 0.6, bz + 3.5), Mk.mat(Color(0.2, 0.2, 0.22), 0.6))
	var cy := Mk.mat(Color(0.3, 0.95, 1.0), 0.3, 2.5)
	for sx in [-3.2, 3.2]:
		Mk.box(self, Vector3(0.3, 4.2, 0.3), Vector3(bx + sx, 2.1, bz), Mk.mat(Color(0.16, 0.17, 0.19), 0.5, 0.0, 0.6))
	Mk.box(self, Vector3(6.8, 0.35, 0.35), Vector3(bx, 4.2, bz), cy)
	Mk.text(self, "PUENTE DE LA CONCORDIA", Vector3(bx, 5.4, bz), 56, Color(0.35, 0.95, 1.0), 0.011)
	Mk.text(self, "SOLO CON SELLO", Vector3(bx, 4.7, bz), 34, Color(1.0, 0.4, 0.3), 0.009)
	_poi("puente", Vector3(bx, 0.0, bz - 6.0), "RUTA DEL REMANENTE", "Cruzar el puente", Color(0.6, 1.0, 0.6), 3.0)
	_speaker(Vector3(bx + 6.0, 0.0, bz + 8.0))
	Sfx.loop_at(self, "hum", Vector3(bx + 6.0, 5.2, bz + 8.0), -22.0, 18.0)


## Los personajes con los que se puede hablar. Cada uno tiene su propio aspecto, su voz y su lugar.
func _npcs(old_block: Rect2) -> void:
	var cast := [
		["nina", "Nina «Cero»", Color(0.45, 0.95, 0.7), Vector3(-36.4, 0.0, 45.6), PI * 0.8, {
			"female": true, "skin": Color(0.72, 0.56, 0.46), "hair": Color(0.07, 0.05, 0.06), "hair_style": "long",
			"cloth": Color(0.12, 0.2, 0.16), "pants": Color(0.1, 0.1, 0.14), "height": 0.96}],
		["ernesto", "Don Ernesto", Color(1.0, 0.85, 0.4), Vector3(41.6, 0.0, 41.2), PI * 0.9, {
			"skin": Color(0.74, 0.6, 0.5), "hair": Color(0.72, 0.72, 0.74), "beard": true, "hair_style": "short",
			"cloth": Color(0.32, 0.23, 0.15), "pants": Color(0.2, 0.2, 0.22), "height": 0.95}],
		["rosa", "Hermana Rosa", Color(1.0, 0.85, 0.5), Vector3(-37.6, 0.0, 0.2), PI, {
			"female": true, "skin": Color(0.7, 0.55, 0.45), "hair": Color(0.2, 0.14, 0.11), "hair_style": "bun",
			"cloth": Color(0.5, 0.26, 0.22), "apron": true, "pants": Color(0.18, 0.15, 0.14), "height": 0.93}],
		["chiqui", "Chiqui", Color(1.0, 0.6, 0.25), Vector3(-37.4, 0.0, -41.6), PI * 1.2, {
			"skin": Color(0.68, 0.5, 0.4), "hair": Color(0.12, 0.08, 0.06), "hair_style": "cap", "head": 1.18,
			"cloth": Color(0.55, 0.5, 0.16), "pants": Color(0.15, 0.2, 0.3), "height": 0.64}],
		["profeta", "Profeta Varga", Color(0.35, 0.95, 1.0), Vector3(3.8, 0.0, -2.0), PI * 0.5, {
			"skin": Color(0.8, 0.66, 0.56), "hair": Color(0.82, 0.83, 0.86), "hair_style": "short", "robe": true,
			"cloth": Color(0.9, 0.9, 0.93), "height": 1.04}],
	]
	for c in cast:
		var pos: Vector3 = c[3]
		if not old_block.has_point(Vector2(pos.x, pos.z)):
			continue
		var person := Person.new()
		person.position = pos
		person.rotation.y = float(c[4])
		add_child(person)
		person.build(c[5])
		person.talk_key = ""
		_collider(pos.x, pos.z, 0.6, 0.6, 1.8)
		var poi := _poi("npc_" + str(c[0]), pos, "", "Hablar con %s" % str(c[1]), c[2], 3.0, false)
		poi.marker = false
		poi.set_meta("person", person)
		poi.set_meta("display", str(c[1]))
		_block(Rect2(pos.x - 0.4, pos.z - 0.4, 0.8, 0.8), 0.3)


## Fuentes de sonido fijas de un sitio: se oyen a medida que te acercás. Los volúmenes son bajos a propósito.
func _sound_sources(old_block: Rect2) -> void:
	var fixed := [
		["neon", Vector3(40, 3.3, 0.0), -9.0, 22.0, 1.0],               # Centro de Sellado
		["neon", Vector3(0, 3.5, 40.0), -13.0, 16.0, 1.0],              # Farmacia
		["radio", Vector3(-40, 1.8, -5.0), -12.0, 20.0, 2.5],           # Merendero
		["generator", Vector3(-31.6, 0.7, 34.0), -9.0, 20.0, 1.0],      # Club: el generador
		["radio", Vector3(40, 2.0, -40.0), -15.0, 18.0, 2.5],           # Puesto de control
	]
	for e in fixed:
		var p: Vector3 = e[1]
		if old_block.has_point(Vector2(p.x, p.z)):
			Sfx.loop_at(self, str(e[0]), p, float(e[2]), float(e[3]), float(e[4]))
	for sp in speakers:
		if sp.x - position.x >= old_block.position.x and sp.x - position.x <= old_block.end.x and sp.z - position.z >= old_block.position.y and sp.z - position.z <= old_block.end.y:
			Sfx.loop_at(self, "hum", sp - position + Vector3(0, 5.2, 0), -22.0, 18.0)       # el altavoz, siempre encendido


func _speaker_pole(p: Vector3) -> void:
	Mk.cyl(self, 0.08, 0.1, 5.2, p + Vector3(0, 2.6, 0), Mk.mat(Color(0.15, 0.15, 0.17), 0.6, 0.0, 0.5))
	if Props.place(self, "Megaphone_01", p + Vector3(0, 5.3, 0), PI * 0.5, 2.4) == null:
		var horn := Mk.cyl(self, 0.5, 0.12, 0.7, p + Vector3(0, 5.3, 0), Mk.mat(Color(0.7, 0.72, 0.78), 0.4, 0.0, 0.5))
		horn.rotation_degrees.x = 90.0


# ───────────────────────── utilidades ─────────────────────────

func _poi(where: String, pos: Vector3, label: String, prompt: String, color: Color, reach: float = 2.8, show_label: bool = true) -> Poi:
	var p := Poi.new()
	p.position = pos
	add_child(p)
	p.setup(where, label, prompt, color, reach, show_label)
	pois.append(p)
	return p


func _collider(cx: float, cz: float, w: float, d: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, d)
	cs.shape = bs
	cs.position = Vector3(cx, h * 0.5, cz)
	_body.add_child(cs)


## Pared invisible entre dos esquinas (x0, z0) → (x1, z1).
func _wall(x0: float, z0: float, x1: float, z1: float) -> void:
	_collider((x0 + x1) * 0.5, (z0 + z1) * 0.5, absf(x1 - x0), absf(z1 - z0), 5.0)


func _unit_box() -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	return bm


func _mm(mesh: Mesh, xforms: Array, colors: Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mi


## Vuelca las casas acumuladas en tres MultiMesh (paredes, techos, ventanas).
func _flush() -> void:
	# Paredes enlucidas (concreto tintado por la paleta), ladrillo a la vista y techos: texturas PBR reales.
	var plaster := Mk.pbr("Concrete034", Color.WHITE, 2.4, 1.3, 1.0)
	plaster.vertex_color_use_as_albedo = true
	_mm(_unit_box(), _wall_xf, _wall_col, plaster)
	var brick := Mk.pbr("Bricks076A", Color.WHITE, 2.0, 1.2, 1.0)
	brick.vertex_color_use_as_albedo = true
	_mm(_unit_box(), _brick_xf, _brick_col, brick)
	_mm(_unit_box(), _roof_xf, [], Mk.pbr("Concrete034", Color(0.3, 0.3, 0.33), 2.0, 1.0, 1.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.7)
	var win := StandardMaterial3D.new()
	win.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win.albedo_color = Color(1.0, 0.78, 0.4)
	night_nodes.append(_mm(quad, _win_xf, [], win))
	for v in _tree_xf.size():
		if not (_tree_xf[v] as Array).is_empty():
			_mm(TreeFactory.mesh(v), _tree_xf[v], [], null)
	var door_box := BoxMesh.new()
	door_box.size = Vector3.ONE
	var door_mat := Mk.mat(Color.WHITE, 0.7, 0.0, 0.1)
	door_mat.vertex_color_use_as_albedo = true
	_mm(door_box, _door_xf, _door_col, door_mat)
	var frame_box := BoxMesh.new()
	frame_box.size = Vector3(1.1, 0.9, 0.02)
	_mm(frame_box, _frame_xf, [], Mk.mat(Color(0.7, 0.68, 0.62), 0.8))
	var glass_box := BoxMesh.new()
	glass_box.size = Vector3(0.9, 0.7, 0.03)
	_mm(glass_box, _glass_xf, [], Mk.mat(Color(0.05, 0.07, 0.09), 0.12, 0.0, 0.6))
	var sill_box := BoxMesh.new()
	sill_box.size = Vector3(1.25, 0.07, 0.22)
	_mm(sill_box, _sill_xf, [], Mk.mat(Color(0.5, 0.48, 0.45), 0.8))
	var ac_box := BoxMesh.new()
	ac_box.size = Vector3(0.75, 0.5, 0.38)
	_mm(ac_box, _ac_xf, [], Mk.mat(Color(0.78, 0.78, 0.76), 0.6, 0.0, 0.2))
	var wlamp_mesh := BoxMesh.new()
	wlamp_mesh.size = Vector3(0.14, 0.2, 0.12)
	var wlamp_mat := Mk.mat(Color(1.0, 0.82, 0.5), 0.4)
	wlamp_mat.emission_enabled = true
	wlamp_mat.emission = Color(1.0, 0.8, 0.45)
	wlamp_mat.emission_energy_multiplier = 0.0
	lamp_mats.append(wlamp_mat)
	_mm(wlamp_mesh, _wlamp_xf, [], wlamp_mat)
