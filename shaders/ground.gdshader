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
	if (tiles > 0.0) {          // rings of marble slabs with gold between them
		float r = length(wp.xz);
		float ring = floor(r / tiles);
		float k = max(6.0, floor((ring + 0.5) * 6.28318 / 1.6));
		float s = (atan(wp.z, wp.x) / 6.28318 + 0.5) * k + mod(ring, 2.0) * 0.5;
		float slab = h(vec2(mod(floor(s), k), ring));
		float vein = smoothstep(0.06, 0.0, abs(n(p * 6.0 + slab * 40.0) - 0.5));
		c = col_a * (0.82 + 0.3 * slab) * (0.94 + 0.12 * n(p * 3.0)) - vein * 0.05;
		float dr = min(fract(r / tiles), 1.0 - fract(r / tiles)) * tiles;
		float da = min(fract(s), 1.0 - fract(s)) * r * 6.28318 / k;
		float px = fwidth(r) + 0.001;
		float d = min(dr, da);
		c = mix(c, col_b, (1.0 - smoothstep(0.05, 0.05 + px * 1.5, d)) * clamp(0.12 / px, 0.25, 1.0));
	}
	ALBEDO = c;
	ROUGHNESS = tiles > 0.0 ? 0.35 : 0.95;
}
