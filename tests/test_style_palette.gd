extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const StylePalette = preload("res://scripts/world/style_palette.gd")

func run(t: RefCounted) -> void:
    var expected_palette: Array[Color] = [
        Color("#d7d1bf"),
        Color("#aab5ae"),
        Color("#8ea883"),
        Color("#3f6654"),
        Color("#4b746c"),
        Color("#76978c"),
        Color("#6c9aaa"),
        Color("#3d6572"),
        Color("#c8b08c"),
        Color("#915f52"),
        Color("#c5a04a"),
        Color("#a34f3f"),
        Color("#293a35"),
        Color("#eee7d7"),
    ]
    t.equal("locked palette contains fourteen colors", StylePalette.LOCKED_COLORS.size(), 14)
    t.equal("locked palette matches art bible", StylePalette.LOCKED_COLORS, expected_palette)
    var selected_rgb := Color(
        StylePalette.SELECTED_HIGHLIGHT.r,
        StylePalette.SELECTED_HIGHLIGHT.g,
        StylePalette.SELECTED_HIGHLIGHT.b,
        1.0
    )
    t.equal("selection highlight uses gold hue", selected_rgb, StylePalette.GOLD)
    var hover_rgb := Color(
        StylePalette.HIGHLIGHT.r,
        StylePalette.HIGHLIGHT.g,
        StylePalette.HIGHLIGHT.b,
        1.0
    )
    t.equal("hover outline uses pure white RGB", hover_rgb, Color.WHITE)

    var seen_tints: Dictionary = {}
    var seen_variants: Dictionary = {}
    for q: int in range(-3, 4):
        for r: int in range(-3, 4):
            var coord := Vector2i(q, r)
            var first: int = StylePalette.tile_tint_index(42, coord)
            var second: int = StylePalette.tile_tint_index(42, coord)
            t.equal("tint deterministic %s" % coord, first, second)
            t.check("tint index in range %s" % coord, first >= 0 and first < 5)
            seen_tints[first] = true
            var variant: int = StylePalette.visual_variant(42, coord)
            t.check("visual variant in range %s" % coord, variant >= 0 and variant < 3)
            seen_variants[variant] = true
    t.equal("fixed sample covers five tint bands", seen_tints.size(), 5)
    t.equal("fixed sample covers three visual variants", seen_variants.size(), 3)

    var base := Color(0.4, 0.5, 0.6, 0.7)
    var coord := Vector2i(1, -2)
    var tint_index: int = StylePalette.tile_tint_index(42, coord)
    var multiplier: float = StylePalette.TILE_TINT_MULTIPLIERS[tint_index]
    var tinted: Color = StylePalette.apply_tile_tint(base, 42, coord)
    t.approx("tint scales red", tinted.r, base.r * multiplier)
    t.approx("tint scales green", tinted.g, base.g * multiplier)
    t.approx("tint scales blue", tinted.b, base.b * multiplier)
    t.approx("tint preserves alpha", tinted.a, base.a)

    t.equal(
        "grass base color",
        StylePalette.base_color(HexGridModel.TileType.GRASS),
        StylePalette.GRASS
    )
    t.equal(
        "mountain base color",
        StylePalette.base_color(HexGridModel.TileType.MOUNTAIN),
        StylePalette.MOUNTAIN
    )
    t.equal(
        "river base color",
        StylePalette.base_color(HexGridModel.TileType.RIVER),
        StylePalette.WATER
    )
    t.equal(
        "forest base color",
        StylePalette.base_color(HexGridModel.TileType.FOREST),
        StylePalette.FOREST
    )
    t.equal(
        "village base color",
        StylePalette.base_color(HexGridModel.TileType.VILLAGE),
        StylePalette.VILLAGE_WALL
    )

    var material_a: ShaderMaterial = StylePalette.make_tile_material(
        HexGridModel.TileType.GRASS,
        42,
        Vector2i.ZERO
    )
    var material_b: ShaderMaterial = StylePalette.make_tile_material(
        HexGridModel.TileType.GRASS,
        42,
        Vector2i.ZERO
    )
    t.check("tile materials are local instances", material_a != material_b)
    t.equal("tile material uses painted shader", material_a.shader, StylePalette.HAND_PAINTED_SHADER)
    t.equal(
        "same seed rebuild keeps painted base color",
        material_a.get_shader_parameter("base_color"),
        material_b.get_shader_parameter("base_color")
    )
    t.equal(
        "painted shader path is stable",
        material_a.shader.resource_path,
        "res://shaders/hand_painted_surface.gdshader"
    )
    var shader_code: String = material_a.shader.code
    for parameter: String in [
        "base_color",
        "light_tint",
        "shadow_tint",
        "ink_color",
        "wash_texture",
        "wash_scale",
        "wash_strength",
        "brush_scale",
        "brush_strength",
        "ink_strength",
    ]:
        t.check("painted shader exposes %s" % parameter, shader_code.contains("uniform") and shader_code.contains(parameter))
    for declaration: String in [
        "uniform vec4 height_tint_color",
        "uniform float height_tint_strength",
        "uniform float height_gradient_start",
        "uniform float height_gradient_end",
    ]:
        t.check(
            "painted shader exposes %s" % declaration.trim_prefix("uniform "),
            shader_code.contains(declaration)
        )
    var ordinary_height_strength: Variant = material_a.get_shader_parameter(
        "height_tint_strength"
    )
    t.check(
        "ordinary painted materials disable height tint",
        ordinary_height_strength is float
        and is_zero_approx(ordinary_height_strength as float)
    )
    t.check(
        "painted height tint is driven by local vertex height",
        shader_code.contains("VERTEX.y")
        and shader_code.contains("height_gradient_start")
        and shader_code.contains("height_gradient_end")
        and shader_code.contains("smoothstep")
    )
    t.check("painted shader is fixed in world space", shader_code.contains("world_position"))
    t.equal("painted shader uses two texture samples", shader_code.count("texture(wash_texture"), 2)
    t.check("painted shader has no animated brushwork", not shader_code.contains("TIME"))
    t.check("painted shader disables metallic", shader_code.contains("METALLIC = 0.0"))
    t.check("painted shader disables specular", shader_code.contains("SPECULAR = 0.0"))
    t.check("painted shader stays fully rough", shader_code.contains("ROUGHNESS = 1.0"))
    t.equal("painted light tint is centralized", material_a.get_shader_parameter("light_tint"), StylePalette.CLOUD)
    t.equal("painted shadow tint is centralized", material_a.get_shader_parameter("shadow_tint"), StylePalette.INK)
    t.equal("painted ink is centralized", material_a.get_shader_parameter("ink_color"), StylePalette.INK)
    t.approx("mineral wash strength", material_a.get_shader_parameter("wash_strength"), 0.16)
    t.approx("dry brush strength", material_a.get_shader_parameter("brush_strength"), 0.075)
    t.approx("edge ink strength", material_a.get_shader_parameter("ink_strength"), 0.16)
    var paper_texture := material_a.get_shader_parameter("wash_texture") as NoiseTexture2D
    var second_texture := material_b.get_shader_parameter("wash_texture") as NoiseTexture2D
    t.check("painted material owns a noise texture", paper_texture != null)
    t.equal("painted materials share wash texture", paper_texture, second_texture)
    t.equal("wash texture width stays mobile-sized", paper_texture.width, 256)
    t.equal("wash texture height stays mobile-sized", paper_texture.height, 256)
    t.equal("wash texture uses deterministic seed", (paper_texture.noise as FastNoiseLite).seed, 271828)
    t.approx(
        "wash texture darkest value is mineral-rich",
        paper_texture.color_ramp.get_color(0).r,
        StylePalette.PAPER_TEXTURE_MIN_VALUE
    )
    t.approx(
        "wash texture lightest value is constrained",
        paper_texture.color_ramp.get_color(1).r,
        StylePalette.PAPER_TEXTURE_MAX_VALUE
    )
    var untouched_color: Color = material_b.get_shader_parameter("base_color")
    material_a.set_shader_parameter("base_color", StylePalette.CINNABAR)
    t.equal(
        "mutating one material does not affect another",
        material_b.get_shader_parameter("base_color"),
        untouched_color
    )

    var water: ShaderMaterial = StylePalette.make_water_material()
    t.equal("water material uses stylized shader", water.shader, StylePalette.WATER_SHADER)
    t.equal(
        "water shallow color is centralized",
        water.get_shader_parameter("shallow_color"),
        StylePalette.WATER_SHALLOW
    )
    t.equal(
        "water deep color is centralized",
        water.get_shader_parameter("deep_color"),
        StylePalette.WATER_DEEP
    )
    t.equal(
        "water edge color is centralized",
        water.get_shader_parameter("edge_color"),
        StylePalette.WATER_EDGE
    )
    t.equal(
        "water ink color is centralized",
        water.get_shader_parameter("ink_color"),
        StylePalette.INK
    )
    _test_water_shader_contract(t, water)

    var environment := Environment.new()
    StylePalette.configure_environment(environment)
    t.equal("environment uses color background", environment.background_mode, Environment.BG_COLOR)
    t.equal("environment sky color is centralized", environment.background_color, StylePalette.SKY_COLOR)
    t.equal(
        "environment ambient source uses color",
        environment.ambient_light_source,
        Environment.AMBIENT_SOURCE_COLOR
    )
    t.equal(
        "environment ambient color is centralized",
        environment.ambient_light_color,
        StylePalette.AMBIENT_COLOR
    )
    t.approx("environment ambient energy restores contrast", environment.ambient_light_energy, 0.42)
    t.equal("environment uses linear tonemapping", environment.tonemap_mode, Environment.TONE_MAPPER_LINEAR)
    t.check("environment fog is enabled", environment.fog_enabled)
    t.equal("environment fog color is centralized", environment.fog_light_color, StylePalette.FOG_COLOR)
    t.approx("environment fog density", environment.fog_density, 0.008)
    t.approx("environment fog height", environment.fog_height, -0.5)
    t.approx("environment fog height density", environment.fog_height_density, 0.05)

    var sun := DirectionalLight3D.new()
    StylePalette.configure_sun(sun)
    t.check(
        "sun rotation is centralized",
        sun.rotation_degrees.is_equal_approx(StylePalette.SUN_ROTATION_DEGREES)
    )
    t.equal("sun color is centralized", sun.light_color, StylePalette.SUN_COLOR)
    t.approx("sun energy is centralized", sun.light_energy, StylePalette.SUN_ENERGY)
    t.approx("sun energy restores directional contrast", sun.light_energy, 1.05)
    t.approx("sun uses a soft focused source", sun.light_angular_distance, 1.0)
    t.approx("sun has no plastic specular", sun.light_specular, 0.0)
    t.check("sun shadows enabled", sun.shadow_enabled)
    t.approx("sun shadows stay soft", sun.shadow_blur, 1.0)
    sun.free()


