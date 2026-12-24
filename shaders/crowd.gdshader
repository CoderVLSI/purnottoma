shader_type spatial;
render_mode cull_disabled;
// One of many people. INSTANCE_CUSTOM: clip + phase, speed, colours of the clothes, lightness of the skin.
uniform sampler2D bones : filter_nearest, repeat_disable;
uniform vec3 clips[6];		// first row, rows, rows a second
uniform float lit = 0.0;		// lamp light on them at night
const vec3 DYE[12] = vec3[](vec3(0.62, 0.09, 0.06), vec3(0.83, 0.33, 0.05), vec3(0.86, 0.58, 0.10), vec3(0.24, 0.40, 0.10), vec3(0.04, 0.28, 0.20), vec3(0.03, 0.27, 0.33),
	vec3(0.06, 0.12, 0.42), vec3(0.28, 0.09, 0.40), vec3(0.62, 0.12, 0.30), vec3(0.80, 0.74, 0.60), vec3(0.36, 0.20, 0.10), vec3(0.55, 0.60, 0.68));
varying vec3 tint;
mat4 bone(float b, float row) {
	int x = int(b) * 3;
	int y = int(row);
	vec4 r0 = texelFetch(bones, ivec2(x, y), 0);
	vec4 r1 = texelFetch(bones, ivec2(x + 1, y), 0);
	vec4 r2 = texelFetch(bones, ivec2(x + 2, y), 0);
	return transpose(mat4(r0, r1, r2, vec4(0.0, 0.0, 0.0, 1.0)));
}
void vertex() {
	vec3 c = clips[int(INSTANCE_CUSTOM.x)];
	float f = mod(TIME * c.z * INSTANCE_CUSTOM.y + fract(INSTANCE_CUSTOM.x) * c.y, c.y);
	float a = c.x + floor(f);
	float b = c.x + mod(floor(f) + 1.0, c.y);
	mat4 m = mat4(0.0);
	float all = 0.0;
	for (int i = 0; i < 4; i++) {
		float w = fract(CUSTOM0[i]);
		if (w > 0.02) {
			m += (bone(CUSTOM0[i], a) * (1.0 - fract(f)) + bone(CUSTOM0[i], b) * fract(f)) * w;
			all += w;
		}
	}
	m /= all;
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	tint = COLOR.rgb;
	int dye = int(INSTANCE_CUSTOM.z);
	if (UV.x > 2.5) tint *= INSTANCE_CUSTOM.w;
	else if (UV.x > 1.5) tint = DYE[(dye * 5 + 3) % 12];
	else if (UV.x > 0.5) tint = DYE[dye % 12];
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.8;
	EMISSION = tint * vec3(1.0, 0.62, 0.3) * lit;
}
