class_name FishSchool
extends Node3D

const StylePaletteScript = preload("res://scripts/world/style_palette.gd")
const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const RiverChannelMeshBuilderScript = preload("res://scripts/world/river_channel_mesh_builder.gd")

## A small procedural school that moves entirely in its parent's map-local space.
## Expected network API: closest_node(), neighbors(), position_for(), edge_length().

const FADE_DURATION: float = 0.3
const SPEED: float = 0.85
const SWIM_HEIGHT: float = RiverChannelMeshBuilderScript.FISH_SWIM_HEIGHT
const SIDE_SWAY: float = 0.08
const POND_RADIUS: float = 0.24
const POND_ANGULAR_SPEED: float = 1.6
const REBIND_MAX_DISTANCE: float = HexGridModelScript.NEIGHBOR_DISTANCE * 2.0
const FISH_COLOR: Color = StylePaletteScript.FISH
const FISH_OFFSETS: Array[Vector3] = [
	Vector3(-0.16, 0.01, -0.10),
	Vector3(0.02, 0.04, -0.16),
	Vector3(0.17, -0.01, -0.06),
	Vector3(-0.10, -0.03, 0.12),
	Vector3(0.12, 0.02, 0.14),
]
const FISH_PHASES: Array[float] = [0.0, 1.1, 2.35, 3.6, 4.8]

var _network: RefCounted = null
var _current: Variant = null
var _previous: Variant = null
var _next: Variant = null
var _pending_rebind: Variant = null
var _progress: float = 0.0
var _active: bool = false
var _fade_target: float = 0.0
var _opacity: float = 0.0
var _pond_phase: float = 0.0
var _motion_phase: float = 0.0
var _animation_time: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _visuals: Node3D = null
var _fish_nodes: Array[Node3D] = []
var _tail_nodes: Array[Node3D] = []
var _materials: Array[StandardMaterial3D] = []
var _material_base_colors: Array[Color] = []


func _ready() -> void:
	_ensure_visuals()
	_apply_opacity()
	if not _active and is_zero_approx(_opacity):
		visible = false
		set_process(false)


func rebind(network: RefCounted, map_seed: int = 0) -> void:
	## Reprojects the school onto a rebuilt river graph. Passing map_seed keeps
	## route choice deterministic without consuming the map generator's RNG.
	_ensure_visuals()
	_network = network
	_pending_rebind = null
	if not _network_is_usable():
		clear()
		return

	var resolved_seed: int = _resolve_map_seed(map_seed)
	_rng.seed = resolved_seed ^ 0x5F15
	_motion_phase = _rng.randf_range(0.0, TAU)

	var closest_value: Variant = _network.call(&"closest_node", position)
	if not (closest_value is Vector2i):
		clear()
		return
	var closest: Vector2i = closest_value
	var closest_position: Vector3 = _network_position(closest)
	var had_binding: bool = _current is Vector2i
	if had_binding and (_active or _opacity > 0.0):
		if position.distance_to(closest_position) > REBIND_MAX_DISTANCE:
			_pending_rebind = closest
			_start_fade_out(false)
			return

	_bind_to_node(closest)


func clear() -> void:
	## Clears navigation immediately and fades the current visuals out.
	_network = null
	_current = null
	_previous = null
	_next = null
	_pending_rebind = null
	_progress = 0.0
	_start_fade_out(true)


func fade_out() -> void:
	## Public alias for coordinators that explicitly want a graceful clear.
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
		if is_zero_approx(_opacity) and _pending_rebind is Vector2i and _network_is_usable():
			var pending: Vector2i = _pending_rebind
			_pending_rebind = null
			_bind_to_node(pending)
		return

	_animation_time += delta
	_animate_fish()
	if not (_current is Vector2i):
		_start_fade_out(true)
		return

	var current: Vector2i = _current
	var links: Array[Vector2i] = _network_neighbors(current)
	if links.is_empty():
		_advance_isolated_pond(current, delta)
	else:
		_advance_connected(delta)


