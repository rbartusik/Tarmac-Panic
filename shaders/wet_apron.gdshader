shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 asphalt_color : source_color = vec3(0.14, 0.15, 0.17);
uniform vec3 puddle_color : source_color = vec3(0.06, 0.08, 0.10);
uniform float puddle_scale : hint_range(0.05, 4.0, 0.05) = 0.35;
uniform float puddle_threshold : hint_range(0.0, 1.0, 0.01) = 0.52;
uniform float puddle_softness : hint_range(0.01, 0.3, 0.01) = 0.08;
uniform float dry_roughness : hint_range(0.3, 1.0, 0.01) = 0.86;
uniform float wet_roughness : hint_range(0.02, 0.3, 0.01) = 0.07;
uniform float wetness : hint_range(0.0, 1.0, 0.01) = 0.85;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * puddle_scale;
	float n = value_noise(uv) * 0.65 + value_noise(uv * 2.37 + vec2(11.3, 4.7)) * 0.35;
	float mask = smoothstep(puddle_threshold - puddle_softness, puddle_threshold + puddle_softness, n) * wetness;

	vec2 eps = vec2(0.05, 0.0);
	float nx = value_noise((world_pos.xz + eps.xy) * puddle_scale) - n;
	float nz = value_noise((world_pos.xz + eps.yx) * puddle_scale) - n;
	vec3 ripple_normal = normalize(vec3(-nx * 1.4, 1.0, -nz * 1.4));

	ALBEDO = mix(asphalt_color, puddle_color, mask);
	ROUGHNESS = mix(dry_roughness, wet_roughness, mask);
	SPECULAR = mix(0.35, 0.85, mask);
	NORMAL = mix(NORMAL, (VIEW_MATRIX * vec4(ripple_normal, 0.0)).xyz, mask * 0.35);
}
