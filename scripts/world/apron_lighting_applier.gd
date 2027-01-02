@tool
class_name ApronLightingApplier
extends Node3D

## Applies a LightingPreset resource to the scene's lighting, environment, fog and the
## wet-apron shader material. Data-only relighting: assign a LightingPreset in the Inspector
## (or swap the .tres) and the apron restyles without code edits (PLAN.md §5.4 / M3 exit).
##
## GPU budget notes (PLAN.md M0 exit: >= 90 FPS on GTX 1660-class):
##   * No additional dynamic lights are created — the preset only tunes existing ones.
##   * Fog + glow are single-pass; wet apron uses a fake stretched-noise reflection, not a probe.

@export_group("Preset")
## The lighting/mood preset to apply on ready. Swap the .tres to relight the apron.
@export var lighting_preset: LightingPreset

@export_group("Targets")
## WorldEnvironment whose Environment receives sky/fog/glow settings.
@export_node_path("WorldEnvironment") var world_environment_path: NodePath
## DirectionalLight3D used as the sun/key light.
@export_node_path("DirectionalLight3D") var sun_path: NodePath
## Optional fill light (second DirectionalLight3D or OmniLight3D) — tuned but never created.
@export_node_path("Light3D") var fill_light_path: NodePath
## MeshInstance3D(s) using the wet_apron shader; their ShaderMaterial gets wetness/reflection.
## Untyped on purpose: Godot 4 refuses to populate a TypedArray[NodePath] from the
## .tscn text format (Object -> NodePath conversion), which breaks scene loading.
@export var wet_apron_meshes: Array = []

func _ready() -> void:
	_apply_preset.call_deferred()

func _apply_preset() -> void:
	if lighting_preset == null:
		push_warning("ApronLightingApplier: lighting_preset not assigned; leaving scene lighting untouched.")
		return

	var environment: Environment = null
	var world_env := get_node_or_null(world_environment_path) as WorldEnvironment
	if world_env != null:
		environment = world_env.environment
	if environment == null:
		push_warning("ApronLightingApplier: no WorldEnvironment/Environment found to apply preset.")
	else:
		lighting_preset.apply_to_environment(environment)

	var sun := get_node_or_null(sun_path) as DirectionalLight3D
	if sun != null:
		sun.light_energy = lighting_preset.sun_energy
		sun.light_color = lighting_preset.sun_color
		sun.rotation_degrees.x = -lighting_preset.sun_angle_degrees

	var fill := get_node_or_null(fill_light_path) as Light3D
	if fill != null:
		fill.light_energy = lighting_preset.ambient_energy * 0.35

	for entry in wet_apron_meshes:
		var path := NodePath(String(entry))
		if path.is_empty():
			continue
		var mesh_instance := get_node_or_null(path) as MeshInstance3D
		if mesh_instance == null:
			continue
		var material := mesh_instance.material_override as ShaderMaterial
		if material == null and mesh_instance.mesh != null:
			material = mesh_instance.mesh.surface_get_material(0) as ShaderMaterial
		if material != null:
			lighting_preset.apply_to_wet_apron_material(material)