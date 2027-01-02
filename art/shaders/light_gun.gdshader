shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, disable fog;

// Volumetric-style light gun beam (tower-only prop, cosmetic per PLAN.md §2.4).
// Additive cone with a soft radial falloff and a subtle flicker; no lights, no probes.

uniform vec3 beam_color : source_color = vec3(0.15, 1.0, 0.25);
uniform float beam_intensity : hint_range(0.0, 4.0, 0.05) = 1.2;
uniform float flicker_speed : hint_range(0.0, 20.0, 0.1) = 6.0;
uniform float flicker_amount : hint_range(0.0, 1.0, 0.01) = 0.08;
uniform float edge_softness : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform float length_fade : hint_range(0.0, 1.0, 0.01) = 0.75;

varying vec3 local_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// Cone axis is local +Z (mesh built as a stretched cone/cylinder along Z).
	// Fade toward the far end so the beam dissolves into the apron mist.
	float along = clamp(local_pos.z * 0.5 + 0.5, 0.0, 1.0);
	float end_fade = 1.0 - smoothstep(1.0 - length_fade, 1.0, along);

	// Radial softness from UV: bright core, soft edge.
	float radial = abs(UV.x * 2.0 - 1.0);
	float core = 1.0 - smoothstep(1.0 - edge_softness, 1.0, radial);

	// Cheap flicker (flashing-red state drives flicker_amount from the rig script).
	float flicker = 1.0 - flicker_amount * (0.5 + 0.5 * sin(TIME * flicker_speed))
		* hash21(vec2(floor(TIME * 24.0), 3.7));

	vec3 colour = beam_color * beam_intensity * core * end_fade * flicker;
	ALBEDO = colour;
	ALPHA = clamp(core * end_fade * beam_intensity, 0.0, 1.0) * 0.6;
}