class_name StylePalette
extends RefCounted

const HexGridModelScript = preload("res://scripts/world/hex_grid_model.gd")
const WATER_SHADER = preload("res://shaders/stylized_water.gdshader")

const SKY_COLOR: Color = Color("#9eabb5")
const AMBIENT_COLOR: Color = Color("#b8c1be")
const FOG_COLOR: Color = Color("#aab4b8")
const GRASS: Color = Color("#91aa91")
const MOUNTAIN: Color = Color("#718786")
const MOUNTAIN_LIGHT: Color = Color("#9aaba8")
const FOREST: Color = Color("#58776b")
const TRUNK: Color = Color("#746d63")
const VILLAGE_WALL: Color = Color("#d3bda5")
const VILLAGE_ROOF: Color = Color("#9b6f66")
const WATER: Color = Color("#76a8b0")
const CLOUD: Color = Color("#f5f3ec")
const FISH: Color = Color("#355d63")
const FISH_LIGHT: Color = Color("#638187")
const WATER_SHALLOW: Color = Color("#76a8b0")
const WATER_DEEP: Color = Color("#406f7a")
const WATER_EDGE: Color = Color(0.67, 0.83, 0.84, 0.28)
const HIGHLIGHT: Color = Color(0.96, 0.86, 0.54, 0.72)
const SELECTED_HIGHLIGHT: Color = Color(1.0, 0.68, 0.30, 0.84)
const SUN_COLOR: Color = Color(1.0, 0.945, 0.88, 1.0)
const SUN_ROTATION_DEGREES: Vector3 = Vector3(-55.0, -35.0, 0.0)
const SUN_ENERGY: float = 1.15
const HUD_BRUSH_COLORS: Array[Color] = [
    Color("#789578"),
    Color("#918e87"),
    Color("#6f9daa"),
    Color("#55765e"),
    Color("#b58b69"),
]
const HUD_LABEL_TEXT: Color = Color("#e5e9e5")
const HUD_BUTTON_TEXT: Color = Color("#f2f4f0")
const HUD_ACTION_TEXT: Color = Color("#f0f3f1")
const HUD_TEXT_HOVER: Color = Color.WHITE
const HUD_ACTION: Color = Color("#657b83")
const HUD_PANEL_BG: Color = Color(0.10, 0.14, 0.16, 0.94)
const HUD_PANEL_BORDER: Color = Color(0.50, 0.61, 0.62, 0.72)
const HUD_PANEL_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.24)
const HUD_BUTTON_BORDER: Color = Color(0.88, 0.94, 0.90, 0.72)
const HUD_FOCUS_BORDER: Color = Color(0.84, 0.92, 0.88, 0.92)
const TILE_TINT_MULTIPLIERS: Array[float] = [0.96, 0.98, 1.0, 1.02, 1.04]

static func tile_tint_index(map_seed: int, coord: Vector2i) -> int:
    var mixed: int = map_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
    mixed ^= mixed >> 13
    return int(posmod(mixed, TILE_TINT_MULTIPLIERS.size()))

static func apply_tile_tint(base: Color, map_seed: int, coord: Vector2i) -> Color:
    var multiplier: float = TILE_TINT_MULTIPLIERS[tile_tint_index(map_seed, coord)]
    return Color(
        clampf(base.r * multiplier, 0.0, 1.0),
        clampf(base.g * multiplier, 0.0, 1.0),
        clampf(base.b * multiplier, 0.0, 1.0),
        base.a
    )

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
    color: Color,
    transparent: bool = false
) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.metallic = 0.0
    material.roughness = 0.9
    if transparent:
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return material

static func make_tile_material(
    tile_type: int,
    map_seed: int,
    coord: Vector2i
) -> StandardMaterial3D:
    var color: Color = apply_tile_tint(base_color(tile_type), map_seed, coord)
    return make_flat_material(color)

static func make_water_material() -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = WATER_SHADER
    material.set_shader_parameter("shallow_color", WATER_SHALLOW)
    material.set_shader_parameter("deep_color", WATER_DEEP)
    material.set_shader_parameter("edge_color", WATER_EDGE)
    return material

static func configure_environment(environment: Environment) -> void:
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = SKY_COLOR
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = AMBIENT_COLOR
    environment.ambient_light_energy = 0.72
    environment.fog_enabled = true
    environment.fog_light_color = FOG_COLOR
    environment.fog_density = 0.018
    environment.fog_height = -0.5
    environment.fog_height_density = 0.12

static func configure_sun(light: DirectionalLight3D) -> void:
    light.rotation_degrees = SUN_ROTATION_DEGREES
    light.light_color = SUN_COLOR
    light.light_energy = SUN_ENERGY
    light.light_angular_distance = 1.0
    light.light_specular = 0.35
    light.shadow_enabled = true
    light.shadow_blur = 1.5
    light.directional_shadow_blend_splits = true
    light.directional_shadow_max_distance = 48.0
