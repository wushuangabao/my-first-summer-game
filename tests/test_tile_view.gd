extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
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
    var second_color: Color = second.get_surface_material().albedo_color
    first.refresh(HexGridModelScript.TileType.FOREST, 0, 42)
    t.equal("refresh does not mutate neighbor material", second.get_surface_material().albedo_color, second_color)

    first.refresh(HexGridModelScript.TileType.RIVER, (1 << 0) | (1 << 3), 42)
    t.equal("river creates one arm per mask bit", first.river_arm_count(), 2)
    var water_material: ShaderMaterial = first.get_water_material()
    t.check("river uses animated shader material", water_material != null and water_material.shader != null)
    first.refresh(HexGridModelScript.TileType.RIVER, 0, 42)
    t.equal("isolated river remains a pond", first.river_arm_count(), 0)

    first.refresh(HexGridModelScript.TileType.MOUNTAIN, 0, 42)
    var anchor: Variant = first.get_peak_anchor_map()
    t.check("mountain exposes actual peak", anchor is Vector3 and (anchor as Vector3).y > first.position.y)
    first.refresh(HexGridModelScript.TileType.GRASS, 0, 42)
    t.equal("non-mountain has no peak", first.get_peak_anchor_map(), null)

    first.set_highlighted(true)
    t.check("highlight can be enabled", first.is_highlighted())
    first.set_selected(true)
    first.set_highlighted(false)
    t.check("selection remains visible without hover", first.is_selected() and first.highlight.visible)
    first.free()
    second.free()
