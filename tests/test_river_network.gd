extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetwork = preload("res://scripts/world/river_network.gd")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    model.map_seed = 77
    model.fill(HexGridModel.TileType.GRASS)
    var branch: Array[Vector2i] = [
        Vector2i(0, 0),
        Vector2i(1, 0),
        Vector2i(2, 0),
        Vector2i(1, -1),
    ]
    for coord: Vector2i in branch:
        t.check(
            "set river %s" % coord,
            model.set_tile_type(coord, HexGridModel.TileType.RIVER)
        )
    model.set_tile_type(Vector2i(-3, 0), HexGridModel.TileType.RIVER)

    var network := RiverNetwork.new()
    network.rebuild(model)
    t.equal("network copies map seed", network.map_seed, 77)
    t.equal("river graph node count", network.nodes().size(), 5)
    t.equal(
        "river nodes are lexically ordered",
        network.nodes(),
        [
            Vector2i(-3, 0),
            Vector2i(0, 0),
            Vector2i(1, -1),
            Vector2i(1, 0),
            Vector2i(2, 0),
        ]
    )
    t.equal("branch center degree", network.neighbors(Vector2i(1, 0)).size(), 3)
    t.equal(
        "branch neighbors are ordered",
        network.neighbors_for(Vector2i(1, 0)),
        [Vector2i(0, 0), Vector2i(1, -1), Vector2i(2, 0)]
    )
    t.equal("river component count", network.components().size(), 2)
    t.equal("isolated pond degree", network.neighbors_for(Vector2i(-3, 0)).size(), 0)
    t.equal("missing node has no neighbors", network.neighbors_for(Vector2i(3, 0)), [])

    var detached_neighbors: Array[Vector2i] = network.neighbors(Vector2i(1, 0))
    detached_neighbors.clear()
    t.equal("neighbors returns a value copy", network.neighbors(Vector2i(1, 0)).size(), 3)

    for coord: Vector2i in network.nodes():
        for neighbor: Vector2i in network.neighbors_for(coord):
            t.check(
                "river adjacency is symmetric %s <-> %s" % [coord, neighbor],
                coord in network.neighbors_for(neighbor)
            )
            t.check(
                "river adjacency follows hex neighbors %s -> %s" % [coord, neighbor],
                HexGridModel.hex_distance(coord, neighbor) == 1
            )

    var expected := HexGridModel.axial_to_map(Vector2i(2, 0))
    t.equal("network position is map space", network.position_for(Vector2i(2, 0)), expected)
    t.equal(
        "closest river node",
        network.closest_node(expected + Vector3(0.1, 0.0, 0.0)),
        Vector2i(2, 0)
    )
    t.approx(
        "edge length",
        network.edge_length(Vector2i(0, 0), Vector2i(1, 0)),
        sqrt(3.0)
    )
    t.check(
        "undirected edge exists in both directions",
        network.has_edge(Vector2i(0, 0), Vector2i(1, 0))
            and network.has_edge(Vector2i(1, 0), Vector2i(0, 0))
    )

    var edge: Dictionary = network.edge_between(Vector2i(0, 0), Vector2i(1, 0))
    t.equal("edge exposes source coordinate", edge["from_coord"], Vector2i(0, 0))
    t.equal("edge exposes target coordinate", edge["to_coord"], Vector2i(1, 0))
    t.equal("edge start is map space", edge["start"], HexGridModel.axial_to_map(Vector2i(0, 0)))
    t.equal("edge end is map space", edge["end"], HexGridModel.axial_to_map(Vector2i(1, 0)))
    var edge_distance: float = edge["length"]
    t.approx("edge info exposes length", edge_distance, sqrt(3.0))
    t.equal("explicit river graph has four unique edges", network.edges().size(), 4)
    t.equal(
        "missing edge has empty info",
        network.edge_between(Vector2i(-3, 0), Vector2i(0, 0)),
        {}
    )

    var first_edges: Array[Dictionary] = network.edges()
    network.rebuild(model)
    t.equal("edge enumeration is deterministic", network.edges(), first_edges)

    model.set_tile_type(Vector2i(1, 0), HexGridModel.TileType.GRASS)
    network.rebuild(model)
    t.check("edited tile removed from graph", not network.has_node(Vector2i(1, 0)))
    t.equal("edit splits branch", network.components().size(), 3)
    t.equal("edit removes incident edges", network.edges().size(), 1)

    model.fill(HexGridModel.TileType.GRASS)
    network.rebuild(model)
    t.equal("empty graph has no nodes", network.nodes(), [])
    t.equal("empty graph has no edges", network.edges(), [])
    t.equal("empty graph has no components", network.components(), [])
    t.equal("empty graph closest node is null", network.closest_node(Vector3.ZERO), null)
    t.equal("empty graph neighbor query is safe", network.neighbors_for(Vector2i.ZERO), [])
    t.check("empty graph has no edge", not network.has_edge(Vector2i.ZERO, Vector2i(1, 0)))
