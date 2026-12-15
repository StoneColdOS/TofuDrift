// Fake volumetric beam under a streetlight: additive, brightest at the lamp, fading toward the ground.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.72, 0.42, 1.0);
uniform float strength = 0.07;

varying float h;

void vertex() {
	h = UV.y; // 0 at the top cap edge, 1 at the bottom
}

void fragment() {
	float edge = pow(abs(dot(NORMAL, VIEW)), 3.0);   // soft sides
	float fade = pow(1.0 - h, 1.6);
	ALBEDO = color.rgb * strength * fade * edge;
}