func _advance_connected(delta: float) -> void:
	var travel_remaining: float = SPEED * delta
	var guard: int = 0
	while travel_remaining > 0.0 and guard < 64:
		guard += 1
		if not (_current is Vector2i):
			_start_fade_out(true)
			return
		var current: Vector2i = _current
		if not (_next is Vector2i):
			_next = _choose_next(current, _previous)
		if not (_next is Vector2i):
			_advance_isolated_pond(current, delta)
			return

		var next_coord: Vector2i = _next
		var edge_length: float = _network_edge_length(current, next_coord)
		if edge_length <= 0.0001:
			_start_fade_out(true)
			return
		var edge_remaining: float = (1.0 - _progress) * edge_length
		if travel_remaining < edge_remaining:
			_progress += travel_remaining / edge_length
			travel_remaining = 0.0
		else:
			travel_remaining -= edge_remaining
			_previous = current
			_current = next_coord
			_progress = 0.0
			_next = _choose_next(next_coord, _previous)

	_update_connected_pose()


func _advance_isolated_pond(coord: Vector2i, delta: float) -> void:
	_pond_phase = fmod(_pond_phase + POND_ANGULAR_SPEED * delta, TAU)
	var center: Vector3 = _network_position(coord) + Vector3.UP * SWIM_HEIGHT
	var target: Vector3 = center + Vector3(
		cos(_pond_phase) * POND_RADIUS,
		sin(_pond_phase * 2.0) * 0.018,
		sin(_pond_phase) * POND_RADIUS
	)
	var movement: Vector3 = target - position
	position = target
	_orient_to_map_direction(movement)


func _update_connected_pose() -> void:
	if not (_current is Vector2i) or not (_next is Vector2i):
		return
	var current: Vector2i = _current
	var next_coord: Vector2i = _next
	var from_position: Vector3 = _network_position(current)
	var to_position: Vector3 = _network_position(next_coord)
	var tangent: Vector3 = to_position - from_position
	if tangent.length_squared() <= 0.000001:
		return
	tangent = tangent.normalized()
	var sideways: Vector3 = Vector3(-tangent.z, 0.0, tangent.x)
	var eased_progress: float = smoothstep(0.0, 1.0, clampf(_progress, 0.0, 1.0))
	var sway: float = sin(_animation_time * 3.2 + _motion_phase) * SIDE_SWAY
	var target: Vector3 = from_position.lerp(to_position, eased_progress)
	target += Vector3.UP * SWIM_HEIGHT + sideways * sway
	var movement: Vector3 = target - position
	position = target
	_orient_to_map_direction(movement if movement.length_squared() > 0.000001 else tangent)


func _orient_to_map_direction(direction: Vector3) -> void:
	var flat_direction: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat_direction.length_squared() <= 0.000001:
		return
	basis = Basis.looking_at(flat_direction.normalized(), Vector3.UP)


func _choose_next(current: Vector2i, previous: Variant) -> Variant:
	var options: Array[Vector2i] = _network_neighbors(current)
	options.sort_custom(_coord_less)
	if options.size() > 1 and previous is Vector2i:
		var previous_coord: Vector2i = previous
		options.erase(previous_coord)
	if options.is_empty():
		return null
	var chosen_index: int = _rng.randi_range(0, options.size() - 1)
	return options[chosen_index]


func _bind_to_node(coord: Vector2i) -> void:
	if not _network_is_usable():
		clear()
		return
	_current = coord
	_previous = null
	_progress = 0.0
	_pond_phase = _rng.randf_range(0.0, TAU)
	position = _network_position(coord) + Vector3.UP * SWIM_HEIGHT
	_next = _choose_next(coord, null)
	_active = true
	visible = true
	_fade_target = 1.0
	set_process(true)


func _start_fade_out(clear_navigation: bool) -> void:
	_active = false
	_fade_target = 0.0
	if clear_navigation:
		_current = null
		_previous = null
		_next = null
		_progress = 0.0
	if is_zero_approx(_opacity):
		visible = false
		if _pending_rebind == null:
			set_process(false)
	else:
		set_process(true)


func _update_fade(delta: float) -> void:
	var fade_step: float = delta / FADE_DURATION
	_opacity = move_toward(_opacity, _fade_target, fade_step)
	_apply_opacity()
	if is_zero_approx(_opacity) and is_zero_approx(_fade_target):
		visible = false
	elif _opacity > 0.0 or _fade_target > 0.0:
		visible = true


