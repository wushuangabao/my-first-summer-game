extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const StylePaletteScript = preload("res://scripts/world/style_palette.gd")
const TileScene = preload("res://scenes/world/tile_view.tscn")

func run(t: RefCounted) -> void:
    var first: Variant = TileScene.instantiate()
    var second: Variant = TileScene.instantiate()
    t.scene_root.add_child(first)
    t.scene_root.add_child(second)
    first.configure(Vector2i.ZERO, HexGridModelScript.axial_to_map(Vector2i.ZERO))
    second.configure(Vector2i(1, 0), HexGridModelScript.axial_to_map(Vector2i(1, 0)))
    first.refresh(HexGridModelScript.TileType.GRASS, 0, 42)
    second.refresh(HexGridModelScript.TileType.GRASS, 0, 42)

    t.equal("tile stores axial coord", first.coord, Vector2i.ZERO)
    t.equal("tile uses map position", second.position, HexGridModelScript.axial_to_map(Vector2i(1, 0)))
    t.equal("tile basis remains identity", second.basis, Basis.IDENTITY)
    var collision: CollisionShape3D = first.get_node("CollisionShape3D")
    t.check("tile collision follows hex footprint", collision.shape is ConvexPolygonShape3D)
    t.check("tile materials are isolated", first.get_surface_material() != second.get_surface_material())
    t.check("tile exposes painted shader material", first.get_surface_material() is ShaderMaterial)
    var second_color: Color = second.get_surface_material().get_shader_parameter("base_color")
    first.refresh(HexGridModelScript.TileType.FOREST, 0, 42)
    t.equal(
        "refresh does not mutate neighbor material",
        second.get_surface_material().get_shader_parameter("base_color"),
        second_color
    )

    first.refresh(HexGridModelScript.TileType.RIVER, (1 << 0) | (1 << 3), 42)
    t.equal("river creates one arm per mask bit", first.river_arm_count(), 2)
    var water_material: ShaderMaterial = first.get_water_material()
    t.check("river uses animated shader material", water_material != null and water_material.shader != null)

    var river_banks := first.get_node_or_null("Content/RiverBanks") as MeshInstance3D
    var riverbed := first.get_node_or_null("Content/Riverbed") as MeshInstance3D
    var water_center := first.get_node_or_null("Content/WaterCenter") as MeshInstance3D
    t.check("river keeps a procedural grass bank mesh", river_banks != null and river_banks.mesh is ArrayMesh)
    t.check("river creates a recessed riverbed", riverbed != null)
    t.check("river keeps a lowered center water mesh", water_center != null)
    if water_center != null:
        t.equal(
            "water center uses the tile's shared water material",
            water_center.material_override,
            water_material
        )
    for child: Node in first.content.get_children():
        if child.name.begins_with("WaterArm"):
            t.equal(
                "water arm shares continuous material %s" % child.name,
                (child as MeshInstance3D).material_override,
                water_material
            )

    var expected_grass_material := StylePaletteScript.make_tile_material(
        HexGridModelScript.TileType.GRASS,
        42,
        Vector2i.ZERO
    )
    var river_bank_material: ShaderMaterial = first.get_surface_material()
    t.equal(
        "river bank uses grass base color",
        river_bank_material.get_shader_parameter("base_color"),
        expected_grass_material.get_shader_parameter("base_color")
    )
    t.equal(
        "river bank shares grass paper texture",
        river_bank_material.get_shader_parameter("wash_texture"),
        expected_grass_material.get_shader_parameter("wash_texture")
    )
    if riverbed != null:
        var riverbed_mesh := riverbed.mesh as ArrayMesh
        t.check(
            "riverbed is limited to the carved channel",
            riverbed_mesh != null
            and _mesh_uses_single_height(riverbed_mesh, -0.16)
        )
    if water_center != null:
        var center_mesh := water_center.mesh as CylinderMesh
        t.check(
            "water surface is recessed below grass",
            center_mesh != null
            and water_center.position.y + center_mesh.height * 0.5 <= -0.09
        )
        t.check("water center uses the locked channel height", is_equal_approx(water_center.position.y, -0.12))
        for child: Node in first.content.get_children():
            if child.name.begins_with("WaterArm"):
                t.check(
                    "water arm matches center height %s" % child.name,
                    is_equal_approx((child as MeshInstance3D).position.y, water_center.position.y)
                )

    first.refresh(HexGridModelScript.TileType.RIVER, 0, 42)
    t.equal("isolated river remains a pond", first.river_arm_count(), 0)
    first.refresh(HexGridModelScript.TileType.GRASS, 0, 42)
    t.check("painting grass removes river banks", not first.content.has_node("RiverBanks"))
    t.check("painting grass removes riverbed", not first.content.has_node("Riverbed"))
    first.refresh(HexGridModelScript.TileType.RIVER, (1 << 1) | (1 << 4), 42)
    t.equal("river rebuild creates one bank mesh", _count_named_children(first.content, "RiverBanks"), 1)
    t.equal("river rebuild creates one riverbed", _count_named_children(first.content, "Riverbed"), 1)

    first.refresh(HexGridModelScript.TileType.MOUNTAIN, 0, 42)
    var anchor: Variant = first.get_peak_anchor_map()
    t.check("mountain exposes actual peak", anchor is Vector3 and (anchor as Vector3).y > first.position.y)
    var mountain_body := first.get_node_or_null("Content/MountainBody") as MeshInstance3D
    t.check(
        "mountain uses one continuous ArrayMesh body",
        mountain_body != null and mountain_body.mesh is ArrayMesh
    )
    t.check("mountain no longer has a lower peak layer", not first.content.has_node("LowerPeak"))
    t.check("mountain no longer has an upper peak layer", not first.content.has_node("UpperPeak"))
    if mountain_body != null and mountain_body.mesh is ArrayMesh:
        var mountain_mesh := mountain_body.mesh as ArrayMesh
        var mountain_material := mountain_body.material_override as ShaderMaterial
        var mountain_base := first.get_node("Content/Base") as MeshInstance3D
        var base_material := mountain_base.material_override as ShaderMaterial
        t.check("mountain mesh is finite and non-degenerate", _mountain_mesh_is_valid(mountain_mesh))
        t.check(
            "mountain mesh has no horizontal intermediate shelf",
            _mountain_mesh_has_no_horizontal_intermediate_faces(mountain_mesh)
        )
        t.check(
            "mountain mesh uses Godot clockwise faces with outward normals",
            _mountain_mesh_faces_oppose_normals(mountain_mesh)
        )
        t.equal(
            "mountain body uses one unified mountain tint",
            mountain_material.get_shader_parameter("base_color"),
            StylePaletteScript.apply_tile_tint(
                StylePaletteScript.MOUNTAIN,
                42,
                Vector2i.ZERO
            )
        )
        t.check(
            "mountain height tint is isolated from its tile base",
            mountain_material != base_material
        )
        t.check(
            "mountain enables a local-height white tint gradient",
            _material_has_mountain_height_tint(mountain_material, mountain_mesh)
        )
        t.check(
            "mountain tile base keeps height tint disabled",
            _material_has_disabled_height_tint(base_material)
        )
        t.check(
            "neighboring grass keeps height tint disabled",
            _material_has_disabled_height_tint(second.get_surface_material())
        )
        var crown_points: PackedVector3Array = _mesh_unique_top_points(mountain_mesh)
        t.check(
            "mountain summit is a non-zero crown instead of one point",
            crown_points.size() >= 3
            and _points_xz_radius(crown_points) > 0.0001
        )
        var crown_center: Vector3 = _points_center(crown_points)
        var crown_center_in_tile: Vector3 = first.content.transform * (
            mountain_body.transform * crown_center
        )
        var expected_anchor: Vector3 = first.position + crown_center_in_tile
        t.check(
            "mountain peak anchor matches the crown center",
            anchor is Vector3
            and (anchor as Vector3).is_equal_approx(expected_anchor)
        )
    first.refresh(HexGridModelScript.TileType.MOUNTAIN, 0, 42)
    t.equal(
        "mountain refresh keeps exactly one body",
        _count_named_children(first.content, "MountainBody"),
        1
    )
    first.refresh(HexGridModelScript.TileType.GRASS, 0, 42)
    t.equal("non-mountain has no peak", first.get_peak_anchor_map(), null)

    var highlight_material := first.highlight.material_override as ShaderMaterial
    first.set_highlighted(true)
    t.check("hover-only outline is visible", first.is_highlighted() and first.highlight.visible)
    t.equal(
        "hover-only outline uses the white hover color",
        highlight_material.get_shader_parameter("highlight_color"),
        StylePaletteScript.HIGHLIGHT
    )
    first.set_selected(true)
    t.check("hover plus selection keeps the outline visible", first.highlight.visible)
    t.equal(
        "selection never overrides the white hover color",
        highlight_material.get_shader_parameter("highlight_color"),
        StylePaletteScript.HIGHLIGHT
    )
    first.set_highlighted(false)
    t.check(
        "selected-only tile has no persistent outline",
        first.is_selected() and not first.highlight.visible
    )
    first.set_highlighted(true)
    first.set_selected(false)
    t.check("clearing selection keeps current hover visible", first.highlight.visible)
    first.set_highlighted(false)
    t.check("outline hides when neither state is active", not first.highlight.visible)
    t.check(
        "highlight uses a thick continuous white core and soft edge glow",
        highlight_material.shader.code.contains("core_line")
        and highlight_material.shader.code.contains("soft_glow")
        and highlight_material.shader.code.contains("VERTEX.xz")
        and highlight_material.shader.code.contains(
            "point.y * HEX_APOTHEM + point.x * 0.5"
        )
        and highlight_material.shader.code.contains("hex_distance /= HEX_APOTHEM")
        and not highlight_material.shader.code.contains("broken_ink")
        and not highlight_material.shader.code.contains("value_noise")
        and not highlight_material.shader.code.contains("inner_wash")
    )
    first.free()
    second.free()


