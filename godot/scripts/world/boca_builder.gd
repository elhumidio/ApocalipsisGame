class_name BocaBuilder
extends RefCounted
## La Boca real: arma el suelo, el agua, las calles, los edificios y el mobiliario urbano a partir de
## res://data/boca_map.json (generado por tools/osm_to_map.mjs con datos de OpenStreetMap, © colaboradores de OSM, ODbL).
## Trabaja sobre un CityBuilder (`host`) y reusa sus MultiMesh, colisiones y grilla de caminos.

const MAP_PATH := "res://data/boca_map.json"
const HALF := 230.0                  # ventana jugable
const BIG := 290.0                   # el suelo llega hasta donde hay datos
const ROAD_W := {"secondary": 11.0, "secondary_link": 7.0, "residential": 8.0, "service": 4.0}
const LA_BOCA := [
	Color(0.22, 0.38, 0.62), Color(0.86, 0.70, 0.22), Color(0.72, 0.22, 0.18), Color(0.20, 0.50, 0.36),
	Color(0.88, 0.52, 0.22), Color(0.76, 0.60, 0.36), Color(0.80, 0.77, 0.70),
]

var host: CityBuilder
var data: Dictionary = {}
var water: Array[PackedVector2Array] = []
var land: Array[PackedVector2Array] = []
var roads: Array = []                # [a: Vector2, b: Vector2, ancho: float]
var lines: Array = []                # [PackedVector2Array, ancho: float]
var polys: Array[PackedVector2Array] = []      # edificios que quedaron en pie
var _bbs: Array[Rect2] = []
var _water_bb: Array[Rect2] = []
var _rng := RandomNumberGenerator.new()
var _bh := {}                        # celda de 40 m -> índices de edificios
var _rh := {}                        # celda de 40 m -> índices de tramos de calle
var _clears: Array[Rect2] = []


func _init(h: CityBuilder) -> void:
	host = h
	_rng.seed = 5150


# ───────────────────────── datos ─────────────────────────

func load_map() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if parsed is Dictionary:
		data = parsed
	var big := _rect_poly(Rect2(-BIG, -BIG, BIG * 2.0, BIG * 2.0))
	for w in data.get("water", []):
		var ring := _v2((w as Dictionary)["pts"])
		for p in Geometry2D.intersect_polygons(ring, big):
			water.append(p)
			_water_bb.append(_bbox(p))
		for p in Geometry2D.clip_polygons(big, ring):
			land.append(p)
	for s in data.get("streets", []):
		var sd: Dictionary = s
		var kind := str(sd["kind"])
		if kind == "footway" or kind == "pedestrian" or bool(sd.get("bridge", false)):
			continue
		var width: float = ROAD_W.get(kind, 6.0)
		var pts := _v2(sd["pts"])
		lines.append([pts, width])
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			if a.distance_to(b) < 0.5:
				continue
			roads.append([a, b, width])
			var idx := roads.size() - 1
			var n := int(a.distance_to(b) / 10.0) + 1
			for k in n + 1:
				_hash_add(_rh, a.lerp(b, float(k) / float(n)), idx)


static func _v2(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(Vector2(float((p as Array)[0]), float((p as Array)[1])))
	return out


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


static func _bbox(poly: PackedVector2Array) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	return Rect2(lo, hi - lo)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / 40.0), floori(p.y / 40.0))


static func _hash_add(h: Dictionary, p: Vector2, idx: int) -> void:
	var c := _cell(p)
	if not h.has(c):
		h[c] = []
	if not (h[c] as Array).has(idx):
		(h[c] as Array).append(idx)


func in_water(p: Vector2) -> bool:
	for i in water.size():
		if _water_bb[i].has_point(p) and Geometry2D.is_point_in_polygon(p, water[i]):
			return true
	return false


## Z de la orilla (primer punto de tierra yendo hacia el sur desde el agua) en una columna X.
func shore_z(x: float) -> float:
	var seen := false
	var z := -BIG + 10.0
	while z < 120.0:
		if in_water(Vector2(x, z)):
			seen = true
		elif seen:
			return z
		z += 1.0
	return -150.0


