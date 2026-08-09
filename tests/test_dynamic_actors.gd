extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetworkScript = preload("res://scripts/world/river_network.gd")
const FishScene = preload("res://scenes/actors/fish_school.tscn")
const CloudScene = preload("res://scenes/actors/cloud_orbit.tscn")

func run(t: RefCounted) -> void:
    var model := HexGridModelScript.new()
    model.fill(HexGridModelScript.TileType.GRASS)
    model.set_tile_type(Vector2i.ZERO, HexGridModelScript.TileType.RIVER)
    model.set_tile_type(Vector2i(1, 0), HexGridModelScript.TileType.RIVER)
    var network := RiverNetworkScript.new()
    network.rebuild(model)

    var fish: Variant = FishScene.instantiate()
    t.scene_root.add_child(fish)
    fish.rebind(network, 42)
    t.check("fish binds to connected river", fish.is_active())
    t.equal("fish procedural school has five members", fish.get_node("Visuals").get_child_count(), 5)
    var before: Vector3 = fish.position
    fish.advance_for_test(0.5)
    t.check("fish advances in map space", fish.position != before)
    t.check(
        "connected fish follows recessed water height",
        is_equal_approx(fish.position.y, -0.025)
    )

    model.fill(HexGridModelScript.TileType.GRASS)
    model.set_tile_type(Vector2i(-1, 0), HexGridModelScript.TileType.RIVER)
    network.rebuild(model)
    fish.rebind(network, 42)
    fish.advance_for_test(0.5)
    t.check("fish orbits isolated pond", fish.is_active())
    t.check(
        "pond fish stays close to recessed water height",
        absf(fish.position.y - -0.025) <= 0.019
    )

    model.fill(HexGridModelScript.TileType.GRASS)
    network.rebuild(model)
    fish.rebind(network, 42)
    fish.advance_for_test(0.31)
    t.check("fish hides on empty graph", not fish.visible and not fish.is_active())

    var cloud: Variant = CloudScene.instantiate()
    t.scene_root.add_child(cloud)
    var original_anchor := Vector3(1.0, 2.0, 3.0)
    var anchors: Array[Vector3] = [original_anchor]
    cloud.rebind(anchors)
    anchors[0] = Vector3(100.0, 100.0, 100.0)
    cloud.advance_for_test(0.5)
    t.check("cloud binds to a copied value anchor", cloud.is_active())
    t.check(
        "cloud remains near the copied anchor after caller mutation",
        cloud.position.distance_to(original_anchor) < 2.0
    )

    var visuals := cloud.get_node("Visuals") as Node3D
    var shadow := visuals.get_node("ShadowParticles") as GPUParticles3D
    var body := visuals.get_node("BodyParticles") as GPUParticles3D
    t.equal("cloud has exactly two particle layers", visuals.get_child_count(), 2)
    t.check("cloud shadow layer is a GPU emitter", shadow != null)
    t.check("cloud body layer is a GPU emitter", body != null)
    t.check("cloud no longer contains mesh blobs", _count_mesh_instances(visuals) == 0)
    t.equal("cloud particle budget is 28", shadow.amount + body.amount, 28)
    t.check("cloud particle budget stays at or below 32", shadow.amount + body.amount <= 32)
    t.check("both cloud layers use local coordinates", shadow.local_coords and body.local_coords)
    t.check("both cloud layers have trails disabled", not shadow.trail_enabled and not body.trail_enabled)
    t.check(
        "both cloud layers disable shadow casting",
        shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        and body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    )
    t.check("both cloud layers emit while active", shadow.emitting and body.emitting)
    t.check("shadow pigment sits below the cloud body", shadow.position.y < body.position.y)
    t.equal("shadow cloud uses one draw pass", shadow.draw_passes, 1)
    t.equal("body cloud uses one draw pass", body.draw_passes, 1)

    var shadow_mesh := shadow.draw_pass_1 as QuadMesh
    var body_mesh := body.draw_pass_1 as QuadMesh
    t.check("shadow particles draw a quad", shadow_mesh != null)
    t.check("body particles draw a quad", body_mesh != null)
    var shadow_material := shadow_mesh.material as StandardMaterial3D
    var body_material := body_mesh.material as StandardMaterial3D
    t.check("cloud layers own independent materials", shadow_material != body_material)
    t.check(
        "cloud materials use alpha blending",
        shadow_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
        and body_material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
    )
    t.check(
        "cloud materials are particle billboards",
        shadow_material.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES
        and body_material.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES
    )
    t.check(
        "cloud materials are unshaded",
        shadow_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
        and body_material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
    )
    t.check(
        "cloud materials do not glow",
        not shadow_material.emission_enabled and not body_material.emission_enabled
    )

    var brush_texture := body_material.albedo_texture as ImageTexture
    t.check("cloud uses a generated image texture", brush_texture != null)
    t.equal("cloud brush width is 64 pixels", brush_texture.get_width(), 64)
    t.equal("cloud brush height is 64 pixels", brush_texture.get_height(), 64)
    var brush_image := brush_texture.get_image()
    t.check(
        "cloud brush has a solid center and broken transparent edge",
        brush_image.get_pixel(32, 32).a > 0.75
        and brush_image.get_pixel(0, 0).a < 0.05
    )
    t.check(
        "cloud brush outline is irregular rather than a constant circle",
        _equal_radius_alpha_range(brush_image) > 0.03
    )

    var shadow_id := shadow.get_instance_id()
    var body_id := body.get_instance_id()
    var shadow_material_id := shadow_material.get_instance_id()
    var body_material_id := body_material.get_instance_id()
    for repeat_index: int in 8:
        var repeated_anchors: Array[Vector3] = [
            original_anchor + Vector3(float(repeat_index), 0.0, 0.0)
        ]
        cloud.rebind(repeated_anchors)
    t.equal("rebind keeps exactly two particle layers", visuals.get_child_count(), 2)
    t.equal("rebind reuses the shadow emitter", shadow.get_instance_id(), shadow_id)
    t.equal("rebind reuses the body emitter", body.get_instance_id(), body_id)
    t.equal(
        "rebind reuses the shadow material",
        shadow_material.get_instance_id(),
        shadow_material_id
    )
    t.equal(
        "rebind reuses the body material",
        body_material.get_instance_id(),
        body_material_id
    )

    var visible_body_alpha: float = body_material.albedo_color.a
    var no_anchors: Array[Vector3] = []
    cloud.rebind(no_anchors)
    t.check("empty rebind stops both emitters immediately", not shadow.emitting and not body.emitting)
    cloud.advance_for_test(0.15)
    t.check(
        "cloud remains visible while fading",
        cloud.visible and body_material.albedo_color.a < visible_body_alpha
        and body_material.albedo_color.a > 0.0
    )
    cloud.advance_for_test(0.16)
    t.check("cloud hides without mountain after 0.3 seconds", not cloud.visible and not cloud.is_active())

    var rebound_anchors: Array[Vector3] = [original_anchor]
    cloud.rebind(rebound_anchors)
    t.check(
        "cloud restarts both emitters when rebound from inactive",
        cloud.visible and shadow.emitting and body.emitting
    )
    fish.free()
    cloud.free()


func _count_mesh_instances(root: Node) -> int:
    var count: int = 0
    for child: Node in root.get_children():
        if child is MeshInstance3D:
            count += 1
        count += _count_mesh_instances(child)
    return count


func _equal_radius_alpha_range(image: Image) -> float:
    var samples: Array[float] = [
        image.get_pixel(52, 32).a,
        image.get_pixel(32, 52).a,
        image.get_pixel(12, 32).a,
        image.get_pixel(32, 12).a,
    ]
    var minimum: float = samples[0]
    var maximum: float = samples[0]
    for sample: float in samples:
        minimum = minf(minimum, sample)
        maximum = maxf(maximum, sample)
    return maximum - minimum