func _test_water_shader_contract(t: RefCounted, water: ShaderMaterial) -> void:
    var water_shader_code: String = water.shader.code
    t.check(
        "water pigment stays continuous across primitive seams",
        water_shader_code.contains("world_position")
        and water_shader_code.contains("MODEL_MATRIX")
        and not water_shader_code.contains("UV")
    )
    t.check(
        "water shader disables physical specular",
        water_shader_code.contains("specular_disabled")
        and water_shader_code.contains("METALLIC = 0.0")
        and water_shader_code.contains("ROUGHNESS = 1.0")
        and water_shader_code.contains("SPECULAR = 0.0")
    )
    t.check(
        "water shader remains mobile-friendly and branch-bounded",
        not water_shader_code.contains("texture(")
        and not water_shader_code.contains("SCREEN_TEXTURE")
        and not water_shader_code.contains("DEPTH_TEXTURE")
        and not water_shader_code.contains("for (")
        and not water_shader_code.contains("while (")
    )

    _check_water_float_parameter(t, water, "ripple_scale", 7.5)
    _check_water_float_parameter(t, water, "ripple_strength", 0.14)
    _check_water_float_parameter(t, water, "sparkle_scale", 16.0)
    _check_water_float_parameter(t, water, "sparkle_strength", 0.24)
    _check_water_float_parameter(t, water, "wave_scale", 3.6)
    _check_water_float_parameter(t, water, "wave_strength", 0.34)
    _check_water_float_parameter(t, water, "wave_steepness", 0.18)
    _check_water_color_parameter(
        t,
        water,
        "ripple_color",
        StylePalette.MOUNTAIN_LIGHT
    )
    _check_water_color_parameter(t, water, "sparkle_color", StylePalette.CLOUD)
    _check_water_color_parameter(
        t,
        water,
        "wave_crest_color",
        StylePalette.MOUNTAIN_LIGHT
    )
    _check_water_color_parameter(
        t,
        water,
        "wave_trough_color",
        StylePalette.WATER_DEEP
    )

    var wave_crest: Variant = water.get_shader_parameter("wave_crest_color")
    var wave_trough: Variant = water.get_shader_parameter("wave_trough_color")
    t.check(
        "water wave crest is visibly lighter than its trough",
        wave_crest is Color
        and wave_trough is Color
        and (wave_crest as Color).get_luminance() > (wave_trough as Color).get_luminance()
    )

    for parameter: String in [
        "shallow_color",
        "deep_color",
        "edge_color",
        "ink_color",
        "ripple_color",
        "sparkle_color",
        "wave_crest_color",
        "wave_trough_color",
    ]:
        var color: Variant = water.get_shader_parameter(parameter)
        t.check(
            "water color %s stays inside the locked palette" % parameter,
            color is Color and _rgb_is_locked(color as Color)
        )


func _check_water_float_parameter(
    t: RefCounted,
    water: ShaderMaterial,
    parameter: String,
    expected: float
) -> void:
    var actual: Variant = water.get_shader_parameter(parameter)
    t.check("water exposes %s" % parameter, actual is float)
    if actual is float:
        t.approx("water injects %s" % parameter, actual as float, expected)


func _check_water_color_parameter(
    t: RefCounted,
    water: ShaderMaterial,
    parameter: String,
    expected: Color
) -> void:
    var actual: Variant = water.get_shader_parameter(parameter)
    t.check("water exposes %s" % parameter, actual is Color)
    if actual is Color:
        t.equal("water injects %s" % parameter, actual as Color, expected)


func _rgb_is_locked(color: Color) -> bool:
    var opaque := Color(color.r, color.g, color.b, 1.0)
    for locked_color: Color in StylePalette.LOCKED_COLORS:
        if opaque.is_equal_approx(locked_color):
            return true
    return false
