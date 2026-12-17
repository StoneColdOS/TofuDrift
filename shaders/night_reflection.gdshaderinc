// Fake night-time reflection for glossy things (car paint, chrome, glass). There's no sky to
// reflect, so we paint one: dark sky, a glowing horizon, a string of warm town lights along it
// that slide as the car turns, and a soft overhead streak like a lamp passing over the roof.
// r: world-space reflection vector, ndv: dot(normal, view) for the fresnel.
vec3 night_reflection(vec3 r, float ndv) {
	float fres = 0.08 + 0.92 * pow(1.0 - clamp(ndv, 0.0, 1.0), 3.0);
	float up = clamp(r.y, -1.0, 1.0);
	vec3 sky = mix(vec3(0.14, 0.18, 0.34), vec3(0.02, 0.03, 0.08), smoothstep(0.0, 0.6, up));
	sky = mix(vec3(0.03, 0.03, 0.04), sky, smoothstep(-0.2, 0.02, up));   // dark ground below the horizon
	float az = atan(r.x, r.z) * 22.0;
	float cell = floor(az);
	float rnd = fract(sin(cell * 91.7) * 43758.5);
	float dotx = smoothstep(0.32, 0.0, abs(fract(az) - 0.5)) * step(0.5, rnd);
	float band = exp(-abs(up - 0.04) * 32.0);
	vec3 town = mix(vec3(1.0, 0.6, 0.28), vec3(0.6, 0.85, 1.0), step(0.85, rnd)) * dotx * band * 3.5;
	float streak = exp(-abs(up - 0.5) * 7.0) * 0.22;
	return (sky + town + vec3(1.0, 0.78, 0.55) * streak) * fres;
}
