shader_type spatial;
render_mode cull_disabled;
// One of a host: the forms and the Rakshasas on the last field. INSTANCE_CUSTOM: clip + phase, speed (0: the phase is set from outside), light, shade.
uniform sampler2D bones : filter_nearest, repeat_disable;
uniform vec3 clips[6];		// first row, rows, rows a second
uniform vec3 light_col : source_color = vec3(1.0, 0.87, 0.6);
varying vec3 tint;
varying vec4 how;		// metal, glow, light, height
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
	float f = INSTANCE_CUSTOM.y > 0.0 ? mod(TIME * c.z * INSTANCE_CUSTOM.y + fract(INSTANCE_CUSTOM.x) * c.y, c.y) : fract(INSTANCE_CUSTOM.x) * (c.y - 1.0);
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
	tint = COLOR.rgb * INSTANCE_CUSTOM.w;
	how = vec4(UV, INSTANCE_CUSTOM.z, VERTEX.y);
}
void fragment() {
	float l = clamp(how.z, 0.0, 1.0);
	ALBEDO = mix(tint, light_col, l);
	METALLIC = how.x * 0.55 * (1.0 - l);
	ROUGHNESS = 0.55;
	EMISSION = tint * how.y * 0.8 + light_col * l * 1.8;
}
