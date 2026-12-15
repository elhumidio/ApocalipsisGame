class_name DayNight
extends Node
## Ciclo de día y noche: mueve el sol/luna, tiñe el aire y la niebla y enciende farolas y ventanas.

var sun: DirectionalLight3D
var env: Environment
const SKY_SHADER := "res://shaders/sky_blend.gdshader"
const HDRI := {
	"day_tex": "res://assets/hdri/kloofendal_overcast_puresky_4k.hdr",
	"dusk_tex": "res://assets/hdri/industrial_sunset_puresky_4k.hdr",
	"night_tex": "res://assets/hdri/kloppenheim_07_puresky_4k.hdr",
}
const HDRI_SUN_AZ := 37.0                  # grados: donde está el brillo del sol/nubes en esos HDRI (medido)
const SKY_ENERGY := Vector3(0.8, 0.7, 0.45)   # día, atardecer, noche

var sky_mat: ProceduralSkyMaterial          # respaldo si faltan los HDRI
var sky_sm: ShaderMaterial                  # cielo HDRI
var _sky_key := Vector3i(-999, -999, -999)
var lamp_mats: Array[StandardMaterial3D] = []
var night_nodes: Array[Node3D] = []
var lamp_spots: Array[Vector3] = []           # dónde hay farolas (se encienden las más cercanas al jugador)
var _pool: Array[SpotLight3D] = []
var _pool_clock := 0.0


func setup(parent: Node3D) -> void:
	env = Environment.new()
	# Cielo HDRI real (o procedural si faltan los archivos): aporta la luz ambiental y los reflejos.
	var sky := Sky.new()
	sky_sm = _hdri_sky()
	if sky_sm != null:
		sky.sky_material = sky_sm
	else:
		sky_mat = ProceduralSkyMaterial.new()
		sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = 1.25
	env.fog_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 2.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.9
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	parent.add_child(sun)
	Quality.apply(env, sun, parent.get_viewport())
	for i in 10:
		var sp := SpotLight3D.new()
		sp.rotation_degrees = Vector3(-90, 0, 0)
		sp.spot_angle = 64.0
		sp.spot_angle_attenuation = 1.3
		sp.spot_range = 12.0
		sp.light_color = Color(1.0, 0.78, 0.48)
		sp.shadow_enabled = false
		sp.visible = false
		parent.add_child(sp)
		_pool.append(sp)
	apply()


func _process(delta: float) -> void:
	apply()
	_pool_clock -= delta
	if _pool_clock <= 0.0:
		_pool_clock = 0.4
		_assign_lamps()


## Las diez farolas más cercanas al jugador tienen luz de verdad (las demás solo brillan): así se ven charcos de luz en el
## suelo, en las paredes y en la niebla sin pagar una luz por farola.
func _assign_lamps() -> void:
	var night := 1.0 - Game.daylight()
	var on := night > 0.3 and Game.player != null
	for sp in _pool:
		sp.visible = on
	if not on:
		return
	var from: Vector3 = Game.player.global_position
	var best: Array = []
	for p in lamp_spots:
		best.append([p.distance_squared_to(from), p])
	best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(_pool.size(), best.size()):
		_pool[i].global_position = (best[i][1] as Vector3) + Vector3(0, 4.9, 0)
		_pool[i].light_energy = lerpf(0.0, 9.0, smoothstep(0.3, 0.8, night))


func _hdri_sky() -> ShaderMaterial:
	if not ResourceLoader.exists(SKY_SHADER):
		return null
	var sm := ShaderMaterial.new()
	sm.shader = load(SKY_SHADER)
	for key in HDRI:
		if not ResourceLoader.exists(HDRI[key]):
			return null
		sm.set_shader_parameter(key, load(HDRI[key]))
	sm.set_shader_parameter("energy", SKY_ENERGY)
	return sm


## Pesos día/atardecer/noche y alineación del brillo del HDRI con el sol. Solo toca el material si cambió
## algo visible: cada cambio obliga al motor a recalcular los reflejos del cielo.
func _apply_hdri(dl: float) -> void:
	var w_day := clampf((dl - 0.5) * 2.0, 0.0, 1.0)
	var w_night := clampf((0.5 - dl) * 2.0, 0.0, 1.0)
	var world_az := fposmod(180.0 - sun.rotation_degrees.y, 360.0)
	var key := Vector3i(roundi(w_day * 100.0), roundi(w_night * 100.0), roundi(world_az))
	if key == _sky_key:
		return
	_sky_key = key
	sky_sm.set_shader_parameter("weights", Vector3(w_day, 1.0 - w_day - w_night, w_night))
	sky_sm.set_shader_parameter("az_offset", deg_to_rad(HDRI_SUN_AZ - world_az))


func apply() -> void:
	if env == null:
		return
	var dl := Game.daylight()
	var n := 1.0 - dl
	if dl > 0.05:
		var t := clampf((Game.hour - 6.0) / 14.0, 0.0, 1.0)
		sun.rotation_degrees = Vector3(-(12.0 + 50.0 * sin(PI * t)), -40.0 + 80.0 * t, 0.0)
	else:
		sun.rotation_degrees = Vector3(-38.0, 150.0, 0.0)          # la luna
	# El sol se pone más anaranjado cuanto más bajo está; a mediodía es casi blanco y bien fuerte (sombras con carácter).
	var t_day := clampf((Game.hour - 6.0) / 14.0, 0.0, 1.0)
	var warmth := pow(1.0 - sin(PI * t_day), 1.6)
	var sun_day := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.55, 0.28), warmth)
	sun.light_color = sun_day.lerp(Color(0.5, 0.62, 1.0), n)
	sun.light_energy = lerpf(1.0, 2.8, dl)
	env.tonemap_exposure = lerpf(1.25, 0.85, dl)           # de día la escena clara se quemaba
	sun.light_volumetric_fog_energy = lerpf(0.1, 0.45, dl)
	env.ambient_light_color = Color(0.55, 0.6, 0.7).lerp(Color(0.3, 0.38, 0.62), n)
	env.ambient_light_energy = lerpf(1.9, 0.8, dl)
	var haze := Color(0.62, 0.66, 0.72).lerp(Color(0.05, 0.07, 0.13), n)
	env.fog_light_color = haze.lerp(Color(0.85, 0.6, 0.42), warmth * dl * 0.6)
	env.fog_density = lerpf(0.0045, 0.009, n)
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.4
	if sky_sm != null:
		sky_sm.set_shader_parameter("sun_vis", lerpf(0.0, 0.7, smoothstep(0.1, 0.5, dl)))
	if sky_sm != null:
		_apply_hdri(dl)
	else:
		sky_mat.sky_top_color = Color(0.28, 0.42, 0.62).lerp(Color(0.03, 0.05, 0.14), n)
		sky_mat.sky_horizon_color = Color(0.62, 0.66, 0.7).lerp(Color(0.1, 0.13, 0.26), n)
		sky_mat.ground_horizon_color = Color(0.4, 0.4, 0.42).lerp(Color(0.04, 0.05, 0.1), n)
		sky_mat.ground_bottom_color = Color(0.12, 0.12, 0.13).lerp(Color(0.02, 0.025, 0.05), n)
		sky_mat.sky_energy_multiplier = lerpf(1.4, 1.0, dl)
	var lamp := lerpf(0.0, 5.0, smoothstep(0.3, 0.8, n))
	for m in lamp_mats:
		m.emission_energy_multiplier = lamp
	for node in night_nodes:
		node.visible = n > 0.35 and not (node.has_meta("low_only") and Quality.level >= 2)
