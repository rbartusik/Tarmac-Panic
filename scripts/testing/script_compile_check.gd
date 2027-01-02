extends SceneTree
## Compile/parse verification harness (M0 tooling, not gameplay).
##
## Usage (headless):
##   godot --headless --path . --script res://scripts/testing/script_compile_check.gd
##
## Loads every GDScript under res://scripts, every .tscn under res://scenes and every
## .gdshader under the shader folders, then reports parse errors / load failures.
## Exits non-zero on any failure.

const SCRIPT_DIR := "res://scripts"
const SCENE_DIR := "res://scenes"
const DATA_DIR := "res://data"
const SHADER_DIR := "res://shaders"
const REQUIRED_CLASSES: Array[String] = ["Towbar", "TugController", "FlightOrder", "DelayMeter", "ApronVisualGuides", "ApronGreyboxHud"]


func _init() -> void:
	var failures: Array[String] = []

	failures.append_array(_check_scripts_in_dir(SCRIPT_DIR))
	failures.append_array(_check_scenes_in_dir(SCENE_DIR))
	failures.append_array(_check_shaders_in_dir(SHADER_DIR))
	failures.append_array(_check_shaders_in_dir("res://art/shaders"))
	failures.append_array(_check_resources_in_dir(DATA_DIR))

	for name in REQUIRED_CLASSES:
		if not _global_class_registered(name):
			failures.append("MISSING GLOBAL CLASS: %s (class_name not registered)" % name)

	if failures.is_empty():
		print("[compile-check] PASS: all scripts, scenes and shaders parsed cleanly.")
		quit(0)
		return

	print("[compile-check] FAIL: %d problem(s):" % failures.size())
	for failure in failures:
		print("  - ", failure)
	quit(1)


func _global_class_registered(name: String) -> bool:
	for registered in ProjectSettings.get_global_class_list():
		if typeof(registered) == TYPE_DICTIONARY and String(registered.get("class", "")) == name:
			return true
	return false


func _list_files_in_dir(dir: String, extension: String, depth: int = 0) -> Array[String]:
	var result: Array[String] = []
	var dir_access := DirAccess.open(dir)
	if dir_access == null:
		push_warning("[compile-check] Cannot open directory: %s" % dir)
		return result

	dir_access.list_dir_begin()
	var entry := dir_access.get_next()
	while entry != "":
		if dir_access.current_is_dir():
			if depth < 8 and not entry.begins_with("."):
				result.append_array(_list_files_in_dir(dir.path_join(entry), extension, depth + 1))
		elif entry.ends_with(extension):
			result.append(dir.path_join(entry))
		entry = dir_access.get_next()
	dir_access.list_dir_end()
	return result


func _check_scripts_in_dir(dir: String) -> Array[String]:
	var failures: Array[String] = []
	for path in _list_files_in_dir(dir, ".gd"):
		var script := load(path) as Script
		if script == null:
			failures.append("SCRIPT LOAD FAILED: %s" % path)
			continue
		if script is GDScript:
			var gdscript := script as GDScript
			if gdscript.can_instantiate():
				print("[compile-check] ok script %s" % path)
			else:
				failures.append("SCRIPT PARSE ERROR: %s" % path)
	return failures


func _check_scenes_in_dir(dir: String) -> Array[String]:
	var failures: Array[String] = []
	for path in _list_files_in_dir(dir, ".tscn"):
		var packed := load(path) as PackedScene
		if packed == null:
			failures.append("SCENE LOAD FAILED: %s" % path)
			continue
		var instance := packed.instantiate()
		if instance == null:
			failures.append("SCENE INSTANTIATE FAILED: %s" % path)
			continue
		instance.free()
		print("[compile-check] ok scene  %s" % path)
	return failures


func _check_shaders_in_dir(dir: String) -> Array[String]:
	var failures: Array[String] = []
	for path in _list_files_in_dir(dir, ".gdshader"):
		var shader := load(path) as Shader
		if shader == null:
			failures.append("SHADER LOAD FAILED: %s" % path)
			continue
		print("[compile-check] ok shader %s" % path)
	return failures


## Loads every .tres / .res so broken ext_resource / sub_resource references are caught.
func _check_resources_in_dir(dir: String) -> Array[String]:
	var failures: Array[String] = []
	for path in _list_files_in_dir(dir, ".tres"):
		var resource := load(path)
		if resource == null:
			failures.append("RESOURCE LOAD FAILED: %s" % path)
			continue
		print("[compile-check] ok resource %s" % path)
	for path in _list_files_in_dir(dir, ".res"):
		var resource := load(path)
		if resource == null:
			failures.append("RESOURCE LOAD FAILED: %s" % path)
			continue
		print("[compile-check] ok resource %s" % path)
	return failures