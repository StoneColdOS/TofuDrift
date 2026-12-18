// The land: five ground textures blended per vertex. COLOR carries the weights, worked out when
// the terrain is built: r = mud (steep banks), g = forest floor (deep in the trees),
// b = moss (damp patches), a = roadside gravel and weeds (along the tarmac). Meadow grass is
// what's left. A second, larger-scale sample of the grass breaks up the tiling.
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

uniform sampler2D t_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_mud : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_forest : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D t_roadside : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 4.0;                 // metres per texture repeat
uniform vec3 tint : source_color = vec3(1.25, 1.28, 1.25);
global uniform float psx_retro;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz / tile;
	vec3 grass = texture(t_grass, uv).rgb;
	vec3 grass_big = texture(t_grass, uv * 0.23 + vec2(0.37, 0.71)).rgb;
	grass = mix(grass, grass_big, 0.35);
	vec4 w = COLOR;
	vec3 c = grass;
	c = mix(c, texture(t_forest, uv * 1.3).rgb, w.g);
	c = mix(c, texture(t_moss, uv * 0.9).rgb, w.b);
	c = mix(c, texture(t_mud, uv).rgb, w.r);
	c = mix(c, texture(t_roadside, uv).rgb, w.a);
	ALBEDO = c * tint;
	ROUGHNESS = mix(0.95, 0.6, w.r);     // mud is a bit shiny
	SPECULAR = 0.3;
}
