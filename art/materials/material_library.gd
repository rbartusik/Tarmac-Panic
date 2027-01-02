class_name MaterialLibrary
extends Resource

## Shared material library (PLAN.md §5.4: "enforced via shared material library, no per-scene
## ad-hoc materials").
##
## Owns the glossy/matte contrasts used across the apron: wet apron, matte concrete, rubber,
## painted line paints, and the colour-coded props that pop under overcast. Every scene samples
## from here so a single edit relights/retextures the whole apron.
##
## GPU budget: all materials are StandardMaterial3D or the cheap procedural .gdshader materials;
## no reflection probes, no additional dynamic lights.

# --- Ground / apron surfaces ---
## Wet apron (glossy): the main drivable surface, driven by wet_apron.gdshader.
@export var wet_apron: ShaderMaterial
## Matte concrete: apron shoulders, hangar floors, kerbs — high roughness, no specular pop.
@export var matte_concrete: StandardMaterial3D
## Matte rubber: chocks, wheel chocks, tyre piles, hose rubber — near-zero specular.
@export var matte_rubber: StandardMaterial3D

# --- Painted line work (diegetic markings, unshaded so they read under any preset) ---
## Painted yellow: apron boundary, slot outlines, hold-short lines.
@export var paint_yellow: StandardMaterial3D
## Painted white: taxiway centreline, slot numbers, stand markings.
@export var paint_white: StandardMaterial3D
## Painted red: fire points, no-park zones, danger areas.
@export var paint_red: StandardMaterial3D

# --- Colour-coded props (pop under overcast per PLAN.md §5.4) ---
## Yellow chocks / safety props.
@export var prop_yellow: StandardMaterial3D
## Green fuel nozzle (Avgas).
@export var fuel_nozzle_green: StandardMaterial3D
## Blue fuel nozzle (Jet-A).
@export var fuel_nozzle_blue: StandardMaterial3D

# --- Structures ---
## Hangar shell / doors: matte painted metal.
@export var hangar_metal: StandardMaterial3D
## Tug body paint.
@export var tug_paint: StandardMaterial3D

## Returns the shared material for a semantic role, or null if unassigned.
func get_material(role: StringName) -> Material:
	match role:
		&"wet_apron": return wet_apron
		&"matte_concrete": return matte_concrete
		&"matte_rubber": return matte_rubber
		&"paint_yellow": return paint_yellow
		&"paint_white": return paint_white
		&"paint_red": return paint_red
		&"prop_yellow": return prop_yellow
		&"fuel_nozzle_green": return fuel_nozzle_green
		&"fuel_nozzle_blue": return fuel_nozzle_blue
		&"hangar_metal": return hangar_metal
		&"tug_paint": return tug_paint
	return null