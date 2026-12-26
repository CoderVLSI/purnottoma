shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A road of the wind: threads of light that run along it. UV.y goes along the road in metres, COLOR.r is another number for every thread.
uniform vec3 tint : source_color = vec3(0.6, 0.9, 0.85);
uniform float strength = 1.0;
uniform float pace = 24.0;
varying float far;
void vertex() { far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	float edge = smoothstep(0.0, 0.5, UV.x) * smoothstep(1.0, 0.5, UV.x);
	float p = fract((UV.y - TIME * pace) / 46.0 + COLOR.r);
	float run = smoothstep(0.0, 0.7, p) * smoothstep(1.0, 0.86, p);
	ALBEDO = mix(tint, vec3(1.0), run * 0.5);
	ALPHA = edge * (0.10 + 0.62 * run) * strength * smoothstep(1.0, 6.0, far) * smoothstep(330.0, 60.0, far);
}
