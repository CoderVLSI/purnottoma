shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// The rock of the mountain, and the walls that its people built of it.
uniform vec3 stone : source_color = vec3(0.45, 0.42, 0.40);
uniform vec3 grass : source_color = vec3(0.36, 0.38, 0.24);
uniform float laid = 0.0;		// walls of blocks
uniform float snow = 0.0;		// how much of it lies
uniform float snowline = 60.0;	// and above this height there is always some
uniform float white_peak = 1.0;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(mat3(MODEL_MATRIX) * NORMAL); }
void fragment() {
	vec3 u = normalize(wn);
	vec2 q = abs(u.y) > 0.7 ? wp.xz : vec2(dot(wp.xz, normalize(vec2(-u.z, u.x) + 0.0001)), wp.y);
	float f = n(q * 0.14) * 0.5 + n(q * 0.5) * 0.3 + n(q * 1.9) * 0.2;
	vec3 c;
	if (laid > 0.5) {
		vec2 g = q / vec2(1.25, 0.62);
		g.x += 0.5 * mod(floor(g.y), 2.0) + 0.3 * h(vec2(floor(g.y), 3.0));
		vec2 e = min(fract(g), 1.0 - fract(g)) * vec2(1.25, 0.62);
		float px = fwidth(q.x) + fwidth(q.y) + 0.001;
		float seam = 1.0 - smoothstep(0.03, 0.03 + px, min(e.x, e.y));
		c = stone * (0.72 + 0.5 * h(floor(g))) * (0.85 + 0.3 * n(q * 3.0));
		c = mix(c, stone * 0.35, seam * clamp(0.05 / px, 0.0, 1.0));
		c = mix(c, grass * 0.8, smoothstep(0.62, 0.8, n(q * 0.35) * 0.7 + n(q * 1.3) * 0.3) * 0.45);
	} else {
		float layers = n(vec2(q.x * 0.05, wp.y * 0.55 + n(q * 0.2) * 1.6));
		c = stone * (0.62 + 0.55 * f) * (0.8 + 0.4 * layers);
		c = mix(c, grass * (0.75 + 0.5 * f), smoothstep(0.62, 0.86, u.y + (f - 0.5) * 0.35) * (1.0 - smoothstep(snowline - 14.0, snowline + 6.0, wp.y)));
	}
	float high = white_peak * 0.36 * smoothstep(snowline - 4.0, snowline + 46.0, wp.y);		// far up it stays even where it is steep
	float up = laid > 0.5 ? smoothstep(0.8, 0.95, u.y + (f - 0.5) * 0.3) : smoothstep(0.42 - high, 0.7 - high, u.y + (f - 0.5) * 0.6);
	float lies = max(snow, white_peak * smoothstep(snowline - 8.0, snowline + 12.0, wp.y + f * 14.0));
	c = mix(c, vec3(0.80, 0.86, 0.95) * (0.92 + 0.1 * f), clamp(up * lies, 0.0, 1.0));
	ALBEDO = c * COLOR.rgb;
	ROUGHNESS = 0.95;
}
