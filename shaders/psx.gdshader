// PS1-style surface: vertex snapping + nearest-filtered textures.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform bool has_tex = false;
uniform vec2 uv_scale = vec2(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform bool emission_from_tex = false;
// Vertex snap grid in "virtual pixels" across the screen width. Lower = wobblier.
uniform float snap_res = 240.0;
uniform bool snap = true;

void vertex() {
	UV *= uv_scale;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (snap) {
		vec2 res = vec2(snap_res, snap_res * 0.5625);
		clip.xy = round(clip.xy / clip.w * res) / res * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec4 c = albedo;
	vec3 t = vec3(1.0);
	if (has_tex) {
		t = texture(albedo_tex, UV).rgb;
		c.rgb *= t;
	}
	ALBEDO = c.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	vec3 e = emission.rgb;
	if (emission_from_tex) {
		e = c.rgb;
	}
	EMISSION = e * emission_energy;
}
