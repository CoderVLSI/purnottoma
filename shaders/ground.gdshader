shader_type spatial;
render_mode diffuse_burley;
uniform vec3 col_a : source_color = vec3(0.25, 0.35, 0.15);
uniform vec3 col_b : source_color = vec3(0.45, 0.36, 0.22);
uniform float freq = 0.12;
uniform float tiles = 0.0;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * freq;
	float f = n(p) * 0.5 + n(p * 2.7) * 0.3 + n(p * 9.0) * 0.2;
	vec3 c = mix(col_a, col_b, smoothstep(0.3, 0.7, f)) * (0.85 + 0.3 * n(p * 40.0));
	if (tiles > 0.0) {
		float r = length(wp.xz); float a = atan(wp.z, wp.x);
		float ringl = smoothstep(0.03, 0.0, abs(fract(r / tiles) - 0.5) - 0.47);
		float k = floor(r / tiles) * 6.0 + 6.0;
		float sp = smoothstep(0.02 * tiles, 0.0, abs(fract(a / 6.28318 * k) - 0.5) * r * 6.28318 / k - 0.0);
		c = mix(c, col_b * 1.2, clamp((1.0 - ringl) * 0.6 + sp * 0.35, 0.0, 0.7));
	}
	ALBEDO = c;
	ROUGHNESS = tiles > 0.0 ? 0.35 : 0.95;
}
