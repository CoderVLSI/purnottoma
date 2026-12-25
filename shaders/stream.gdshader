shader_type spatial;
render_mode diffuse_burley, cull_disabled;
// Running water: UV.y goes with the stream, in metres.
uniform vec3 deep : source_color = vec3(0.16, 0.42, 0.52);
uniform vec3 foam : source_color = vec3(0.86, 0.95, 1.0);
uniform float fall = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float v = UV.y - TIME * mix(2.2, 7.0, fall);
	float f = n(vec2(UV.x * 5.0, v * 0.9)) * 0.6 + n(vec2(UV.x * 13.0, v * 2.1)) * 0.4;
	float rim = smoothstep(0.36, 0.5, abs(UV.x - 0.5));
	float w = smoothstep(mix(0.62, 0.30, fall), mix(0.78, 0.7, fall), f + rim * 0.25);
	ALBEDO = mix(deep, foam, w);
	EMISSION = ALBEDO * 0.12;
	ROUGHNESS = mix(0.08, 0.5, w);
	SPECULAR = 0.6;
}
