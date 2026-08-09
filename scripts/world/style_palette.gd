class_name StylePalette
extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const WATER_SHADER = preload("res://shaders/stylized_water.gdshader")
const HAND_PAINTED_SHADER = preload("res://shaders/hand_painted_surface.gdshader")

# 锁定的 14 色：项目中的主色只能从这里取值。
const PAPER: Color = Color("#d7d1bf")
const MIST: Color = Color("#aab5ae")
const GRASS: Color = Color("#8ea883")
const FOREST: Color = Color("#3f6654")
const MOUNTAIN: Color = Color("#4b746c")
const MOUNTAIN_LIGHT: Color = Color("#76978c")
const WATER_SHALLOW: Color = Color("#6c9aaa")
const WATER_DEEP: Color = Color("#3d6572")
const VILLAGE_WALL: Color = Color("#c8b08c")
const VILLAGE_ROOF: Color = Color("#915f52")
const GOLD: Color = Color("#c5a04a")
const CINNABAR: Color = Color("#a34f3f")
const INK: Color = Color("#293a35")
const CLOUD: Color = Color("#eee7d7")

const LOCKED_COLORS: Array[Color] = [
    PAPER,
    MIST,
    GRASS,
    FOREST,
    MOUNTAIN,
    MOUNTAIN_LIGHT,
    WATER_SHALLOW,
    WATER_DEEP,
    VILLAGE_WALL,
    VILLAGE_ROOF,
    GOLD,
    CINNABAR,
    INK,
    CLOUD,
]

# 世界、道具与特效的语义映射。
const SKY_COLOR: Color = PAPER
const AMBIENT_COLOR: Color = MIST
const FOG_COLOR: Color = MIST
const TRUNK: Color = INK
const WATER: Color = WATER_SHALLOW
const WATER_EDGE: Color = Color("#d7d1bf47")
const FISH: Color = INK
const FISH_LIGHT: Color = MOUNTAIN_LIGHT
const HIGHLIGHT: Color = Color("#fffffff2")
const SELECTED_HIGHLIGHT: Color = Color("#c5a04ad6")
const SUN_COLOR: Color = CLOUD
const SUN_ROTATION_DEGREES: Vector3 = Vector3(-55.0, -35.0, 0.0)
const SUN_ENERGY: float = 1.05

# HUD 的每个可见颜色都来自锁定色板；透明度只承担层级与交互状态。
const HUD_BRUSH_COLORS: Array[Color] = [
    GRASS,
    MOUNTAIN,
    WATER_SHALLOW,
    FOREST,
    VILLAGE_WALL,
]
const HUD_LABEL_TEXT: Color = CLOUD
const HUD_BUTTON_TEXT: Color = CLOUD
const HUD_ACTION_TEXT: Color = CLOUD
const HUD_TEXT_HOVER: Color = CLOUD
const HUD_DISABLED_TEXT: Color = Color("#aab5ae99")
const HUD_ACTION: Color = MOUNTAIN
const HUD_PANEL_BG: Color = Color("#293a35f0")
const HUD_PANEL_BORDER: Color = Color("#c5a04ab8")
const HUD_PANEL_SHADOW: Color = Color("#293a353d")
const HUD_BUTTON_BORDER: Color = Color("#d7d1bfb8")
const HUD_FOCUS_BORDER: Color = Color("#c5a04aeb")
const HUD_FOCUS_BG: Color = Color("#293a3500")
const HUD_INPUT_BG: Color = Color("#293a35e8")
const HUD_INPUT_BORDER: Color = Color("#aab5ae99")
const HUD_INPUT_FOCUS_BORDER: Color = GOLD
const HUD_INPUT_SELECTION: Color = Color("#c5a04a66")
const HUD_INPUT_CARET: Color = GOLD
const HUD_SEPARATOR: Color = Color("#c5a04a8f")

