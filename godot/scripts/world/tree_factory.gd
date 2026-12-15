class_name TreeFactory
extends RefCounted
## Árboles procedurales: tronco y ramas que se ahúsan y se bifurcan, y copa hecha de tarjetas con hojas (textura con
## recorte), con el viento moviéndolas. Hay variantes sanas, amarillentas, con flor de jacarandá y secas (sin hojas).
## Cada variante es un ArrayMesh de dos superficies (tronco y hojas) pensado para un MultiMesh.

enum { GREEN_A, GREEN_B, AUTUMN, JACARANDA, DRY_A, DRY_B }
const COUNT := 6

const LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind = 0.07;
void vertex() {
	float k = clamp(VERTEX.y / 7.0, 0.0, 1.0);
	float ph = MODEL_MATRIX[3].x * 0.6 + MODEL_MATRIX[3].z * 0.4;
	VERTEX.x += sin(TIME * 1.3 + ph + VERTEX.y * 0.7) * wind * k;
	VERTEX.z += cos(TIME * 1.1 + ph + VERTEX.x * 0.6) * wind * k * 0.8;
}
void fragment() {
	vec4 t = texture(leaf_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = t.rgb * COLOR.rgb;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
	BACKLIGHT = ALBEDO * 0.55;
}
"""

static var _cache: Dictionary = {}
static var _leaf_tex: ImageTexture
static var _leaf_mat: ShaderMaterial
static var _bark_mat: Material


static func mesh(variant: int) -> ArrayMesh:
	if not _cache.has(variant):
		_cache[variant] = _build(variant)
	return _cache[variant]


## Qué variante toca para un número al azar de 0 a 1: casi todos sanos, algunos amarillos o floridos, una cuarta parte secos.
static func pick(r: float) -> int:
	if r < 0.28:
		return GREEN_A
	if r < 0.5:
		return GREEN_B
	if r < 0.58:
		return AUTUMN
	if r < 0.68:
		return JACARANDA
	return DRY_A if r < 0.84 else DRY_B


static func _build(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + variant * 131
	var dry := variant == DRY_A or variant == DRY_B
	var trunk := _Soup.new()
	var leaves := _Soup.new()
	var tips: Array = []                       # [posición, dirección] donde van las hojas
	var h := rng.randf_range(3.0, 3.8) * (1.15 if variant == DRY_B else 1.0)
	var r0 := rng.randf_range(0.2, 0.27)
	var top := _trunk(trunk, rng, h, r0)
	var n_main := 5 if not dry else 4
	for i in n_main:
		var yaw := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / float(n_main)
		var tilt := rng.randf_range(0.65, 1.15)                 # desde la vertical
		var dir := Vector3(sin(tilt) * cos(yaw), cos(tilt) * 0.8 + 0.25, sin(tilt) * sin(yaw)).normalized()
		_branch(trunk, rng, top - Vector3(0, rng.randf_range(0.0, 0.5), 0), dir, rng.randf_range(2.0, 2.8), r0 * 0.42, 0, 3 if dry else 2, tips)
	if not dry:
		var crown := top + Vector3(0, 2.0, 0)
		for t in tips:
			_clump(leaves, rng, t[0], crown, variant)
	var am := ArrayMesh.new()
	trunk.commit(am)
	am.surface_set_material(0, _bark())
	if not dry and leaves.verts.size() > 0:
		leaves.commit(am)
		am.surface_set_material(1, _leaf())
	return am


## Tronco con base ensanchada y un pequeño vaivén. Devuelve la punta.
static func _trunk(s: _Soup, rng: RandomNumberGenerator, h: float, r: float) -> Vector3:
	var p := Vector3.ZERO
	var r_now := r * 1.35
	var segs := 4
	var v := 0.0
	for i in segs:
		var q := p + Vector3(rng.randf_range(-0.06, 0.06), h / float(segs), rng.randf_range(-0.06, 0.06))
		var r_next := lerpf(r, r * 0.7, float(i + 1) / float(segs))
		v = s.tube(p, q, r_now, r_next, 7, v)
		p = q
		r_now = r_next
	return p


static func _branch(s: _Soup, rng: RandomNumberGenerator, p: Vector3, dir: Vector3, length: float, r: float,
		depth: int, max_depth: int, tips: Array) -> void:
	var pos := p
	var d := dir
	var r_now := r
	var pieces := 2
	var v := 0.0
	for i in pieces:
		d = (d + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.05, 0.25), rng.randf_range(-0.3, 0.3))).normalized()
		var q := pos + d * (length / float(pieces))
		var r_next := r_now * 0.66
		v = s.tube(pos, q, r_now, r_next, 5, v)
		pos = q
		r_now = r_next
	if depth >= max_depth:
		tips.append([pos, d])
		return
	var kids := 3 if depth == 0 else 2
	for k in kids:
		var side := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.2, 0.6), rng.randf_range(-1.0, 1.0)).normalized()
		var nd := (d * 0.8 + side * 0.65).normalized()
		_branch(s, rng, pos, nd, length * 0.72, r_now * 0.85, depth + 1, max_depth, tips)
	if depth >= 1:
		tips.append([pos, d])                  # también hojas en el codo, para que la copa no quede hueca


## Un puñado de tarjetas con hojas alrededor de la punta de una rama. La normal apunta desde el centro de la copa:
## así la copa se ve como un volumen suave y no como un montón de papeles.
static func _clump(s: _Soup, rng: RandomNumberGenerator, at: Vector3, crown: Vector3, variant: int) -> void:
	var n := 6
	var size := rng.randf_range(1.5, 2.1) if variant != GREEN_B else rng.randf_range(1.9, 2.5)
	for i in n:
		var off := Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.45, 0.6), rng.randf_range(-0.7, 0.7))
		var c := at + off
		var nrm := ((c - crown) * Vector3(1.0, 1.4, 1.0)).normalized()
		var a := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.4, 0.4), rng.randf_range(-1.0, 1.0)).normalized()
		var right := a.cross(nrm).normalized()
		if right.length() < 0.1:
			right = Vector3.RIGHT
		var up := nrm.cross(right).normalized()
		var sz := size * rng.randf_range(0.8, 1.15)
		s.card(c, right * sz * 0.5, up * sz * 0.5, nrm, _leaf_color(rng, variant))


static func _leaf_color(rng: RandomNumberGenerator, variant: int) -> Color:
	var base := Color(0.27, 0.47, 0.15)
	match variant:
		GREEN_B:
			base = Color(0.2, 0.4, 0.13)
		AUTUMN:
			base = Color(0.55, 0.45, 0.13) if rng.randf() < 0.65 else Color(0.38, 0.42, 0.12)
		JACARANDA:
			base = Color(0.6, 0.42, 0.85) if rng.randf() < 0.55 else Color(0.25, 0.45, 0.16)
	var v := rng.randf_range(0.82, 1.12)
	return Color(base.r * v, base.g * v, base.b * v, 1.0)


# ───────────────────────── materiales y textura ─────────────────────────

static func _bark() -> Material:
	if _bark_mat == null:
		_bark_mat = Mk.surface(Color(0.3, 0.24, 0.19), 0.95, 0.9, 2.4, 0.0, 0.0, 31)
	return _bark_mat


static func _leaf() -> Material:
	if _leaf_mat == null:
		var sh := Shader.new()
		sh.code = LEAF_SHADER
		_leaf_mat = ShaderMaterial.new()
		_leaf_mat.shader = sh
		_leaf_mat.set_shader_parameter("leaf_tex", leaf_texture())
	return _leaf_mat


## Mancha de hojas sobre fondo transparente (en tonos de gris: el color lo pone cada tarjeta).
static func leaf_texture() -> ImageTexture:
	if _leaf_tex != null:
		return _leaf_tex
	var n := 256
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for i in 110:
		var ang := rng.randf() * TAU
		var rad := sqrt(rng.randf()) * 104.0
		var c := Vector2(n * 0.5 + cos(ang) * rad, n * 0.5 + sin(ang) * rad)
		var th := rng.randf() * PI
		var a := rng.randf_range(15.0, 24.0)
		var b := a * rng.randf_range(0.34, 0.46)
		var cs := cos(th)
		var sn := sin(th)
		var shade := rng.randf_range(0.5, 1.0) * (0.75 + 0.35 * (1.0 - c.y / float(n)))
		for y in range(maxi(0, int(c.y - a)), mini(n, int(c.y + a) + 1)):
			for x in range(maxi(0, int(c.x - a)), mini(n, int(c.x + a) + 1)):
				var dx := float(x) - c.x
				var dy := float(y) - c.y
				var u := (dx * cs + dy * sn) / a
				var w := (-dx * sn + dy * cs) / b
				# hoja con punta: se afina hacia los extremos
				if u * u + w * w * (1.0 + absf(u) * 0.8) <= 1.0:
					var rib := 1.18 if absf(w) < 0.14 else 1.0
					img.set_pixel(x, y, Color(minf(shade * rib, 1.0), minf(shade * rib, 1.0), minf(shade * rib, 1.0), 1.0))
	img.generate_mipmaps()
	_leaf_tex = ImageTexture.create_from_image(img)
	return _leaf_tex


## Acumulador de geometría: tubos para ramas y tarjetas para hojas.
class _Soup extends RefCounted:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	## Tubo entre a y b (radios ra y rb). `v0` es la coordenada V donde empieza; devuelve donde termina.
	func tube(a: Vector3, b: Vector3, ra: float, rb: float, sides: int, v0: float) -> float:
		var axis := (b - a).normalized()
		var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var u := axis.cross(ref).normalized()
		var w := axis.cross(u).normalized()
		var v1 := v0 + a.distance_to(b) * 0.7
		var base := verts.size()
		for i in sides + 1:
			var th := TAU * float(i) / float(sides)
			var n := u * cos(th) + w * sin(th)
			verts.append(a + n * ra)
			norms.append(n)
			uvs.append(Vector2(float(i) / float(sides), v0))
			cols.append(Color.WHITE)
			verts.append(b + n * rb)
			norms.append(n)
			uvs.append(Vector2(float(i) / float(sides), v1))
			cols.append(Color.WHITE)
		for i in sides:
			var a0 := base + i * 2
			var b0 := a0 + 1
			var a1 := a0 + 2
			var b1 := a0 + 3
			idx.append_array([a0, b1, a1, a0, b0, b1])
		return v1

	func card(c: Vector3, right: Vector3, up: Vector3, nrm: Vector3, col: Color) -> void:
		var base := verts.size()
		for k in 4:
			var sx := -1.0 if k == 0 or k == 3 else 1.0
			var sy := -1.0 if k < 2 else 1.0
			verts.append(c + right * sx + up * sy)
			norms.append(nrm)
			uvs.append(Vector2(0.5 + 0.5 * sx, 0.5 - 0.5 * sy))
			cols.append(col)
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

	func commit(into: ArrayMesh) -> void:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
