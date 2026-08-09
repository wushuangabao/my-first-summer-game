extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    var coords: Array[Vector2i] = model.coords()

    t.equal("radius 3 contains 37 cells", coords.size(), 37)
    t.check("center is contained", model.contains(Vector2i.ZERO))
    t.check("outside coordinate is rejected", not model.contains(Vector2i(4, 0)))
    t.equal("center has six neighbors", model.neighbors(Vector2i.ZERO).size(), 6)
    t.equal("invalid coordinate has no neighbors", model.neighbors(Vector2i(4, 0)), [])

    var coords_are_sorted: bool = true
    for index: int in range(1, coords.size()):
        var previous: Vector2i = coords[index - 1]
        var current: Vector2i = coords[index]
        if previous.x > current.x or (previous.x == current.x and previous.y >= current.y):
            coords_are_sorted = false
            break
    t.check("coordinates use q-r lexical order", coords_are_sorted)

    for coord: Vector2i in coords:
        t.check(
            "coordinate remains within radius %s" % coord,
            HexGridModel.hex_distance(Vector2i.ZERO, coord) <= HexGridModel.RADIUS
        )
        for neighbor: Vector2i in model.neighbors(coord):
            t.check(
                "neighbor remains inside map %s -> %s" % [coord, neighbor],
                model.contains(neighbor)
            )
            t.equal(
                "neighbor distance is one %s -> %s" % [coord, neighbor],
                HexGridModel.hex_distance(coord, neighbor),
                1
            )

    var expected_distance: float = sqrt(3.0) * HexGridModel.HEX_SIZE
    t.approx("neighbor distance constant", HexGridModel.NEIGHBOR_DISTANCE, expected_distance)
    for index: int in range(HexGridModel.DIRECTIONS.size()):
        var direction: Vector2i = HexGridModel.DIRECTIONS[index]
        var next_direction: Vector2i = HexGridModel.DIRECTIONS[
            (index + 1) % HexGridModel.DIRECTIONS.size()
        ]
        var opposite: Vector2i = HexGridModel.DIRECTIONS[
            (index + 3) % HexGridModel.DIRECTIONS.size()
        ]
        var delta: Vector3 = HexGridModel.axial_to_map(direction)
        var next_delta: Vector3 = HexGridModel.axial_to_map(next_direction)
        t.approx("direction distance %s" % direction, delta.length(), expected_distance)
        t.approx("direction lies in XZ plane %s" % direction, delta.y, 0.0)
        t.approx(
            "successive directions differ by 60 degrees %d" % index,
            delta.normalized().dot(next_delta.normalized()),
            0.5
        )
        t.equal("direction opposite is consistent %d" % index, direction, -opposite)

    var copied_coords: Array[Vector2i] = model.coords()
    copied_coords.pop_back()
    t.equal("coords returns a value copy", model.coords().size(), 37)

    var original: Dictionary = model.snapshot()
    t.check(
        "invalid coordinate edit fails",
        not model.set_tile_type(Vector2i(4, 0), HexGridModel.TileType.RIVER)
    )
    t.check("invalid type edit fails", not model.set_tile_type(Vector2i.ZERO, 999))
    t.equal("rejected edits leave model unchanged", model.snapshot(), original)

    t.check("valid type edit succeeds", model.set_tile_type(Vector2i.ZERO, HexGridModel.TileType.MOUNTAIN))
    t.equal(
        "valid type edit is readable",
        model.get_tile_type(Vector2i.ZERO),
        HexGridModel.TileType.MOUNTAIN
    )

    t.check("fill accepts a tile type", model.fill(HexGridModel.TileType.GRASS))
    var before_invalid_fill: Dictionary = model.snapshot()
    t.check("fill rejects an invalid type", not model.fill(-1))
    t.equal("rejected fill is atomic", model.snapshot(), before_invalid_fill)

    var river_directions: Array[int] = [0, 2, 5]
    model.set_tile_type(Vector2i.ZERO, HexGridModel.TileType.RIVER)
    for direction_index: int in river_directions:
        model.set_tile_type(
            HexGridModel.DIRECTIONS[direction_index],
            HexGridModel.TileType.RIVER
        )
    var expected_mask: int = (1 << 0) | (1 << 2) | (1 << 5)
    t.equal("river mask bits match direction indices", model.river_mask(Vector2i.ZERO), expected_mask)
    t.check(
        "river mask is reciprocal",
        (model.river_mask(HexGridModel.DIRECTIONS[0]) & (1 << 3)) != 0
    )
    t.equal("non-river has zero river mask", model.river_mask(Vector2i(-1, 0)), 0)

    model.fill(HexGridModel.TileType.GRASS)
    model.set_tile_type(Vector2i(1, 0), HexGridModel.TileType.MOUNTAIN)
    model.set_tile_type(Vector2i(-1, 1), HexGridModel.TileType.MOUNTAIN)
    var expected_mountains: Array[Vector2i] = [Vector2i(-1, 1), Vector2i(1, 0)]
    t.equal(
        "mountain coordinates are lexical and complete",
        model.get_mountain_coords(),
        expected_mountains
    )
    t.equal(
        "coords of type is lexical and complete",
        model.coords_of_type(HexGridModel.TileType.MOUNTAIN),
        expected_mountains
    )
    t.equal("coords of invalid type is empty", model.coords_of_type(999), [])
