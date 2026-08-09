class_name RiverNetwork
extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")

var map_seed: int = 0
var _adjacency: Dictionary = {}
var _positions: Dictionary = {}

func rebuild(model: RefCounted) -> void:
    map_seed = model.map_seed
    _adjacency.clear()
    _positions.clear()

    for coord: Vector2i in model.coords():
        if model.get_tile_type(coord) != HexGridModelScript.TileType.RIVER:
            continue
        var links: Array[Vector2i] = []
        _adjacency[coord] = links
        _positions[coord] = HexGridModelScript.axial_to_map(coord)

    for coord: Vector2i in nodes():
        var links: Array[Vector2i] = _adjacency[coord]
        for neighbor: Vector2i in model.neighbors(coord):
            if _adjacency.has(neighbor):
                links.append(neighbor)
        links.sort_custom(_coord_less)

func has_node(coord: Vector2i) -> bool:
    return _adjacency.has(coord)

func nodes() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for coord: Vector2i in _adjacency.keys():
        result.append(coord)
    result.sort_custom(_coord_less)
    return result

func neighbors(coord: Vector2i) -> Array[Vector2i]:
    if not _adjacency.has(coord):
        return []
    var links: Array[Vector2i] = _adjacency[coord]
    return links.duplicate()

func neighbors_for(coord: Vector2i) -> Array[Vector2i]:
    return neighbors(coord)

func position_for(coord: Vector2i) -> Vector3:
    assert(_positions.has(coord), "River node does not exist: %s" % coord)
    var map_position: Vector3 = _positions[coord]
    return map_position

func closest_node(map_position: Vector3) -> Variant:
    var best: Variant = null
    var best_distance: float = INF
    for coord: Vector2i in nodes():
        var distance: float = map_position.distance_squared_to(position_for(coord))
        if distance < best_distance:
            best_distance = distance
            best = coord
    return best

func has_edge(a: Vector2i, b: Vector2i) -> bool:
    if not _adjacency.has(a):
        return false
    var links: Array[Vector2i] = _adjacency[a]
    return b in links

func edge_length(a: Vector2i, b: Vector2i) -> float:
    assert(has_edge(a, b), "River nodes are not adjacent: %s -> %s" % [a, b])
    return position_for(a).distance_to(position_for(b))

func edge_between(a: Vector2i, b: Vector2i) -> Dictionary:
    if not has_edge(a, b):
        return {}
    return {
        "from_coord": a,
        "to_coord": b,
        "start": position_for(a),
        "end": position_for(b),
        "length": edge_length(a, b),
    }

func edges() -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for coord: Vector2i in nodes():
        for neighbor: Vector2i in neighbors(coord):
            if _coord_less(coord, neighbor):
                result.append(edge_between(coord, neighbor))
    return result

func components() -> Array:
    var result: Array = []
    var visited: Dictionary = {}
    for start: Vector2i in nodes():
        if visited.has(start):
            continue
        var component: Array[Vector2i] = []
        var pending: Array[Vector2i] = [start]
        visited[start] = true
        while not pending.is_empty():
            var current: Vector2i = pending.pop_front()
            component.append(current)
            for neighbor: Vector2i in neighbors(current):
                if visited.has(neighbor):
                    continue
                visited[neighbor] = true
                pending.append(neighbor)
        result.append(component)
    return result

static func _coord_less(a: Vector2i, b: Vector2i) -> bool:
    return a.x < b.x or (a.x == b.x and a.y < b.y)
