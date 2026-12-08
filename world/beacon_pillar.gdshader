// Tall additive light column so beacons can be spotted from across the island.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.25, 1.0);
uniform float half_height = 80.0;
instance uniform float strength = 1.0;

varying float v_h;

void vertex() {
	v_h = VERTEX.y;
}

void fragment() {
	float t = clamp((v_h + half_height) / (2.0 * half_height), 0.0, 1.0);
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float pulse = 0.85 + 0.15 * sin(TIME * 2.0 - t * 12.0);
	ALBEDO = tint.rgb * (1.0 - t) * (1.0 - t) * mix(0.25, 1.0, rim) * pulse * 1.5 * strength;
}
