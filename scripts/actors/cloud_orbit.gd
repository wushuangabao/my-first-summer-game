class_name CloudOrbit
extends Node3D

const StylePaletteScript = preload("res://scripts/world/style_palette.gd")

## A two-layer ink-wash particle cloud orbiting mountain peak positions in
## map-local space. Only value anchors are retained; scene nodes are never held.

const FADE_DURATION: float = 0.3
const ORBIT_SPEED: float = 0.42
const ORBIT_RADIUS_X: float = 1.15
const ORBIT_RADIUS_Z: float = 0.72
const HEIGHT_OFFSET: float = 0.38
const HEIGHT_BOB: float = 0.08

const BRUSH_SIZE: int = 64
const BODY_PARTICLE_AMOUNT: int = 18
const SHADOW_PARTICLE_AMOUNT: int = 10
const BODY_COLOR: Color = StylePaletteScript.CLOUD
const SHADOW_COLOR: Color = StylePaletteScript.MIST

var _anchors: Array[Vector3] = []
var _anchor: Vector3 = Vector3.ZERO
var _phase: float = 0.0
var _active: bool = false
var _opacity: float = 0.0
var _fade_target: float = 0.0

var _visuals: Node3D = null
var _shadow_particles: GPUParticles3D = null
var _body_particles: GPUParticles3D = null
var _particle_layers: Array[GPUParticles3D] = []
var _materials: Array[StandardMaterial3D] = []
var _material_base_colors: Array[Color] = []
var _brush_texture: ImageTexture = null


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
	var was_active: bool = _active
	_active = true
	visible = true
	_fade_target = 1.0
	_set_emitters_emitting(true, not was_active)
	set_process(true)


func clear() -> void:
	## Stops emission immediately and fades surviving particles in FADE_DURATION.
	_ensure_visuals()
	_anchors.clear()
	_active = false
	_fade_target = 0.0
	_set_emitters_emitting(false, false)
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
	if not is_instance_valid(_visuals):
		_visuals = get_node_or_null("Visuals") as Node3D
		if _visuals == null:
			_visuals = Node3D.new()
			_visuals.name = &"Visuals"
			add_child(_visuals)

	if is_instance_valid(_shadow_particles) and is_instance_valid(_body_particles):
		return

	# Remove the former sphere-blob implementation, or a partially-built layer,
	# before constructing the fixed pair of emitters.
	for child: Node in _visuals.get_children():
		_visuals.remove_child(child)
		child.free()

	_particle_layers.clear()
	_materials.clear()
	_material_base_colors.clear()
	_brush_texture = _create_ink_brush_texture()

	_shadow_particles = _create_particle_layer(
		&"ShadowParticles",
		SHADOW_PARTICLE_AMOUNT,
		SHADOW_COLOR,
		0.58,
		Vector3(0.04, -0.10, 0.03),
		Vector3(0.58, 0.12, 0.25),
		Vector2(0.50, 0.28),
		0.62,
		1.18,
		5.4
	)
	_body_particles = _create_particle_layer(
		&"BodyParticles",
		BODY_PARTICLE_AMOUNT,
		BODY_COLOR,
		0.88,
		Vector3(0.0, 0.04, 0.0),
		Vector3(0.64, 0.16, 0.28),
		Vector2(0.46, 0.31),
		0.54,
		1.10,
		4.8
	)
	_visuals.add_child(_shadow_particles)
	_visuals.add_child(_body_particles)
	_particle_layers.append(_shadow_particles)
	_particle_layers.append(_body_particles)


func _create_particle_layer(
	layer_name: StringName,
	amount: int,
	pigment: Color,
	base_alpha: float,
	local_offset: Vector3,
	emission_extents: Vector3,
	quad_size: Vector2,
	minimum_scale: float,
	maximum_scale: float,
	lifetime: float
) -> GPUParticles3D:
	var particle_material := ParticleProcessMaterial.new()
	particle_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	particle_material.emission_box_extents = emission_extents
	particle_material.direction = Vector3.RIGHT
	particle_material.spread = 180.0
	particle_material.gravity = Vector3.ZERO
	particle_material.initial_velocity_min = 0.008
	particle_material.initial_velocity_max = 0.025
	particle_material.scale_min = minimum_scale
	particle_material.scale_max = maximum_scale
	particle_material.color = Color.WHITE

	var draw_material := StandardMaterial3D.new()
	draw_material.albedo_color = Color(pigment, base_alpha)
	draw_material.albedo_texture = _brush_texture
	draw_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw_material.vertex_color_use_as_albedo = true
	draw_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	draw_material.metallic = 0.0
	draw_material.roughness = 1.0
	draw_material.emission_enabled = false
	_register_material(draw_material)

	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = draw_material

	var particles := GPUParticles3D.new()
	particles.name = layer_name
	particles.position = local_offset
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	particles.randomness = 0.72
	particles.one_shot = false
	particles.local_coords = true
	particles.trail_enabled = false
	particles.visibility_aabb = AABB(Vector3(-1.8, -0.8, -1.2), Vector3(3.6, 1.6, 2.4))
	particles.draw_passes = 1
	particles.draw_pass_1 = quad
	particles.process_material = particle_material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	return particles


func _create_ink_brush_texture() -> ImageTexture:
	var image := Image.create(BRUSH_SIZE, BRUSH_SIZE, false, Image.FORMAT_RGBA8)
	for y: int in BRUSH_SIZE:
		for x: int in BRUSH_SIZE:
			var point := Vector2(
				(float(x) + 0.5) / float(BRUSH_SIZE) * 2.0 - 1.0,
				(float(y) + 0.5) / float(BRUSH_SIZE) * 2.0 - 1.0
			)
			var radius: float = point.length()
			var angle: float = atan2(point.y, point.x)
			var outline_wobble: float = (
				sin(angle * 3.0 + 0.7) * 0.075
				+ sin(angle * 7.0 - 1.1) * 0.045
				+ sin(angle * 11.0 + 2.4) * 0.025
			)
			var boundary: float = 0.78 + outline_wobble
			var soft_body: float = 1.0 - smoothstep(boundary - 0.24, boundary, radius)
			var wash: float = 0.88 + 0.08 * sin(point.x * 4.8 + point.y * 2.1)
			wash += 0.05 * sin(point.x * 9.2 - point.y * 5.7 + 1.3)
			var grain: float = _brush_hash(x, y)
			var granular_alpha: float = lerpf(0.82, 1.0, grain)
			if radius > 0.36 and grain < 0.065:
				granular_alpha *= 0.28
			var alpha: float = clampf(soft_body * wash * granular_alpha, 0.0, 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _brush_hash(x: int, y: int) -> float:
	var value: float = sin(float(x) * 12.9898 + float(y) * 78.233 + 37.719) * 43758.5453
	return fposmod(value, 1.0)


func _set_emitters_emitting(should_emit: bool, restart_particles: bool) -> void:
	for particles: GPUParticles3D in _particle_layers:
		particles.emitting = should_emit
		if should_emit and restart_particles:
			particles.restart()


func _register_material(material: StandardMaterial3D) -> void:
	_materials.append(material)
	_material_base_colors.append(material.albedo_color)


func _apply_opacity() -> void:
	for index: int in _materials.size():
		var color: Color = _material_base_colors[index]
		color.a *= clampf(_opacity, 0.0, 1.0)
		_materials[index].albedo_color = color
