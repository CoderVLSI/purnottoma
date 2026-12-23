shader_type sky;
uniform vec3 top : source_color = vec3(0.1, 0.12, 0.35);
uniform vec3 mid : source_color = vec3(0.6, 0.45, 0.6);
uniform vec3 low : source_color = vec3(1.0, 0.75, 0.5);
uniform float stars = 0.0;
uniform float clouds = 0.4;
uniform vec3 cloud_col : source_color = vec3(1.0, 0.9, 0.85);
float h(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n(vec3 p) { vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y), f.z); }
void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 c = mix(low, mid, smoothstep(0.0, 0.22, y));
	c = mix(c, top, smoothstep(0.15, 0.75, y));
	vec3 q = d * vec3(3.0, 9.0, 3.0);
	float f = n(q) * 0.55 + n(q * 2.1) * 0.3 + n(q * 4.3) * 0.15;
	c = mix(c, cloud_col, smoothstep(0.52, 0.78, f) * clouds * smoothstep(-0.05, 0.15, d.y));
	vec3 g = floor(d * 170.0);
	float s = step(0.9975, h(g)) * h(g + 3.0);
	c += vec3(s) * stars * smoothstep(0.05, 0.4, d.y);
	if (LIGHT0_ENABLED) {
		float a = max(dot(d, LIGHT0_DIRECTION), 0.0);
		c += LIGHT0_COLOR * (pow(a, 900.0) * 3.0 + pow(a, 24.0) * 0.28);
	}
	if (d.y < 0.0) { c = mix(c, low * 0.8, clamp(-d.y * 4.0, 0.0, 1.0)); }
	COLOR = c;
}
