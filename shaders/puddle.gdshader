// A spilled broth puddle: a soft-edged wet blob, a bright meniscus line where the liquid edge
// catches the light, a glossy highlight, faint oil beads and the odd scallion fleck.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 broth : source_color = vec3(0.72, 0.56, 0.36);
uniform float seed = 0.0;
uniform float spread = 1.0;     // 0..1 as it spreads out on landing

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.3) * 43758.5453); }

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = atan(p.y, p.x);
	float r = length(p);
	// gently uneven outline (liquid, not a cookie)
	float edge = 0.7 + 0.07 * sin(a * 2.0 + seed * 5.0) + 0.04 * sin(a * 3.0 + seed * 11.0);
	edge *= mix(0.4, 1.0, spread);
	float t = r / edge;
	if (t > 1.0) { discard; }
	vec3 col = broth * mix(1.05, 0.9, t);
	// faint oil beads
	vec2 g = p * 5.0;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	vec2 off = vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5;
	float oil = step(0.7, hash(cell)) * smoothstep(0.2, 0.1, length(f - off * 0.4)) * step(t, 0.8);
	col = mix(col, vec3(1.0, 0.82, 0.45), oil * 0.4);
	// a scallion fleck or two
	vec2 g2 = p * 2.5;
	vec2 c2 = floor(g2);
	vec2 o2 = (vec2(hash(c2 + 5.0), hash(c2 + 9.0)) - 0.5) * 0.5;
	float fleck = smoothstep(0.12, 0.07, length((fract(g2) - 0.5 - o2) * vec2(1.0, 2.0))) * step(0.85, hash(c2 + 19.0)) * step(t, 0.75);
	col = mix(col, vec3(0.32, 0.68, 0.22), fleck);
	ALBEDO = col;
	ROUGHNESS = 0.05;
	SPECULAR = 1.0;
	// wet look: bright rim line + a soft highlight streak
	float rim = smoothstep(0.82, 0.95, t) * (1.0 - smoothstep(0.95, 1.0, t));
	float hl = smoothstep(0.45, 0.0, length((p / max(edge, 0.01) - vec2(-0.3, -0.35)) * vec2(1.0, 2.4)));
	EMISSION = vec3(1.0, 0.95, 0.85) * (hl * 0.4 + rim * 0.18);
	ALPHA = smoothstep(1.0, 0.9, t) * 0.92;    // soft, thin edge
}
