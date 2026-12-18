// Car glass: dark tint you can still see the driver through face-on, turning to a mirror of the
// night sky at glancing angles.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

#include "res://shaders/night_reflection.gdshaderinc"

void fragment() {
	float ndv = abs(dot(NORMAL, VIEW));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	ALBEDO = vec3(0.02, 0.03, 0.045);
	ROUGHNESS = 0.05;
	METALLIC = 0.2;
	EMISSION = night_reflection(reflect(-v, n), ndv) * 1.2;
	ALPHA = mix(0.12, 0.6, pow(1.0 - ndv, 3.0));
}
