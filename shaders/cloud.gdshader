shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
// A cloud with a bright back and a blue belly, so that it stands out from the sky and from other clouds.
uniform vec3 lit : source_color = vec3(0.88, 0.87, 0.90);
uniform vec3 shade : source_color = vec3(0.42, 0.52, 0.76);
varying float up;
void vertex() { up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y; }
void fragment() {
	ALBEDO = mix(shade, lit, smoothstep(-0.35, 0.95, up));
	ROUGHNESS = 1.0;
}
