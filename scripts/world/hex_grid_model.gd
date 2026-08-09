class_name HexGridModel
extends RefCounted

const PathSearchScript = preload("res://scripts/world/path_search.gd")

enum TileType { GRASS, MOUNTAIN, RIVER, FOREST, VILLAGE }

const RADIUS: int = 3
const HEX_SIZE: float = 1.0
const BASE_THICKNESS: float = 0.25
const NEIGHBOR_DISTANCE: float = HEX_SIZE * 1.7320508075688772
const DIRECTIONS: Array[Vector2i] = [
    Vector2i(1, 0),
    Vector2i(1, -1),
    Vector2i(0, -1),
    Vector2i(-1, 0),
    Vector2i(-1, 1),
    Vector2i(0, 1),
]
const FALLBACK_RIVER: Array[Vector2i] = [
    Vector2i(0, -3),
    Vector2i(0, -2),
    Vector2i(0, -1),
    Vector2i(0, 0),
    Vector2i(0, 1),
]

var map_seed: int = 0
var _tiles: Dictionary = {}
var _coords: Array[Vector2i] = []

func _init() -> void:
    _coords = _build_coords()
    for coord: Vector2i in _coords:
        _tiles[coord] = TileType.GRASS

func coords() -> Array[Vector2i]:
    return _coords.duplicate()

func contains(coord: Vector2i) -> bool:
    return _tiles.has(coord)

func get_tile_type(coord: Vector2i) -> int:
    return int(_tiles.get(coord, -1))

func coords_of_type(tile_type: int) -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    if tile_type < TileType.GRASS or tile_type > TileType.VILLAGE:
        return result
    for coord: Vector2i in _coords:
        if get_tile_type(coord) == tile_type:
            result.append(coord)
    return result

func set_tile_type(coord: Vector2i, tile_type: int) -> bool:
    if not contains(coord):
        return false
    if tile_type < TileType.GRASS or tile_type > TileType.VILLAGE:
        return false
    _tiles[coord] = tile_type
    return true

func neighbors(coord: Vector2i) -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    if not contains(coord):
        return result
    for direction: Vector2i in DIRECTIONS:
        var candidate: Vector2i = coord + direction
        if contains(candidate):
            result.append(candidate)
    return result

static func hex_distance(a: Vector2i, b: Vector2i) -> int:
    var delta: Vector2i = a - b
    return maxi(abs(delta.x), maxi(abs(delta.y), abs(-delta.x - delta.y)))

static func axial_to_map(coord: Vector2i) -> Vector3:
    return Vector3(
        HEX_SIZE * sqrt(3.0) * (coord.x + coord.y / 2.0),
        0.0,
        HEX_SIZE * 1.5 * coord.y
    )

func river_mask(coord: Vector2i) -> int:
    if get_tile_type(coord) != TileType.RIVER:
        return 0
    var mask: int = 0
    for index: int in range(DIRECTIONS.size()):
        if get_tile_type(coord + DIRECTIONS[index]) == TileType.RIVER:
            mask |= 1 << index
    return mask

func get_mountain_coords() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for coord: Vector2i in _coords:
        if get_tile_type(coord) == TileType.MOUNTAIN:
            result.append(coord)
    return result

func generate(new_seed: int) -> void:
    map_seed = new_seed
    for coord: Vector2i in _coords:
        _tiles[coord] = TileType.GRASS

    var rng := RandomNumberGenerator.new()
    rng.seed = map_seed
    var target_length: int = 3 + rng.randi_range(0, 2)
    var starts: Array[Vector2i] = []
    for coord: Vector2i in _coords:
        if hex_distance(Vector2i.ZERO, coord) == RADIUS:
            starts.append(coord)
    _shuffle(starts, rng)

    var river_path: Array[Vector2i] = []
    for start: Vector2i in starts:
        river_path = find_river_path(start, target_length, rng)
        if not river_path.is_empty():
            break
    if river_path.is_empty():
        for index: int in range(target_length):
            river_path.append(FALLBACK_RIVER[index])
    for coord: Vector2i in river_path:
        _tiles[coord] = TileType.RIVER

    var mountain_candidates: Array[Vector2i] = []
    for coord: Vector2i in _coords:
        if hex_distance(Vector2i.ZERO, coord) <= 2 and get_tile_type(coord) != TileType.RIVER:
            mountain_candidates.append(coord)
    var mountain_index: int = rng.randi_range(0, mountain_candidates.size() - 1)
    var mountain: Vector2i = mountain_candidates[mountain_index]
    _tiles[mountain] = TileType.MOUNTAIN

    for coord: Vector2i in _coords:
        if coord in river_path or coord == mountain:
            continue
        var roll: int = rng.randi_range(1, 10)
        if roll <= 6:
            _tiles[coord] = TileType.GRASS
        elif roll <= 9:
            _tiles[coord] = TileType.FOREST
        else:
            _tiles[coord] = TileType.VILLAGE
    _ensure_required_terrain()

