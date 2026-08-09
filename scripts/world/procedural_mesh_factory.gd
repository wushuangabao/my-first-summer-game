class_name ProceduralMeshFactory
extends RefCounted

const MOUNTAIN_BASE_RADIUS: float = 0.72
const MOUNTAIN_LOWER_RADIUS: float = 0.58
const MOUNTAIN_UPPER_RADIUS: float = 0.34
const MOUNTAIN_CROWN_RADIUS: float = 0.09
const MOUNTAIN_LOWER_HEIGHT_RATIO: float = 0.34
const MOUNTAIN_UPPER_HEIGHT_RATIO: float = 0.64
const MOUNTAIN_SEGMENTS: int = 6
const MOUNTAIN_CROWN_ROTATION_DEGREES: float = 2.0
const MOUNTAIN_CROWN_RADIUS_SCALES: Array[float] = [
    0.94,
    1.06,
    0.98,
    0.94,
    1.06,
    0.98,
]
const _GEOMETRY_EPSILON: float = 0.00001


static func hex_prism(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh

static func tapered_rock(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius * 0.12
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh


static func mountain_body(height: float, summit_offset: Vector2) -> ArrayMesh:
    if (
        is_nan(height)
        or is_inf(height)
        or height <= _GEOMETRY_EPSILON
        or not summit_offset.is_finite()
        or not _mountain_profile_is_valid()
    ):
        push_error("ProceduralMeshFactory requires a finite, non-degenerate mountain profile")
        return ArrayMesh.new()

    var base_center := Vector2.ZERO
    var lower_center: Vector2 = summit_offset * 0.28
    var upper_center: Vector2 = summit_offset * 0.62
    var crown_center: Vector2 = summit_offset
    var base_ring: PackedVector3Array = _mountain_ring(
        0.0,
        MOUNTAIN_BASE_RADIUS,
        base_center,
        0.0
    )
    var lower_ring: PackedVector3Array = _mountain_ring(
        height * MOUNTAIN_LOWER_HEIGHT_RATIO,
        MOUNTAIN_LOWER_RADIUS,
        lower_center,
        4.0
    )
    var upper_ring: PackedVector3Array = _mountain_ring(
        height * MOUNTAIN_UPPER_HEIGHT_RATIO,
        MOUNTAIN_UPPER_RADIUS,
        upper_center,
        -3.0
    )
    var crown_ring: PackedVector3Array = _mountain_crown_ring(
        height,
        crown_center
    )

    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var indices := PackedInt32Array()
    _append_mountain_band(
        base_ring,
        lower_ring,
        base_center,
        lower_center,
        vertices,
        normals,
        indices
    )
    _append_mountain_band(
        lower_ring,
        upper_ring,
        lower_center,
        upper_center,
        vertices,
        normals,
        indices
    )
    _append_mountain_band(
        upper_ring,
        crown_ring,
        upper_center,
        crown_center,
        vertices,
        normals,
        indices
    )
    _append_mountain_top_cap(
        crown_ring,
        Vector3(crown_center.x, height, crown_center.y),
        vertices,
        normals,
        indices
    )

    var expected_index_count: int = MOUNTAIN_SEGMENTS * 7 * 3
    if indices.size() != expected_index_count:
        push_error("ProceduralMeshFactory produced a degenerate mountain face")
        return ArrayMesh.new()

    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh

static func rounded_blob(radius: float, height: float) -> SphereMesh:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh.radial_segments = 8
    mesh.rings = 4
    return mesh

static func box(size: Vector3) -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh


static func _mountain_ring(
    y: float,
    radius: float,
    center: Vector2,
    rotation_degrees: float
) -> PackedVector3Array:
    var ring := PackedVector3Array()
    for index: int in range(MOUNTAIN_SEGMENTS):
        var angle: float = deg_to_rad(
            30.0 + rotation_degrees + 60.0 * float(index)
        )
        ring.append(Vector3(
            center.x + cos(angle) * radius,
            y,
            center.y + sin(angle) * radius
        ))
    return ring


static func _mountain_crown_ring(
    y: float,
    center: Vector2
) -> PackedVector3Array:
    var ring := PackedVector3Array()
    for index: int in range(MOUNTAIN_SEGMENTS):
        var angle: float = deg_to_rad(
            30.0
            + MOUNTAIN_CROWN_ROTATION_DEGREES
            + 60.0 * float(index)
        )
        var radius: float = (
            MOUNTAIN_CROWN_RADIUS
            * MOUNTAIN_CROWN_RADIUS_SCALES[index]
        )
        ring.append(Vector3(
            center.x + cos(angle) * radius,
            y,
            center.y + sin(angle) * radius
        ))
    return ring


static func _append_mountain_band(
    lower_ring: PackedVector3Array,
    upper_ring: PackedVector3Array,
    lower_center: Vector2,
    upper_center: Vector2,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var upper_weighted_center: Vector2 = (
        lower_center + upper_center * 2.0
    ) / 3.0
    var lower_weighted_center: Vector2 = (
        lower_center * 2.0 + upper_center
    ) / 3.0
    for index: int in range(MOUNTAIN_SEGMENTS):
        var next_index: int = (index + 1) % MOUNTAIN_SEGMENTS
        _append_mountain_side_triangle(
            lower_ring[index],
            upper_ring[index],
            upper_ring[next_index],
            upper_weighted_center,
            vertices,
            normals,
            indices
        )
        _append_mountain_side_triangle(
            lower_ring[index],
            upper_ring[next_index],
            lower_ring[next_index],
            lower_weighted_center,
            vertices,
            normals,
            indices
        )


static func _append_mountain_side_triangle(
    a: Vector3,
    b: Vector3,
    c: Vector3,
    axis_center: Vector2,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var centroid: Vector3 = (a + b + c) / 3.0
    var outward := Vector3(
        centroid.x - axis_center.x,
        0.0,
        centroid.z - axis_center.y
    )
    _append_oriented_mountain_triangle(
        a,
        b,
        c,
        outward,
        vertices,
        normals,
        indices
    )


static func _append_mountain_top_cap(
    crown_ring: PackedVector3Array,
    center: Vector3,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    for index: int in range(MOUNTAIN_SEGMENTS):
        var next_index: int = (index + 1) % MOUNTAIN_SEGMENTS
        _append_oriented_mountain_triangle(
            center,
            crown_ring[index],
            crown_ring[next_index],
            Vector3.UP,
            vertices,
            normals,
            indices
        )


static func _append_oriented_mountain_triangle(
    a: Vector3,
    b: Vector3,
    c: Vector3,
    desired_normal: Vector3,
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> void:
    var face_cross: Vector3 = (b - a).cross(c - a)
    if (
        face_cross.length_squared() <= _GEOMETRY_EPSILON * _GEOMETRY_EPSILON
        or desired_normal.length_squared() <= _GEOMETRY_EPSILON * _GEOMETRY_EPSILON
    ):
        return
    if face_cross.dot(desired_normal) < 0.0:
        var temporary: Vector3 = b
        b = c
        c = temporary
        face_cross = -face_cross
    var normal: Vector3 = face_cross.normalized()

    var first_index: int = vertices.size()
    vertices.append(a)
    vertices.append(b)
    vertices.append(c)
    normals.append(normal)
    normals.append(normal)
    normals.append(normal)
    # Godot treats clockwise triangles as front-facing. Keep the stored normal
    # pointing outward while reversing the rendered index order.
    indices.append(first_index)
    indices.append(first_index + 2)
    indices.append(first_index + 1)


static func _mountain_profile_is_valid() -> bool:
    if (
        MOUNTAIN_SEGMENTS < 3
        or MOUNTAIN_CROWN_RADIUS_SCALES.size() != MOUNTAIN_SEGMENTS
        or MOUNTAIN_LOWER_HEIGHT_RATIO <= 0.0
        or MOUNTAIN_UPPER_HEIGHT_RATIO <= MOUNTAIN_LOWER_HEIGHT_RATIO
        or MOUNTAIN_UPPER_HEIGHT_RATIO >= 1.0
        or MOUNTAIN_CROWN_RADIUS <= _GEOMETRY_EPSILON
        or MOUNTAIN_CROWN_RADIUS >= MOUNTAIN_UPPER_RADIUS
        or MOUNTAIN_UPPER_RADIUS >= MOUNTAIN_LOWER_RADIUS
        or MOUNTAIN_LOWER_RADIUS >= MOUNTAIN_BASE_RADIUS
    ):
        return false
    for scale: float in MOUNTAIN_CROWN_RADIUS_SCALES:
        if scale <= _GEOMETRY_EPSILON or not is_finite(scale):
            return false
    return true
