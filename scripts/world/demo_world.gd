class_name DemoWorld
extends Node3D

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetworkScript = preload("res://scripts/world/river_network.gd")
const StylePaletteScript = preload("res://scripts/world/style_palette.gd")
const TileScene = preload("res://scenes/world/tile_view.tscn")

var model := HexGridModelScript.new()
var river_network := RiverNetworkScript.new()
var current_brush: int = HexGridModelScript.TileType.GRASS

var _tile_views: Dictionary = {}
var _hovered_view: Variant = null
var _selected_view: Variant = null

@onready var tiles: Node3D = $HexMap/Tiles
@onready var fish: Node3D = $HexMap/DynamicActors/FishRoot
@onready var cloud: Node3D = $HexMap/DynamicActors/CloudRoot
@onready var hud: Control = get_node("../UI/DemoHud")
@onready var camera: Camera3D = get_node("../OrbitCameraRig/Camera3D")
@onready var sun: DirectionalLight3D = get_node("../DirectionalLight3D")

func _ready() -> void:
    get_viewport().physics_object_picking = false
    StylePaletteScript.configure_sun(sun)
    for coord: Vector2i in model.coords():
        var view: Node = TileScene.instantiate()
        tiles.add_child(view)
        view.call("configure", coord, HexGridModelScript.axial_to_map(coord))
        _tile_views[coord] = view

    _connect_hud_signals()
    var world_environment := get_node_or_null("../WorldEnvironment") as WorldEnvironment
    if world_environment != null and world_environment.environment != null:
        StylePaletteScript.configure_environment(world_environment.environment)
    _bootstrap.call_deferred()

func _bootstrap() -> void:
    rebuild_from_seed(1337)

func rebuild_from_seed(map_seed: int) -> void:
    _set_selected(null)
    model.generate(map_seed)
    _sync_all_views()
    _rebuild_derived_state()
    _update_seed_display()

func paint_tile(coord: Vector2i, next_type: int) -> bool:
    if not model.set_tile_type(coord, next_type):
        return false
    _sync_views_for_edit(coord)
    _rebuild_derived_state()
    return true

func collect_mountain_anchors() -> Array[Vector3]:
    var anchors: Array[Vector3] = []
    for coord: Vector2i in model.coords():
        var view: Node = _tile_views[coord]
        if int(view.get("tile_type")) != HexGridModelScript.TileType.MOUNTAIN:
            continue
        var anchor: Variant = view.call("get_peak_anchor_map")
        if anchor is Vector3:
            anchors.append(anchor)
    return anchors

func get_tile_view(coord: Vector2i) -> Node:
    return _tile_views.get(coord) as Node

func _sync_all_views() -> void:
    for coord: Vector2i in model.coords():
        _refresh_view(coord)

func _sync_views_for_edit(coord: Vector2i) -> void:
    _refresh_view(coord)
    for neighbor: Vector2i in model.neighbors(coord):
        _refresh_view(neighbor)

func _refresh_view(coord: Vector2i) -> void:
    var view: Node = _tile_views.get(coord) as Node
    if view == null:
        return
    view.call("refresh", model.get_tile_type(coord), model.river_mask(coord), model.map_seed)

func _rebuild_derived_state() -> void:
    river_network.rebuild(model)
    fish.call("rebind", river_network, model.map_seed)
    cloud.call("rebind", collect_mountain_anchors())

func _connect_hud_signals() -> void:
    if hud.has_signal("brush_selected"):
        hud.connect("brush_selected", Callable(self, "_on_brush_selected"))
    if hud.has_signal("regenerate_requested"):
        hud.connect("regenerate_requested", Callable(self, "_on_regenerate_requested"))
    elif hud.has_signal("randomize_requested"):
        hud.connect("randomize_requested", Callable(self, "_on_regenerate_requested"))
    if hud.has_signal("rebuild_requested"):
        hud.connect("rebuild_requested", Callable(self, "_on_rebuild_requested"))
    elif hud.has_signal("seed_rebuild_requested"):
        hud.connect("seed_rebuild_requested", Callable(self, "_on_rebuild_requested"))

func _on_brush_selected(tile_type: int) -> void:
    current_brush = tile_type

func _on_regenerate_requested() -> void:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    rebuild_from_seed(rng.randi_range(1, 2147483647))

func _on_rebuild_requested(value: Variant) -> void:
    var next_seed: Variant = value
    if value is String:
        var text_value := String(value).strip_edges()
        if text_value.is_valid_int():
            next_seed = text_value.to_int()
        else:
            next_seed = null
    if next_seed == null:
        _update_seed_display()
        return
    rebuild_from_seed(int(next_seed))

func _update_seed_display() -> void:
    if hud.has_method("set_seed"):
        hud.call("set_seed", model.map_seed)
    elif hud.has_method("set_seed_text"):
        hud.call("set_seed_text", model.map_seed)

func _unhandled_input(event: InputEvent) -> void:
    if event is not InputEventMouseButton:
        return
    var mouse_button := event as InputEventMouseButton
    if mouse_button.button_index != MOUSE_BUTTON_LEFT or not mouse_button.pressed:
        return
    var view: Variant = _pick_tile(mouse_button.position)
    if view is Node:
        var coord_value: Variant = (view as Node).get("coord")
        if coord_value is Vector2i:
            if paint_tile(coord_value, current_brush):
                _set_selected(view)
                get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
    if hud.has_method("is_pointer_over_controls") and bool(hud.call("is_pointer_over_controls")):
        _set_hovered(null)
        return
    _set_hovered(_pick_tile(get_viewport().get_mouse_position()))

func _pick_tile(screen_position: Vector2) -> Variant:
    if camera == null or not camera.is_inside_tree():
        return null
    var origin := camera.project_ray_origin(screen_position)
    var end := origin + camera.project_ray_normal(screen_position) * 200.0
    var query := PhysicsRayQueryParameters3D.create(origin, end)
    query.collide_with_areas = false
    query.collide_with_bodies = true
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return null
    var collider: Object = hit.get("collider")
    if collider is Node:
        var node := collider as Node
        if node.has_method("set_highlighted") and node.get("coord") is Vector2i:
            return node
    return null

func _set_hovered(next_view: Variant) -> void:
    if next_view == _hovered_view:
        return
    if _hovered_view is Node:
        (_hovered_view as Node).call("set_highlighted", false)
    _hovered_view = next_view
    if _hovered_view is Node:
        (_hovered_view as Node).call("set_highlighted", true)

func _set_selected(next_view: Variant) -> void:
    if next_view == _selected_view:
        return
    if _selected_view is Node:
        (_selected_view as Node).call("set_selected", false)
    _selected_view = next_view
    if _selected_view is Node:
        (_selected_view as Node).call("set_selected", true)
