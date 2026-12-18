// Distant mountain ridge + starry sky painted on a ring around the map. Ignores fog.
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;

uniform vec4 sky_top : source_color = vec4(0.02, 0.025, 0.07, 1.0);
uniform vec4 sky_low : source_color = vec4(0.09, 0.1, 0.2, 1.0);
uniform vec4 ridge_near : source_color = vec4(0.035, 0.045, 0.09, 1.0);
uniform vec4 ridge_far : source_color = vec4(0.06, 0.07, 0.14, 1.0);

global uniform float grid_flash;
// Weather: how much the fog swallows the sky (stars gone, ridges a grey silhouette).
global uniform float sky_haze;
global uniform vec4 haze_color;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float a = atan(wpos.z, wpos.x);
	float y = wpos.y;
	float far_r = 70.0 + 30.0 * sin(a * 2.0 + 0.7) + 14.0 * sin(a * 9.0) + 5.0 * sin(a * 23.0);
	float near_r = 45.0 + 22.0 * sin(a * 3.0) + 10.0 * sin(a * 7.0 + 1.3) + 4.0 * sin(a * 19.0);
	vec3 col = mix(sky_low.rgb, sky_top.rgb, clamp((y - 20.0) / 160.0, 0.0, 1.0));
	vec2 cell = floor(vec2(a * 220.0, y * 1.2));
	if (hash(cell) > 0.996 && y > far_r + 10.0) {
		col += vec3(0.6, 0.65, 0.8) * hash(cell + 3.1);
	}
	if (y < far_r) col = ridge_far.rgb;
	if (y < near_r) col = ridge_near.rgb;
	if (grid_flash > 0.001) {
		float edge = step(abs(y - near_r), 0.8) + step(abs(y - far_r), 0.8) * 0.6;
		col = mix(col, vec3(0.25, 0.55, 1.0) * edge, grid_flash);
	}
	col = mix(col, haze_color.rgb, sky_haze);
	ALBEDO = col;
}
