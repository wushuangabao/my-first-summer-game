class_name TileView
extends StaticBody3D

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const StylePaletteScript = preload("res://scripts/world/style_palette.gd")
const MeshFactory = preload("res://scripts/world/procedural_mesh_factory.gd")
const RiverChannelMeshBuilderScript = preload("res://scripts/world/river_channel_mesh_builder.gd")
const HIGHLIGHT_SHADER = preload("res://shaders/tile_highlight.gdshader")

var coord: Vector2i = Vector2i.ZERO
var tile_type: int = 0

var _surface_material: ShaderMaterial
var _water_material: ShaderMaterial
var _river_arm_nodes: Array[MeshInstance3D] = []
var _peak_local: Vector3 = Vector3.ZERO
var _hovered: bool = false
var _selected: bool = false

@onready var content: Node3D = $Content
@onready var peak_marker: Marker3D = $PeakMarker
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var highlight: MeshInstance3D = $Highlight

func _ready() -> void:
    if collision_shape.shape == null:
        collision_shape.shape = _make_hex_collision_shape()
    collision_shape.position.y = -HexGridModelScript.BASE_THICKNESS * 0.5

    if highlight.mesh == null:
        highlight.mesh = MeshFactory.hex_prism(HexGridModelScript.HEX_SIZE * 1.03, 0.03)
    if highlight.material_override == null:
        var highlight_material := ShaderMaterial.new()
        highlight_material.shader = HIGHLIGHT_SHADER
        highlight_material.set_shader_parameter("highlight_color", StylePaletteScript.HIGHLIGHT)
        highlight_material.set_shader_parameter(
            "hex_radius",
            HexGridModelScript.HEX_SIZE * 1.03
        )
        highlight.material_override = highlight_material
    highlight.position.y = 0.016
    _update_highlight()

func _make_hex_collision_shape() -> ConvexPolygonShape3D:
    var points := PackedVector3Array()
    var half_height := HexGridModelScript.BASE_THICKNESS * 0.5
    for y: float in [-half_height, half_height]:
        for index: int in range(6):
            var angle := deg_to_rad(30.0 + 60.0 * index)
            points.append(Vector3(
                cos(angle) * HexGridModelScript.HEX_SIZE,
                y,
                sin(angle) * HexGridModelScript.HEX_SIZE
            ))
    var shape := ConvexPolygonShape3D.new()
    shape.points = points
    return shape

func configure(value: Vector2i, map_position: Vector3) -> void:
    coord = value
    position = map_position
    basis = Basis.IDENTITY

func refresh(next_type: int, river_mask: int, map_seed: int) -> void:
    tile_type = next_type
    for child: Node in content.get_children():
        child.free()
    _river_arm_nodes.clear()
    _water_material = null
    _peak_local = Vector3.ZERO
    if tile_type == HexGridModelScript.TileType.RIVER:
        _surface_material = StylePaletteScript.make_tile_material(
            HexGridModelScript.TileType.GRASS,
            map_seed,
            coord
        )
        _add_river(river_mask)
        peak_marker.position = Vector3.ZERO
        return

    _surface_material = StylePaletteScript.make_tile_material(
        tile_type,
        map_seed,
        coord
    )
    _add_base()
    match tile_type:
        HexGridModelScript.TileType.MOUNTAIN:
            _add_mountain(map_seed)
        HexGridModelScript.TileType.FOREST:
            _add_forest(map_seed)
        HexGridModelScript.TileType.VILLAGE:
            _add_village(map_seed)
    peak_marker.position = _peak_local if tile_type == HexGridModelScript.TileType.MOUNTAIN else Vector3.ZERO

func get_peak_anchor_map() -> Variant:
    if tile_type != HexGridModelScript.TileType.MOUNTAIN:
        return null
    return position + peak_marker.position

func get_surface_material() -> ShaderMaterial:
    return _surface_material

func get_water_material() -> ShaderMaterial:
    return _water_material

func river_arm_count() -> int:
    return _river_arm_nodes.size()

func set_highlighted(value: bool) -> void:
    _hovered = value
    _update_highlight()

func is_highlighted() -> bool:
    return _hovered

func set_selected(value: bool) -> void:
    _selected = value
    _update_highlight()

func is_selected() -> bool:
    return _selected

func _update_highlight() -> void:
    highlight.visible = _hovered
    var highlight_material := highlight.material_override as ShaderMaterial
    if highlight_material == null:
        return
    highlight_material.set_shader_parameter("highlight_color", StylePaletteScript.HIGHLIGHT)

func _add_base() -> void:
    var base := MeshInstance3D.new()
    base.name = "Base"
    base.mesh = MeshFactory.hex_prism(
        HexGridModelScript.HEX_SIZE * 0.98,
        HexGridModelScript.BASE_THICKNESS
    )
    base.position.y = -HexGridModelScript.BASE_THICKNESS * 0.5
    base.material_override = _surface_material
    content.add_child(base)

func _add_mountain(map_seed: int) -> void:
    var variant: int = StylePaletteScript.visual_variant(map_seed, coord)
    var heights: Array[float] = [1.65, 1.85, 2.05]
    var total_height: float = heights[variant]
    var offset := Vector3(0.10 - variant * 0.04, 0.0, -0.08 + variant * 0.05)

    var mountain_body := MeshInstance3D.new()
    mountain_body.name = "MountainBody"
    mountain_body.mesh = MeshFactory.mountain_body(
        total_height,
        Vector2(offset.x, offset.z)
    )
    mountain_body.material_override = StylePaletteScript.make_mountain_material(
        map_seed,
        coord,
        total_height
    )
    content.add_child(mountain_body)
    _peak_local = Vector3(offset.x, total_height, offset.z)