func _ensure_required_terrain() -> void:
    var required_types: Array[int] = [TileType.GRASS, TileType.FOREST, TileType.VILLAGE]
    var counts: Dictionary = {}
    for tile_type: int in required_types:
        counts[tile_type] = coords_of_type(tile_type).size()
    for missing_type: int in required_types:
        if int(counts[missing_type]) > 0:
            continue
        for coord: Vector2i in _coords:
            var current_type: int = get_tile_type(coord)
            if current_type not in required_types:
                continue
            if int(counts[current_type]) <= 1:
                continue
            _tiles[coord] = missing_type
            counts[current_type] = int(counts[current_type]) - 1
            counts[missing_type] = 1
            break

func fill(tile_type: int) -> bool:
    if tile_type < TileType.GRASS or tile_type > TileType.VILLAGE:
        return false
    for coord: Vector2i in _coords:
        _tiles[coord] = tile_type
    return true

func snapshot() -> Dictionary:
    return _tiles.duplicate(true)

func find_river_path(
    start: Vector2i,
    target_length: int,
    rng: RandomNumberGenerator
) -> Array[Vector2i]:
    if not contains(start) or target_length <= 0 or target_length > _coords.size():
        return []
    var raw: Array = PathSearchScript.find_simple_path(
        start,
        target_length,
        func(node: Variant) -> Array:
            return neighbors(node),
        func(path: Array, candidates: Array) -> Array:
            return _weighted_order(path, candidates, rng)
    )
    var result: Array[Vector2i] = []
    for coord: Vector2i in raw:
        result.append(coord)
    return result

func _weighted_order(
    path: Array,
    candidates: Array,
    rng: RandomNumberGenerator
) -> Array:
    var remaining: Array = candidates.duplicate()
    remaining.sort_custom(
        func(a: Vector2i, b: Vector2i) -> bool:
            return _coord_less(a, b)
    )
    var ordered: Array = []
    while not remaining.is_empty():
        var weights: Array[int] = []
        var total: int = 0
        for candidate: Vector2i in remaining:
            var weight: int = _direction_weight(path, candidate)
            weights.append(weight)
            total += weight
        var pick: int = rng.randi_range(1, total)
        var chosen: int = 0
        for index: int in range(weights.size()):
            pick -= weights[index]
            if pick <= 0:
                chosen = index
                break
        ordered.append(remaining.pop_at(chosen))
    return ordered

func _direction_weight(path: Array, candidate: Vector2i) -> int:
    if path.size() < 2:
        return 1
    var previous: Vector2i = path[-2]
    var current: Vector2i = path[-1]
    var previous_index: int = DIRECTIONS.find(current - previous)
    var next_index: int = DIRECTIONS.find(candidate - current)
    var turn: int = absi(previous_index - next_index)
    turn = mini(turn, DIRECTIONS.size() - turn)
    if turn == 0:
        return 3
    if turn == 1:
        return 2
    return 1

func _shuffle(values: Array[Vector2i], rng: RandomNumberGenerator) -> void:
    for index: int in range(values.size() - 1, 0, -1):
        var other: int = rng.randi_range(0, index)
        var temporary: Vector2i = values[index]
        values[index] = values[other]
        values[other] = temporary

func _build_coords() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for q: int in range(-RADIUS, RADIUS + 1):
        var r_min: int = maxi(-RADIUS, -q - RADIUS)
        var r_max: int = mini(RADIUS, -q + RADIUS)
        for r: int in range(r_min, r_max + 1):
            result.append(Vector2i(q, r))
    result.sort_custom(
        func(a: Vector2i, b: Vector2i) -> bool:
            return _coord_less(a, b)
    )
    return result

static func _coord_less(a: Vector2i, b: Vector2i) -> bool:
    return a.x < b.x or (a.x == b.x and a.y < b.y)
