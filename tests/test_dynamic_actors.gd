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

    model.fill(HexGridModelScript.TileType.GRASS)
    model.set_tile_type(Vector2i(-1, 0), HexGridModelScript.TileType.RIVER)
    network.rebuild(model)
    fish.rebind(network, 42)
    fish.advance_for_test(0.5)
    t.check("fish orbits isolated pond", fish.is_active())

    model.fill(HexGridModelScript.TileType.GRASS)
    network.rebuild(model)
    fish.rebind(network, 42)
    fish.advance_for_test(0.31)
    t.check("fish hides on empty graph", not fish.visible and not fish.is_active())

    var cloud: Variant = CloudScene.instantiate()
    t.scene_root.add_child(cloud)
    var anchors: Array[Vector3] = [Vector3(1.0, 2.0, 3.0)]
    cloud.rebind(anchors)
    cloud.advance_for_test(0.5)
    t.check("cloud binds to value anchor", cloud.is_active())
    t.equal("cloud procedural body has four blobs", cloud.get_node("Visuals").get_child_count(), 4)
    var no_anchors: Array[Vector3] = []
    cloud.rebind(no_anchors)
    cloud.advance_for_test(0.31)
    t.check("cloud hides without mountain", not cloud.visible and not cloud.is_active())
    fish.free()
    cloud.free()
