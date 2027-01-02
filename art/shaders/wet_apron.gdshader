shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// --- Apron surface colours (shared material library: wet apron vs matte concrete) ---
uniform vec3 asphalt_color : source_color = vec3(0.14, 0.15, 0.17);
uniform vec3 puddle_color : source_color = vec3(0.06, 0.08, 0.10);
uniform float puddle_scale : hint_range(0.05, 4.0, 0.05) = 0.35;
uniform float puddle_threshold : hint_range(0.0, 1.0, 0.01) = 0.52;
uniform float puddle_softness : hint_range(0.01, 0.3, 0.01) = 0.08;
uniform float dry_roughness : hint_range(0.3, 1.0, 0.01) = 0.86;
uniform float wet_roughness : hint_range(0.02, 0.3, 0.01) = 0.07;
uniform float wetness : hint_range(0.0, 1.0, 0.01) = 0.85;

// --- Puddle edge readability (grip zones read from the cab camera) ---
uniform vec3 puddle_edge_color : source_color = vec3(0.62, 0.72, 0.80);
uniform float puddle_edge_strength : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform float puddle_edge_width : hint_range(0.005, 0.4, 0.005) = 0.08;
uniform float puddle_edge_roughness : hint_range(0.02, 1.0, 0.01) = 0.35;
uniform float show_grip_debug : hint_range(0.0, 1.0, 0.01) = 0.0;

// --- Cheap fake reflection / specular star field (no screen-space probe: mid-GPU friendly) ---
uniform float reflection_strength : hint_range(0.0, 1.0, 0.01) = 0.35;
uniform float reflection_stretch : hint_range(0.5, 8.0, 0.1) = 3.0;
uniform vec3 light_direction : source_color = vec3(0.4, 0.85, 0.35);

varying vec3 world_pos;
varying vec3 world_normal;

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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = world_pos.xz * puddle_scale;
	float n = value_noise(uv) * 0.65 + value_noise(uv * 2.37 + vec2(11.3, 4.7)) * 0.35;
	float mask = smoothstep(puddle_threshold - puddle_softness, puddle_threshold + puddle_softness, n) * wetness;

	vec2 eps = vec2(0.05, 0.0);
	float nx = value_noise((world_pos.xz + eps.xy) * puddle_scale) - n;
	float nz = value_noise((world_pos.xz + eps.yx) * puddle_scale) - n;
	vec3 ripple_normal = normalize(vec3(-nx * 1.4, 1.0, -nz * 1.4));

	// Puddle boundary rim: a bright band that tracks the wet/dry contour so grip zones are
	// legible from CabCamera even where the fill contrast alone is too subtle.
	float contour = abs(n - puddle_threshold);
	float edge_width = max(puddle_edge_width, 0.001);
	float rim = (1.0 - smoothstep(edge_width * 0.35, edge_width, contour)) * wetness;

	ALBEDO = mix(asphalt_color, puddle_color, mask);
	ALBEDO = mix(ALBEDO, puddle_edge_color, rim * puddle_edge_strength);
	ROUGHNESS = mix(dry_roughness, wet_roughness, mask);
	ROUGHNESS = mix(ROUGHNESS, puddle_edge_roughness, rim * puddle_edge_strength);

	// Grip debug view: magenta fill marks the grip (wet) zone, cyan marks dry apron.
	if (show_grip_debug > 0.0) {
		vec3 dry_view = vec3(0.10, 0.55, 0.75);
		vec3 wet_view = vec3(0.85, 0.10, 0.55);
		ALBEDO = mix(ALBEDO, mix(dry_view, wet_view, mask), show_grip_debug);
	}

	// Fake reflected sky/light sheen: stretched noise along the light direction, only on wet
	// pixels. Cheaper than a reflection probe and holds 90+ FPS on GTX 1660-class hardware.
	vec3 view_dir = normalize(VIEW);
	vec3 reflect_dir = reflect(-view_dir, ripple_normal);
	float sky_fresnel = pow(clamp(1.0 - dot(view_dir, world_normal), 0.0, 1.0), 3.0);
	float streak = value_noise(vec2(dot(reflect_dir.xz, light_direction.xz) * reflection_stretch, reflect_dir.y * 4.0));
	float sheen = mask * reflection_strength * sky_fresnel * smoothstep(0.45, 0.9, streak);
	ALBEDO += vec3(0.35, 0.42, 0.52) * sheen;
	ROUGHNESS = mix(ROUGHNESS, wet_roughness * 0.6, sheen);

	SPECULAR = mix(0.35, 0.85, mask);
	NORMAL = mix(NORMAL, (VIEW_MATRIX * vec4(ripple_normal, 0.0)).xyz, mask * 0.35);
}