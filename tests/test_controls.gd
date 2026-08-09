extends RefCounted

const HudScene = preload("res://scenes/ui/demo_hud.tscn")
const CameraRigScript = preload("res://scripts/camera/orbit_camera_rig.gd")

func run(t: RefCounted) -> void:
    var hud: Variant = HudScene.instantiate()
    t.scene_root.add_child(hud)
    t.equal("HUD root ignores blank area", hud.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    var bar: Control = hud.get_node("BottomBar")
    t.equal("bottom bar stops input", bar.mouse_filter, Control.MOUSE_FILTER_STOP)
    t.equal("bottom bar stops scroll propagation", bar.mouse_force_pass_scroll_events, false)
    t.equal("default brush is grass", hud.current_brush, 0)
    hud.set_seed(42)
    t.equal("seed text is reproducible", hud.get_seed_text(), "42")

    var content: HBoxContainer = hud.get_node("BottomBar/MarginContainer/HBoxContainer")
    var expected_buttons: Array[String] = [
        "GrassButton", "MountainButton", "RiverButton", "ForestButton", "VillageButton"
    ]
    for button_name: String in expected_buttons:
        var button: Button = content.get_node(button_name)
        t.check("%s is toggle brush" % button_name, button.toggle_mode)
    t.check("grass brush starts pressed", (content.get_node("GrassButton") as Button).button_pressed)
    (content.get_node("RiverButton") as Button).pressed.emit()
    t.equal("river button emits brush selection", hud.current_brush, 2)

    var rig: Variant = CameraRigScript.new()
    t.approx("minimum zoom clamp", rig.clamp_distance(1.0), 5.5)
    t.approx("maximum zoom clamp", rig.clamp_distance(100.0), 13.0)
    t.approx("minimum pitch clamp", rig.clamp_pitch(deg_to_rad(-90.0)), deg_to_rad(-72.0))
    t.approx("maximum pitch clamp", rig.clamp_pitch(deg_to_rad(10.0)), deg_to_rad(-28.0))
    hud.free()
    rig.free()
