extends RefCounted

const RiverChannelMeshBuilderScript = preload(
    "res://scripts/world/river_channel_mesh_builder.gd"
)

const EPSILON: float = 0.0001
const SAMPLE_RADIUS: float = 0.82


func run(t: RefCounted) -> void:
    _test_public_contract(t)
    _test_all_masks_produce_finite_meshes(t)
    _test_mask_is_sanitized(t)
    _test_riverbed_only_uses_channel(t)
    _test_isolated_pond(t)
    _test_straight_channel(t)
    _test_bend_channel(t)
    _test_three_way_branch(t)


func _test_public_contract(t: RefCounted) -> void:
    t.approx("river bank top height is fixed", RiverChannelMeshBuilderScript.BANK_TOP_Y, 0.0)
    t.approx("river bank bottom meets the bed", RiverChannelMeshBuilderScript.BANK_BOTTOM_Y, -0.16)
    t.equal(
        "river bank wall closes exactly onto the bed",
        RiverChannelMeshBuilderScript.BANK_BOTTOM_Y,
        RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
    )
    t.approx("river channel center radius is fixed", RiverChannelMeshBuilderScript.CHANNEL_RADIUS, 0.60)
    t.approx("river channel width is fixed", RiverChannelMeshBuilderScript.CHANNEL_WIDTH, 0.66)
    t.approx("river water center height is fixed", RiverChannelMeshBuilderScript.WATER_CENTER_Y, -0.12)
    t.approx("river water thickness is fixed", RiverChannelMeshBuilderScript.WATER_HEIGHT, 0.035)
    t.approx("riverbed top height is fixed", RiverChannelMeshBuilderScript.RIVERBED_TOP_Y, -0.16)
    t.approx("fish swim height is fixed", RiverChannelMeshBuilderScript.FISH_SWIM_HEIGHT, -0.025)


func _test_all_masks_produce_finite_meshes(t: RefCounted) -> void:
    for river_mask: int in range(64):
        var mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh(river_mask)
        var arrays: Array = _surface_arrays(mesh)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var all_finite := true
        var only_expected_heights := true
        for vertex: Vector3 in vertices:
            all_finite = all_finite and vertex.is_finite()
            only_expected_heights = only_expected_heights and (
                is_equal_approx(vertex.y, RiverChannelMeshBuilderScript.BANK_TOP_Y)
                or is_equal_approx(vertex.y, RiverChannelMeshBuilderScript.BANK_BOTTOM_Y)
            )
        for normal: Vector3 in normals:
            all_finite = all_finite and normal.is_finite()
        t.check(
            "river mask %d builds a non-empty indexed mesh" % river_mask,
            mesh != null
            and mesh.get_surface_count() == 1
            and not vertices.is_empty()
            and not indices.is_empty()
        )
        t.check("river mask %d contains only finite values" % river_mask, all_finite)
        t.check(
            "river mask %d uses only the two bank height layers" % river_mask,
            only_expected_heights
        )
        t.check(
            "river mask %d uses Godot clockwise faces with outward normals" % river_mask,
            _triangle_front_faces_oppose_normals(vertices, normals, indices)
        )

        var bed_mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_riverbed_mesh(
            river_mask
        )
        var bed_arrays: Array = _surface_arrays(bed_mesh)
        var bed_vertices: PackedVector3Array = bed_arrays[Mesh.ARRAY_VERTEX]
        var bed_normals: PackedVector3Array = bed_arrays[Mesh.ARRAY_NORMAL]
        var bed_indices: PackedInt32Array = bed_arrays[Mesh.ARRAY_INDEX]
        var bed_is_finite := true
        var bed_is_closed_to_banks := true
        for vertex: Vector3 in bed_vertices:
            bed_is_finite = bed_is_finite and vertex.is_finite()
            bed_is_closed_to_banks = bed_is_closed_to_banks and is_equal_approx(
                vertex.y,
                RiverChannelMeshBuilderScript.BANK_BOTTOM_Y
            )
        for normal: Vector3 in bed_normals:
            bed_is_finite = bed_is_finite and normal.is_finite()
        t.check(
            "riverbed mask %d builds a finite channel-only surface" % river_mask,
            bed_mesh.get_surface_count() == 1
            and not bed_vertices.is_empty()
            and not bed_indices.is_empty()
            and bed_is_finite
        )
        t.check(
            "riverbed mask %d closes onto its bank walls" % river_mask,
            bed_is_closed_to_banks
        )
        t.check(
            "riverbed mask %d uses Godot clockwise faces" % river_mask,
            _triangle_front_faces_oppose_normals(
                bed_vertices,
                bed_normals,
                bed_indices
            )
        )


func _test_mask_is_sanitized(t: RefCounted) -> void:
    var clean: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh(1 << 2)
    var dirty: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh((1 << 2) | 0x7FC0)
    t.equal(
        "river builder ignores mask bits above the low six",
        _mesh_signature(dirty),
        _mesh_signature(clean)
    )


