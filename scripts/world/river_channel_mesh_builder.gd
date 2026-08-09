class_name RiverChannelMeshBuilder
extends RefCounted

const BANK_TOP_Y: float = 0.0
const BANK_BOTTOM_Y: float = -0.16
const CHANNEL_RADIUS: float = 0.60
const CHANNEL_WIDTH: float = 0.66
const WATER_CENTER_Y: float = -0.12
const WATER_HEIGHT: float = 0.035
const RIVERBED_TOP_Y: float = -0.16
const FISH_SWIM_HEIGHT: float = -0.025

const _DIRECTION_COUNT: int = 6
const _VALID_MASK: int = 0x3F
const _GEOMETRY_EPSILON: float = 0.00001
const _ARM_OVERSHOOT: float = 0.20


static func build_bank_mesh(river_mask: int, outer_radius: float = 0.98) -> ArrayMesh:
    if is_nan(outer_radius) or is_inf(outer_radius) or outer_radius <= CHANNEL_RADIUS:
        push_error("RiverChannelMeshBuilder requires outer_radius > CHANNEL_RADIUS")
        return ArrayMesh.new()

    var sanitized_mask: int = river_mask & _VALID_MASK
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var indices := PackedInt32Array()
    var built_successfully: bool
    if sanitized_mask == 0:
        built_successfully = _append_isolated_pond(
            outer_radius,
            vertices,
            normals,
            indices
        )
    else:
        built_successfully = _append_connected_banks(
            sanitized_mask,
            outer_radius,
            vertices,
            normals,
            indices
        )

    if not built_successfully or vertices.is_empty() or indices.is_empty():
        push_error(
            "RiverChannelMeshBuilder failed to triangulate river mask %d"
            % sanitized_mask
        )
        return ArrayMesh.new()

    var surface_arrays: Array = []
    surface_arrays.resize(Mesh.ARRAY_MAX)
    surface_arrays[Mesh.ARRAY_VERTEX] = vertices
    surface_arrays[Mesh.ARRAY_NORMAL] = normals
    surface_arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
    return mesh


static func build_riverbed_mesh(
    river_mask: int,
    outer_radius: float = 0.98
) -> ArrayMesh:
    if is_nan(outer_radius) or is_inf(outer_radius) or outer_radius <= CHANNEL_RADIUS:
        push_error("RiverChannelMeshBuilder requires outer_radius > CHANNEL_RADIUS")
        return ArrayMesh.new()

    var channel_shape: PackedVector2Array = _build_channel_shape(
        river_mask & _VALID_MASK,
        outer_radius
    )
    if channel_shape.is_empty():
        push_error("RiverChannelMeshBuilder failed to build riverbed channel")
        return ArrayMesh.new()

    var clipped_shapes: Array[PackedVector2Array] = Geometry2D.intersect_polygons(
        _make_hexagon(outer_radius),
        channel_shape
    )
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var indices := PackedInt32Array()
    for raw_polygon: PackedVector2Array in clipped_shapes:
        var polygon: PackedVector2Array = _remove_duplicate_points(raw_polygon)
        if polygon.size() < 3 or not _append_polygon_at_y(
            polygon,
            RIVERBED_TOP_Y,
            vertices,
            normals,
            indices
        ):
            push_error("RiverChannelMeshBuilder failed to triangulate riverbed")
            return ArrayMesh.new()

    if vertices.is_empty() or indices.is_empty():
        push_error("RiverChannelMeshBuilder produced an empty riverbed")
        return ArrayMesh.new()

    var surface_arrays: Array = []
    surface_arrays.resize(Mesh.ARRAY_MAX)
    surface_arrays[Mesh.ARRAY_VERTEX] = vertices
    surface_arrays[Mesh.ARRAY_NORMAL] = normals
    surface_arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
    return mesh


