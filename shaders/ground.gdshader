shader_type spatial;
render_mode diffuse_burley;
uniform vec3 col_a : source_color = vec3(0.25, 0.35, 0.15);
uniform vec3 col_b : source_color = vec3(0.45, 0.36, 0.22);
uniform float freq = 0.12;
uniform vec3 wake = vec3(0.0);	// where new colour spreads: its middle, and how far it has come
uniform vec3 col_c : source_color = vec3(0.1, 0.3, 0.1);
uniform vec3 col_d : source_color = vec3(0.3, 0.5, 0.1);
uniform float tiles = 0.0;
uniform sampler2D streets : filter_linear_mipmap, repeat_disable, hint_default_black;	// red: trodden earth, green: paving, blue: lamplight
uniform float street_size = 0.0;
uniform vec4 street_at = vec4(0.0, 0.0, 1.0, 0.0);	// middle of the picture, and the cosine and sine of its turn
uniform vec3 street_col = vec3(0.42, 0.27, 0.14);
uniform vec3 slab_col = vec3(0.40, 0.36, 0.29);
uniform float laid = 0.0;		// the streets are great slabs too, with gold in the seams
uniform float lamplight = 0.0;
uniform float snow = 0.0;		// fresh snow: thick on the ground, thin where people walk
uniform sampler2D waters : filter_linear, repeat_disable, hint_default_black;	// how deep in the water: the ground is open above 0.5
uniform float water_size = 0.0;
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (water_size > 0.0 && texture(waters, clamp(wp.xz / water_size + 0.5, 0.002, 0.998)).r > 0.5)
		discard;
	vec2 p = wp.xz * freq;
	float f = n(p) * 0.5 + n(p * 2.7) * 0.3 + n(p * 9.0) * 0.2;
	vec3 c = mix(col_a, col_b, smoothstep(0.3, 0.7, f)) * (0.85 + 0.3 * n(p * 40.0));
	if (wake.z > 0.0) {
		float d = length(wp.xz - wake.xy) + (f - 0.5) * 7.0;
		float w = 1.0 - smoothstep(wake.z - 5.0, wake.z, d);
		c = mix(c, mix(col_c, col_d, smoothstep(0.3, 0.7, f)) * (0.85 + 0.3 * n(p * 40.0)), w);
		EMISSION = vec3(0.9, 0.75, 0.2) * w * (1.0 - w) * 0.9;
	}
	if (street_size > 0.0) {
		vec2 from = wp.xz - street_at.xy;
		vec2 uv = vec2(from.x * street_at.z - from.y * street_at.w, from.x * street_at.w + from.y * street_at.z) / street_size + 0.5;
		if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
			vec3 s = texture(streets, uv).rgb;
			vec3 way = street_col * (0.8 + 0.35 * n(p * 22.0)) * (0.9 + 0.2 * f);
			if (laid > 0.0) {
				vec2 q = wp.xz * 0.52;
				q = vec2(q.x + 0.5 * mod(floor(q.y), 2.0), q.y);
				vec2 seam = min(fract(q), 1.0 - fract(q));
				float w = max(0.02, fwidth(wp.x) * 0.8);
				way = street_col * (0.88 + 0.2 * h(floor(q))) * (0.95 + 0.1 * n(p * 6.0));
				way = mix(way, vec3(0.62, 0.44, 0.16) * laid, (1.0 - smoothstep(w, w * 2.0, min(seam.x, seam.y))) * clamp(0.03 / w, 0.0, 1.0) * 0.8);
				s.r = smoothstep(0.35, 0.55, s.r);
			}
			c = mix(c, way, s.r);
			vec2 g = wp.xz * 0.9 + vec2(0.0, n(floor(wp.xz * 0.9)) * 0.0);
			vec2 cell = vec2(g.x + 0.5 * mod(floor(g.y), 2.0), g.y);
			vec2 e = min(fract(cell), 1.0 - fract(cell));
			vec3 slab = slab_col * (0.8 + 0.35 * h(floor(cell)));
			slab *= mix(0.55, 1.0, smoothstep(0.02, 0.02 + max(0.05, fwidth(g.x) * 1.5), min(e.x, e.y)));
			c = mix(c, slab, s.g);
			EMISSION = c * vec3(1.0, 0.55, 0.2) * s.b * lamplight * 1.6;
		}
	}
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
	if (snow > 0.0) {
		float way = 0.0;
		if (street_size > 0.0) { vec3 s = texture(streets, clamp(wp.xz / street_size + 0.5, 0.0, 1.0)).rgb; way = max(s.r, s.g); }
		float lies = smoothstep(0.62, 0.38, f * 0.75 + way * 0.42 - snow * 0.12) * snow;
		c = mix(c, vec3(0.80, 0.86, 0.95) * (0.9 + 0.12 * n(p * 5.0)), lies);
	}
	ALBEDO = c;
	ROUGHNESS = tiles > 0.0 ? 0.35 : 0.95;
}
