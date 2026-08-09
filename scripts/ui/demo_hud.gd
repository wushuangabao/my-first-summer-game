class_name DemoHud
extends Control

const StylePaletteScript = preload("res://scripts/world/style_palette.gd")

signal brush_selected(tile_type: int)
signal regenerate_requested
signal rebuild_requested(seed_text: String)

const DEFAULT_SEED: int = 1337
const BRUSH_NAMES: Array[String] = ["草地", "山峰", "河流", "森林", "村落"]
const BRUSH_NODE_NAMES: Array[StringName] = [
    &"GrassButton",
    &"MountainButton",
    &"RiverButton",
    &"ForestButton",
    &"VillageButton",
]
var current_brush: int = 0

var _bottom_bar: Control
var _content: HBoxContainer
var _seed_input: LineEdit
var _brush_group := ButtonGroup.new()
var _brush_buttons: Array[Button] = []
var _seed_text: String = str(DEFAULT_SEED)


func _ready() -> void:
    _configure_root()
    if not _build_toolbar():
        return

    _seed_input.text = _seed_text
    _apply_brush_selection()


func set_seed(seed_value: int) -> void:
    _seed_text = str(seed_value)
    if _seed_input != null:
        _seed_input.text = _seed_text


func set_seed_text(seed_value: int) -> void:
    set_seed(seed_value)


func restore_seed_text(seed_value: int) -> void:
    set_seed(seed_value)


func get_seed_text() -> String:
    if _seed_input != null:
        return _seed_input.text
    return _seed_text


func is_pointer_over_controls() -> bool:
    if not is_inside_tree():
        return false

    var viewport := get_viewport()
    var hovered: Control = viewport.gui_get_hovered_control()
    if hovered != null:
        return true
    return (
        _bottom_bar != null
        and _bottom_bar.get_global_rect().has_point(viewport.get_mouse_position())
    )


func _configure_root() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_toolbar() -> bool:
    var existing_bar: Node = get_node_or_null("BottomBar")
    if existing_bar == null:
        var panel := PanelContainer.new()
        panel.name = "BottomBar"
        add_child(panel)
        _bottom_bar = panel
    elif existing_bar is Control:
        _bottom_bar = existing_bar as Control
    else:
        push_error("DemoHud/BottomBar 必须是 Control。")
        return false

    _configure_bottom_bar()

    var existing_margin: Node = _bottom_bar.get_node_or_null("MarginContainer")
    var margin: MarginContainer
    if existing_margin == null:
        margin = MarginContainer.new()
        margin.name = "MarginContainer"
        _bottom_bar.add_child(margin)
    elif existing_margin is MarginContainer:
        margin = existing_margin as MarginContainer
    else:
        push_error("DemoHud/BottomBar/MarginContainer 类型无效。")
        return false
    _configure_margin(margin)

    var existing_content: Node = margin.get_node_or_null("HBoxContainer")
    if existing_content == null:
        _content = HBoxContainer.new()
        _content.name = "HBoxContainer"
        margin.add_child(_content)
    elif existing_content is HBoxContainer:
        _content = existing_content as HBoxContainer
    else:
        push_error("DemoHud 工具栏内容必须是 HBoxContainer。")
        return false
    _configure_content()

    _brush_group.allow_unpress = false
    for tile_type: int in range(BRUSH_NAMES.size()):
        var button := _ensure_button(
            BRUSH_NODE_NAMES[tile_type],
            BRUSH_NAMES[tile_type],
            Vector2(72.0, 40.0)
        )
        if button == null:
            return false
        button.toggle_mode = true
        button.button_group = _brush_group
        button.tooltip_text = "选择%s画笔" % BRUSH_NAMES[tile_type]
        _style_brush_button(button, StylePaletteScript.HUD_BRUSH_COLORS[tile_type])
        var callback: Callable = _on_brush_pressed.bind(tile_type)
        if not button.pressed.is_connected(callback):
            button.pressed.connect(callback)
        _brush_buttons.append(button)

    if not _ensure_separator():
        return false
    if not _ensure_seed_controls():
        return false
    return true


func _configure_bottom_bar() -> void:
    _bottom_bar.anchor_left = 0.0
    _bottom_bar.anchor_top = 1.0
    _bottom_bar.anchor_right = 1.0
    _bottom_bar.anchor_bottom = 1.0
    _bottom_bar.offset_left = 22.0
    _bottom_bar.offset_top = -82.0
    _bottom_bar.offset_right = -22.0
    _bottom_bar.offset_bottom = -16.0
    _bottom_bar.custom_minimum_size = Vector2(0.0, 66.0)
    _bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
    _bottom_bar.mouse_force_pass_scroll_events = false
    _bottom_bar.add_theme_stylebox_override("panel", _make_panel_style())


