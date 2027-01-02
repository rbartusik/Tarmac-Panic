shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// Additive decal-style puddle: a flat quad laid just above the apron that fakes a
// reflected sky sheen plus a ripple normal, without any reflection probe.
// Keep instances few and small (decals, not full-surface overlays) for GPU budget.

uniform vec3 sky_tint : source_color = vec3(0.55, 0.63, 0.74);
uniform vec3 deep_tint : source_color = vec3(0.05, 0.07, 0.10);
uniform float ripple_scale : hint_range(0.5, 20.0, 0.1) = 6.0;
uniform float ripple_speed : hint_range(0.0, 4.0, 0.05) = 0.35;
uniform float opacity : hint_range(0.0, 1.0, 0.01) = 0.55;
uniform float edge_softness : hint_range(0.0, 0.5, 0.01) = 0.35;

varying vec2 uv_local;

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
	uv_local = UV;
}

void fragment() {
	// Circular puddle mask with a soft rim.
	vec2 centered = UV * 2.0 - 1.0;
	float radius = length(centered);
	float mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, radius);
	if (mask <= 0.001) {
		discard;
	}

	// Animated ripple normal fake: two noise layers scrolling in opposite directions.
	float t = TIME * ripple_speed;
	float n = value_noise(UV * ripple_scale + vec2(t, -t * 0.5)) * 0.6
		+ value_noise(UV * ripple_scale * 2.1 - vec2(t * 0.7, t * 0.3)) * 0.4;

	// Fake sky reflection: fresnel-ish brightening toward the puddle rim + ripple sheen.
	float rim_sheen = smoothstep(0.35, 1.0, radius);
	float sparkle = smoothstep(0.55, 0.95, n);
	vec3 colour = mix(deep_tint, sky_tint, rim_sheen * 0.75 + sparkle * 0.25);

	ALBEDO = colour;
	ALPHA = mask * opacity * (0.65 + 0.35 * n);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
}