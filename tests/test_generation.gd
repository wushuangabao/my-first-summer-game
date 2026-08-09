extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const PathSearch = preload("res://scripts/world/path_search.gd")
const FIXED_SEEDS: Array[int] = [1, 42, 1337, 99991]

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    var fixed_signatures: Dictionary = {}
    for map_seed: int in FIXED_SEEDS:
        model.generate(map_seed)
        var first: String = _signature(model)
        model.generate(map_seed)
        t.equal("seed %d reproduces layout" % map_seed, _signature(model), first)
        fixed_signatures[first] = true
    t.check("fixed seeds include distinct layouts", fixed_signatures.size() > 1)

    for map_seed: int in range(200):
        model.generate(map_seed)
        var mountains: Array[Vector2i] = model.get_mountain_coords()
        var rivers: Array[Vector2i] = _coords_of_type(model, HexGridModel.TileType.RIVER)
        t.equal("seed %d has one mountain" % map_seed, mountains.size(), 1)
        t.check(
            "seed %d river length is 3..5" % map_seed,
            rivers.size() >= 3 and rivers.size() <= 5
        )
        t.check("seed %d river is connected" % map_seed, _is_connected(model, rivers))
        t.check(
            "seed %d mountain does not overwrite river" % map_seed,
            mountains.size() == 1 and not mountains[0] in rivers
        )
        t.check(
            "seed %d has grass" % map_seed,
            not model.coords_of_type(HexGridModel.TileType.GRASS).is_empty()
        )
        t.check(
            "seed %d has forest" % map_seed,
            not model.coords_of_type(HexGridModel.TileType.FOREST).is_empty()
        )
        t.check(
            "seed %d has village" % map_seed,
            not model.coords_of_type(HexGridModel.TileType.VILLAGE).is_empty()
        )

    var graph: Dictionary = {
        "start": ["dead", "good"],
        "dead": [],
        "good": ["finish"],
        "finish": [],
    }
    var path: Array = PathSearch.find_simple_path(
        "start",
        3,
        func(node: Variant) -> Array:
            return graph[node].duplicate(),
        func(_path: Array, candidates: Array) -> Array:
            return candidates
    )
    t.equal("DFS backtracks after dead end", path, ["start", "good", "finish"])
    t.equal(
        "DFS rejects non-positive length",
        PathSearch.find_simple_path("start", 0, func(_node: Variant) -> Array: return []),
        []
    )
    t.equal(
        "DFS supports a one-node path",
        PathSearch.find_simple_path("start", 1, func(_node: Variant) -> Array: return []),
        ["start"]
    )

    var edge_starts: Array[Vector2i] = []
    for coord: Vector2i in model.coords():
        if HexGridModel.hex_distance(Vector2i.ZERO, coord) == HexGridModel.RADIUS:
            edge_starts.append(coord)
    t.equal("radius 3 has eighteen edge starts", edge_starts.size(), 18)

    for start: Vector2i in edge_starts:
        for length: int in [3, 4, 5]:
            var rng := RandomNumberGenerator.new()
            rng.seed = 9000 + start.x * 101 + start.y * 17 + length
            var river_path: Array[Vector2i] = model.find_river_path(start, length, rng)
            t.equal("path length %s/%d" % [start, length], river_path.size(), length)
            t.check("path unique %s/%d" % [start, length], _all_unique(river_path))
            t.check("path adjacent %s/%d" % [start, length], _all_adjacent(river_path))

    var rng_a := RandomNumberGenerator.new()
    var rng_b := RandomNumberGenerator.new()
    rng_a.seed = 707
    rng_b.seed = 707
    t.equal(
        "river DFS ordering is seeded and deterministic",
        model.find_river_path(edge_starts[0], 5, rng_a),
        model.find_river_path(edge_starts[0], 5, rng_b)
    )
    var invalid_rng := RandomNumberGenerator.new()
    invalid_rng.seed = 1
    t.equal(
        "river path rejects an invalid start",
        model.find_river_path(Vector2i(99, 99), 3, invalid_rng),
        []
    )

    model.generate(42)
    var snapshot_copy: Dictionary = model.snapshot()
    var sample: Vector2i = model.coords()[0]
    snapshot_copy[sample] = 999
    t.check("snapshot returns a value copy", model.get_tile_type(sample) != 999)

func _signature(model: RefCounted) -> String:
    var parts: Array[String] = []
    for coord: Vector2i in model.coords():
        parts.append("%d,%d:%d" % [coord.x, coord.y, model.get_tile_type(coord)])
    return "|".join(parts)

func _coords_of_type(model: RefCounted, tile_type: int) -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for coord: Vector2i in model.coords():
        if model.get_tile_type(coord) == tile_type:
            result.append(coord)
    return result

func _is_connected(model: RefCounted, coords: Array[Vector2i]) -> bool:
    if coords.is_empty():
        return false
    var allowed: Dictionary = {}
    for coord: Vector2i in coords:
        allowed[coord] = true
    var open: Array[Vector2i] = [coords[0]]
    var seen: Dictionary = {coords[0]: true}
    while not open.is_empty():
        var current: Vector2i = open.pop_back()
        for neighbor: Vector2i in model.neighbors(current):
            if allowed.has(neighbor) and not seen.has(neighbor):
                seen[neighbor] = true
                open.append(neighbor)
    return seen.size() == coords.size()

func _all_unique(path: Array[Vector2i]) -> bool:
    var seen: Dictionary = {}
    for coord: Vector2i in path:
        if seen.has(coord):
            return false
        seen[coord] = true
    return true

func _all_adjacent(path: Array[Vector2i]) -> bool:
    for index: int in range(1, path.size()):
        if HexGridModel.hex_distance(path[index - 1], path[index]) != 1:
            return false
    return true
