// Old map paper: warm parchment, fibres, blotchy stains, darker burnt edges.
shader_type canvas_item;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
	return v;
}

void fragment() {
	vec2 p = UV * vec2(12.0, 15.0);
	vec3 base = vec3(0.84, 0.76, 0.57);
	float stain = fbm(p * 0.6);
	float blot = smoothstep(0.55, 0.8, fbm(p * 0.25 + 7.0));
	float fibre = noise(vec2(UV.x * 900.0, UV.y * 60.0)) * 0.5 + noise(vec2(UV.x * 70.0, UV.y * 1100.0)) * 0.5;
	vec3 c = base * (0.9 + 0.14 * stain) - vec3(0.08, 0.07, 0.04) * blot;
	c *= 0.96 + 0.05 * fibre;
	vec2 e = min(UV, 1.0 - UV);
	float edge = 1.0 - smoothstep(0.0, 0.06 + 0.03 * fbm(p * 2.0), min(e.x, e.y));
	c = mix(c, vec3(0.45, 0.3, 0.16), edge * 0.7);
	COLOR = vec4(c, 1.0);
}
