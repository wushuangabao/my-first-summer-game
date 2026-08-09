extends SceneTree

const TestContextScript = preload("res://tests/test_context.gd")
const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var t := TestContextScript.new()
    var packed: PackedScene = load("res://scenes/main.tscn")
    t.check("main scene loads", packed != null)
    if packed == null:
        print(t.summary())
        quit(1)
        return

    var main: Node3D = packed.instantiate()
    root.add_child(main)
    await process_frame
    await process_frame
    await physics_frame

    var world: Variant = main.get_node("DemoWorld")
    var hex_map: Node3D = world.get_node("HexMap")
    var tiles: Node3D = hex_map.get_node("Tiles")
    var actors: Node3D = hex_map.get_node("DynamicActors")
    t.equal("initial tile view count", tiles.get_child_count(), 37)
    t.equal("tiles container is identity", tiles.transform, Transform3D.IDENTITY)
    t.equal("actors container is identity", actors.transform, Transform3D.IDENTITY)
    for tile: Variant in tiles.get_children():
        t.equal("tile map position %s" % tile.coord, tile.position, HexGridModelScript.axial_to_map(tile.coord))
        t.equal("tile basis %s" % tile.coord, tile.basis, Basis.IDENTITY)

    var first_coord := Vector2i.ZERO
    var second_coord: Vector2i = HexGridModelScript.DIRECTIONS[0]
    var first_view: Variant = world.get_tile_view(first_coord)
    var second_view: Variant = world.get_tile_view(second_coord)
    t.check(
        "main-scene adjacent tiles own isolated materials",
        first_view.get_surface_material() != second_view.get_surface_material()
    )
    var second_color: Color = second_view.get_surface_material().albedo_color
    var first_type: int = world.model.get_tile_type(first_coord)
    first_view.refresh(HexGridModelScript.TileType.FOREST, 0, world.model.map_seed)
    t.equal(
        "main-scene refresh does not tint neighbor",
        second_view.get_surface_material().albedo_color,
        second_color
    )
    first_view.refresh(first_type, world.model.river_mask(first_coord), world.model.map_seed)
    var first_collision: CollisionShape3D = first_view.get_node("CollisionShape3D")
    t.check("tile picking uses exact convex hex shape", first_collision.shape is ConvexPolygonShape3D)

    var mountains: Array[Vector2i] = world.model.get_mountain_coords()
    var rivers: Array[Vector2i] = world.model.coords_of_type(HexGridModelScript.TileType.RIVER)
    t.equal("generated map has one mountain", mountains.size(), 1)
    t.check("generated river length is 3..5", rivers.size() >= 3 and rivers.size() <= 5)

    var hud: Variant = main.get_node("UI/DemoHud")
    t.equal("smoke HUD ignores blank area", hud.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    var bar: Control = hud.get_node("BottomBar")
    t.equal("smoke bottom bar stops input", bar.mouse_filter, Control.MOUSE_FILTER_STOP)
    t.equal("smoke bottom bar stops scroll", bar.mouse_force_pass_scroll_events, false)
    t.equal("viewport physics object auto-picking stays disabled", root.physics_object_picking, false)
    var river_button: Button = hud.get_node("BottomBar/MarginContainer/HBoxContainer/RiverButton")
    river_button.pressed.emit()
    t.equal("brush signal reaches DemoWorld", world.current_brush, HexGridModelScript.TileType.RIVER)

    var before_layout: Dictionary = world.model.snapshot()
    world.rebuild_from_seed(world.model.map_seed)
    t.equal("same seed rebuild is deterministic", world.model.snapshot(), before_layout)

    var seed_input: LineEdit = hud.get_node("BottomBar/MarginContainer/HBoxContainer/SeedInput")
    seed_input.text = "invalid"
    var rebuild_button: Button = hud.get_node("BottomBar/MarginContainer/HBoxContainer/RebuildButton")
    rebuild_button.pressed.emit()
    t.equal("invalid seed leaves map unchanged", world.model.snapshot(), before_layout)
    t.equal("invalid seed restores displayed value", hud.get_seed_text(), str(world.model.map_seed))

    var sample: Vector2i = world.model.coords()[0]
    t.check("paint accepts valid coordinate", world.paint_tile(sample, HexGridModelScript.TileType.MOUNTAIN))
    t.equal("paint updates model", world.model.get_tile_type(sample), HexGridModelScript.TileType.MOUNTAIN)

    var fish: Variant = actors.get_node("FishRoot")
    var cloud: Variant = actors.get_node("CloudRoot")
    t.check("fish root is a descendant of hex map", hex_map.is_ancestor_of(fish))
    t.check("cloud root is a descendant of hex map", hex_map.is_ancestor_of(cloud))
    var fish_local: Transform3D = fish.transform
    var cloud_local: Transform3D = cloud.transform
    var sample_tile_local: Transform3D = (tiles.get_child(0) as Node3D).transform
    hex_map.transform = Transform3D(
        Basis.from_euler(Vector3(0.08, 0.24, -0.05)).scaled(Vector3(1.1, 0.95, 1.05)),
        Vector3(2.5, 0.6, -1.75)
    )
    t.equal("HexMap transform preserves fish map-local pose", fish.transform, fish_local)
    t.equal("HexMap transform preserves cloud map-local pose", cloud.transform, cloud_local)
    t.equal(
        "HexMap transform preserves tile map-local pose",
        (tiles.get_child(0) as Node3D).transform,
        sample_tile_local
    )
    hex_map.transform = Transform3D.IDENTITY

    for coord: Vector2i in world.model.coords():
        if world.model.get_tile_type(coord) == HexGridModelScript.TileType.RIVER:
            world.paint_tile(coord, HexGridModelScript.TileType.GRASS)
    fish.advance_for_test(0.31)
    t.check("removing all rivers hides fish", not fish.visible and not fish.is_active())

    for coord: Vector2i in world.model.coords():
        if world.model.get_tile_type(coord) == HexGridModelScript.TileType.MOUNTAIN:
            world.paint_tile(coord, HexGridModelScript.TileType.GRASS)
    cloud.advance_for_test(0.31)
    t.check("removing all mountains hides cloud", not cloud.visible and not cloud.is_active())
    world.paint_tile(Vector2i.ZERO, HexGridModelScript.TileType.MOUNTAIN)
    t.check("adding a mountain reactivates cloud", cloud.is_active())

    var world_environment: WorldEnvironment = main.get_node("WorldEnvironment")
    t.check("environment resource exists", world_environment.environment != null)
    t.check("soft fog is configured", world_environment.environment.fog_enabled)

    main.free()
    print(t.summary())
    quit(1 if t.failed > 0 else 0)
