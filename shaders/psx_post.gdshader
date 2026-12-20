// Full-screen finish for the 3D world (sits under the HUD): the Silent Hill f grade.
// Muted, sickly green-grey shadows, warm sodium highlights, milky lifted blacks, reds kept
// vivid (spider lilies, tail lights, shrine paint), film grain, heavy vignette, a hint of lens
// fringing at the edges, then the PS2-ish colour steps + ordered dither on top.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float levels = 48.0;          // colour steps per channel
uniform float dither_strength = 0.45; // ordered dither
uniform float vignette = 0.42;
uniform float saturation = 0.62;      // everything but red
uniform float red_keep = 0.85;        // how much of a red's saturation survives (1 = all)
uniform vec3 shadow_tint = vec3(0.88, 1.0, 0.93);   // greenish-grey in the darks
uniform vec3 light_tint = vec3(1.06, 0.98, 0.86);   // sodium warmth in the lights
uniform float lift = 0.028;           // milky blacks (fog never quite lets it go to black)
uniform float contrast = 1.12;
uniform float grain = 0.032;
uniform float fringe = 0.0025;        // chromatic aberration at the edges (UV units)
uniform float grade_amount = 1.0;     // 0 = off (debug toggle)
// 0..1 from the Heat meter: pushes toward the green-gold 'speed' grade.
uniform float heat = 0.0;

const float BAYER[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 v = SCREEN_UV - 0.5;
	float r2 = dot(v, v);
	// lens fringing: red and blue pulled apart a touch toward the corners
	vec2 off = v * r2 * fringe * 8.0;
	vec3 src;
	src.r = texture(screen_tex, SCREEN_UV + off).r;
	src.g = texture(screen_tex, SCREEN_UV).g;
	src.b = texture(screen_tex, SCREEN_UV - off).b;
	vec3 c = src;

	// --- grade
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = mx - mn;
	// "redness": hue near red and actually coloured
	float redness = smoothstep(0.05, 0.25, c.r - max(c.g, c.b)) * smoothstep(0.04, 0.15, sat);
	float s = mix(saturation, red_keep * 1.15, redness);
	vec3 g = mix(vec3(lum), c, s);
	// split tone by brightness
	vec3 tint = mix(shadow_tint, light_tint, smoothstep(0.05, 0.6, lum));
	g *= tint;
	// contrast around mid-grey, then lift the blacks
	g = (g - 0.18) * contrast + 0.18;
	g = g * (1.0 - lift) + lift * vec3(0.92, 1.0, 0.96);
	g = max(g, vec3(0.0));
	c = mix(c, g, grade_amount);

	vec3 heat_g = mix(vec3(lum), c, 1.35) * vec3(0.95, 1.08, 0.62) + vec3(0.03, 0.035, 0.0);
	c = mix(c, heat_g, heat * 0.75);

	// film grain (stronger in the darks, like real film), animated
	float n = hash(FRAGCOORD.xy * 0.5 + fract(TIME * 7.13) * 91.7) - 0.5;
	c += n * grain * (1.2 - lum) * grade_amount;

	// vignette
	c *= 1.0 - r2 * vignette * 2.2;

	// PS2-ish colour steps + ordered dither
	int x = int(mod(FRAGCOORD.x, 4.0));
	int y = int(mod(FRAGCOORD.y, 4.0));
	float d = (BAYER[y * 4 + x] / 16.0 - 0.5) * dither_strength;
	c = floor(c * levels + d + 0.5) / levels;
	COLOR = vec4(c, 1.0);
}
