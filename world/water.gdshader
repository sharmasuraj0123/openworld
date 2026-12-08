// Ocean surface: depth-tinted colour, shoreline foam, two scrolling normal layers.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.02, 0.10, 0.16);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.42, 0.45);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 1.0);
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz;
	vec3 n1 = texture(normal_map, uv * 0.025 + TIME * vec2(0.012, 0.008)).rgb;
	vec3 n2 = texture(normal_map, uv * 0.061 - TIME * vec2(0.010, 0.017)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.6;

	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float water_depth = clamp(VERTEX.z - behind.z, 0.0, 200.0);
	float d = 1.0 - exp(-water_depth * 0.18);
	float foam = 1.0 - smoothstep(0.0, 0.7, water_depth);

	ALBEDO = mix(mix(shallow_color, deep_color, d), foam_color, foam * 0.6);
	ALPHA = clamp(mix(0.35, 0.96, d) + foam * 0.3, 0.0, 1.0);
	ROUGHNESS = 0.04;
	SPECULAR = 0.6;
}