func _configure_margin(margin: MarginContainer) -> void:
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
    margin.add_theme_constant_override("margin_left", 12)
    margin.add_theme_constant_override("margin_top", 10)
    margin.add_theme_constant_override("margin_right", 12)
    margin.add_theme_constant_override("margin_bottom", 10)


func _configure_content() -> void:
    _content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _content.alignment = BoxContainer.ALIGNMENT_CENTER
    _content.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _content.add_theme_constant_override("separation", 8)


func _ensure_button(
    node_name: StringName,
    button_text: String,
    minimum_size: Vector2
) -> Button:
    var existing: Node = _content.get_node_or_null(String(node_name))
    var button: Button
    if existing == null:
        button = Button.new()
        button.name = node_name
        _content.add_child(button)
    elif existing is Button:
        button = existing as Button
    else:
        push_error("DemoHud/%s 必须是 Button。" % String(node_name))
        return null

    button.text = button_text
    button.custom_minimum_size = minimum_size
    button.focus_mode = Control.FOCUS_ALL
    return button


func _ensure_separator() -> bool:
    var existing: Node = _content.get_node_or_null("Separator")
    var separator: VSeparator
    if existing == null:
        separator = VSeparator.new()
        separator.name = "Separator"
        _content.add_child(separator)
    elif existing is VSeparator:
        separator = existing as VSeparator
    else:
        push_error("DemoHud/Separator 必须是 VSeparator。")
        return false

    separator.custom_minimum_size = Vector2(10.0, 36.0)
    separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
    separator.add_theme_color_override("separator", StylePaletteScript.HUD_SEPARATOR)
    return true


func _ensure_seed_controls() -> bool:
    var existing_label: Node = _content.get_node_or_null("SeedLabel")
    var seed_label: Label
    if existing_label == null:
        seed_label = Label.new()
        seed_label.name = "SeedLabel"
        _content.add_child(seed_label)
    elif existing_label is Label:
        seed_label = existing_label as Label
    else:
        push_error("DemoHud/SeedLabel 必须是 Label。")
        return false
    seed_label.text = "种子"
    seed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    seed_label.add_theme_color_override("font_color", StylePaletteScript.HUD_LABEL_TEXT)

    var existing_input: Node = _content.get_node_or_null("SeedInput")
    if existing_input == null:
        _seed_input = LineEdit.new()
        _seed_input.name = "SeedInput"
        _content.add_child(_seed_input)
    elif existing_input is LineEdit:
        _seed_input = existing_input as LineEdit
    else:
        push_error("DemoHud/SeedInput 必须是 LineEdit。")
        return false
    _seed_input.custom_minimum_size = Vector2(126.0, 40.0)
    _seed_input.placeholder_text = "输入整数种子"
    _seed_input.max_length = 20
    _seed_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
    _seed_input.tooltip_text = "输入一个整数以复现同一张地图"
    _style_seed_input(_seed_input)
    if not _seed_input.text_submitted.is_connected(_on_seed_submitted):
        _seed_input.text_submitted.connect(_on_seed_submitted)

    var rebuild_button := _ensure_button(
        &"RebuildButton",
        "使用此种子重建",
        Vector2(142.0, 40.0)
    )
    if rebuild_button == null:
        return false
    rebuild_button.tooltip_text = "按输入框中的种子重建地图"
    _style_action_button(rebuild_button)
    if not rebuild_button.pressed.is_connected(_on_rebuild_pressed):
        rebuild_button.pressed.connect(_on_rebuild_pressed)

    var regenerate_button := _ensure_button(
        &"RegenerateButton",
        "随机重新生成",
        Vector2(116.0, 40.0)
    )
    if regenerate_button == null:
        return false
    regenerate_button.tooltip_text = "抽取一个新种子并重新生成地图"
    _style_action_button(regenerate_button)
    if not regenerate_button.pressed.is_connected(_on_regenerate_pressed):
        regenerate_button.pressed.connect(_on_regenerate_pressed)
    return true


func _on_brush_pressed(tile_type: int) -> void:
    current_brush = clampi(tile_type, 0, BRUSH_NAMES.size() - 1)
    _apply_brush_selection()
    brush_selected.emit(current_brush)


func _on_rebuild_pressed() -> void:
    var seed_text := get_seed_text().strip_edges()
    rebuild_requested.emit(seed_text)


func _on_seed_submitted(_submitted_text: String) -> void:
    _on_rebuild_pressed()


func _on_regenerate_pressed() -> void:
    regenerate_requested.emit()


func _apply_brush_selection() -> void:
    current_brush = clampi(current_brush, 0, BRUSH_NAMES.size() - 1)
    for tile_type: int in range(_brush_buttons.size()):
        _brush_buttons[tile_type].button_pressed = tile_type == current_brush


