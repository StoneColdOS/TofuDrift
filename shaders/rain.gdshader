// Rain: a fixed cloud of streaks in a box that wraps around the camera, so it costs one draw call
// and never runs out. Streaks fall in world space (drive through them), slant with the wind, face
// the camera, and fade with distance. amount 0..1 thins them out (rain coming and going).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float count = 900.0;
uniform float speed = 17.0;
uniform vec2 wind = vec2(1.2, 0.6);
uniform float box = 30.0;
uniform float box_h = 16.0;
uniform vec4 tint : source_color = vec4(0.7, 0.75, 0.85, 0.38);

varying float fade;

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 seed = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;    // instance origin: its slot in the box
	float t = TIME * speed;
	vec3 p;
	p.y = cam.y + mod(seed.y - t - cam.y + box_h * 0.5, box_h) - box_h * 0.35;
	vec2 drift = wind * (t / speed);
	p.xz = cam.xz + mod(seed.xz + drift - cam.xz + box * 0.5, vec2(box)) - box * 0.5;
	vec3 dir = normalize(vec3(wind.x, -speed, wind.y));
	vec3 to_cam = normalize(cam - p);
	vec3 side = normalize(cross(dir, to_cam));
	vec3 world = p + side * VERTEX.x - dir * VERTEX.y;
	float on = step(float(INSTANCE_ID), amount * count);
	world = mix(cam - to_cam * 0.0 + vec3(0.0, -1000.0, 0.0), world, on);
	float d = length(p - cam);
	fade = on * smoothstep(box * 0.5, 4.0, d) * smoothstep(0.8, 2.5, d);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade * (1.0 - abs(UV.x * 2.0 - 1.0));
}
