extends SceneTree

const TestContextScript = preload("res://tests/test_context.gd")
const SUITE_PATHS: Array[String] = [
    "res://tests/test_harness.gd",
    "res://tests/test_hex_grid.gd",
    "res://tests/test_generation.gd",
    "res://tests/test_style_palette.gd",
    "res://tests/test_river_network.gd",
    "res://tests/test_river_channel_mesh_builder.gd",
    "res://tests/test_tile_view.gd",
    "res://tests/test_dynamic_actors.gd",
    "res://tests/test_controls.gd",
]

func _initialize() -> void:
    call_deferred("_run_all")

func _run_all() -> void:
    var t := TestContextScript.new(root)
    for path: String in SUITE_PATHS:
        var suite_script: Script = load(path)
        if suite_script == null:
            t.check("load %s" % path, false, "script could not be loaded")
            continue
        var suite: RefCounted = suite_script.new()
        suite.run(t)
    print(t.summary())
    quit(0 if t.failed == 0 else 1)
