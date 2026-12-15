shader_type sky;
// Mezcla tres cielos HDRI reales (nublado de día, atardecer, noche) según la hora del juego.
// Pesos y desfase los calcula DayNight: el brillo del HDRI se alinea con el sol (o la luna) del juego.

uniform sampler2D day_tex : filter_linear, repeat_enable;
uniform sampler2D dusk_tex : filter_linear, repeat_enable;
uniform sampler2D night_tex : filter_linear, repeat_enable;
uniform vec3 weights = vec3(1.0, 0.0, 0.0);   // día, atardecer, noche (suman 1)
uniform vec3 energy = vec3(1.0);              // brillo propio de cada cielo
uniform vec3 tint : source_color = vec3(1.0);
uniform float az_offset = 0.0;                // radianes
uniform float sun_vis = 0.6;                  // cuánto se ve el sol a través de las nubes (0 de noche)

void sky() {
	vec3 d = EYEDIR;
	float az = atan(d.x, -d.z) + az_offset;
	vec2 uv = vec2(az / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
	vec3 col = vec3(0.0);
	// textureLod: sin derivadas no hay costura donde el azimut da la vuelta
	if (weights.x > 0.002) col += textureLod(day_tex, uv, 0.0).rgb * energy.x * weights.x;
	if (weights.y > 0.002) col += textureLod(dusk_tex, uv, 0.0).rgb * energy.y * weights.y;
	if (weights.z > 0.002) col += textureLod(night_tex, uv, 0.0).rgb * energy.z * weights.z;
	// disco del sol con su halo: detrás de las nubes es un brillo, no un círculo recortado
	float s = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	col += LIGHT0_COLOR * (pow(s, 900.0) * 6.0 + pow(s, 40.0) * 0.35 + pow(s, 6.0) * 0.05) * sun_vis;
	COLOR = col * tint;
}