func _count_named_children(root: Node, target_name: String) -> int:
    var count: int = 0
    for child: Node in root.get_children():
        if child.name == target_name:
            count += 1
    return count


func _mesh_uses_single_height(mesh: ArrayMesh, expected_y: float) -> bool:
    if mesh.get_surface_count() != 1:
        return false
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    if vertices.is_empty():
        return false
    for vertex: Vector3 in vertices:
        if not is_equal_approx(vertex.y, expected_y):
            return false
    return true


func _mountain_mesh_is_valid(mesh: ArrayMesh) -> bool:
    if mesh.get_surface_count() != 1:
        return false
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    if vertices.is_empty() or normals.size() != vertices.size():
        return false
    if indices.is_empty() or indices.size() % 3 != 0:
        return false
    for vertex: Vector3 in vertices:
        if not vertex.is_finite():
            return false
    for normal: Vector3 in normals:
        if not normal.is_finite() or normal.length_squared() < 0.99:
            return false
    for offset: int in range(0, indices.size(), 3):
        var a: Vector3 = vertices[indices[offset]]
        var b: Vector3 = vertices[indices[offset + 1]]
        var c: Vector3 = vertices[indices[offset + 2]]
        if (b - a).cross(c - a).length_squared() <= 0.00000001:
            return false
    return true