func _test_riverbed_only_uses_channel(t: RefCounted) -> void:
    var pond: ArrayMesh = RiverChannelMeshBuilderScript.build_riverbed_mesh(0)
    t.check(
        "pond riverbed covers only the carved center",
        _surface_covers_point_at_height(
            pond,
            Vector2.ZERO,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
        and not _surface_covers_point_at_height(
            pond,
            _direction(0) * SAMPLE_RADIUS,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
    )

    var straight_mask: int = (1 << 0) | (1 << 3)
    var straight: ArrayMesh = RiverChannelMeshBuilderScript.build_riverbed_mesh(
        straight_mask
    )
    t.check(
        "straight riverbed follows its channel instead of the whole hex",
        _surface_covers_point_at_height(
            straight,
            _direction(0) * SAMPLE_RADIUS,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
        and not _surface_covers_point_at_height(
            straight,
            _direction(1) * SAMPLE_RADIUS,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
    )

    var branch: ArrayMesh = RiverChannelMeshBuilderScript.build_riverbed_mesh(45)
    t.check(
        "branch riverbed keeps closed bank sectors flat",
        _surface_covers_point_at_height(
            branch,
            _direction(0) * SAMPLE_RADIUS,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
        and not _surface_covers_point_at_height(
            branch,
            _direction(1) * SAMPLE_RADIUS,
            RiverChannelMeshBuilderScript.RIVERBED_TOP_Y
        )
    )


func _test_isolated_pond(t: RefCounted) -> void:
    var mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh(0)
    t.check("isolated pond leaves its center open", not _top_covers_point(mesh, Vector2.ZERO))
    for direction_index: int in range(6):
        t.check(
            "isolated pond keeps bank segment %d" % direction_index,
            _top_covers_point(mesh, _direction(direction_index) * SAMPLE_RADIUS)
        )


func _test_straight_channel(t: RefCounted) -> void:
    var mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh((1 << 0) | (1 << 3))
    _check_open_directions(t, "straight channel", mesh, [0, 3])


func _test_bend_channel(t: RefCounted) -> void:
    var mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh((1 << 0) | (1 << 5))
    _check_open_directions(t, "bend channel", mesh, [0, 5])


func _test_three_way_branch(t: RefCounted) -> void:
    var mesh: ArrayMesh = RiverChannelMeshBuilderScript.build_bank_mesh(
        (1 << 0) | (1 << 2) | (1 << 4)
    )
    _check_open_directions(t, "three-way branch", mesh, [0, 2, 4])


func _check_open_directions(
    t: RefCounted,
    label: String,
    mesh: ArrayMesh,
    open_directions: Array[int]
) -> void:
    t.check("%s leaves the central pool open" % label, not _top_covers_point(mesh, Vector2.ZERO))
    for direction_index: int in range(6):
        var is_open: bool = direction_index in open_directions
        var covered: bool = _top_covers_point(
            mesh,
            _direction(direction_index) * SAMPLE_RADIUS
        )
        t.check(
            "%s direction %d has the expected bank state" % [label, direction_index],
            covered != is_open
        )


func _surface_arrays(mesh: ArrayMesh) -> Array:
    if mesh == null or mesh.get_surface_count() != 1:
        return []
    return mesh.surface_get_arrays(0)


func _mesh_signature(mesh: ArrayMesh) -> String:
    var arrays: Array = _surface_arrays(mesh)
    return "%s|%s|%s" % [
        arrays[Mesh.ARRAY_VERTEX],
        arrays[Mesh.ARRAY_NORMAL],
        arrays[Mesh.ARRAY_INDEX],
    ]


func _triangle_front_faces_oppose_normals(
    vertices: PackedVector3Array,
    normals: PackedVector3Array,
    indices: PackedInt32Array
) -> bool:
    if vertices.size() != normals.size() or indices.size() % 3 != 0:
        return false
    for offset: int in range(0, indices.size(), 3):
        var a_index: int = indices[offset]
        var b_index: int = indices[offset + 1]
        var c_index: int = indices[offset + 2]
        var face_normal: Vector3 = (
            vertices[b_index] - vertices[a_index]
        ).cross(vertices[c_index] - vertices[a_index])
        if face_normal.length_squared() <= EPSILON * EPSILON:
            return false
        face_normal = face_normal.normalized()
        var average_normal: Vector3 = (
            normals[a_index] + normals[b_index] + normals[c_index]
        ).normalized()
        if face_normal.dot(average_normal) > -0.99:
            return false
    return true


func _top_covers_point(mesh: ArrayMesh, point: Vector2) -> bool:
    return _surface_covers_point_at_height(
        mesh,
        point,
        RiverChannelMeshBuilderScript.BANK_TOP_Y
    )


func _surface_covers_point_at_height(
    mesh: ArrayMesh,
    point: Vector2,
    expected_y: float
) -> bool:
    var arrays: Array = _surface_arrays(mesh)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    for offset: int in range(0, indices.size(), 3):
        var a: Vector3 = vertices[indices[offset]]
        var b: Vector3 = vertices[indices[offset + 1]]
        var c: Vector3 = vertices[indices[offset + 2]]
        if not (
            is_equal_approx(a.y, expected_y)
            and is_equal_approx(b.y, expected_y)
            and is_equal_approx(c.y, expected_y)
        ):
            continue
        if _point_in_triangle(
            point,
            Vector2(a.x, a.z),
            Vector2(b.x, b.z),
            Vector2(c.x, c.z)
        ):
            return true
    return false


func _point_in_triangle(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
    var first: float = (b - a).cross(point - a)
    var second: float = (c - b).cross(point - b)
    var third: float = (a - c).cross(point - c)
    var has_negative: bool = first < -EPSILON or second < -EPSILON or third < -EPSILON
    var has_positive: bool = first > EPSILON or second > EPSILON or third > EPSILON
    return not (has_negative and has_positive)


func _direction(index: int) -> Vector2:
    return Vector2.RIGHT.rotated(deg_to_rad(-60.0 * float(index)))
