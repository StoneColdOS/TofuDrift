// Grass clumps: crossed cards with a cut-out blade texture. Tips sway in the wind; each clump has
// its own tint (fresh green to dry straw) from the instance colour. Lit like the ground, so the
// headlights pick them out.
shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_prepass_alpha;

uniform sampler2D blades : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.09;

varying vec3 tint;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float top = 1.0 - UV.y;
	float gust = sin(TIME * 1.6 + w.x * 0.25 + w.z * 0.18) + 0.5 * sin(TIME * 3.7 + w.z * 0.6);
	VERTEX.x += gust * sway * top * top;
	VERTEX.z += gust * sway * 0.6 * top * top;
	NORMAL = vec3(0.0, 1.0, 0.0);   // soft, even lighting like the ground under it
}

void fragment() {
	vec4 t = texture(blades, UV);
	if (t.a < 0.45) { discard; }
	ALBEDO = t.rgb * tint * 1.9 * mix(0.55, 1.0, 1.0 - UV.y);   // darker at the roots
	ROUGHNESS = 0.9;
}