func _mountain_mesh_has_no_horizontal_intermediate_faces(mesh: ArrayMesh) -> bool:
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var minimum_y: float = _mesh_min_y(mesh)
    var maximum_y: float = _mesh_max_y(mesh)
    for offset: int in range(0, indices.size(), 3):
        var a: Vector3 = vertices[indices[offset]]
        var b: Vector3 = vertices[indices[offset + 1]]
        var c: Vector3 = vertices[indices[offset + 2]]
        if (
            is_equal_approx(a.y, b.y)
            and is_equal_approx(a.y, c.y)
            and a.y > minimum_y + 0.0001
            and a.y < maximum_y - 0.0001
        ):
            return false
    return true


func _mountain_mesh_faces_oppose_normals(mesh: ArrayMesh) -> bool:
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    for offset: int in range(0, indices.size(), 3):
        var first_index: int = indices[offset]
        var second_index: int = indices[offset + 1]
        var third_index: int = indices[offset + 2]
        var a: Vector3 = vertices[first_index]
        var b: Vector3 = vertices[second_index]
        var c: Vector3 = vertices[third_index]
        var face_cross: Vector3 = (b - a).cross(c - a).normalized()
        var average_normal: Vector3 = (
            normals[first_index] + normals[second_index] + normals[third_index]
        ).normalized()
        if face_cross.dot(average_normal) >= -0.99:
            return false
    return true


func _mesh_max_y(mesh: ArrayMesh) -> float:
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var maximum: float = -INF
    for vertex: Vector3 in vertices:
        maximum = maxf(maximum, vertex.y)
    return maximum


func _mesh_min_y(mesh: ArrayMesh) -> float:
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var minimum: float = INF
    for vertex: Vector3 in vertices:
        minimum = minf(minimum, vertex.y)
    return minimum


func _mesh_unique_top_points(mesh: ArrayMesh) -> PackedVector3Array:
    var arrays: Array = mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var maximum_y: float = _mesh_max_y(mesh)
    var unique_points := PackedVector3Array()
    for vertex: Vector3 in vertices:
        if not is_equal_approx(vertex.y, maximum_y):
            continue
        var already_seen := false
        for point: Vector3 in unique_points:
            if point.is_equal_approx(vertex):
                already_seen = true
                break
        if not already_seen:
            unique_points.append(vertex)
    return unique_points


func _points_center(points: PackedVector3Array) -> Vector3:
    if points.is_empty():
        return Vector3.INF
    var center := Vector3.ZERO
    for point: Vector3 in points:
        center += point
    return center / float(points.size())


func _points_xz_radius(points: PackedVector3Array) -> float:
    var center: Vector3 = _points_center(points)
    if not center.is_finite():
        return 0.0
    var radius: float = 0.0
    for point: Vector3 in points:
        radius = maxf(radius, Vector2(point.x - center.x, point.z - center.z).length())
    return radius


func _material_has_mountain_height_tint(
    material: ShaderMaterial,
    mesh: ArrayMesh
) -> bool:
    if material == null:
        return false
    var tint_color: Variant = material.get_shader_parameter("height_tint_color")
    var strength: Variant = material.get_shader_parameter("height_tint_strength")
    var gradient_start: Variant = material.get_shader_parameter("height_gradient_start")
    var gradient_end: Variant = material.get_shader_parameter("height_gradient_end")
    return (
        tint_color is Color
        and (tint_color as Color).is_equal_approx(StylePaletteScript.CLOUD)
        and strength is float
        and (strength as float) > 0.0
        and gradient_start is float
        and gradient_end is float
        and (gradient_start as float) < (gradient_end as float)
        and (gradient_start as float) >= _mesh_min_y(mesh) - 0.0001
        and (gradient_end as float) <= _mesh_max_y(mesh) + 0.0001
    )


func _material_has_disabled_height_tint(material: ShaderMaterial) -> bool:
    if material == null:
        return false
    var strength: Variant = material.get_shader_parameter("height_tint_strength")
    return strength is float and is_zero_approx(strength as float)
