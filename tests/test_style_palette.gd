extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const StylePalette = preload("res://scripts/world/style_palette.gd")

func run(t: RefCounted) -> void:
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

    var material_a: StandardMaterial3D = StylePalette.make_tile_material(
        HexGridModel.TileType.GRASS,
        42,
        Vector2i.ZERO
    )
    var material_b: StandardMaterial3D = StylePalette.make_tile_material(
        HexGridModel.TileType.GRASS,
        42,
        Vector2i.ZERO
    )
    t.check("tile materials are local instances", material_a != material_b)
    t.approx("flat material is non-metallic", material_a.metallic, 0.0)
    t.approx("flat material is rough", material_a.roughness, 0.9)
    var untouched_color: Color = material_b.albedo_color
    material_a.albedo_color = Color.BLACK
    t.equal("mutating one material does not affect another", material_b.albedo_color, untouched_color)

    var transparent: StandardMaterial3D = StylePalette.make_flat_material(
        Color(1.0, 1.0, 1.0, 0.5),
        true
    )
    t.equal(
        "transparent material enables alpha mode",
        transparent.transparency,
        BaseMaterial3D.TRANSPARENCY_ALPHA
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
    t.approx("environment ambient energy", environment.ambient_light_energy, 0.72)
    t.check("environment fog is enabled", environment.fog_enabled)
    t.equal("environment fog color is centralized", environment.fog_light_color, StylePalette.FOG_COLOR)
    t.approx("environment fog density", environment.fog_density, 0.018)
    t.approx("environment fog height", environment.fog_height, -0.5)
    t.approx("environment fog height density", environment.fog_height_density, 0.12)

    var sun := DirectionalLight3D.new()
    StylePalette.configure_sun(sun)
    t.check(
        "sun rotation is centralized",
        sun.rotation_degrees.is_equal_approx(StylePalette.SUN_ROTATION_DEGREES)
    )
    t.equal("sun color is centralized", sun.light_color, StylePalette.SUN_COLOR)
    t.approx("sun energy is centralized", sun.light_energy, StylePalette.SUN_ENERGY)
    t.check("sun shadows enabled", sun.shadow_enabled)
    sun.free()
