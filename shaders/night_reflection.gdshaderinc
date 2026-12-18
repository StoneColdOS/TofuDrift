// Fake night-time reflection for glossy things (car paint, chrome, glass). There's no sky to
// reflect, so we paint one: dark sky, a faint glow at the horizon, a string of warm town lights
// along it that slide as the car turns, and a soft overhead streak like a lamp passing over.
// Values are in linear light (the handheld's renderer): small numbers go a long way.
// r: world-space reflection vector, ndv: dot(normal, view) for the fresnel.
vec3 night_reflection(vec3 r, float ndv) {
	float fres = 0.04 + 0.96 * pow(1.0 - clamp(ndv, 0.0, 1.0), 4.0);
	float up = clamp(r.y, -1.0, 1.0);
	vec3 sky = mix(vec3(0.03, 0.035, 0.06), vec3(0.004, 0.006, 0.014), smoothstep(0.0, 0.6, up));
	sky = mix(vec3(0.004, 0.004, 0.006), sky, smoothstep(-0.2, 0.02, up));   // dark ground below the horizon
	float az = atan(r.x, r.z) * 22.0;
	float cell = floor(az);
	float rnd = fract(sin(cell * 91.7) * 43758.5);
	float dotx = smoothstep(0.3, 0.0, abs(fract(az) - 0.5)) * step(0.5, rnd);
	float band = exp(-abs(up - 0.04) * 40.0);
	vec3 town = mix(vec3(1.0, 0.55, 0.22), vec3(0.5, 0.8, 1.0), step(0.85, rnd)) * dotx * band * 1.8;
	float streak = exp(-abs(up - 0.5) * 9.0) * 0.05;
	return (sky + town + vec3(1.0, 0.75, 0.5) * streak) * fres;
}