## Distancia libre hasta el borde de la calle más cercana (negativa si estás sobre la calzada).
func road_gap(p: Vector2) -> float:
	var best := 1.0e9
	var c := _cell(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Array = _rh.get(Vector2i(c.x + dx, c.y + dz), [])
			for idx in list:
				var r: Array = roads[idx]
				var q := Geometry2D.get_closest_point_to_segment(p, r[0], r[1])
				best = minf(best, p.distance_to(q) - float(r[2]) * 0.5)
	return best


func in_building(p: Vector2, skip: int = -1) -> bool:
	for idx in _bh.get(_cell(p), []):
		if idx != skip and _bbs[idx].has_point(p) and Geometry2D.is_point_in_polygon(p, polys[idx]):
			return true
	return false


func _free_spot(p: Vector2) -> bool:
	if absf(p.x) > HALF - 3.0 or absf(p.y) > HALF - 3.0 or in_water(p) or in_building(p):
		return false
	for r in _clears:
		if r.has_point(p):
			return false
	return true


# ───────────────────────── construcción ─────────────────────────

func build(clears: Array[Rect2]) -> void:
	_clears = clears
	host.water_polys.clear()
	for w in water:
		for q in Geometry2D.intersect_polygons(w, _rect_poly(Rect2(-HALF, -HALF, HALF * 2.0, HALF * 2.0))):
			host.water_polys.append(q)
	_terrain()
	_road_meshes()
	_rails()
	_buildings()
	_furniture()
	_details()
	_signs()
	_bridge()
	_walls()
	_grid_water()


func _tris(st: SurfaceTool, poly: PackedVector2Array, y: float, uv_scale: float = 0.0) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in idx.size():
		var p := poly[idx[k]]
		st.set_normal(Vector3.UP)
		if uv_scale > 0.0:
			st.set_uv(p * uv_scale)
		st.add_vertex(Vector3(p.x, y, p.y))


func _terrain() -> void:
	# Tierra
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poly in land:
		_tris(st, poly, 0.0)
	var ground := MeshInstance3D.new()
	ground.mesh = st.commit()
	var paving := Mk.pbr("PavingStones070", Color(0.62, 0.62, 0.65), 2.4, 1.0, 0.9)
	paving.cull_mode = BaseMaterial3D.CULL_DISABLED
	ground.material_override = paving
	host.add_child(ground)
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	host._body.add_child(floor_shape)
	# Agua (por debajo del nivel de la calle, con el muelle a la vista)
	var sh := Shader.new()
	sh.code = CityBuilder.WATER_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	var wt := SurfaceTool.new()
	wt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for poly in water:
		_tris(wt, poly, -0.4, 1.0 / 60.0)
	var wm := MeshInstance3D.new()
	wm.mesh = wt.commit()
	wm.material_override = sm
	host.add_child(wm)
	# Más allá de los datos: tierra a los costados y al sur, agua al norte
	var far_ground := Mk.pbr("Concrete034", Color(0.3, 0.3, 0.32), 3.0, 1.0, 1.0)
	for c in [[Vector3(-590.0, -0.03, 0.0), Vector2(600.0, 1800.0)], [Vector3(590.0, -0.03, 0.0), Vector2(600.0, 1800.0)],
			[Vector3(0.0, -0.03, 590.0), Vector2(580.0, 600.0)]]:
		var pm := PlaneMesh.new()
		pm.size = c[1]
		var mi := MeshInstance3D.new()
		mi.mesh = pm
		mi.material_override = far_ground
		mi.position = c[0]
		host.add_child(mi)
	var north := PlaneMesh.new()
	north.size = Vector2(1780.0, 600.0)
	var nm := MeshInstance3D.new()
	nm.mesh = north
	nm.material_override = sm
	nm.position = Vector3(0.0, -0.4, -590.0)
	host.add_child(nm)
	# Costa lejana ("Zona Verde"): limpia, oscura y brillante
	Mk.box(host, Vector3(1780.0, 0.1, 80.0), Vector3(0.0, -0.05, -330.0), Mk.mat(Color(0.11, 0.12, 0.14), 0.4, 0.0, 0.2))


func _road_meshes() -> void:
	var asphalt := Mk.pbr("Asphalt026C", Color(0.55, 0.56, 0.6), 3.0, 1.0, 0.7)
	var xf: Array = []
	var dashes: Array = []
	for r in roads:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var w: float = r[2]
		var d := b - a
		var ln := d.length()
		var yaw := atan2(-d.y, d.x)
		var mid := (a + b) * 0.5
		xf.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(ln + 2.0, 0.02, w)), Vector3(mid.x, 0.01, mid.y)))
		if w >= 8.0 and ln > 10.0:
			var t := 3.0
			while t < ln - 3.0:
				var p := a + d / ln * t
				dashes.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1.8, 0.02, 0.18)), Vector3(p.x, 0.022, p.y)))
				t += 5.0
	host._mm(host._unit_box(), xf, [], asphalt)
	host._mm(host._unit_box(), dashes, [], Mk.mat(Color(0.55, 0.5, 0.25), 0.9))


