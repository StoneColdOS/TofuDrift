// Surface shader. Smooth by default; with the global psx_retro = 1 it goes PS1:
// vertex snapping (wobbly edges) + hard nearest-pixel textures.
shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = false;
uniform vec2 uv_scale = vec2(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform bool emission_from_tex = false;
uniform vec3 lamp_tint = vec3(1.0);   // lamp lenses: tints the glow (a red tail lens glows red even where the scan is grey)
uniform bool use_vertex_color = false;
uniform bool crisp = false;   // pixel-art texture: hard texels at any resolution
global uniform float psx_crisp;   // the PS2 look: every texture gets hard texels
// The car's skin: rain beads and streaks while it's wet, mud that builds up off-road.
uniform bool car_body = false;
global uniform float car_wet;
global uniform float car_dirt;   // tint (and emission) by the mesh's vertex colours
// Car paint: a fake night-sky reflection (dark sky, a warm band of far-off town lights at the
// horizon, the odd moving streak) added on top, stronger at glancing angles. 0 = off.
uniform float gloss : hint_range(0.0, 2.0) = 0.0;
// Vertex snap grid in "virtual pixels" across the screen width. Lower = wobblier.
uniform float snap_res = 240.0;
uniform bool snap = true;
global uniform float psx_retro;   // 0 smooth (default), 1 PS1 look
// Wireframe flash (max Heat / mountain glitches). Driven globally by the game.
global uniform float grid_flash;
uniform vec4 grid_color : source_color = vec4(0.25, 0.55, 1.0, 1.0);
uniform float grid_size = 1.6;
uniform bool grid_object_space = false;   // true for things that move (the car)

varying vec3 grid_pos;

#include "res://shaders/night_reflection.gdshaderinc"

void vertex() {
	UV *= uv_scale;
	grid_pos = grid_object_space ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	if (snap && psx_retro > 0.5) {
		vec2 res = vec2(snap_res, snap_res * 0.5625);
		clip.xy = round(clip.xy / clip.w * res) / res * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	vec4 c = albedo;
	vec3 t = vec3(1.0);
	if (has_tex) {
		vec2 uv = UV;
		if (psx_retro > 0.5 || crisp || psx_crisp > 0.5) {   // hard texels, the PS1 way (mip chosen from the real UV)
			vec2 ts = vec2(textureSize(albedo_tex, 0));
			uv = (floor(uv * ts) + 0.5) / ts;
			t = textureGrad(albedo_tex, uv, dFdx(UV), dFdy(UV)).rgb;
		} else {
			t = texture(albedo_tex, uv).rgb;
		}
		c.rgb *= t;
	}
	if (use_vertex_color) {
		c.rgb *= COLOR.rgb;
	}
	ALBEDO = c.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	vec3 e = emission.rgb;
	if (emission_from_tex) {
		e = c.rgb * lamp_tint;
	}
	if (use_vertex_color) {
		e *= COLOR.rgb;
	}
	EMISSION = e * emission_energy;
	float shine = gloss;
	if (car_body) {
		vec3 op = grid_pos;                                   // car model space
		vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		// mud: caked along the sills and bumpers, flecks higher up the more you go off-road
		float low = 1.0 - smoothstep(0.1, 0.55, op.y);       // sills, bumpers, wheel arches
		float mid = 1.0 - smoothstep(0.4, 0.95, op.y);       // flecks thrown up the doors
		float n1 = fract(sin(dot(floor(op * 22.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float n2 = fract(sin(dot(floor(op * 7.0), vec3(39.3468, 11.135, 83.155))) * 43758.5453);
		float band = smoothstep(0.0, 1.0, car_dirt * 1.6 * low - n2 * 0.5);   // ragged edge, not a stripe
		float fleck = step(1.0 - car_dirt * 0.3 * mid, n1);
		float mud = clamp(max(band, fleck * 0.85), 0.0, 1.0);
		ALBEDO = mix(ALBEDO, vec3(0.13, 0.1, 0.065), mud * 0.9);
		ROUGHNESS = mix(ROUGHNESS, 1.0, mud);
		shine *= 1.0 - mud;
		// rain: round beads on top, drawn-out streaks down the sides, the paint a touch darker
		bool top = abs(nw.y) > 0.6;
		vec2 bp = top ? op.xz : (abs(nw.x) > 0.5 ? op.zy : op.xy);
		vec2 g = bp * (top ? vec2(30.0) : vec2(30.0, 10.0));
		vec2 cell = floor(g);
		float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
		vec2 off = vec2(fract(h * 13.7), fract(h * 71.3)) - 0.5;
		vec2 d = (fract(g) - 0.5 - off * 0.4) * (top ? vec2(1.0) : vec2(1.0, 0.5));
		float bead = step(0.5, h) * smoothstep(0.2, 0.08, length(d)) * car_wet * (1.0 - mud);
		ALBEDO *= 1.0 - 0.12 * car_wet;
		ROUGHNESS = mix(ROUGHNESS, 0.06, car_wet * 0.6 * (1.0 - mud));
		EMISSION += vec3(0.55, 0.6, 0.7) * bead * 0.06;
		shine *= 1.0 + 0.15 * car_wet;
	}
	if (shine > 0.0) {
		vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		EMISSION += night_reflection(reflect(-v, n), dot(NORMAL, VIEW)) * shine;
	}
	if (grid_flash > 0.001) {
		vec3 p = grid_pos / grid_size;
		vec3 fw = fwidth(p);
		vec3 d = abs(fract(p - 0.5) - 0.5) / max(fw, vec3(1e-4));
		d = mix(vec3(1e3), d, step(vec3(1e-3), fw));   // ignore axes a flat surface doesn't vary along
		float line = 1.0 - clamp(min(min(d.x, d.y), d.z), 0.0, 1.0);
		line *= clamp(1.0 - (max(max(fw.x, fw.y), fw.z) - 0.12) * 4.0, 0.0, 1.0);   // fade where cells get too small
		ALBEDO = mix(ALBEDO, vec3(0.0), grid_flash);
		EMISSION = mix(EMISSION, grid_color.rgb * line * 4.0, grid_flash);
	}
}