const TILE_TINT_MULTIPLIERS: Array[float] = [0.96, 0.98, 1.0, 1.02, 1.04]
const UI_TONE_MIN: float = 0.88
const UI_TONE_MAX: float = 1.12
const PAPER_TEXTURE_SIZE: int = 256
const PAPER_TEXTURE_FREQUENCY: float = 0.026
const PAPER_TEXTURE_MIN_VALUE: float = 0.82
const PAPER_TEXTURE_MAX_VALUE: float = 1.0
const PAINT_WASH_SCALE: float = 0.18
const PAINT_WASH_STRENGTH: float = 0.16
const PAINT_BRUSH_SCALE: float = 3.6
const PAINT_BRUSH_STRENGTH: float = 0.075
const PAINT_INK_STRENGTH: float = 0.16
const MOUNTAIN_HEIGHT_TINT_STRENGTH: float = 0.55
const MOUNTAIN_HEIGHT_GRADIENT_START: float = 0.42
const MOUNTAIN_HEIGHT_GRADIENT_END: float = 0.96
const WATER_FLOW_SPEED: float = 0.055
const WATER_RIPPLE_SCALE: float = 7.5
const WATER_RIPPLE_STRENGTH: float = 0.14
const WATER_SPARKLE_SCALE: float = 16.0
const WATER_SPARKLE_STRENGTH: float = 0.24
const WATER_WAVE_SCALE: float = 3.6
const WATER_WAVE_STRENGTH: float = 0.34
const WATER_WAVE_STEEPNESS: float = 0.18

static var _paper_texture: NoiseTexture2D


static func tile_tint_index(map_seed: int, coord: Vector2i) -> int:
    var mixed: int = map_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
    mixed ^= mixed >> 13
    return int(posmod(mixed, TILE_TINT_MULTIPLIERS.size()))


static func apply_tile_tint(base: Color, map_seed: int, coord: Vector2i) -> Color:
    var multiplier: float = TILE_TINT_MULTIPLIERS[tile_tint_index(map_seed, coord)]
    return _multiply_rgb(base, multiplier)


static func ui_tone(base: Color, multiplier: float) -> Color:
    return _multiply_rgb(base, clampf(multiplier, UI_TONE_MIN, UI_TONE_MAX))


static func visual_variant(map_seed: int, coord: Vector2i) -> int:
    return int(posmod(tile_tint_index(map_seed ^ 0x2D31, coord), 3))


static func base_color(tile_type: int) -> Color:
    match tile_type:
        HexGridModelScript.TileType.MOUNTAIN:
            return MOUNTAIN
        HexGridModelScript.TileType.RIVER:
            return WATER
        HexGridModelScript.TileType.FOREST:
            return FOREST
        HexGridModelScript.TileType.VILLAGE:
            return VILLAGE_WALL
        _:
            return GRASS


static func make_flat_material(
    color: Color
) -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = HAND_PAINTED_SHADER
    material.set_shader_parameter("base_color", color)
    material.set_shader_parameter("light_tint", CLOUD)
    material.set_shader_parameter("shadow_tint", INK)
    material.set_shader_parameter("ink_color", INK)
    material.set_shader_parameter("wash_texture", get_paper_texture())
    material.set_shader_parameter("wash_scale", PAINT_WASH_SCALE)
    material.set_shader_parameter("wash_strength", PAINT_WASH_STRENGTH)
    material.set_shader_parameter("brush_scale", PAINT_BRUSH_SCALE)
    material.set_shader_parameter("brush_strength", PAINT_BRUSH_STRENGTH)
    material.set_shader_parameter("ink_strength", PAINT_INK_STRENGTH)
    material.set_shader_parameter("height_tint_color", CLOUD)
    material.set_shader_parameter("height_tint_strength", 0.0)
    material.set_shader_parameter("height_gradient_start", 0.0)
    material.set_shader_parameter("height_gradient_end", 1.0)
    return material


static func make_tile_material(
    tile_type: int,
    map_seed: int,
    coord: Vector2i
) -> ShaderMaterial:
    var color: Color = apply_tile_tint(base_color(tile_type), map_seed, coord)
    return make_flat_material(color)


