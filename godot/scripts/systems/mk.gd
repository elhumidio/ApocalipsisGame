class_name Mk
extends RefCounted
## Atajos para armar modelos con primitivas (cajas, cilindros, esferas, carteles 3D).

static func mat(color: Color, rough: float = 0.9, emit: float = 0.0, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	return m


static var _tex_cache := {}


## Textura de ruido cacheada. `normal` la convierte en mapa de normales; `lo`/`hi` remapean el rango de grises.
static func noise_tex(freq: float, seed_: int, normal: bool, bump: float, lo: float, hi: float) -> NoiseTexture2D:
	var key := "%s_%s_%s_%s_%s_%s" % [freq, seed_, normal, bump, lo, hi]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 3
	fn.seed = seed_
	var t := NoiseTexture2D.new()
	t.noise = fn
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = bump
	if not normal:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([Color(lo, lo, lo), Color(hi, hi, hi)])
		t.color_ramp = g
	_tex_cache[key] = t
	return t


## Material PBR con relieve, manchas de color y rugosidad variable generados por ruido y mapeados en triplanar
## (se ve bien sobre cualquier caja sin UVs). `wet` > 0 abre charcos brillantes que reflejan la luz.
static func surface(color: Color, rough: float = 0.9, scale: float = 0.3, bump: float = 1.6,
		wet: float = 0.0, metal: float = 0.0, seed_: int = 1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = noise_tex(0.012, seed_, false, 0.0, 0.8, 1.0)
	m.normal_enabled = true
	m.normal_texture = noise_tex(0.05, seed_ + 11, true, bump, 0.0, 1.0)
	m.normal_scale = 1.0
	m.metallic = metal
	m.roughness = rough
	m.roughness_texture = noise_tex(0.02, seed_ + 23, false, 0.0, 0.15 if wet > 0.0 else 0.7, 1.0)
	if wet > 0.0:
		m.roughness = rough * (1.0 - wet * 0.55)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m


## Material PBR con texturas reales (CC0 de ambientCG en res://assets/textures/<nombre>/: color, normal, rough,
## ao y a veces metal), mapeado en triplanar de mundo para que sirva sobre cualquier caja sin UVs.
## `tile` son los metros que cubre una repetición; `rough_mul` < 1 moja la superficie; `tint` oscurece o tiñe.
## Si faltan los archivos cae al material procedural de `surface`, así el juego nunca se rompe.
static func pbr(tex_name: String, tint: Color = Color.WHITE, tile: float = 2.0, normal_scale: float = 1.0,
		rough_mul: float = 1.0, metal: float = 0.0) -> StandardMaterial3D:
	var dir := "res://assets/textures/%s/" % tex_name
	if not ResourceLoader.exists(dir + "color.jpg"):
		return surface(tint, 0.9, 1.0 / tile)
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = load(dir + "color.jpg")
	m.normal_enabled = true
	m.normal_texture = load(dir + "normal.jpg")
	m.normal_scale = normal_scale
	m.roughness = rough_mul
	m.roughness_texture = load(dir + "rough.jpg")
	if ResourceLoader.exists(dir + "ao.jpg"):
		m.ao_enabled = true
		m.ao_texture = load(dir + "ao.jpg")
		m.ao_light_affect = 0.6
	if ResourceLoader.exists(dir + "metal.jpg"):
		m.metallic = 1.0
		m.metallic_texture = load(dir + "metal.jpg")
	else:
		m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile
	return m


## Material translúcido sin sombreado (haces de luz, conos de visión, auras).
static func glow(color: Color, alpha: float = 0.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	return m


static func box(parent: Node, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func cyl(parent: Node, r_top: float, r_bottom: float, h: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func ball(parent: Node, r: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


## Un nodo vacío que sirve de pivote (para animar brazos, patas, cabezas).
static func pivot(parent: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


static func text(parent: Node, s: String, pos: Vector3, size_px: int, color: Color, pixel: float = 0.01) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font_size = size_px
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.shaded = false
	l.position = pos
	parent.add_child(l)
	return l
