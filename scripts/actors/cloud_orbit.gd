class_name CloudOrbit
extends Node3D

const StylePaletteScript = preload("res://scripts/world/style_palette.gd")

## A procedural cloud orbiting mountain peak positions in map-local space.
## Only value anchors are retained; no TileView or scene-node references are held.

const FADE_DURATION: float = 0.3
const ORBIT_SPEED: float = 0.42
const ORBIT_RADIUS_X: float = 1.15
const ORBIT_RADIUS_Z: float = 0.72
const HEIGHT_OFFSET: float = 0.38
const HEIGHT_BOB: float = 0.08
const CLOUD_COLOR: Color = StylePaletteScript.CLOUD
const BLOB_OFFSETS: Array[Vector3] = [
	Vector3(-0.38, 0.00, 0.00),
	Vector3(-0.08, 0.12, 0.03),
	Vector3(0.24, 0.04, -0.02),
	Vector3(0.50, -0.03, 0.04),
]
const BLOB_SCALES: Array[Vector3] = [
	Vector3(0.66, 0.38, 0.42),
	Vector3(0.82, 0.52, 0.55),
	Vector3(0.74, 0.43, 0.48),
	Vector3(0.52, 0.31, 0.37),
]

var _anchors: Array[Vector3] = []
var _anchor: Vector3 = Vector3.ZERO
var _phase: float = 0.0
var _active: bool = false
var _opacity: float = 0.0
var _fade_target: float = 0.0

var _visuals: Node3D = null
var _materials: Array[StandardMaterial3D] = []
var _material_base_colors: Array[Color] = []


func _ready() -> void:
	_ensure_visuals()
	_apply_opacity()
	if not _active and is_zero_approx(_opacity):
		visible = false
		set_process(false)


func rebind(anchors: Array[Vector3]) -> void:
	## Chooses the nearest remaining peak, preserving the current orbit phase.
	## The duplicate prevents callers from mutating our value-only binding.
	_ensure_visuals()
	_anchors = anchors.duplicate()
	if _anchors.is_empty():
		clear()
		return

	_anchors.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return position.distance_squared_to(a) < position.distance_squared_to(b)
	)
	_anchor = _anchors[0]
	_active = true
	visible = true
	_fade_target = 1.0
	set_process(true)


func clear() -> void:
	## Stops orbiting and fades out in FADE_DURATION seconds.
	_anchors.clear()
	_active = false
	_fade_target = 0.0
	if is_zero_approx(_opacity):
		visible = false
		set_process(false)
	else:
		set_process(true)


func fade_out() -> void:
	clear()


func is_active() -> bool:
	return _active


func advance_for_test(delta: float) -> void:
	_advance(delta)


func _process(delta: float) -> void:
	_advance(delta)


func _advance(delta: float) -> void:
	if delta <= 0.0:
		return

	_update_fade(delta)
	if not _active:
		if is_zero_approx(_opacity):
			set_process(false)
		return

	_phase = fmod(_phase + delta * ORBIT_SPEED, TAU)
	position = _anchor + Vector3(
		cos(_phase) * ORBIT_RADIUS_X,
		HEIGHT_OFFSET + sin(_phase * 2.0) * HEIGHT_BOB,
		sin(_phase) * ORBIT_RADIUS_Z
	)
	var breathing_scale: float = 1.0 + sin(_phase * 1.7) * 0.04
	scale = Vector3.ONE * breathing_scale


func _update_fade(delta: float) -> void:
	var fade_step: float = delta / FADE_DURATION
	_opacity = move_toward(_opacity, _fade_target, fade_step)
	_apply_opacity()
	if is_zero_approx(_opacity) and is_zero_approx(_fade_target):
		visible = false
	elif _opacity > 0.0 or _fade_target > 0.0:
		visible = true


func _ensure_visuals() -> void:
	if is_instance_valid(_visuals):
		return
	_visuals = get_node_or_null("Visuals") as Node3D
	if _visuals == null:
		_visuals = Node3D.new()
		_visuals.name = &"Visuals"
		add_child(_visuals)

	if _visuals.get_child_count() == 0:
		_build_procedural_cloud()
	else:
		_capture_existing_materials(_visuals)


func _build_procedural_cloud() -> void:
	var blob_mesh: SphereMesh = SphereMesh.new()
	blob_mesh.radius = 0.5
	blob_mesh.height = 1.0
	blob_mesh.radial_segments = 8
	blob_mesh.rings = 4

	var cloud_material: StandardMaterial3D = StandardMaterial3D.new()
	cloud_material.albedo_color = Color(CLOUD_COLOR, 0.86)
	cloud_material.metallic = 0.0
	cloud_material.roughness = 1.0
	cloud_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_register_material(cloud_material)

	for index: int in BLOB_OFFSETS.size():
		var blob: MeshInstance3D = MeshInstance3D.new()
		blob.name = "Blob%02d" % (index + 1)
		blob.mesh = blob_mesh
		blob.material_override = cloud_material
		blob.position = BLOB_OFFSETS[index]
		blob.scale = BLOB_SCALES[index]
		blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visuals.add_child(blob)


func _register_material(material: StandardMaterial3D) -> void:
	if material in _materials:
		return
	_materials.append(material)
	_material_base_colors.append(material.albedo_color)


func _capture_existing_materials(node: Node) -> void:
	for child: Node in node.get_children():
		if child is MeshInstance3D:
			var mesh_instance: MeshInstance3D = child
			if mesh_instance.material_override is StandardMaterial3D:
				var local_material: StandardMaterial3D = mesh_instance.material_override.duplicate()
				local_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh_instance.material_override = local_material
				_register_material(local_material)
		_capture_existing_materials(child)


func _apply_opacity() -> void:
	for index: int in _materials.size():
		var color: Color = _material_base_colors[index]
		color.a *= clampf(_opacity, 0.0, 1.0)
		_materials[index].albedo_color = color
