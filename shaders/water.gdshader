shader_type spatial;
render_mode cull_disabled;
uniform vec3 deep : source_color = vec3(0.55, 0.65, 0.85);
uniform vec3 crest : source_color = vec3(1.0, 0.97, 0.9);
uniform float amp = 0.35;
varying vec3 wp;
varying float ht;
float w(vec2 p) { return sin(p.x * 0.23 + TIME * 0.7) + sin(p.y * 0.31 - TIME * 0.5) + 0.6 * sin((p.x + p.y) * 0.47 + TIME * 1.1); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ht = w(wp.xz);
	VERTEX.y += ht * amp;
	float e = 0.5;
	NORMAL = normalize(vec3((w(wp.xz - vec2(e, 0.0)) - w(wp.xz + vec2(e, 0.0))) * amp, 2.0 * e, (w(wp.xz - vec2(0.0, e)) - w(wp.xz + vec2(0.0, e))) * amp));
}
void fragment() {
	float s = sin(wp.x * 1.7 + sin(wp.z * 1.3 + TIME) + TIME * 0.8) * sin(wp.z * 2.1 + sin(wp.x * 0.9 - TIME * 0.6));
	ALBEDO = mix(deep, crest, clamp(0.35 + ht * 0.16 + smoothstep(0.55, 0.95, s) * 0.6, 0.0, 1.0));
	ROUGHNESS = 0.18;
	METALLIC = 0.1;
	EMISSION = crest * smoothstep(0.8, 1.0, s) * 0.25;
}