func _add_forest(map_seed: int) -> void:
    var variant: int = StylePaletteScript.visual_variant(map_seed, coord)
    var positions: Array[Vector3] = [
        Vector3(-0.34, 0.0, -0.18),
        Vector3(0.30, 0.0, -0.12),
        Vector3(-0.02, 0.0, 0.36),
    ]
    for index in positions.size():
        var shift := Vector3(
            (variant - 1) * 0.035 * (index + 1),
            0.0,
            (1 - variant) * 0.025 * (2 - index)
        )
        _add_tree(positions[index] + shift, 0.92 + 0.08 * float((index + variant) % 3), map_seed)

func _add_tree(at: Vector3, scale_factor: float, map_seed: int) -> void:
    var trunk := MeshInstance3D.new()
    trunk.name = "Trunk"
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.075
    trunk_mesh.bottom_radius = 0.095
    trunk_mesh.height = 0.38 * scale_factor
    trunk_mesh.radial_segments = 6
    trunk.mesh = trunk_mesh
    trunk.position = at + Vector3.UP * (0.19 * scale_factor)
    trunk.material_override = StylePaletteScript.make_flat_material(
        StylePaletteScript.apply_tile_tint(StylePaletteScript.TRUNK, map_seed, coord)
    )
    content.add_child(trunk)

    var crown := MeshInstance3D.new()
    crown.name = "Crown"
    crown.mesh = MeshFactory.tapered_rock(0.30 * scale_factor, 0.62 * scale_factor)
    crown.position = at + Vector3.UP * (0.38 * scale_factor + 0.31 * scale_factor)
    crown.material_override = StylePaletteScript.make_flat_material(
        StylePaletteScript.apply_tile_tint(StylePaletteScript.FOREST, map_seed, coord)
    )
    content.add_child(crown)

func _add_village(map_seed: int) -> void:
    var variant: int = StylePaletteScript.visual_variant(map_seed, coord)
    var positions: Array[Vector3] = [
        Vector3(-0.30, 0.0, -0.12),
        Vector3(0.28, 0.0, 0.18),
    ]
    for index in positions.size():
        var house_position: Vector3 = positions[index]
        house_position.z += (variant - 1) * 0.04 * (1 if index == 0 else -1)
        _add_house(house_position, -0.18 + index * 0.42, map_seed)

func _add_house(at: Vector3, yaw: float, map_seed: int) -> void:
    var house := Node3D.new()
    house.name = "House"
    house.position = at
    house.rotation.y = yaw
    content.add_child(house)

    var walls := MeshInstance3D.new()
    walls.name = "Walls"
    walls.mesh = MeshFactory.box(Vector3(0.42, 0.36, 0.34))
    walls.position.y = 0.18
    walls.material_override = StylePaletteScript.make_flat_material(
        StylePaletteScript.apply_tile_tint(StylePaletteScript.VILLAGE_WALL, map_seed, coord)
    )
    house.add_child(walls)

    var roof := MeshInstance3D.new()
    roof.name = "Roof"
    roof.mesh = MeshFactory.box(Vector3(0.48, 0.12, 0.40))
    roof.position.y = 0.43
    roof.rotation.z = deg_to_rad(8.0)
    roof.material_override = StylePaletteScript.make_flat_material(
        StylePaletteScript.apply_tile_tint(StylePaletteScript.VILLAGE_ROOF, map_seed, coord)
    )
    house.add_child(roof)

func _add_river(river_mask: int) -> void:
    _water_material = StylePaletteScript.make_water_material()

    var riverbed := MeshInstance3D.new()
    riverbed.name = "Riverbed"
    riverbed.mesh = RiverChannelMeshBuilderScript.build_riverbed_mesh(
        river_mask,
        HexGridModelScript.HEX_SIZE * 0.98
    )
    riverbed.material_override = StylePaletteScript.make_flat_material(
        StylePaletteScript.WATER_DEEP
    )
    content.add_child(riverbed)

    var river_banks := MeshInstance3D.new()
    river_banks.name = "RiverBanks"
    river_banks.mesh = RiverChannelMeshBuilderScript.build_bank_mesh(
        river_mask,
        HexGridModelScript.HEX_SIZE * 0.98
    )
    river_banks.material_override = _surface_material
    content.add_child(river_banks)

    var center_water := MeshInstance3D.new()
    center_water.name = "WaterCenter"
    center_water.mesh = MeshFactory.hex_prism(
        0.50,
        RiverChannelMeshBuilderScript.WATER_HEIGHT
    )
    center_water.position.y = RiverChannelMeshBuilderScript.WATER_CENTER_Y
    center_water.material_override = _water_material
    content.add_child(center_water)

    var arm_length: float = HexGridModelScript.NEIGHBOR_DISTANCE * 0.56
    for index in HexGridModelScript.DIRECTIONS.size():
        if (river_mask & (1 << index)) == 0:
            continue
        var direction: Vector3 = (
            HexGridModelScript.axial_to_map(coord + HexGridModelScript.DIRECTIONS[index])
            - HexGridModelScript.axial_to_map(coord)
        ).normalized()
        var arm := MeshInstance3D.new()
        arm.name = "WaterArm%d" % index
        arm.mesh = MeshFactory.box(Vector3(
            0.56,
            RiverChannelMeshBuilderScript.WATER_HEIGHT,
            arm_length
        ))
        arm.position = (
            direction * (arm_length * 0.5)
            + Vector3.UP * RiverChannelMeshBuilderScript.WATER_CENTER_Y
        )
        arm.rotation.y = atan2(direction.x, direction.z)
        arm.material_override = _water_material
        content.add_child(arm)
        _river_arm_nodes.append(arm)
