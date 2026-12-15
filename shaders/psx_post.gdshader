// Full-screen PS1 finish: 15-bit-ish colour with ordered dither, soft vignette.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float levels = 32.0;
uniform float dither_strength = 1.0;
uniform float vignette = 0.35;

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	int x = int(mod(FRAGCOORD.x, 4.0));
	int y = int(mod(FRAGCOORD.y, 4.0));
	float d = (BAYER[y * 4 + x] / 16.0 - 0.5) * dither_strength;
	c = floor(c * levels + d + 0.5) / levels;
	vec2 v = SCREEN_UV - 0.5;
	c *= 1.0 - dot(v, v) * vignette * 2.0;
	COLOR = vec4(c, 1.0);
}
