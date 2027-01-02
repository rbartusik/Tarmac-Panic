class_name LightingPreset
extends Resource

## Lighting/mood preset resource (PLAN.md §5.4).
##
## Holds the knobs for one apron lighting preset so a LevelConfig or WorldEnvironment can
## apply a consistent look without code edits. Presets are data-only: swap the .tres and the
## apron relights (dawn shift / overcast / floodlit night).
##
## Everything here is applied by `scripts/world/apron_lighting_applier.gd` (or manually in the
## Inspector): sky, sun/fill lights, fog, and the wet-apron shader parameters.

enum Preset {
	DawnShift,    # long warm shadows, hangar floodlights still on, apron mist
	Overcast,     # flat grey, bold colour-coded props pop
	FloodlitNight # tower beam, jet nav strobes, wet apron specular star field
}

@export var preset: Preset = Preset.Overcast
@export_range(0.0, 1.0, 0.01) var wetness: float = 0.85
@export_range(0.0, 1.0, 0.01) var reflection_strength: float = 0.35
@export var ambient_energy: float = 0.55
@export var sun_energy: float = 0.75
@export var sun_color: Color = Color(0.95, 0.96, 1.0)
@export var sun_angle_degrees: float = 55.0
@export var sky_tint: Color = Color(0.55, 0.62, 0.72)
@export var ground_tint: Color = Color(0.22, 0.23, 0.25)
@export var fog_density: float = 0.0025
@export var fog_color: Color = Color(0.62, 0.66, 0.72)
@export var glow_amount: float = 0.35

## Applies this preset onto a WorldEnvironment's Environment resource.
func apply_to_environment(environment: Environment) -> void:
	if environment == null:
		return

	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = ambient_energy
	environment.fog_enabled = true
	environment.fog_light_color = fog_color
	environment.fog_density = fog_density
	environment.fog_light_energy = ambient_energy

	# Glow is intentionally NOT created here: it needs an Environment.Compositor
	# which is absent by default in a greybox scene, and an extra compositor pass
	# is exactly what PLAN.md's GPU budget forbids. Use `glow_amount` as the knob
	# for a future authored Compositor (.tres) instead of paying for it at runtime.

	# Tinting the sky material is cheaper and more predictable than relying on
	# Environment.sky_tint, which is only honoured by some background modes.
	environment.background_mode = Environment.BG_SKY
	if environment.sky != null and environment.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = environment.sky.sky_material
		sky_mat.sky_top_color = sky_tint
		sky_mat.sky_horizon_color = sky_tint.lerp(Color.WHITE, 0.35)
		sky_mat.ground_bottom_color = ground_tint
		sky_mat.ground_horizon_color = fog_color
		sky_mat.sky_energy_multiplier = maxf(ambient_energy, 0.05)
		sky_mat.ground_energy_multiplier = maxf(ambient_energy * 0.5, 0.02)

## Applies the wetness/reflection knobs onto a ShaderMaterial that uses wet_apron.gdshader.
func apply_to_wet_apron_material(material: ShaderMaterial) -> void:
	if material == null:
		return
	material.set_shader_parameter("wetness", wetness)
	material.set_shader_parameter("reflection_strength", reflection_strength)