func _rails() -> void:
	var ballast: Array = []
	var rails: Array = []
	for line in data.get("rail", []):
		var pts := _v2(line)
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			if absf(a.x) > BIG or absf(a.y) > BIG or in_water(a) or in_water(b):
				continue
			var d := b - a
			var ln := d.length()
			if ln < 0.5:
				continue
			var yaw := atan2(-d.y, d.x)
			var mid := (a + b) * 0.5
			var nrm := Vector2(-d.y, d.x) / ln
			ballast.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(ln + 0.4, 0.06, 4.4)), Vector3(mid.x, 0.03, mid.y)))
			for s: float in [-0.72, 0.72]:
				var p := mid + nrm * s
				rails.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(ln + 0.4, 0.14, 0.08)), Vector3(p.x, 0.13, p.y)))
	host._mm(host._unit_box(), ballast, [], Mk.mat(Color(0.28, 0.27, 0.26), 0.95))
	host._mm(host._unit_box(), rails, [], Mk.mat(Color(0.35, 0.3, 0.28), 0.5, 0.0, 0.7))


func _buildings() -> void:
	var wall_mat := Mk.pbr("Concrete034", Color.WHITE, 6.0, 0.55, 1.0)
	wall_mat.vertex_color_use_as_albedo = true
	wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tin_mat := Mk.pbr("Metal032", Color.WHITE, 2.2, 1.5, 1.0)
	tin_mat.vertex_color_use_as_albedo = true
	tin_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roof_mat := Mk.pbr("Concrete034", Color(0.34, 0.34, 0.37), 2.0, 1.0, 1.0)
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var chunks := {}
	var tones := [Color(0.16, 0.1, 0.07), Color(0.12, 0.15, 0.14), Color(0.2, 0.17, 0.12), Color(0.08, 0.1, 0.16)]
	var window_x := 0
	var jobs: Array = []
	for raw in data.get("buildings", []):
		var bd: Dictionary = raw
		var pts := _v2(bd["pts"])
		if pts.size() < 3:
			continue
		var bb := _bbox(pts)
		if absf(bb.get_center().x) > BIG or absf(bb.get_center().y) > BIG:
			continue
		if _area(pts) < 8.0 or in_water(pts[0]) or in_water(bb.get_center()):
			continue
		var removed := false
		for r in _clears:
			if bb.intersects(r) and not Geometry2D.intersect_polygons(pts, _rect_poly(r)).is_empty():
				removed = true
				break
		if removed:
			continue
		if Geometry2D.is_polygon_clockwise(pts):
			pts.reverse()
		var area := _area(pts)
		var h := float(bd.get("h", 0.0))
		if h <= 0.0:
			if area > 1400.0:
				h = _rng.randf_range(7.0, 9.5)
			else:
				var roll := _rng.randf()
				h = (1.0 if roll < 0.35 else (2.0 if roll < 0.8 else 3.0)) * 3.1 + 0.3
		var tin := h < 8.0 and _rng.randf() < 0.28
		var col: Color
		if tin:
			col = LA_BOCA[_rng.randi() % 5]
		elif _rng.randf() < 0.35:
			col = (CityBuilder.PALETTE[_rng.randi() % CityBuilder.PALETTE.size()] as Color).lerp(Color(0.82, 0.78, 0.72), 0.3)
		else:
			col = (LA_BOCA[_rng.randi() % LA_BOCA.size()] as Color).lerp(Color(0.62, 0.6, 0.57), 0.22)
		var tone := _rng.randf_range(0.82, 1.08)
		col = Color(clampf(col.r * tone, 0.0, 1.0), clampf(col.g * tone, 0.0, 1.0), clampf(col.b * tone, 0.0, 1.0), 1.0)
		var idx := polys.size()
		polys.append(pts)
		_bbs.append(bb)
		var c0 := _cell(bb.position)
		var c1 := _cell(bb.end)
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				var hk := Vector2i(cx, cz)
				if not _bh.has(hk):
					_bh[hk] = []
				(_bh[hk] as Array).append(idx)
		var key := "%d,%d,%d" % [floori(bb.get_center().x / 100.0), floori(bb.get_center().y / 100.0), 1 if tin else 0]
		if not chunks.has(key):
			var sw := SurfaceTool.new()
			sw.begin(Mesh.PRIMITIVE_TRIANGLES)
			var sr := SurfaceTool.new()
			sr.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[key] = {"wall": sw, "roof": sr, "faces": PackedVector3Array(), "tin": tin}
		var ch: Dictionary = chunks[key]
		var cw: SurfaceTool = ch["wall"]
		var faces: PackedVector3Array = ch["faces"]
		var dark := col * 0.62
		dark.a = 1.0
		var n := pts.size()
		for i in n:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			var d := b - a
			var ln := d.length()
			if ln < 0.3:
				continue
			var nrm := Vector2(d.y, -d.x) / ln
			var nv := Vector3(nrm.x, 0.0, nrm.y)
			var ba := Vector3(a.x, -0.05, a.y)
			var ta := Vector3(a.x, h, a.y)
			var tb := Vector3(b.x, h, b.y)
			var bbv := Vector3(b.x, -0.05, b.y)
			var zb := Vector3(b.x, 0.9, b.y)
			var za := Vector3(a.x, 0.9, a.y)
			var low := col * 0.88
			low.a = 1.0
			var pa := Vector3(a.x, h + 0.55, a.y)
			var pb := Vector3(b.x, h + 0.55, b.y)
			var cap := col.lerp(Color(0.9, 0.88, 0.84), 0.35)
			for q in [[bbv, dark], [zb, dark], [za, dark], [bbv, dark], [za, dark], [ba, dark],
					[zb, low], [tb, col], [ta, col], [zb, low], [ta, col], [za, low],
					[tb, cap], [pb, cap], [pa, cap], [tb, cap], [pa, cap], [ta, cap]]:
				cw.set_normal(nv)
				cw.set_color(q[1])
				cw.add_vertex(q[0])
			faces.append_array(PackedVector3Array([bbv, tb, ta, bbv, ta, ba]))
			if ln >= 3.0 and h > 2.6:
				jobs.append([idx, a, d, ln, nrm, h])
		ch["faces"] = faces
		_tris_color(ch["roof"], pts, h, col.lerp(Color(0.3, 0.3, 0.33), 0.55))
		polys[idx] = pts
		host.buildings.append(bb)
		host.building_polys.append(pts)
		host._block_poly(pts)
	for j in jobs:
		window_x += _facade(j[0], j[1], j[2], j[3], j[4], j[5], tones)
	for key in chunks:
		var ch: Dictionary = chunks[key]
		var mesh := ArrayMesh.new()
		(ch["wall"] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(0, tin_mat if bool(ch["tin"]) else wall_mat)
		(ch["roof"] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(1, roof_mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		host.add_child(mi)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(ch["faces"])
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		host._body.add_child(cs)
	print("[BOCA] edificios=%d ventanas=%d" % [polys.size(), window_x])


func _tris_color(st: SurfaceTool, poly: PackedVector2Array, y: float, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in idx.size():
		var p := poly[idx[k]]
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.add_vertex(Vector3(p.x, y, p.y))


static func _area(pts: PackedVector2Array) -> float:
	var s := 0.0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		s += a.x * b.y - b.x * a.y
	return absf(s) * 0.5


## Ventanas, puerta y farol sobre una pared que da a la calle. Devuelve cuántas ventanas puso.
func _facade(idx: int, a: Vector2, d: Vector2, ln: float, nrm: Vector2, h: float, tones: Array) -> int:
	var mid := a + d * 0.5
	if road_gap(mid) > 9.0:
		return 0
	if _in_other(mid + nrm * 0.6, idx):
		return 0
	var yaw := atan2(nrm.x, nrm.y)
	var basis := Basis(Vector3.UP, yaw)
	var nv := Vector3(nrm.x, 0.0, nrm.y)
	var tg := Vector3(d.x, 0.0, d.y) / ln
	var count := int((ln - 0.8) / 3.0)
	if count < 1:
		return 0
	var door_i := _rng.randi() % count if _rng.randf() < 0.7 else -1
	var floors := maxi(1, int((h - 0.3) / 3.1))
	var placed := 0
	for k in count:
		var t := (float(k) + 0.5) / float(count)
		var p := a + d * t
		var base := Vector3(p.x, 0.0, p.y)
		if k == door_i:
			host._door_xf.append(Transform3D(basis * Basis.from_scale(Vector3(1.0, 2.1, 0.1)), base + nv * 0.03 + Vector3(0, 1.05, 0)))
			host._door_col.append(tones[_rng.randi() % tones.size()])
			host._door_xf.append(Transform3D(basis * Basis.from_scale(Vector3(1.5, 0.14, 0.55)), base + nv * 0.27 + Vector3(0, 0.07, 0)))
			host._door_col.append(Color(0.34, 0.33, 0.31))
			host._wlamp_xf.append(Transform3D(basis, base + tg * 0.8 + nv * 0.1 + Vector3(0, 2.3, 0)))
		for f in floors:
			if f == 0 and k == door_i:
				continue
			var y := 1.7 + 3.0 * float(f)
			if y + 0.5 > h:
				continue
			host._frame_xf.append(Transform3D(basis, base + nv * 0.04 + Vector3(0, y, 0)))
			host._glass_xf.append(Transform3D(basis, base + nv * 0.06 + Vector3(0, y, 0)))
			host._sill_xf.append(Transform3D(basis, base + nv * 0.12 + Vector3(0, y - 0.42, 0)))
			if _rng.randf() < 0.45:
				host._win_xf.append(Transform3D(basis, base + nv * 0.075 + Vector3(0, y, 0)))
			placed += 1
	return placed


func _in_other(p: Vector2, skip: int) -> bool:
	for i in _bh.get(_cell(p), []):
		if i != skip and i < polys.size() and _bbs[i].has_point(p) and Geometry2D.is_point_in_polygon(p, polys[i]):
			return true
	return false


# ───────────────────────── mobiliario urbano ─────────────────────────

func _furniture() -> void:
	var lamps: Array = []
	var samples: Array = []          # [posición, ¿corre a lo largo de Z?, ancho]
	for line in lines:
		var pts: PackedVector2Array = line[0]
		var w: float = line[1]
		if w < 7.0:
			continue
		var acc := 0.0
		var side := 1.0
		var next_lamp := 12.0
		var next_sample := 6.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var ln := d.length()
			if ln < 0.1:
				continue
			var dir := d / ln
			var nrm := Vector2(-dir.y, dir.x)
			while next_lamp < acc + ln:
				var p := a + dir * (next_lamp - acc) + nrm * side * (w * 0.5 + 1.0)
				if _free_spot(p):
					lamps.append(Vector3(p.x, 0.0, p.y))
				side = -side
				next_lamp += 24.0
			while next_sample < acc + ln:
				var sp := a + dir * (next_sample - acc)
				if _free_spot(sp):
					samples.append([sp, absf(dir.y) > absf(dir.x), w, dir])
				next_sample += 9.0
			acc += ln
	host.make_lamps(lamps)
	var slots: Array = []
	for s in samples:
		slots.append([Vector3((s[0] as Vector2).x, 0.0, (s[0] as Vector2).y), s[1]])
	host.street_props(slots)
	# Autos abandonados sobre el borde de las calles
	var picks: Array = samples.duplicate()
	var placed := 0
	for i in picks.size():
		var j := _rng.randi_range(i, picks.size() - 1)
		var tmp: Array = picks[i]
		picks[i] = picks[j]
		picks[j] = tmp
		var s: Array = picks[i]
		var along_z: bool = s[1]
		var off := (float(s[2]) * 0.5 - 1.7) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var sp: Vector2 = s[0]
		var p := sp + (Vector2(off, 0.0) if along_z else Vector2(0.0, off))
		if absf(p.x - host.bridge_x) < 9.0 and p.y < host.bridge_z + 20.0:
			continue
		if not _free_spot(p) or not _free_spot(p + Vector2(0, 2.5)) or not _free_spot(p - Vector2(0, 2.5)) or not _free_spot(p + Vector2(2.5, 0)) or not _free_spot(p - Vector2(2.5, 0)):
			continue
		host._wreck(Vector3(p.x, 0.0, p.y), 0.0 if along_z else PI * 0.5)
		placed += 1
		if placed >= 26:
			break
	# Árboles de vereda
	for s in samples:
		if _rng.randf() > 0.13:
			continue
		var sp: Vector2 = s[0]
		var dir: Vector2 = s[3]
		var nrm := Vector2(-dir.y, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var p := sp + nrm * (float(s[2]) * 0.5 + 1.6)
		if _free_spot(p):
			host._tree(p)
	# Parques y plazas
	for raw in data.get("parks", []):
		var pk := _v2((raw as Dictionary)["pts"])
		var bb := _bbox(pk)
		var area := _area(pk)
		if area < 120.0 or area > 9000.0 or absf(bb.get_center().x) > HALF or absf(bb.get_center().y) > HALF:
			continue
		var x := bb.position.x + 3.0
		while x < bb.end.x:
			var z := bb.position.y + 3.0
			while z < bb.end.y:
				var p := Vector2(x + _rng.randf_range(-2.0, 2.0), z + _rng.randf_range(-2.0, 2.0))
				if _rng.randf() < 0.6 and Geometry2D.is_point_in_polygon(p, pk) and _free_spot(p) and road_gap(p) > 2.0:
					host._tree(p)
				z += 9.0
			x += 9.0


func _bridge() -> void:
	var bx := host.bridge_x
	var z0 := host.bridge_z - 4.0                # la orilla
	var z1 := -BIG                               # la otra orilla
	var length := z0 - z1
	var zc := (z0 + z1) * 0.5
	var concrete := Mk.pbr("Concrete034", Color(0.6, 0.6, 0.64), 2.6, 1.2, 1.0)
	Mk.box(host, Vector3(8.0, 0.5, length), Vector3(bx, -0.25, zc), concrete)
	for sx in [-3.8, 3.8]:
		Mk.box(host, Vector3(0.3, 1.0, length), Vector3(bx + sx, 0.45, zc), concrete)
	var z := z0 - 20.0
	while z > z1:
		Mk.box(host, Vector3(6.0, 4.0, 1.4), Vector3(bx, -2.3, z), concrete)
		z -= 24.0
	host._collider(bx - 4.1, zc, 0.8, length, 5.0)
	host._collider(bx + 4.1, zc, 0.8, length, 5.0)
	host._collider(bx, z1 - 0.5, 9.0, 1.0, 5.0)


func _walls() -> void:
	var bx := host.bridge_x
	# Límites del mundo (con un hueco para el puente al norte)
	host._wall(-HALF - 2.0, -HALF - 2.0, bx - 4.5, -HALF)
	host._wall(bx + 4.5, -HALF - 2.0, HALF + 2.0, -HALF)
	host._wall(-HALF - 2.0, -HALF, -HALF, HALF + 2.0)
	host._wall(HALF, -HALF, HALF + 2.0, HALF + 2.0)
	host._wall(-HALF, HALF, HALF, HALF + 2.0)
	# Costa: pared invisible a lo largo del borde del agua (salvo donde arranca el puente)
	for poly in land:
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			if (absf(a.x - b.x) < 0.05 and absf(absf(a.x) - BIG) < 0.5) or (absf(a.y - b.y) < 0.05 and absf(absf(a.y) - BIG) < 0.5):
				continue
			var m := (a + b) * 0.5
			if absf(m.x) > HALF + 4.0 or absf(m.y) > HALF + 4.0:
				continue
			if absf(m.x - bx) < 6.0 and m.y < host.bridge_z + 2.0:
				continue
			var d := b - a
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(d.length() + 0.6, 6.0, 0.8)
			cs.shape = bs
			cs.transform = Transform3D(Basis(Vector3.UP, atan2(-d.y, d.x)), Vector3(m.x, 3.0, m.y))
			host._body.add_child(cs)


func _grid_water() -> void:
	for w in water:
		host.grid.block_polygon(w)
	host.grid.clear_rect(Rect2(host.bridge_x - 4.0, -BIG, 8.0, host.bridge_z + 30.0 + BIG))


# ───────────────────────── realismo: cordones, desgaste, postes, cables, carteles ─────────────────────────

func _details() -> void:
	var box := host._unit_box()
	# Cordones a ambos lados de cada tramo (se cortan donde cruza otra calle)
	var curbs: Array = []
	for r in roads:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var w: float = r[2]
		var d := b - a
		var ln := d.length()
		var dir := d / ln
		var nrm := Vector2(-dir.y, dir.x)
		var n := maxi(1, int(ln / 3.0))
		var step := ln / float(n)
		var yaw := atan2(-dir.y, dir.x)
		for side in [-1.0, 1.0]:
			for k in n:
				var p: Vector2 = a + dir * (step * (float(k) + 0.5)) + nrm * float(side) * (w * 0.5 + 0.12)
				if road_gap(p) < -0.4 or in_water(p) or in_building(p) or absf(p.x) > HALF or absf(p.y) > HALF:
					continue
				curbs.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(step + 0.05, 0.17, 0.26)), Vector3(p.x, 0.085, p.y)))
	host._mm(box, curbs, [], Mk.pbr("Concrete034", Color(0.72, 0.71, 0.69), 2.0, 0.6, 1.0))
	# Parches de asfalto, grietas anchas y tapas de alcantarilla
	var dark: Array = []
	var pale: Array = []
	var covers: Array = []
	for i in 320:
		var r: Array = roads[_rng.randi() % roads.size()]
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		var w: float = r[2]
		var d := b - a
		var ln := d.length()
		if ln < 4.0:
			continue
		var dir := d / ln
		var nrm := Vector2(-dir.y, dir.x)
		var p := a + dir * _rng.randf_range(1.0, ln - 1.0) + nrm * _rng.randf_range(-w * 0.38, w * 0.38)
		if road_gap(p) < -0.3 or in_water(p) or absf(p.x) > HALF or absf(p.y) > HALF:
			continue
		var yaw := atan2(-dir.y, dir.x) + _rng.randf_range(-0.12, 0.12)
		var sz := Vector3(_rng.randf_range(1.0, 4.2), 0.006, _rng.randf_range(0.7, 2.4))
		var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(sz), Vector3(p.x, 0.0235, p.y))
		if i % 7 == 0:
			covers.append(Transform3D(Basis.from_scale(Vector3(0.8, 0.012, 0.8)), Vector3(p.x, 0.026, p.y)))
		elif i % 3 == 0:
			pale.append(xf)
		else:
			dark.append(xf)
	host._mm(box, dark, [], Mk.mat(Color(0.06, 0.06, 0.07), 0.95))
	host._mm(box, pale, [], Mk.mat(Color(0.3, 0.3, 0.32), 0.95))
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 1.0
	host._mm(disc, covers, [], Mk.mat(Color(0.14, 0.13, 0.12), 0.5, 0.0, 0.8))
	# Postes de madera con cruceta y tres cables con comba entre poste y poste
	var poles: Array = []
	var arms: Array = []
	var wires: Array = []
	for line in lines:
		var pts: PackedVector2Array = line[0]
		var w: float = line[1]
		if w < 7.0:
			continue
		var acc := 0.0
		var next_pole := 20.0
		var prev: Array = []          # [posición, yaw]
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var ln := d.length()
			if ln < 0.1:
				continue
			var dir := d / ln
			var nrm := Vector2(-dir.y, dir.x)
			var yaw := atan2(-dir.y, dir.x)
			while next_pole < acc + ln:
				var p := a + dir * (next_pole - acc) + nrm * (w * 0.5 + 2.1)
				next_pole += 34.0
				if not _free_spot(p) or road_gap(p) < 0.8:
					prev = []
					continue
				poles.append(Transform3D(Basis.from_scale(Vector3(0.24, 8.6, 0.24)), Vector3(p.x, 4.3, p.y)))
				arms.append(Transform3D(Basis(Vector3.UP, yaw + PI * 0.5) * Basis.from_scale(Vector3(2.2, 0.12, 0.12)), Vector3(p.x, 8.0, p.y)))
				if not prev.is_empty():
					var q: Vector2 = prev[0]
					for lat in [-0.9, 0.0, 0.9]:
						var off := Vector2(-dir.y, dir.x) * float(lat)
						var pa := Vector3(q.x + off.x, 8.05, q.y + off.y)
						var pb := Vector3(p.x + off.x, 8.05, p.y + off.y)
						var last := pa
						for k in range(1, 5):
							var t := float(k) / 4.0
							var cur := pa.lerp(pb, t)
							cur.y -= 0.9 * sin(PI * t)
							var seg := cur - last
							wires.append(Transform3D(Basis.looking_at(seg.normalized(), Vector3.UP).scaled_local(Vector3(0.035, 0.035, seg.length() + 0.02)), (last + cur) * 0.5))
							last = cur
				prev = [p, yaw]
			acc += ln
	host._mm(box, poles, [], Mk.mat(Color(0.2, 0.14, 0.09), 0.9))
	host._mm(box, arms, [], Mk.mat(Color(0.18, 0.13, 0.09), 0.9))
	host._mm(box, wires, [], Mk.mat(Color(0.02, 0.02, 0.02), 0.6))
	# Pasto en los parques
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for raw in data.get("parks", []):
		var pk := _v2((raw as Dictionary)["pts"])
		if absf(_bbox(pk).get_center().x) > BIG or absf(_bbox(pk).get_center().y) > BIG:
			continue
		var inside := pk
		_tris(gst, inside, 0.008)
	var gm := MeshInstance3D.new()
	gm.mesh = gst.commit()
	var grass := Mk.mat(Color(0.2, 0.3, 0.13), 0.95)
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.material_override = grass
	host.add_child(gm)


## Carteles con los nombres reales de OpenStreetMap, sobre la fachada que mira al lugar.
func _signs() -> void:
	var board_xf: Array = []
	var board_col: Array = []
	var shown := 0
	for raw in data.get("places", []):
		var pd: Dictionary = raw
		var pp: Array = pd["p"]
		var p := Vector2(float(pp[0]), float(pp[1]))
		var name := str(pd.get("name", ""))
		if name == "" or absf(p.x) > HALF - 4.0 or absf(p.y) > HALF - 4.0:
			continue
		var best := 14.0
		var bq := Vector2.ZERO
		var bn := Vector2.ZERO
		var blen := 0.0
		var c := _cell(p)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for idx in _bh.get(Vector2i(c.x + dx, c.y + dz), []):
					var poly: PackedVector2Array = polys[idx]
					for i in poly.size():
						var a := poly[i]
						var b := poly[(i + 1) % poly.size()]
						var d := b - a
						var ln := d.length()
						if ln < 3.5:
							continue
						var nrm := Vector2(d.y, -d.x) / ln
						var q := Geometry2D.get_closest_point_to_segment(p, a, b)
						var dist := p.distance_to(q)
						if dist < best and nrm.dot(p - q) >= -1.0 and road_gap(q + nrm * 1.0) < 8.0 and not _in_other(q + nrm * 0.6, idx):
							best = dist
							bq = q
							bn = nrm
							blen = ln
		if bn == Vector2.ZERO:
			continue
		var width := clampf(float(name.length()) * 0.26 + 0.8, 2.4, minf(5.2, blen - 0.4))
		var yaw := atan2(bn.x, bn.y)
		var kind := str(pd.get("kind", ""))
		var col := Color(0.55, 0.12, 0.1)
		match kind:
			"cafe": col = Color(0.12, 0.4, 0.28)
			"school", "kindergarten": col = Color(0.14, 0.26, 0.5)
			"pub": col = Color(0.08, 0.08, 0.1)
			"place_of_worship": col = Color(0.3, 0.26, 0.2)
		var y := 3.3
		var pos := Vector3(bq.x, y, bq.y) + Vector3(bn.x, 0.0, bn.y) * 0.12
		board_xf.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(width, 0.8, 0.14)), pos))
		board_col.append(col)
		var lab := Mk.text(host, name, pos + Vector3(bn.x, 0.0, bn.y) * 0.1, 44, Color(0.96, 0.92, 0.8), 0.0085)
		lab.rotation.y = yaw
		lab.width = width / 0.0085
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.outline_size = 4
		shown += 1
	var bm := Mk.mat(Color.WHITE, 0.7)
	bm.vertex_color_use_as_albedo = true
	host._mm(host._unit_box(), board_xf, board_col, bm)
	print("[BOCA] carteles=%d" % shown)