func _style_brush_button(button: Button, color: Color) -> void:
    _style_button_text(button)
    button.add_theme_stylebox_override(
        "normal",
        _make_button_style(StylePaletteScript.ui_tone(color, 0.90), 0)
    )
    button.add_theme_stylebox_override(
        "hover",
        _make_button_style(StylePaletteScript.ui_tone(color, 0.96), 1)
    )
    button.add_theme_stylebox_override("pressed", _make_button_style(color, 2))
    button.add_theme_stylebox_override(
        "hover_pressed",
        _make_button_style(StylePaletteScript.ui_tone(color, 1.04), 2)
    )
    button.add_theme_stylebox_override("focus", _make_focus_style())


func _style_action_button(button: Button) -> void:
    var color: Color = StylePaletteScript.HUD_ACTION
    _style_button_text(button)
    button.add_theme_stylebox_override(
        "normal",
        _make_button_style(StylePaletteScript.ui_tone(color, 0.90), 0)
    )
    button.add_theme_stylebox_override(
        "hover",
        _make_button_style(StylePaletteScript.ui_tone(color, 0.96), 1)
    )
    button.add_theme_stylebox_override("pressed", _make_button_style(color, 1))
    button.add_theme_stylebox_override(
        "hover_pressed",
        _make_button_style(StylePaletteScript.ui_tone(color, 1.04), 1)
    )
    button.add_theme_stylebox_override("focus", _make_focus_style())


func _style_seed_input(input: LineEdit) -> void:
    input.add_theme_color_override("font_color", StylePaletteScript.HUD_ACTION_TEXT)
    input.add_theme_color_override("font_selected_color", StylePaletteScript.INK)
    input.add_theme_color_override("font_uneditable_color", StylePaletteScript.HUD_DISABLED_TEXT)
    input.add_theme_color_override("font_placeholder_color", StylePaletteScript.HUD_DISABLED_TEXT)
    input.add_theme_color_override("caret_color", StylePaletteScript.HUD_INPUT_CARET)
    input.add_theme_color_override("selection_color", StylePaletteScript.HUD_INPUT_SELECTION)
    input.add_theme_stylebox_override(
        "normal",
        _make_input_style(StylePaletteScript.HUD_INPUT_BORDER, 1)
    )
    input.add_theme_stylebox_override(
        "focus",
        _make_input_style(StylePaletteScript.HUD_INPUT_FOCUS_BORDER, 2)
    )
    input.add_theme_stylebox_override(
        "read_only",
        _make_input_style(StylePaletteScript.HUD_INPUT_BORDER, 1)
    )


static func _style_button_text(button: Button) -> void:
    button.add_theme_color_override("font_color", StylePaletteScript.HUD_BUTTON_TEXT)
    button.add_theme_color_override("font_hover_color", StylePaletteScript.HUD_TEXT_HOVER)
    button.add_theme_color_override("font_pressed_color", StylePaletteScript.HUD_TEXT_HOVER)
    button.add_theme_color_override("font_hover_pressed_color", StylePaletteScript.HUD_TEXT_HOVER)
    button.add_theme_color_override("font_focus_color", StylePaletteScript.HUD_TEXT_HOVER)
    button.add_theme_color_override("font_disabled_color", StylePaletteScript.HUD_DISABLED_TEXT)


static func _make_panel_style() -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = StylePaletteScript.HUD_PANEL_BG
    style.border_color = StylePaletteScript.HUD_PANEL_BORDER
    style.set_border_width_all(1)
    style.set_corner_radius_all(12)
    style.shadow_color = StylePaletteScript.HUD_PANEL_SHADOW
    style.shadow_size = 8
    return style


static func _make_button_style(color: Color, border_width: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.border_color = StylePaletteScript.HUD_BUTTON_BORDER
    style.set_border_width_all(border_width)
    style.set_corner_radius_all(7)
    style.content_margin_left = 10.0
    style.content_margin_right = 10.0
    style.content_margin_top = 6.0
    style.content_margin_bottom = 6.0
    return style


static func _make_input_style(border_color: Color, border_width: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = StylePaletteScript.HUD_INPUT_BG
    style.border_color = border_color
    style.set_border_width_all(border_width)
    style.set_corner_radius_all(7)
    style.content_margin_left = 10.0
    style.content_margin_right = 10.0
    style.content_margin_top = 6.0
    style.content_margin_bottom = 6.0
    return style


static func _make_focus_style() -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = StylePaletteScript.HUD_FOCUS_BG
    style.border_color = StylePaletteScript.HUD_FOCUS_BORDER
    style.set_border_width_all(2)
    style.set_corner_radius_all(8)
    style.expand_margin_left = 2.0
    style.expand_margin_top = 2.0
    style.expand_margin_right = 2.0
    style.expand_margin_bottom = 2.0
    return style
