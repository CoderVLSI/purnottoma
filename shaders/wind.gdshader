shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A road of the wind: soft, broad ribbons of air that run along it. UV.y goes along the road in metres, COLOR.r is another number for every ribbon.
uniform vec3 tint : source_color = vec3(0.3, 0.7, 0.65);
uniform float strength = 1.0;
uniform float pace = 24.0;
varying float far;
void vertex() { far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
void fragment() {
	float edge = smoothstep(0.0, 0.5, UV.x) * smoothstep(1.0, 0.5, UV.x);
	float p = fract((UV.y - TIME * pace) / 46.0 + COLOR.r);
	float run = smoothstep(0.0, 0.6, p) * smoothstep(1.0, 0.75, p);
	ALBEDO = mix(tint, vec3(1.0), run * 0.18);
	ALPHA = clamp(edge * (0.12 + 0.48 * run) * strength * smoothstep(4.0, 14.0, far) * smoothstep(210.0, 50.0, far), 0.0, 1.0);
}