func _resolve_map_seed(fallback_seed: int) -> int:
	if _network != null:
		for property_info: Dictionary in _network.get_property_list():
			if str(property_info.get(&"name", "")) != "map_seed":
				continue
			var network_seed: Variant = _network.get(&"map_seed")
			if network_seed is int:
				return network_seed
			break
	return fallback_seed


func _network_is_usable() -> bool:
	return (
		_network != null
		and _network.has_method(&"closest_node")
		and _network.has_method(&"neighbors")
		and _network.has_method(&"position_for")
		and _network.has_method(&"edge_length")
	)


func _network_neighbors(coord: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _network_is_usable():
		return result
	var raw_neighbors: Variant = _network.call(&"neighbors", coord)
	if raw_neighbors is Array:
		for value: Variant in raw_neighbors:
			if value is Vector2i:
				result.append(value)
	return result


func _network_position(coord: Vector2i) -> Vector3:
	if not _network_is_usable():
		return Vector3.ZERO
	var raw_position: Variant = _network.call(&"position_for", coord)
	if raw_position is Vector3:
		var typed_position: Vector3 = raw_position
		return typed_position
	return Vector3.ZERO


func _network_edge_length(a: Vector2i, b: Vector2i) -> float:
	if not _network_is_usable():
		return 0.0
	var raw_length: Variant = _network.call(&"edge_length", a, b)
	if raw_length is float or raw_length is int:
		return float(raw_length)
	return _network_position(a).distance_to(_network_position(b))


static func _coord_less(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


func _ensure_visuals() -> void:
	if is_instance_valid(_visuals):
		return
	_visuals = get_node_or_null("Visuals") as Node3D
	if _visuals == null:
		_visuals = Node3D.new()
		_visuals.name = &"Visuals"
		add_child(_visuals)

	if _visuals.get_child_count() == 0:
		_build_procedural_school()
	else:
		_capture_existing_materials(_visuals)


func _build_procedural_school() -> void:
	var body_mesh: PrismMesh = PrismMesh.new()
	body_mesh.size = Vector3(0.17, 0.10, 0.42)
	body_mesh.left_to_right = 0.52
	var tail_mesh: PrismMesh = PrismMesh.new()
	tail_mesh.size = Vector3(0.14, 0.025, 0.16)
	tail_mesh.left_to_right = 0.5

	for index: int in FISH_OFFSETS.size():
		var fish: Node3D = Node3D.new()
		fish.name = "Fish%02d" % (index + 1)
		fish.position = FISH_OFFSETS[index]
		_visuals.add_child(fish)
		_fish_nodes.append(fish)

		var color_mix: float = float(index) / float(maxi(1, FISH_OFFSETS.size() - 1))
		var fish_color: Color = FISH_COLOR.lerp(StylePaletteScript.FISH_LIGHT, color_mix * 0.28)
		var material: StandardMaterial3D = _make_material(fish_color)
		_register_material(material)

		var body: MeshInstance3D = MeshInstance3D.new()
		body.name = &"Body"
		body.mesh = body_mesh
		body.material_override = material
		fish.add_child(body)

		var tail: MeshInstance3D = MeshInstance3D.new()
		tail.name = &"Tail"
		tail.mesh = tail_mesh
		tail.material_override = material
		tail.position = Vector3(0.0, 0.0, 0.27)
		tail.rotation.z = PI * 0.5
		fish.add_child(tail)
		_tail_nodes.append(tail)


func _make_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.0
	material.roughness = 0.88
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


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


func _animate_fish() -> void:
	for index: int in _fish_nodes.size():
		var phase: float = FISH_PHASES[index]
		var fish: Node3D = _fish_nodes[index]
		var offset: Vector3 = FISH_OFFSETS[index]
		offset.y += sin(_animation_time * 4.2 + phase) * 0.018
		offset.x += sin(_animation_time * 2.1 + phase) * 0.012
		fish.position = offset
		if index < _tail_nodes.size():
			_tail_nodes[index].rotation.y = sin(_animation_time * 7.0 + phase) * 0.38
