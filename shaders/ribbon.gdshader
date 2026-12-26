shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
// Long ribbons, hundreds in one drawing. Without wind they hang, with it they stream. INSTANCE_CUSTOM: length, width, phase.
uniform float wind = 1.0;
uniform vec3 to = vec3(-0.28, 0.0, -0.96);
void vertex() {
	float u = UV.x;
	float l = INSTANCE_CUSTOM.x;
	float ph = INSTANCE_CUSTOM.z * 6.2832;
	float gust = clamp(wind * (0.86 + 0.22 * sin(TIME * 0.8 + ph)), 0.0, 1.0);
	vec3 d = normalize(mix(vec3(0.0, -1.0, 0.0), vec3(to.x + 0.16 * sin(TIME * 0.6 + ph), -0.10 + 0.14 * sin(TIME * 0.9 + ph * 2.0), to.z), smoothstep(0.0, 0.9, gust)));
	vec3 across = normalize(mix(vec3(1.0, 0.0, 0.1), vec3(0.1, 1.0, 0.0), gust));
	vec3 side = normalize(cross(d, across));
	float a = u * min(0.12 * l, 0.75) * (0.12 + gust);
	float w = sin(u * l * 1.25 - TIME * (1.2 + 6.0 * gust) + ph);
	VERTEX = d * u * l + side * w * a + across * (cos(u * l * 0.9 - TIME * (1.0 + 4.0 * gust) + ph) * a * 0.55 + (UV.y - 0.5) * INSTANCE_CUSTOM.y * (1.0 - 0.45 * u));
	NORMAL = normalize(side * 0.45 * (w > 0.0 ? 1.0 : -1.0) + vec3(0.0, 0.8, 0.3));
}
void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * 0.10;
	ROUGHNESS = 0.9;
}