static func _append_isolated_pond(
    outer_radius: float,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> bool:
    var outer: PackedVector2Array = _make_hexagon(outer_radius)
    var inner: PackedVector2Array = _make_hexagon(CHANNEL_RADIUS)
    for index: int in range(_DIRECTION_COUNT):
        var next_index: int = (index + 1) % _DIRECTION_COUNT
        var bank_segment := PackedVector2Array([
            outer[index],
            outer[next_index],
            inner[next_index],
            inner[index],
        ])
        if not _append_top_polygon(bank_segment, vertices, normals, indices):
            return false

    _append_wall_loop(
        _with_clockwise_winding(outer),
        vertices,
        normals,
        indices
    )
    _append_wall_loop(
        _with_counter_clockwise_winding(inner),
        vertices,
        normals,
        indices
    )
    return true


static func _append_connected_banks(
    river_mask: int,
    outer_radius: float,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> bool:
    var outer: PackedVector2Array = _make_hexagon(outer_radius)
    var channel_shape: PackedVector2Array = _build_channel_shape(
        river_mask,
        outer_radius
    )
    if channel_shape.is_empty():
        return false

    var bank_polygons: Array[PackedVector2Array] = Geometry2D.clip_polygons(
        outer,
        channel_shape
    )
    if bank_polygons.is_empty():
        return false
    for raw_polygon: PackedVector2Array in bank_polygons:
        var polygon: PackedVector2Array = _remove_duplicate_points(raw_polygon)
        if polygon.size() < 3:
            return false
        polygon = _with_clockwise_winding(polygon)
        if not _append_top_polygon(polygon, vertices, normals, indices):
            return false
        _append_wall_loop(polygon, vertices, normals, indices)
    return true


static func _build_channel_shape(
    river_mask: int,
    outer_radius: float
) -> PackedVector2Array:
    var channel_shape: PackedVector2Array = _make_hexagon(CHANNEL_RADIUS)
    for index: int in range(_DIRECTION_COUNT):
        if (river_mask & (1 << index)) == 0:
            continue
        var arm: PackedVector2Array = _make_channel_arm(
            _direction(index),
            outer_radius + _ARM_OVERSHOOT
        )
        var merged: Array[PackedVector2Array] = Geometry2D.merge_polygons(
            channel_shape,
            arm
        )
        if merged.size() != 1:
            return PackedVector2Array()
        channel_shape = merged[0]
    return channel_shape


static func _make_hexagon(radius: float) -> PackedVector2Array:
    var polygon := PackedVector2Array()
    for index: int in range(_DIRECTION_COUNT):
        var angle: float = deg_to_rad(30.0 + 60.0 * float(index))
        polygon.append(Vector2(cos(angle), sin(angle)) * radius)
    return _with_clockwise_winding(polygon)


static func _make_channel_arm(direction: Vector2, length: float) -> PackedVector2Array:
    var perpendicular := Vector2(-direction.y, direction.x)
    var half_width: float = CHANNEL_WIDTH * 0.5
    var start := Vector2.ZERO
    var finish: Vector2 = direction * length
    return _with_clockwise_winding(PackedVector2Array([
        start + perpendicular * half_width,
        finish + perpendicular * half_width,
        finish - perpendicular * half_width,
        start - perpendicular * half_width,
    ]))


static func _direction(index: int) -> Vector2:
    return Vector2.RIGHT.rotated(deg_to_rad(-60.0 * float(index)))


static func _append_top_polygon(
    raw_polygon: PackedVector2Array,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> bool:
    return _append_polygon_at_y(
        raw_polygon,
        BANK_TOP_Y,
        vertices,
        normals,
        indices
    )


static func _append_polygon_at_y(
    raw_polygon: PackedVector2Array,
    height: float,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> bool:
    var polygon: PackedVector2Array = _with_clockwise_winding(raw_polygon)
    var triangle_indices: PackedInt32Array = Geometry2D.triangulate_polygon(polygon)
    if triangle_indices.is_empty() or triangle_indices.size() % 3 != 0:
        return false
    var appended_triangle := false
    for offset: int in range(0, triangle_indices.size(), 3):
        var a: Vector2 = polygon[triangle_indices[offset]]
        var b: Vector2 = polygon[triangle_indices[offset + 1]]
        var c: Vector2 = polygon[triangle_indices[offset + 2]]
        if absf((b - a).cross(c - a)) <= _GEOMETRY_EPSILON:
            continue
        _append_horizontal_triangle(a, b, c, height, vertices, normals, indices)
        appended_triangle = true
    return appended_triangle


static func _append_top_triangle(
    a: Vector2,
    b: Vector2,
    c: Vector2,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    _append_horizontal_triangle(a, b, c, BANK_TOP_Y, vertices, normals, indices)


static func _append_horizontal_triangle(
    a: Vector2,
    b: Vector2,
    c: Vector2,
    height: float,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var first := Vector3(a.x, height, a.y)
    var second := Vector3(b.x, height, b.y)
    var third := Vector3(c.x, height, c.y)
    if (second - first).cross(third - first).y < 0.0:
        var temporary: Vector3 = second
        second = third
        third = temporary
    _append_triangle(first, second, third, Vector3.UP, vertices, normals, indices)


static func _append_wall_loop(
    polygon: PackedVector2Array,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    for index: int in range(polygon.size()):
        var a: Vector2 = polygon[index]
        var b: Vector2 = polygon[(index + 1) % polygon.size()]
        _append_wall_edge(a, b, vertices, normals, indices)


static func _append_wall_edge(
    a: Vector2,
    b: Vector2,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var edge: Vector2 = b - a
    if edge.length_squared() <= _GEOMETRY_EPSILON * _GEOMETRY_EPSILON:
        return
    var normal := Vector3(-edge.y, 0.0, edge.x).normalized()
    var top_a := Vector3(a.x, BANK_TOP_Y, a.y)
    var top_b := Vector3(b.x, BANK_TOP_Y, b.y)
    var bottom_a := Vector3(a.x, BANK_BOTTOM_Y, a.y)
    var bottom_b := Vector3(b.x, BANK_BOTTOM_Y, b.y)
    _append_triangle(
        top_a,
        bottom_a,
        bottom_b,
        normal,
        vertices,
        normals,
        indices
    )
    _append_triangle(
        top_a,
        bottom_b,
        top_b,
        normal,
        vertices,
        normals,
        indices
    )


static func _append_triangle(
    a: Vector3,
    b: Vector3,
    c: Vector3,
    normal: Vector3,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var first_index: int = vertices.size()
    vertices.append(a)
    vertices.append(b)
    vertices.append(c)
    normals.append(normal)
    normals.append(normal)
    normals.append(normal)
    indices.append(first_index)
    indices.append(first_index + 2)
    indices.append(first_index + 1)


static func _with_clockwise_winding(polygon: PackedVector2Array) -> PackedVector2Array:
    if _signed_area(polygon) <= 0.0:
        return polygon
    return _reversed_polygon(polygon)


static func _with_counter_clockwise_winding(
    polygon: PackedVector2Array
) -> PackedVector2Array:
    if _signed_area(polygon) >= 0.0:
        return polygon
    return _reversed_polygon(polygon)


static func _reversed_polygon(polygon: PackedVector2Array) -> PackedVector2Array:
    var reversed := PackedVector2Array()
    for index: int in range(polygon.size() - 1, -1, -1):
        reversed.append(polygon[index])
    return reversed


static func _signed_area(polygon: PackedVector2Array) -> float:
    var twice_area: float = 0.0
    for index: int in range(polygon.size()):
        var current: Vector2 = polygon[index]
        var next: Vector2 = polygon[(index + 1) % polygon.size()]
        twice_area += current.cross(next)
    return twice_area * 0.5


static func _remove_duplicate_points(polygon: PackedVector2Array) -> PackedVector2Array:
    var result := PackedVector2Array()
    for point: Vector2 in polygon:
        if result.is_empty() or result[-1].distance_squared_to(point) > (
            _GEOMETRY_EPSILON * _GEOMETRY_EPSILON
        ):
            result.append(point)
    if result.size() > 1 and result[0].distance_squared_to(result[-1]) <= (
        _GEOMETRY_EPSILON * _GEOMETRY_EPSILON
    ):
        result.resize(result.size() - 1)
    var removed_point := true
    while removed_point and result.size() >= 3:
        removed_point = false
        var simplified := PackedVector2Array()
        for index: int in range(result.size()):
            var previous: Vector2 = result[
                (index - 1 + result.size()) % result.size()
            ]
            var current: Vector2 = result[index]
            var next: Vector2 = result[(index + 1) % result.size()]
            if _distance_squared_to_segment(current, previous, next) <= (
                _GEOMETRY_EPSILON * _GEOMETRY_EPSILON
            ):
                removed_point = true
                continue
            simplified.append(current)
        if simplified.size() < 3:
            break
        result = simplified
    return result


static func _distance_squared_to_segment(
    point: Vector2,
    a: Vector2,
    b: Vector2
) -> float:
    var segment: Vector2 = b - a
    var length_squared: float = segment.length_squared()
    if length_squared <= _GEOMETRY_EPSILON * _GEOMETRY_EPSILON:
        return point.distance_squared_to(a)
    var factor: float = clampf(
        (point - a).dot(segment) / length_squared,
        0.0,
        1.0
    )
    return point.distance_squared_to(a + segment * factor)
