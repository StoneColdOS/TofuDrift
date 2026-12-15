// Distant giants: flat dark silhouettes that ignore the fog so they loom through it.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

uniform vec4 color : source_color = vec4(0.085, 0.09, 0.17, 1.0);
uniform vec4 glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float glow_energy = 0.0;

varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 c = color.rgb * (0.85 + clamp(wy / 140.0, 0.0, 1.0) * 0.6);   // faint sky-lit tops
	ALBEDO = c + glow.rgb * glow_energy;
}
