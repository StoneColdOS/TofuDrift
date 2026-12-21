// The corner map has no frame: it fades out in a soft circle so it floats over the road.
shader_type canvas_item;
uniform vec2 center;      // in viewport pixels
uniform float radius = 50.0;
void fragment() {
	float d = distance(FRAGCOORD.xy, center) / radius;
	COLOR.a *= 1.0 - smoothstep(0.7, 1.0, d);
}
