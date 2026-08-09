class_name PathSearch
extends RefCounted

static func find_simple_path(
    start: Variant,
    target_length: int,
    neighbors_for: Callable,
    order_candidates: Callable = Callable()
) -> Array:
    if target_length <= 0:
        return []
    var path: Array = [start]
    var visited: Dictionary = {start: true}
    if _dfs(path, visited, target_length, neighbors_for, order_candidates):
        return path
    return []

static func _dfs(
    path: Array,
    visited: Dictionary,
    target_length: int,
    neighbors_for: Callable,
    order_candidates: Callable
) -> bool:
    if path.size() == target_length:
        return true
    var candidates: Array = neighbors_for.call(path.back())
    candidates = candidates.filter(
        func(candidate: Variant) -> bool:
            return not visited.has(candidate)
    )
    if order_candidates.is_valid():
        candidates = order_candidates.call(path, candidates)
    for candidate: Variant in candidates:
        path.append(candidate)
        visited[candidate] = true
        if _dfs(path, visited, target_length, neighbors_for, order_candidates):
            return true
        visited.erase(candidate)
        path.pop_back()
    return false
