extends SceneTree

const TestContextScript = preload("res://tests/test_context.gd")
const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var t := TestContextScript.new()
    t.equal(
        "project enables MSAA 2x",
        int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")),
        1
    )
    t.equal(
        "project uses mobile renderer",
        String(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
        "mobile"
    )
    var project_clear_color: Color = ProjectSettings.get_setting(
        "rendering/environment/defaults/default_clear_color"
    )
    t.check(
        "project clear color is paper",
        project_clear_color.is_equal_approx(Color("#d7d1bf"))
    )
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
    var second_color: Color = second_view.get_surface_material().get_shader_parameter(
        "base_color"
    )
    var first_type: int = world.model.get_tile_type(first_coord)
    first_view.refresh(HexGridModelScript.TileType.FOREST, 0, world.model.map_seed)
    t.equal(
        "main-scene refresh does not tint neighbor",
        second_view.get_surface_material().get_shader_parameter("base_color"),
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
    var paper_overlay := main.get_node("UI/PaperOverlay") as ColorRect
    t.equal("paper overlay ignores pointer input", paper_overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    t.equal("paper overlay cannot take focus", paper_overlay.focus_mode, Control.FOCUS_NONE)
    t.check("paper overlay spans full width", paper_overlay.anchor_left == 0.0 and paper_overlay.anchor_right == 1.0)
    t.check("paper overlay spans full height", paper_overlay.anchor_top == 0.0 and paper_overlay.anchor_bottom == 1.0)
    t.check("paper overlay renders below HUD", paper_overlay.get_index() < hud.get_index())
    var paper_material := paper_overlay.material as ShaderMaterial
    t.check("paper overlay uses shader material", paper_material != null and paper_material.shader != null)
    if paper_material != null and paper_material.shader != null:
        t.equal(
            "paper overlay shader path",
            paper_material.shader.resource_path,
            "res://shaders/paper_overlay.gdshader"
        )
        t.check("paper overlay is static", not paper_material.shader.code.contains("TIME"))
        t.check(
            "paper overlay darkens with multiply blending",
            paper_material.shader.code.contains("blend_mul")
        )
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
    var cloud_visuals: Node3D = cloud.get_node("Visuals")
    var shadow_particles := cloud_visuals.get_node("ShadowParticles") as GPUParticles3D
    var body_particles := cloud_visuals.get_node("BodyParticles") as GPUParticles3D
    t.equal("cloud owns exactly two particle layers", cloud_visuals.get_child_count(), 2)
    t.check("cloud shadow layer exists", shadow_particles != null)
    t.check("cloud body layer exists", body_particles != null)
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

    for fixed_seed: int in [1, 42, 1337, 99991]:
        world.rebuild_from_seed(fixed_seed)
        await process_frame
        t.equal("seed %d keeps 37 tile views" % fixed_seed, tiles.get_child_count(), 37)
        t.equal("seed %d keeps 37 model coords" % fixed_seed, world.model.coords().size(), 37)
        t.equal(
            "seed %d keeps one mountain anchor" % fixed_seed,
            world.collect_mountain_anchors().size(),
            1
        )
        t.check("seed %d activates cloud" % fixed_seed, cloud.is_active())
        t.equal(
            "seed %d does not accumulate cloud layers" % fixed_seed,
            cloud_visuals.get_child_count(),
            2
        )
        var fixed_rivers: Array[Vector2i] = world.model.coords_of_type(
            HexGridModelScript.TileType.RIVER
        )
        for river_coord: Vector2i in fixed_rivers:
            var river_view: Variant = world.get_tile_view(river_coord)
            t.check(
                "seed %d river %s keeps grass banks" % [fixed_seed, river_coord],
                river_view.get_node_or_null("Content/RiverBanks") != null
            )
            t.check(
                "seed %d river %s keeps recessed bed" % [fixed_seed, river_coord],
                river_view.get_node_or_null("Content/Riverbed") != null
            )
            var center_water := river_view.get_node_or_null(
                "Content/WaterCenter"
            ) as MeshInstance3D
            t.check(
                "seed %d river %s lowers water" % [fixed_seed, river_coord],
                center_water != null and is_equal_approx(center_water.position.y, -0.12)
            )
        t.check(
            "seed %d keeps fish near recessed water" % fixed_seed,
            is_equal_approx(fish.position.y, -0.025)
        )
        if shadow_particles != null and body_particles != null:
            t.check("seed %d emits shadow particles" % fixed_seed, shadow_particles.emitting)
            t.check("seed %d emits body particles" % fixed_seed, body_particles.emitting)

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
    if shadow_particles != null and body_particles != null:
        t.check(
            "removing all mountains stops cloud emission",
            not shadow_particles.emitting and not body_particles.emitting
        )
    world.paint_tile(Vector2i.ZERO, HexGridModelScript.TileType.MOUNTAIN)
    t.check("adding a mountain reactivates cloud", cloud.is_active())
    if shadow_particles != null and body_particles != null:
        t.check(
            "adding a mountain restarts cloud emission",
            shadow_particles.emitting and body_particles.emitting
        )

    var world_environment: WorldEnvironment = main.get_node("WorldEnvironment")
    t.check("environment resource exists", world_environment.environment != null)
    t.check("soft fog is configured", world_environment.environment.fog_enabled)

    main.free()
    print(t.summary())
    quit(1 if t.failed > 0 else 0)
