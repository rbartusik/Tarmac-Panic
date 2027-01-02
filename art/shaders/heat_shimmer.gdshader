shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded, disable fog;

// Jet exhaust heat shimmer: a transparent billboard/quad behind a running engine that
// refracts and distorts the backdrop with animated noise. No screen-texture probe, so it
// stays cheap enough for multiple engines within the Forward+ light budget.

uniform float distortion_strength : hint_range(0.0, 0.2, 0.005) = 0.035;
uniform float scroll_speed : hint_range(0.0, 4.0, 0.05) = 1.6;
uniform float noise_scale : hint_range(0.5, 20.0, 0.1) = 8.0;
uniform float plume_opacity : hint_range(0.0, 1.0, 0.01) = 0.18;
uniform vec3 plume_tint : source_color = vec3(0.85, 0.88, 0.92);
uniform float edge_softness : hint_range(0.0, 0.5, 0.01) = 0.4;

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
	// Plume mask: narrow at the nozzle (v=0), widening and fading downstream (v=1).
	float across = abs(UV.x * 2.0 - 1.0);
	float width = mix(0.25, 1.0, UV.y);
	float mask = (1.0 - smoothstep(width * (1.0 - edge_softness), width, across)) * (1.0 - smoothstep(0.55, 1.0, UV.y));

	// Rising heat distortion: two noise layers scrolling upward at different rates.
	float t = TIME * scroll_speed;
	float n = value_noise(vec2(UV.x * noise_scale, UV.y * noise_scale * 0.5 - t)) * 0.65
		+ value_noise(vec2(UV.x * noise_scale * 2.3 + 7.1, UV.y * noise_scale - t * 1.7)) * 0.35;

	// Refract the background by perturbing the screen-space UV.
	vec2 distortion = (n - 0.5) * distortion_strength * mask;
	SCREEN_UV = clamp(SCREEN_UV + distortion, vec2(0.001), vec2(0.999));

	float shimmer = smoothstep(0.45, 0.9, n);
	ALBEDO = plume_tint * shimmer;
	ALPHA = mask * plume_opacity * (0.5 + 0.5 * shimmer);
	ROUGHNESS = 0.4;
}