static func make_mountain_material(
    map_seed: int,
    coord: Vector2i,
    height: float
) -> ShaderMaterial:
    var color: Color = apply_tile_tint(MOUNTAIN, map_seed, coord)
    var material: ShaderMaterial = make_flat_material(color)
    material.set_shader_parameter("height_tint_color", CLOUD)
    material.set_shader_parameter(
        "height_tint_strength",
        MOUNTAIN_HEIGHT_TINT_STRENGTH
    )
    material.set_shader_parameter(
        "height_gradient_start",
        height * MOUNTAIN_HEIGHT_GRADIENT_START
    )
    material.set_shader_parameter(
        "height_gradient_end",
        height * MOUNTAIN_HEIGHT_GRADIENT_END
    )
    return material


static func make_water_material() -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = WATER_SHADER
    material.set_shader_parameter("shallow_color", WATER_SHALLOW)
    material.set_shader_parameter("deep_color", WATER_DEEP)
    material.set_shader_parameter("edge_color", WATER_EDGE)
    material.set_shader_parameter("ink_color", INK)
    material.set_shader_parameter("ripple_color", MOUNTAIN_LIGHT)
    material.set_shader_parameter("sparkle_color", CLOUD)
    material.set_shader_parameter("flow_speed", WATER_FLOW_SPEED)
    material.set_shader_parameter("ripple_scale", WATER_RIPPLE_SCALE)
    material.set_shader_parameter("ripple_strength", WATER_RIPPLE_STRENGTH)
    material.set_shader_parameter("sparkle_scale", WATER_SPARKLE_SCALE)
    material.set_shader_parameter("sparkle_strength", WATER_SPARKLE_STRENGTH)
    material.set_shader_parameter("wave_crest_color", MOUNTAIN_LIGHT)
    material.set_shader_parameter("wave_trough_color", WATER_DEEP)
    material.set_shader_parameter("wave_scale", WATER_WAVE_SCALE)
    material.set_shader_parameter("wave_strength", WATER_WAVE_STRENGTH)
    material.set_shader_parameter("wave_steepness", WATER_WAVE_STEEPNESS)
    return material


static func get_paper_texture() -> NoiseTexture2D:
    if _paper_texture != null:
        return _paper_texture

    var noise := FastNoiseLite.new()
    noise.seed = 271828
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.frequency = PAPER_TEXTURE_FREQUENCY
    noise.fractal_type = FastNoiseLite.FRACTAL_FBM
    noise.fractal_octaves = 2
    noise.fractal_gain = 0.42

    var value_ramp := Gradient.new()
    value_ramp.set_color(
        0,
        Color(PAPER_TEXTURE_MIN_VALUE, PAPER_TEXTURE_MIN_VALUE, PAPER_TEXTURE_MIN_VALUE, 1.0)
    )
    value_ramp.set_color(
        1,
        Color(PAPER_TEXTURE_MAX_VALUE, PAPER_TEXTURE_MAX_VALUE, PAPER_TEXTURE_MAX_VALUE, 1.0)
    )

    _paper_texture = NoiseTexture2D.new()
    _paper_texture.width = PAPER_TEXTURE_SIZE
    _paper_texture.height = PAPER_TEXTURE_SIZE
    _paper_texture.seamless = true
    _paper_texture.normalize = true
    _paper_texture.color_ramp = value_ramp
    _paper_texture.noise = noise
    return _paper_texture


static func configure_environment(environment: Environment) -> void:
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = SKY_COLOR
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = AMBIENT_COLOR
    environment.ambient_light_energy = 0.42
    environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
    environment.fog_enabled = true
    environment.fog_light_color = FOG_COLOR
    environment.fog_density = 0.008
    environment.fog_height = -0.5
    environment.fog_height_density = 0.05


static func configure_sun(light: DirectionalLight3D) -> void:
    light.rotation_degrees = SUN_ROTATION_DEGREES
    light.light_color = SUN_COLOR
    light.light_energy = SUN_ENERGY
    light.light_angular_distance = 1.0
    light.light_specular = 0.0
    light.shadow_enabled = true
    light.shadow_blur = 1.0
    light.directional_shadow_blend_splits = true
    light.directional_shadow_max_distance = 48.0


static func _multiply_rgb(base: Color, multiplier: float) -> Color:
    return Color(
        clampf(base.r * multiplier, 0.0, 1.0),
        clampf(base.g * multiplier, 0.0, 1.0),
        clampf(base.b * multiplier, 0.0, 1.0),
        base.a
    )
