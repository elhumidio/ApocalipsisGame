class_name Quality
extends RefCounted
## Niveles de calidad gráfica (renderizador Forward+). 0 = bajo · 1 = medio · 2 = alto · 3 = ultra.
## Se elige con --quality=N en la línea de comandos o con F10 durante el juego.

const NAMES := ["Bajo", "Medio", "Alto", "Ultra"]

static var level := 3


static func cycle() -> void:
	level = (level + 1) % NAMES.size()


static func label() -> String:
	return "Calidad gráfica: %s" % NAMES[level]


## Enciende o apaga cada efecto del Environment, las sombras y el suavizado según el nivel.
static func apply(env: Environment, sun: DirectionalLight3D, vp: Viewport) -> void:
	var l := level
	# Oclusión ambiental: oscurece rincones y juntas, da volumen a todo.
	env.ssao_enabled = l >= 1
	env.ssao_radius = 1.8
	env.ssao_intensity = 2.4
	env.ssao_power = 1.7
	env.ssao_detail = 0.7
	# Iluminación indirecta en pantalla: el color de lo iluminado «rebota» en lo cercano.
	env.ssil_enabled = l >= 2
	env.ssil_radius = 4.0
	env.ssil_intensity = 1.2
	# Reflejos en pantalla: el asfalto mojado refleja farolas, carteles y máquinas.
	env.ssr_enabled = l >= 2
	env.ssr_max_steps = 96 if l >= 3 else 48
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.25
	# Iluminación global dinámica con SDFGI: la luz de las farolas y de los carteles se esparce de verdad.
	env.sdfgi_enabled = l >= 3
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.35
	env.sdfgi_read_sky_light = false          # que rebote solo la luz de lámparas y sol, no el cielo (evita el lavado blanco)
	env.sdfgi_energy = 1.0
	env.sdfgi_bounce_feedback = 0.5
	# Niebla volumétrica: los conos de los focos y los haces de los drones se vuelven visibles en el aire.
	env.volumetric_fog_enabled = l >= 2
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.55, 0.6, 0.72)
	env.volumetric_fog_length = 70.0
	env.volumetric_fog_gi_inject = 0.4
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_ambient_inject = 0.0
	# Sombras del sol/luna: más divisiones y atlas más grande = bordes más nítidos de cerca.
	if sun != null:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if l >= 2 \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 150.0 if l >= 2 else 80.0
		sun.shadow_blur = 1.4 if l >= 2 else 1.0
		sun.light_angular_distance = 0.4 if l >= 2 else 0.0      # sombras que se ablandan con la distancia
	RenderingServer.directional_shadow_atlas_set_size(8192 if l >= 3 else 4096, true)
	var soft := RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if l >= 3 \
		else (RenderingServer.SHADOW_QUALITY_SOFT_HIGH if l >= 2 else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(soft)
	# Suavizado de bordes.
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_4X if l >= 2 else Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if l == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
		vp.use_taa = l >= 3
