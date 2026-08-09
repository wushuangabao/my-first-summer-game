# 程序化六边形山水 Demo Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Godot 4.5 Mobile 渲染器中构建一个可编辑的 37 格六边形低模场景，支持确定性生成、河流连通、鱼群跨格游动、云朵绕山、桌面镜头和柔彩非写实渲染。

**Architecture:** `HexGridModel` 是唯一地图事实来源；`TileView`、`RiverNetwork`、`FishSchool`、`CloudOrbit` 都从模型派生。地块和动态对象共享 `HexMap` 局部空间，UI 先消费事件，世界编辑与镜头使用明确分层的输入处理。

**Tech Stack:** Godot 4.5.1、GDScript、Godot Mobile 渲染器、内置 `StandardMaterial3D`/spatial shader、无第三方测试框架的 `SceneTree` 测试入口、PowerShell、Git。

## Global Constraints

- 权威规格：`docs/superpowers/specs/2026-08-07-procedural-hex-npr-demo-design.md`。
- Godot 可执行文件只能使用 `tools/godot.local.psd1` 中 `GodotPath` 指定的 `godot.windows.editor.dev.x86_64.exe`；不得使用 `template_debug` 或其他 Godot 二进制。首次执行前运行 `& (powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\get-godot-path.ps1) --version`，输出必须匹配 `^4\.5(?:\.|$)`；带窗口的 `--editor` 命令继续通过该路径读取脚本启动。
- `godot.windows.editor.dev.x86_64.exe` 是 `WINDOWS_GUI` 程序，其原生进程退出码不可信，自动化门禁不得依赖它。所有 headless 测试统一调用 `& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script <res://脚本>`；提交前读取的 `$LASTEXITCODE` 是该 PowerShell 包装器的退出码。
- `tools/run-godot-test.ps1` 必须检查每次测试的完整独立日志：任意行首 `[FAIL]` 都失败，且只有最终汇总严格匹配 `^\d+ passed, 0 failed$` 才成功。测试 runner 内部保留 `quit(...)` 作为标准 Godot 结束行为，但门禁不读取或信任该原生退出码。
- 项目保持 `config/features=PackedStringArray("4.5", "Mobile")` 与 `renderer/rendering_method="mobile"`。
- 目标平台为桌面；只实现鼠标左键绘制、右键环绕和滚轮缩放。
- 地图使用半径 3 的 pointy-top 轴向六边坐标，共 37 格，`HEX_SIZE = 1.0`。
- 初始地图必须恰有一座山峰，并有一条长度 3 到 5 格的连续河流。
- 河流生成必须使用完整 DFS 回溯；不得重新引入有限次数随机重试作为正确性条件。
- 地块色差只依赖 `map_seed + coord`，使用五档 `0.96..1.04` 明度乘数；不得使用世界空间噪声。
- `DemoHud.mouse_filter = IGNORE`；`BottomBar.mouse_filter = STOP` 且 `mouse_force_pass_scroll_events = false`。
- 全部项目资源路径使用小写；不引入外部美术资产、插件或测试框架。
- 默认项目的 `inference_on_variant` 是 Error 级而非 Warning。从容器方法取值（`pop_front`、`pop_back`、`pop_at`、`front`、`back`、`pick_random`）必须写显式类型，不得用 `:=`；下标取值会正确传播元素类型，可以用 `:=`。
- `HexGridModel.axial_to_map()` 与 `hex_distance()` 是 `static func`，全项目统一写作 `HexGridModel.axial_to_map(...)`，不通过实例调用，以免触发 `STATIC_CALLED_ON_INSTANCE`。`TileView` 等没有模型引用的节点也因此能使用同一份六边数学。
- 不修改或提交 `.codex/`、`tools/godot-mcp/`、`docs/superpowers/plans/2026-08-07-godot-mcp-codex.md`、`docs/superpowers/specs/2026-08-07-godot-mcp-codex-design.md`。
- 每个生产行为必须先有失败测试；每次提交前运行完整逻辑测试和相应场景冒烟测试。
- 该 dev 构建会打印 `ResourceLoader::remove_resource_format_loader` 关闭噪声，并可能打印 root certificate 诊断；两者都不作为测试失败。包装器只按行首 `[FAIL]` 与最终汇总协议判定结果。

## File Map

```text
project.godot
.gitignore
tools/run-godot-test.ps1
scenes/main.tscn
scenes/world/tile_view.tscn
scenes/actors/fish_school.tscn
scenes/actors/cloud_orbit.tscn
scenes/ui/demo_hud.tscn
scripts/world/path_search.gd
scripts/world/hex_grid_model.gd
scripts/world/style_palette.gd
scripts/world/river_network.gd
scripts/world/procedural_mesh_factory.gd
scripts/world/tile_view.gd
scripts/world/demo_world.gd
scripts/actors/fish_school.gd
scripts/actors/cloud_orbit.gd
scripts/camera/orbit_camera_rig.gd
scripts/ui/demo_hud.gd
shaders/stylized_water.gdshader
shaders/tile_highlight.gdshader
tests/test_context.gd
tests/test_harness.gd
tests/test_hex_grid.gd
tests/test_generation.gd
tests/test_style_palette.gd
tests/test_river_network.gd
tests/test_tile_view.gd
tests/test_dynamic_actors.gd
tests/test_controls.gd
tests/run_tests.gd
tests/test_main_scene.gd
```

---

### Task 1: 建立无第三方依赖的测试入口

**Files:**
- Modify: `.gitignore`
- Create: `tools/run-godot-test.ps1`
- Create: `tests/test_context.gd`
- Create: `tests/test_harness.gd`
- Create: `tests/run_tests.gd`

**Interfaces:**
- Consumes: Godot `SceneTree`、`RefCounted`；`tools/godot.local.psd1` 中唯一允许的 editor dev 路径；Godot 完整测试日志。
- Produces: `TestContext.check(name, condition, details)`、`equal()`、`approx()`；`tests/run_tests.gd` 打印逐项结果与最终汇总并按标准 Godot 行为调用 `quit(...)`；`tools/run-godot-test.ps1` 提供可信的自动化退出码。

- [ ] **Step 1: 创建测试上下文、运行器和一个故意失败的自检**

保留 `.gitignore` 中已有的用户规则，并确保至少包含以下条目：

```gitignore
# Godot 4+ specific ignores
.godot/
/android/
.superpowers/

# Local Godot MCP dependencies and diagnostics
tools/godot-mcp/node_modules/
tools/godot-mcp/*.log

# Local Godot executable configuration
tools/godot.local.psd1
```

不要用上述片段覆盖整个文件，避免删除既有忽略规则。提交前验证本机配置仍被忽略：

```powershell
git check-ignore -q tools/godot.local.psd1
if ($LASTEXITCODE -ne 0) { throw "tools/godot.local.psd1 must remain ignored" }
```

创建 `tools/run-godot-test.ps1`，实现以下完整门禁契约：

- 参数至少包含必填 `-Script` 与可配置 `-TimeoutSeconds`；脚本直接用 `Import-PowerShellDataFile` 读取同目录 `godot.local.psd1` 的 `GodotPath`，验证目标文件存在且文件名为 `godot.windows.editor.dev.x86_64.exe`。
- 每次运行在项目 `.superpowers/test-logs/` 下生成带时间戳与 GUID 的唯一 `--log-file`，直接启动该 GUI editor dev 的 `--headless --path . --script <脚本>` 实例，不等待也不读取其原生退出码。
- 轮询日志时用 `System.IO.File::Open(..., FileShare.ReadWrite)`，容忍 Godot 持有文件；检测到 `^\d+ passed, \d+ failed$` 汇总后，继续轮询直至能以 `FileShare.None` 独占打开并完整读取日志，证明该实例已释放日志，避免后续测试与它重叠。
- 超时、读不到汇总、日志存在任意行首 `[FAIL]`、或最终汇总不匹配 `^\d+ passed, 0 failed$` 时，输出完整日志并 `exit 1`；成功时同样输出完整日志并 `exit 0`。日志始终保留，不删除。ResourceLoader 关闭噪声与 root certificate 诊断不匹配失败协议，因此不影响结果。

创建 `tests/test_context.gd`：

```gdscript
extends RefCounted

var passed := 0
var failed := 0
var scene_root: Node

func _init(value: Node = null) -> void:
    scene_root = value

func check(name: String, condition: bool, details: String = "") -> void:
    if condition:
        passed += 1
        print("[PASS] %s" % name)
        return
    failed += 1
    var suffix := "" if details.is_empty() else ": %s" % details
    print("[FAIL] %s%s" % [name, suffix])

func equal(name: String, actual: Variant, expected: Variant) -> void:
    check(name, actual == expected, "expected %s, got %s" % [expected, actual])

func approx(name: String, actual: float, expected: float, epsilon: float = 0.0001) -> void:
    check(name, absf(actual - expected) <= epsilon,
        "expected %f +/- %f, got %f" % [expected, epsilon, actual])

func summary() -> String:
    return "%d passed, %d failed" % [passed, failed]
```

创建 `tests/test_harness.gd`：

```gdscript
extends RefCounted

func run(t: RefCounted) -> void:
    t.check("test harness reports failures", false, "intentional RED")
```

创建 `tests/run_tests.gd`：

```gdscript
extends SceneTree

const TestContextScript = preload("res://tests/test_context.gd")
const SUITE_PATHS: Array[String] = [
    "res://tests/test_harness.gd",
]

func _initialize() -> void:
    call_deferred("_run_all")

func _run_all() -> void:
    var t := TestContextScript.new(root)
    for path in SUITE_PATHS:
        var suite_script: Script = load(path)
        if suite_script == null:
            t.check("load %s" % path, false, "script could not be loaded")
            continue
        var suite: RefCounted = suite_script.new()
        suite.run(t)
    print(t.summary())
    quit(0 if t.failed == 0 else 1)
```

- [ ] **Step 2: 运行测试并确认 RED**

Run:

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 完整日志输出 `[FAIL] test harness reports failures: intentional RED` 与 `0 passed, 1 failed`，包装器退出码为 `1`；不检查 Godot 原生退出码。

- [ ] **Step 3: 将测试入口自检改为 GREEN**

把 `tests/test_harness.gd` 完整内容改为：

```gdscript
extends RefCounted

func run(t: RefCounted) -> void:
    t.check("test harness reports passes", true)
```

- [ ] **Step 4: 运行测试并确认 GREEN**

Run:

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 完整日志输出 `[PASS] test harness reports passes` 与严格最终汇总 `1 passed, 0 failed`，且没有任何行首 `[FAIL]`；包装器退出码为 `0`。

- [ ] **Step 5: 提交测试基础设施**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "test harness check failed" }
git add -- .gitignore tools/run-godot-test.ps1 tests/test_context.gd tests/test_harness.gd tests/run_tests.gd
git commit -m "test: add lightweight Godot test harness"
```

---

### Task 2: 实现六边数学、DFS 生成和稳定色偏

**Files:**
- Create: `scripts/world/path_search.gd`
- Create: `scripts/world/hex_grid_model.gd`
- Create: `scripts/world/style_palette.gd`
- Create: `tests/test_hex_grid.gd`
- Create: `tests/test_generation.gd`
- Create: `tests/test_style_palette.gd`
- Modify: `tests/run_tests.gd`

**Interfaces:**
- Consumes: Task 1 的 `TestContext` 与测试入口。
- Produces: `PathSearch.find_simple_path()`；`HexGridModel.generate()`、`coords()`、`neighbors()`、`axial_to_map()`、`river_mask()`、`fill()`、`snapshot()`；`StylePalette.tile_tint_index()`、`apply_tile_tint()`、`visual_variant()`、材质构造器。

- [ ] **Step 1: 先写模型、生成和色偏的失败测试**

创建 `tests/test_hex_grid.gd`：

```gdscript
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    var coords: Array = model.coords()
    t.equal("radius 3 contains 37 cells", coords.size(), 37)
    t.equal("center has six neighbors", model.neighbors(Vector2i.ZERO).size(), 6)
    for coord in coords:
        for neighbor in model.neighbors(coord):
            t.check("neighbor remains inside map %s -> %s" % [coord, neighbor], model.contains(neighbor))
    var expected_distance := sqrt(3.0) * HexGridModel.HEX_SIZE
    for direction in HexGridModel.DIRECTIONS:
        var delta: Vector3 = HexGridModel.axial_to_map(direction) - HexGridModel.axial_to_map(Vector2i.ZERO)
        t.approx("direction distance %s" % direction, delta.length(), expected_distance)
```

创建 `tests/test_generation.gd`：

```gdscript
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const PathSearch = preload("res://scripts/world/path_search.gd")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    model.generate(42)
    var signature_42 := _signature(model)
    model.generate(42)
    t.equal("same seed reproduces layout", _signature(model), signature_42)
    model.generate(1337)
    t.check("different seed changes layout", _signature(model) != signature_42)

    for map_seed in range(200):
        model.generate(map_seed)
        var mountains: Array = model.get_mountain_coords()
        var rivers := _coords_of_type(model, HexGridModel.TileType.RIVER)
        t.equal("seed %d has one mountain" % map_seed, mountains.size(), 1)
        t.check("seed %d river length is 3..5" % map_seed,
            rivers.size() >= 3 and rivers.size() <= 5)
        t.check("seed %d river is connected" % map_seed, _is_connected(model, rivers))

    var graph := {
        "start": ["dead", "good"],
        "dead": [],
        "good": ["finish"],
        "finish": [],
    }
    var path: Array = PathSearch.find_simple_path(
        "start",
        3,
        func(node: Variant) -> Array: return graph[node].duplicate(),
        func(_path: Array, candidates: Array) -> Array: return candidates
    )
    t.equal("DFS backtracks after dead end", path, ["start", "good", "finish"])

    var edge_starts: Array[Vector2i] = []
    for coord in model.coords():
        if HexGridModel.hex_distance(Vector2i.ZERO, coord) == HexGridModel.RADIUS:
            edge_starts.append(coord)
    for start in edge_starts:
        for length in [3, 4, 5]:
            var rng := RandomNumberGenerator.new()
            rng.seed = 9000 + start.x * 101 + start.y * 17 + length
            var river_path: Array[Vector2i] = model.find_river_path(start, length, rng)
            t.equal("path length %s/%d" % [start, length], river_path.size(), length)
            t.check("path unique %s/%d" % [start, length], _all_unique(river_path))
            t.check("path adjacent %s/%d" % [start, length], _all_adjacent(river_path))

func _signature(model: RefCounted) -> String:
    var parts: Array[String] = []
    for coord in model.coords():
        parts.append("%d,%d:%d" % [coord.x, coord.y, model.get_tile_type(coord)])
    return "|".join(parts)

func _coords_of_type(model: RefCounted, tile_type: int) -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for coord in model.coords():
        if model.get_tile_type(coord) == tile_type:
            result.append(coord)
    return result

func _is_connected(model: RefCounted, coords: Array[Vector2i]) -> bool:
    if coords.is_empty():
        return false
    var allowed := {}
    for coord in coords:
        allowed[coord] = true
    var open: Array[Vector2i] = [coords[0]]
    var seen := {coords[0]: true}
    while not open.is_empty():
        var current: Vector2i = open.pop_back()
        for neighbor in model.neighbors(current):
            if allowed.has(neighbor) and not seen.has(neighbor):
                seen[neighbor] = true
                open.append(neighbor)
    return seen.size() == coords.size()

func _all_unique(path: Array[Vector2i]) -> bool:
    var seen := {}
    for coord in path:
        if seen.has(coord):
            return false
        seen[coord] = true
    return true

func _all_adjacent(path: Array[Vector2i]) -> bool:
    for index in range(1, path.size()):
        if HexGridModel.hex_distance(path[index - 1], path[index]) != 1:
            return false
    return true
```

创建 `tests/test_style_palette.gd`：

```gdscript
extends RefCounted

func run(t: RefCounted) -> void:
    var script: Script = load("res://scripts/world/style_palette.gd")
    t.check("style palette script exists", script != null)
    if script == null:
        return
    var seen := {}
    for q in range(-3, 4):
        for r in range(-3, 4):
            var coord := Vector2i(q, r)
            var first: int = script.tile_tint_index(42, coord)
            var second: int = script.tile_tint_index(42, coord)
            t.equal("tint deterministic %s" % coord, first, second)
            t.check("tint index in range %s" % coord, first >= 0 and first < 5)
            seen[first] = true
    t.equal("fixed sample covers five tint bands", seen.size(), 5)
    t.equal("tint has no world transform input",
        script.tile_tint_index(42, Vector2i(1, -2)),
        script.tile_tint_index(42, Vector2i(1, -2)))
```

把 `tests/run_tests.gd` 的 `SUITE_PATHS` 改为：

```gdscript
const SUITE_PATHS: Array[String] = [
    "res://tests/test_harness.gd",
    "res://tests/test_hex_grid.gd",
    "res://tests/test_generation.gd",
    "res://tests/test_style_palette.gd",
]
```

- [ ] **Step 2: 运行测试并确认 RED**

Run:

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 三个新套件分别报告脚本不存在，包装器退出码为 `1`；测试运行器本身能够继续执行并打印汇总。

- [ ] **Step 3: 实现通用 DFS、六边模型和样式静态脚本**

创建 `scripts/world/path_search.gd`：

```gdscript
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
    var visited := {start: true}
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
    candidates = candidates.filter(func(candidate: Variant) -> bool: return not visited.has(candidate))
    if order_candidates.is_valid():
        candidates = order_candidates.call(path, candidates)
    for candidate in candidates:
        path.append(candidate)
        visited[candidate] = true
        if _dfs(path, visited, target_length, neighbors_for, order_candidates):
            return true
        visited.erase(candidate)
        path.pop_back()
    return false
```

创建 `scripts/world/style_palette.gd`：

```gdscript
class_name StylePalette
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")

const SKY_COLOR := Color("#9eabb5")
const AMBIENT_COLOR := Color("#b8c1be")
const FOG_COLOR := Color("#aab4b8")
const GRASS := Color("#91aa91")
const MOUNTAIN := Color("#718786")
const FOREST := Color("#58776b")
const VILLAGE_WALL := Color("#d3bda5")
const VILLAGE_ROOF := Color("#9b6f66")
const WATER := Color("#76a8b0")
const CLOUD := Color("#f5f3ec")
const FISH := Color("#355d63")
const TILE_TINT_MULTIPLIERS: Array[float] = [0.96, 0.98, 1.0, 1.02, 1.04]

static func tile_tint_index(map_seed: int, coord: Vector2i) -> int:
    var mixed := map_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
    mixed ^= mixed >> 13
    return int(posmod(mixed, TILE_TINT_MULTIPLIERS.size()))

static func apply_tile_tint(base: Color, map_seed: int, coord: Vector2i) -> Color:
    var multiplier := TILE_TINT_MULTIPLIERS[tile_tint_index(map_seed, coord)]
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
        HexGridModel.TileType.MOUNTAIN: return MOUNTAIN
        HexGridModel.TileType.RIVER: return WATER
        HexGridModel.TileType.FOREST: return FOREST
        HexGridModel.TileType.VILLAGE: return VILLAGE_WALL
        _: return GRASS

static func make_flat_material(color: Color, transparent: bool = false) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.metallic = 0.0
    material.roughness = 0.9
    if transparent:
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    return material

static func make_tile_material(tile_type: int, map_seed: int, coord: Vector2i) -> StandardMaterial3D:
    return make_flat_material(apply_tile_tint(base_color(tile_type), map_seed, coord))
```

创建 `scripts/world/hex_grid_model.gd`：

```gdscript
class_name HexGridModel
extends RefCounted

const PathSearch = preload("res://scripts/world/path_search.gd")

enum TileType { GRASS, MOUNTAIN, RIVER, FOREST, VILLAGE }

const RADIUS := 3
const HEX_SIZE := 1.0
const BASE_THICKNESS := 0.25
const DIRECTIONS: Array[Vector2i] = [
    Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
    Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]
const FALLBACK_RIVER: Array[Vector2i] = [
    Vector2i(0, -3), Vector2i(0, -2), Vector2i(0, -1),
    Vector2i(0, 0), Vector2i(0, 1),
]

var map_seed := 0
var _tiles: Dictionary = {}
var _coords: Array[Vector2i] = []

func _init() -> void:
    _coords = _build_coords()
    for coord in _coords:
        _tiles[coord] = TileType.GRASS

func coords() -> Array[Vector2i]:
    return _coords.duplicate()

func contains(coord: Vector2i) -> bool:
    return _tiles.has(coord)

func get_tile_type(coord: Vector2i) -> int:
    return int(_tiles.get(coord, -1))

func set_tile_type(coord: Vector2i, tile_type: int) -> bool:
    if not contains(coord) or tile_type < TileType.GRASS or tile_type > TileType.VILLAGE:
        return false
    _tiles[coord] = tile_type
    return true

func neighbors(coord: Vector2i) -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for direction in DIRECTIONS:
        var candidate := coord + direction
        if contains(candidate):
            result.append(candidate)
    return result

static func hex_distance(a: Vector2i, b: Vector2i) -> int:
    var delta := a - b
    return maxi(abs(delta.x), maxi(abs(delta.y), abs(-delta.x - delta.y)))

static func axial_to_map(coord: Vector2i) -> Vector3:
    return Vector3(
        HEX_SIZE * sqrt(3.0) * (coord.x + coord.y / 2.0),
        0.0,
        HEX_SIZE * 1.5 * coord.y
    )

func river_mask(coord: Vector2i) -> int:
    if get_tile_type(coord) != TileType.RIVER:
        return 0
    var mask := 0
    for index in DIRECTIONS.size():
        if get_tile_type(coord + DIRECTIONS[index]) == TileType.RIVER:
            mask |= 1 << index
    return mask

func get_mountain_coords() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for coord in _coords:
        if get_tile_type(coord) == TileType.MOUNTAIN:
            result.append(coord)
    return result

func generate(new_seed: int) -> void:
    map_seed = new_seed
    for coord in _coords:
        _tiles[coord] = TileType.GRASS
    var rng := RandomNumberGenerator.new()
    rng.seed = map_seed
    var target_length := 3 + rng.randi_range(0, 2)
    var starts: Array[Vector2i] = []
    for coord in _coords:
        if hex_distance(Vector2i.ZERO, coord) == RADIUS:
            starts.append(coord)
    _shuffle(starts, rng)
    var river_path: Array[Vector2i] = []
    for start in starts:
        river_path = find_river_path(start, target_length, rng)
        if not river_path.is_empty():
            break
    if river_path.is_empty():
        for coord in FALLBACK_RIVER.slice(0, target_length):
            river_path.append(coord)
    for coord in river_path:
        _tiles[coord] = TileType.RIVER

    var mountain_candidates: Array[Vector2i] = []
    for coord in _coords:
        if hex_distance(Vector2i.ZERO, coord) <= 2 and get_tile_type(coord) != TileType.RIVER:
            mountain_candidates.append(coord)
    var mountain := mountain_candidates[rng.randi_range(0, mountain_candidates.size() - 1)]
    _tiles[mountain] = TileType.MOUNTAIN
    for coord in _coords:
        if coord in river_path or coord == mountain:
            continue
        var roll := rng.randi_range(1, 10)
        _tiles[coord] = TileType.GRASS if roll <= 6 else (TileType.FOREST if roll <= 9 else TileType.VILLAGE)

func fill(tile_type: int) -> bool:
    if tile_type < TileType.GRASS or tile_type > TileType.VILLAGE:
        return false
    for coord in _coords:
        _tiles[coord] = tile_type
    return true

func snapshot() -> Dictionary:
    return _tiles.duplicate(true)

func find_river_path(start: Vector2i, target_length: int, rng: RandomNumberGenerator) -> Array[Vector2i]:
    var raw: Array = PathSearch.find_simple_path(
        start,
        target_length,
        func(node: Variant) -> Array: return neighbors(node),
        func(path: Array, candidates: Array) -> Array: return _weighted_order(path, candidates, rng)
    )
    var result: Array[Vector2i] = []
    for coord in raw:
        result.append(coord)
    return result

func _weighted_order(path: Array, candidates: Array, rng: RandomNumberGenerator) -> Array:
    var remaining := candidates.duplicate()
    remaining.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
        return a.x < b.x or (a.x == b.x and a.y < b.y)
    )
    var ordered: Array = []
    while not remaining.is_empty():
        var weights: Array[int] = []
        var total := 0
        for candidate in remaining:
            var weight := _direction_weight(path, candidate)
            weights.append(weight)
            total += weight
        var pick := rng.randi_range(1, total)
        var chosen := 0
        for index in weights.size():
            pick -= weights[index]
            if pick <= 0:
                chosen = index
                break
        ordered.append(remaining.pop_at(chosen))
    return ordered

func _direction_weight(path: Array, candidate: Vector2i) -> int:
    if path.size() < 2:
        return 1
    var previous: Vector2i = path[-2]
    var current: Vector2i = path[-1]
    var previous_index := DIRECTIONS.find(current - previous)
    var next_index := DIRECTIONS.find(candidate - current)
    var turn := absi(previous_index - next_index)
    turn = mini(turn, 6 - turn)
    return 3 if turn == 0 else (2 if turn == 1 else 1)

func _shuffle(values: Array[Vector2i], rng: RandomNumberGenerator) -> void:
    for index in range(values.size() - 1, 0, -1):
        var other := rng.randi_range(0, index)
        var temporary := values[index]
        values[index] = values[other]
        values[other] = temporary

func _build_coords() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for q in range(-RADIUS, RADIUS + 1):
        var r_min := maxi(-RADIUS, -q - RADIUS)
        var r_max := mini(RADIUS, -q + RADIUS)
        for r in range(r_min, r_max + 1):
            result.append(Vector2i(q, r))
    result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
        return a.x < b.x or (a.x == b.x and a.y < b.y)
    )
    return result
```

- [ ] **Step 4: 运行新增测试并修正任何解析错误**

Run:

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 所有测试通过，包装器退出码为 `0`；输出覆盖 200 个种子、18 个边缘起点 × 3 种长度，以及五档颜色偏移。

- [ ] **Step 5: 提交纯逻辑基础**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
git add -- scripts/world/path_search.gd scripts/world/hex_grid_model.gd scripts/world/style_palette.gd tests/test_hex_grid.gd tests/test_generation.gd tests/test_style_palette.gd tests/run_tests.gd
git commit -m "feat: add deterministic hex world model"
```

---

### Task 3: 构建与视图无关的河流拓扑

**Files:**
- Create: `scripts/world/river_network.gd`
- Create: `tests/test_river_network.gd`
- Modify: `tests/run_tests.gd`

**Interfaces:**
- Consumes: `HexGridModel` 中类型为 `RIVER` 的坐标与 `axial_to_map()`。
- Produces: `rebuild(model)`、`nodes()`、`neighbors(coord)`、`components()`、`position_for(coord)`、`closest_node(position)`、`edge_length(a, b)`。
- Invariant: 只保存地图空间值，不保存 `TileView` 或其他 `Node` 引用。

- [ ] **Step 1: 先写河图失败测试并加入测试入口**

创建 `tests/test_river_network.gd`，测试数据必须显式构造，不依赖随机生成：

```gdscript
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetwork = preload("res://scripts/world/river_network.gd")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    model.fill(HexGridModel.TileType.GRASS)
    var branch: Array[Vector2i] = [
        Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, -1),
    ]
    for coord in branch:
        t.check("set river %s" % coord, model.set_tile_type(coord, HexGridModel.TileType.RIVER))
    model.set_tile_type(Vector2i(-3, 0), HexGridModel.TileType.RIVER)

    var network := RiverNetwork.new()
    network.rebuild(model)
    t.equal("river graph node count", network.nodes().size(), 5)
    t.equal("branch center degree", network.neighbors(Vector2i(1, 0)).size(), 3)
    t.equal("river component count", network.components().size(), 2)
    t.equal("isolated pond degree", network.neighbors(Vector2i(-3, 0)).size(), 0)

    var expected := HexGridModel.axial_to_map(Vector2i(2, 0))
    t.equal("network position is map space", network.position_for(Vector2i(2, 0)), expected)
    t.equal("closest river node", network.closest_node(expected + Vector3(0.1, 0.0, 0.0)), Vector2i(2, 0))
    t.approx("edge length", network.edge_length(Vector2i(0, 0), Vector2i(1, 0)), sqrt(3.0))

    model.set_tile_type(Vector2i(1, 0), HexGridModel.TileType.GRASS)
    network.rebuild(model)
    t.check("edited tile removed from graph", not network.has_node(Vector2i(1, 0)))
    t.equal("edit splits branch", network.components().size(), 3)
```

在 `tests/run_tests.gd` 的 `SUITE_PATHS` 末尾加入：

```gdscript
"res://tests/test_river_network.gd",
```

- [ ] **Step 2: 运行测试，确认 RED 来自缺少 `RiverNetwork`**

Run:

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 包装器退出码非 `0`，错误明确指向 `res://scripts/world/river_network.gd` 尚不存在；不能因已有套件失败而误判。

- [ ] **Step 3: 实现确定、有序的无向河图**

创建 `scripts/world/river_network.gd`：

```gdscript
class_name RiverNetwork
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")

var map_seed := 0
var _adjacency: Dictionary = {} # Vector2i -> Array[Vector2i]
var _positions: Dictionary = {} # Vector2i -> Vector3

func rebuild(model: RefCounted) -> void:
    map_seed = model.map_seed
    _adjacency.clear()
    _positions.clear()
    for coord in model.coords():
        if model.get_tile_type(coord) != HexGridModel.TileType.RIVER:
            continue
        var links: Array[Vector2i] = []
        _adjacency[coord] = links
        _positions[coord] = HexGridModel.axial_to_map(coord)
    for coord in nodes():
        var links: Array[Vector2i] = _adjacency[coord]
        for neighbor in model.neighbors(coord):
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
    return (_adjacency[coord] as Array[Vector2i]).duplicate()

func position_for(coord: Vector2i) -> Vector3:
    assert(_positions.has(coord), "River node does not exist: %s" % coord)
    return _positions[coord]

func closest_node(map_position: Vector3) -> Variant:
    var best: Variant = null
    var best_distance := INF
    for coord in nodes():
        var distance := map_position.distance_squared_to(position_for(coord))
        if distance < best_distance:
            best_distance = distance
            best = coord
    return best

func edge_length(a: Vector2i, b: Vector2i) -> float:
    assert(b in neighbors(a), "River nodes are not adjacent: %s -> %s" % [a, b])
    return position_for(a).distance_to(position_for(b))

func components() -> Array:
    var result: Array = []
    var visited: Dictionary = {}
    for start in nodes():
        if visited.has(start):
            continue
        var component: Array[Vector2i] = []
        var pending: Array[Vector2i] = [start]
        visited[start] = true
        while not pending.is_empty():
            var current: Vector2i = pending.pop_front()
            component.append(current)
            for neighbor in neighbors(current):
                if not visited.has(neighbor):
                    visited[neighbor] = true
                    pending.append(neighbor)
        result.append(component)
    return result

static func _coord_less(a: Vector2i, b: Vector2i) -> bool:
    return a.x < b.x or (a.x == b.x and a.y < b.y)
```

- [ ] **Step 4: 跑完整逻辑测试并提交**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
git add -- scripts/world/river_network.gd tests/test_river_network.gd tests/run_tests.gd
git commit -m "feat: build river connectivity graph"
```

Expected: 全部套件通过；提交只包含本任务列出的三个文件。

---

### Task 4: 实现可复用的程序化地块视图与 NPR 材质

**Files:**
- Create: `scripts/world/procedural_mesh_factory.gd`
- Create: `scripts/world/tile_view.gd`
- Create: `scenes/world/tile_view.tscn`
- Create: `shaders/stylized_water.gdshader`
- Create: `shaders/tile_highlight.gdshader`
- Create: `tests/test_tile_view.gd`
- Modify: `scripts/world/style_palette.gd`
- Modify: `tests/run_tests.gd`

**Interfaces:**
- `TileView.configure(coord, map_position)` 只执行一次，保存坐标并设置平移。
- `TileView.refresh(tile_type, river_mask, map_seed)` 可反复调用，不替换节点自身。
- `get_peak_anchor_map()` 仅山峰成功；非山峰返回 `null`，调用方必须先检查类型。
- `get_surface_material()` 仅供材质隔离测试；返回该地块自己的 `StandardMaterial3D`。
- `get_water_material()` 仅供测试；河流地块返回其绑定的 `ShaderMaterial`，其他类型返回 `null`。
- `river_arm_count()` 与 `set_highlighted(bool)` 为可验证的视图状态接口。

- [ ] **Step 1: 先写地块生命周期和材质隔离测试**

创建 `tests/test_tile_view.gd`，并把路径加入 `tests/run_tests.gd`：

```gdscript
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const TileScene = preload("res://scenes/world/tile_view.tscn")

func run(t: RefCounted) -> void:
    var a = TileScene.instantiate()
    var b = TileScene.instantiate()
    t.scene_root.add_child(a)
    t.scene_root.add_child(b)
    a.configure(Vector2i(0, 0), HexGridModel.axial_to_map(Vector2i(0, 0)))
    b.configure(Vector2i(1, 0), HexGridModel.axial_to_map(Vector2i(1, 0)))
    a.refresh(HexGridModel.TileType.GRASS, 0, 42)
    b.refresh(HexGridModel.TileType.GRASS, 0, 42)

    t.equal("tile stores axial coord", a.coord, Vector2i.ZERO)
    t.equal("tile uses map position", b.position, HexGridModel.axial_to_map(Vector2i(1, 0)))
    t.equal("tile basis remains identity", b.basis, Basis.IDENTITY)
    t.check("tile materials are isolated", a.get_surface_material() != b.get_surface_material())
    var b_color: Color = b.get_surface_material().albedo_color
    a.refresh(HexGridModel.TileType.FOREST, 0, 42)
    t.equal("refresh does not mutate neighbor material", b.get_surface_material().albedo_color, b_color)

    a.refresh(HexGridModel.TileType.RIVER, (1 << 0) | (1 << 3), 42)
    t.equal("river creates one arm per mask bit", a.river_arm_count(), 2)
    var water_material: ShaderMaterial = a.get_water_material()
    t.check("river uses a shader material",
        water_material != null and water_material.shader != null)
    a.refresh(HexGridModel.TileType.RIVER, 0, 42)
    t.equal("isolated river is pond", a.river_arm_count(), 0)

    a.refresh(HexGridModel.TileType.MOUNTAIN, 0, 42)
    var anchor: Variant = a.get_peak_anchor_map()
    t.check("mountain exposes actual peak", anchor is Vector3 and anchor.y > a.position.y)
    a.refresh(HexGridModel.TileType.GRASS, 0, 42)
    t.equal("non-mountain has no peak", a.get_peak_anchor_map(), null)

    a.set_highlighted(true)
    t.check("highlight can be enabled", a.is_highlighted())
    a.free()
    b.free()
```

- [ ] **Step 2: 运行 RED，确认场景和脚本缺失是唯一新失败**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 包装器退出码非 `0`，缺少 `tile_view.tscn`；已有逻辑套件仍可单独解析。

- [ ] **Step 3: 实现小型几何工厂**

创建 `scripts/world/procedural_mesh_factory.gd`，只提供以下静态构造器：

```gdscript
class_name ProceduralMeshFactory
extends RefCounted

static func hex_prism(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh

static func tapered_rock(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius * 0.12
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh

static func rounded_blob(radius: float, height: float) -> SphereMesh:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh.radial_segments = 8
    mesh.rings = 4
    return mesh

static func box(size: Vector3) -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh
```

不要在工厂中创建材质、节点或保存状态；`TileView` 仍是具体构图的唯一负责人。

- [ ] **Step 4: 创建两个 Mobile 兼容的局部 shader**

创建 `shaders/stylized_water.gdshader`：

```glsl
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 shallow_color : source_color = vec4(0.34, 0.62, 0.67, 1.0);
uniform vec4 deep_color : source_color = vec4(0.20, 0.43, 0.50, 1.0);
uniform float flow_speed = 0.18;

void fragment() {
    float band = sin((UV.x + UV.y) * 8.0 + TIME * flow_speed) * 0.5 + 0.5;
    ALBEDO = mix(deep_color.rgb, shallow_color.rgb, band * 0.24 + 0.38);
    ROUGHNESS = 0.82;
    SPECULAR = 0.18;
}
```

创建 `shaders/tile_highlight.gdshader`：

```glsl
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

uniform vec4 highlight_color : source_color = vec4(0.96, 0.86, 0.54, 0.72);

void fragment() {
    ALBEDO = highlight_color.rgb;
    ALPHA = highlight_color.a;
}
```

- [ ] **Step 5: 创建最小场景并实现 `TileView`**

创建 `scenes/world/tile_view.tscn`：根节点必须是挂载 `tile_view.gd` 的 `StaticBody3D`；预置子节点只能是 `Content`、`PeakMarker`、`CollisionShape3D`、`Highlight`。`Highlight` 使用半径 `1.03`、高度 `0.03` 的六棱柱，初始隐藏，材质使用高亮 shader。

在 `shaders/stylized_water.gdshader` 已创建后，向 `scripts/world/style_palette.gd` 增加水面材质工厂：

```gdscript
const WATER_SHADER = preload("res://shaders/stylized_water.gdshader")

static func make_water_material() -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = WATER_SHADER
    return material
```

`scripts/world/tile_view.gd` 的实现必须遵循这些细节：

```gdscript
class_name TileView
extends StaticBody3D

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const StylePalette = preload("res://scripts/world/style_palette.gd")
const MeshFactory = preload("res://scripts/world/procedural_mesh_factory.gd")

var coord := Vector2i.ZERO
var tile_type: int = HexGridModel.TileType.GRASS
var _surface_material: StandardMaterial3D
var _water_material: ShaderMaterial
var _river_arm_nodes: Array[MeshInstance3D] = []
@onready var content: Node3D = $Content
@onready var peak_marker: Marker3D = $PeakMarker
@onready var highlight: MeshInstance3D = $Highlight

func configure(value: Vector2i, map_position: Vector3) -> void:
    coord = value
    position = map_position
    basis = Basis.IDENTITY

func refresh(next_type: int, river_mask: int, map_seed: int) -> void:
    tile_type = next_type
    for child in content.get_children():
        child.free()
    _river_arm_nodes.clear()
    _surface_material = StylePalette.make_tile_material(tile_type, map_seed, coord)
    _add_base()
    match tile_type:
        HexGridModel.TileType.MOUNTAIN: _add_mountain(map_seed)
        HexGridModel.TileType.RIVER: _add_river(river_mask)
        HexGridModel.TileType.FOREST: _add_forest(map_seed)
        HexGridModel.TileType.VILLAGE: _add_village(map_seed)
    peak_marker.position = _actual_peak_local_position() if tile_type == HexGridModel.TileType.MOUNTAIN else Vector3.ZERO

func get_peak_anchor_map() -> Variant:
    if tile_type != HexGridModel.TileType.MOUNTAIN:
        return null
    return position + peak_marker.position

func get_surface_material() -> StandardMaterial3D:
    return _surface_material

func get_water_material() -> ShaderMaterial:
    return _water_material

func river_arm_count() -> int:
    return _river_arm_nodes.size()

func set_highlighted(value: bool) -> void:
    highlight.visible = value

func is_highlighted() -> bool:
    return highlight.visible
```

补齐上述私有方法时使用以下固定构图，不另造随机体系：

- 基座：半径 `1.0`、高度 `0.25`，中心 `y=-0.125`，材质是 `_surface_material`。
- 山峰：两段偏心六棱锥；高度由 `StylePalette.visual_variant(map_seed, coord)` 在 `1.65/1.85/2.05` 中选择；`PeakMarker` 必须等于最高几何体的实际顶点高度。
- 森林：3 棵树，每棵由棕色小圆柱和灰绿六棱锥组成，位置与高度只由视觉变体确定。
- 村落：2 个低矮盒体房屋加三角屋顶；材质为低饱和米灰和赭红。
- 河流中心：半径 `0.48`、高度 `0.035` 的水面六棱柱；孤立时它本身就是池塘。中心与所有河流臂都必须共享本地 `_water_material = StylePalette.make_water_material()`，从而实际使用 `stylized_water.gdshader`。
- 河流臂：每个有效 bit 创建一块水面盒体，尺寸固定为 `Vector3(0.54, 0.035, HEX_SIZE * sqrt(3.0) * 0.56)`，即长轴始终是盒体本地 `+Z`。方向必须由 `HexGridModel.axial_to_map(coord + HexGridModel.DIRECTIONS[i]) - HexGridModel.axial_to_map(coord)` 计算；归一化后将盒体中心放在 `direction * (arm_length * 0.5) + Vector3.UP * 0.0175`，再以 `atan2(direction.x, direction.z)` 设 `rotation.y`，不得写死六个角度。这样水面从地块中心延伸越过边界并与邻格重叠，避免出现裂缝。`TileView` 没有模型实例，只能通过静态方法访问这份六边数学。
- 除水面外的内容材质全部通过 `StylePalette.make_flat_material(color)` 创建；金属度 `0`、粗糙度不小于 `0.75`。
- `CollisionShape3D` 使用半径 `1.0`、高度 `0.25` 的 `CylinderShape3D`，放在基座位置；不启用 Viewport 物理对象自动 picking。
- `Highlight.position.y` 固定为 `0.016`，避免与基座顶面产生 z-fighting。

Task 2 已提供 `make_flat_material()` 与 `make_tile_material()`；本任务只在该静态脚本中补充 `make_water_material()`，不复制第二套通用材质工厂。

- [ ] **Step 6: 运行测试、检查资源路径并提交**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
rg -n "res://[A-Z]" scenes scripts shaders tests
if ($LASTEXITCODE -eq 0) { throw "uppercase resource paths found" }
if ($LASTEXITCODE -gt 1) { throw "resource path check failed" }
git add -- scenes/world/tile_view.tscn scripts/world/procedural_mesh_factory.gd scripts/world/tile_view.gd scripts/world/style_palette.gd shaders/stylized_water.gdshader shaders/tile_highlight.gdshader tests/test_tile_view.gd tests/run_tests.gd
git commit -m "feat: render editable stylized hex tiles"
```

Expected: 测试包装器退出码 `0`；`rg` 不输出大小写不一致的资源路径。

---

### Task 5: 实现跨地块鱼群与绕峰云朵

**Files:**
- Create: `scripts/actors/fish_school.gd`
- Create: `scripts/actors/cloud_orbit.gd`
- Create: `scenes/actors/fish_school.tscn`
- Create: `scenes/actors/cloud_orbit.tscn`
- Create: `tests/test_dynamic_actors.gd`
- Modify: `tests/run_tests.gd`

**Interfaces:**
- `FishSchool.rebind(network)` 将现有鱼群投射到最新河图；不保存 `TileView`。
- `CloudOrbit.rebind(anchors)` 只保存 `Vector3` 地图空间锚点；不保存山峰节点。
- 两者根节点均保持单位变换，并由 `DemoWorld` 放入 `HexMap/DynamicActors`。

- [ ] **Step 1: 先写动态对象在正常、孤立和空数据下的失败测试**

创建 `tests/test_dynamic_actors.gd` 并加入测试入口。测试必须覆盖：

```gdscript
extends RefCounted

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetwork = preload("res://scripts/world/river_network.gd")
const FishScene = preload("res://scenes/actors/fish_school.tscn")
const CloudScene = preload("res://scenes/actors/cloud_orbit.tscn")

func run(t: RefCounted) -> void:
    var model := HexGridModel.new()
    model.fill(HexGridModel.TileType.GRASS)
    model.set_tile_type(Vector2i(0, 0), HexGridModel.TileType.RIVER)
    model.set_tile_type(Vector2i(1, 0), HexGridModel.TileType.RIVER)
    var network := RiverNetwork.new()
    network.rebuild(model)

    var fish = FishScene.instantiate()
    t.scene_root.add_child(fish)
    fish.rebind(network)
    t.check("fish binds to connected river", fish.is_active())
    var before: Vector3 = fish.position
    fish.advance_for_test(0.5)
    t.check("fish advances in map space", fish.position != before)

    model.fill(HexGridModel.TileType.GRASS)
    model.set_tile_type(Vector2i(-1, 0), HexGridModel.TileType.RIVER)
    network.rebuild(model)
    fish.rebind(network)
    fish.advance_for_test(0.5)
    t.check("fish orbits isolated pond", fish.is_active())

    model.fill(HexGridModel.TileType.GRASS)
    network.rebuild(model)
    fish.rebind(network)
    fish.advance_for_test(0.31)
    t.check("fish hides on empty graph", not fish.visible and not fish.is_active())

    var cloud = CloudScene.instantiate()
    t.scene_root.add_child(cloud)
    cloud.rebind([Vector3(1.0, 2.0, 3.0)])
    cloud.advance_for_test(0.5)
    t.check("cloud binds to value anchor", cloud.is_active())
    cloud.rebind([])
    cloud.advance_for_test(0.31)
    t.check("cloud hides without mountain", not cloud.visible and not cloud.is_active())
    fish.free()
    cloud.free()
```

- [ ] **Step 2: 运行 RED**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

Expected: 包装器退出码非 `0`，只因两个 actor 场景缺失。

- [ ] **Step 3: 实现鱼群状态机与低模表现**

`scenes/actors/fish_school.tscn` 的根节点为 `Node3D`，挂载 `fish_school.gd`；子节点 `Visuals` 包含 5 条鱼，每条由一个小型 `PrismMesh` 身体和三角尾鳍组成，共用不可变基础网格但各自有本地材质。

`scripts/actors/fish_school.gd` 固定状态与算法：

```gdscript
class_name FishSchool
extends Node3D

const FADE_DURATION := 0.3
const SPEED := 0.85
var _network: RefCounted
var _current: Variant = null
var _previous: Variant = null
var _next: Variant = null
var _progress := 0.0
var _active := false
var _fade_target := 0.0
var _opacity := 0.0
var _rng := RandomNumberGenerator.new()

func rebind(network: RefCounted) -> void:
    _network = network
    _rng.seed = network.map_seed ^ 0x5F15
    var closest: Variant = network.closest_node(position)
    if closest == null:
        _begin_hide()
        return
    var max_distance := sqrt(3.0) * 2.0
    if _current != null and position.distance_to(network.position_for(closest)) > max_distance:
        _begin_hide()
        return
    _current = closest
    _previous = null
    _progress = 0.0
    position = network.position_for(_current) + Vector3.UP * 0.32
    _next = _choose_next(_current, _previous)
    _active = true
    visible = true
    _fade_target = 1.0

func _process(delta: float) -> void:
    _advance(delta)

func advance_for_test(delta: float) -> void:
    _advance(delta)

func is_active() -> bool:
    return _active
```

补齐 `_advance()` 时：

- 空图或 `_active=false` 时只把 `_opacity` 以 `delta / 0.3` 移向 0，到 0 后隐藏。
- 孤立节点在中心半径 `0.24` 的 XZ 圆上环游，高度 `0.32`。
- 有边时按真实 `edge_length` 推进 `_progress += SPEED * delta / edge_length`，用 `smoothstep(0,1,progress)` 在两个中心间插值，再叠加幅度 `0.08` 的正弦侧向偏移；到达节点后保留溢出的进度。
- `_choose_next()` 先按坐标排序，优先排除来路；无其他边时掉头；再用独立 RNG 选取，保证地图生成 RNG 不受鱼群影响。
- 每条鱼的局部相位与偏移固定，整体 `look_at()` 朝向移动方向；不得创建跨地块共享曲线网格。

- [ ] **Step 4: 实现云朵轨道与淡入淡出**

`scenes/actors/cloud_orbit.tscn` 根节点为 `Node3D`，挂载 `cloud_orbit.gd`；`Visuals` 使用 4 个相交的低面数 `SphereMesh`，材质开启透明、粗糙度 `1.0`、低饱和灰白色。

`scripts/actors/cloud_orbit.gd`：

```gdscript
class_name CloudOrbit
extends Node3D

const FADE_DURATION := 0.3
var _anchors: Array[Vector3] = []
var _anchor := Vector3.ZERO
var _phase := 0.0
var _active := false
var _opacity := 0.0
var _fade_target := 0.0

func rebind(anchors: Array[Vector3]) -> void:
    _anchors = anchors.duplicate()
    if _anchors.is_empty():
        _active = false
        _fade_target = 0.0
        return
    _anchors.sort_custom(func(a: Vector3, b: Vector3) -> bool:
        return position.distance_squared_to(a) < position.distance_squared_to(b)
    )
    _anchor = _anchors[0]
    _active = true
    visible = true
    _fade_target = 1.0

func _process(delta: float) -> void:
    _advance(delta)

func advance_for_test(delta: float) -> void:
    _advance(delta)

func is_active() -> bool:
    return _active
```

`_advance()` 使用 `_phase += delta * 0.42`，位置为 `_anchor + Vector3(cos(_phase)*1.15, 0.38 + sin(_phase*2.0)*0.08, sin(_phase)*0.72)`；缩放在 `0.96..1.04` 之间轻微呼吸。透明度用 `move_toward()` 在 0.3 秒内变化，到 0 时隐藏。

- [ ] **Step 5: 运行完整逻辑测试并提交**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
git add -- scenes/actors/fish_school.tscn scenes/actors/cloud_orbit.tscn scripts/actors/fish_school.gd scripts/actors/cloud_orbit.gd tests/test_dynamic_actors.gd tests/run_tests.gd
git commit -m "feat: animate fish and cloud across tiles"
```

---

### Task 6: 实现底部地块栏和桌面镜头输入

**Files:**
- Create: `scripts/ui/demo_hud.gd`
- Create: `scenes/ui/demo_hud.tscn`
- Create: `scripts/camera/orbit_camera_rig.gd`
- Create: `tests/test_controls.gd`
- Modify: `tests/run_tests.gd`

**Interfaces:**
- HUD 发出 `brush_selected(tile_type)`、`randomize_requested`、`seed_rebuild_requested(map_seed)`。
- HUD 提供 `set_seed_text(map_seed)`、`restore_seed_text(map_seed)`、`is_pointer_over_controls()`。
- Camera rig 只处理右键与滚轮，公开纯函数式 clamp 辅助接口供测试。

- [ ] **Step 1: 先写 UI 事件隔离和镜头边界测试**

创建 `tests/test_controls.gd` 并加入测试入口：

```gdscript
extends RefCounted

const HudScene = preload("res://scenes/ui/demo_hud.tscn")
const CameraRig = preload("res://scripts/camera/orbit_camera_rig.gd")

func run(t: RefCounted) -> void:
    var hud = HudScene.instantiate()
    t.scene_root.add_child(hud)
    t.equal("HUD root ignores blank area", hud.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    var bar: Control = hud.get_node("BottomBar")
    t.equal("bottom bar stops input", bar.mouse_filter, Control.MOUSE_FILTER_STOP)
    t.equal("bottom bar stops scroll propagation", bar.mouse_force_pass_scroll_events, false)
    t.equal("default brush is grass", hud.current_brush, 0)
    hud.set_seed_text(42)
    t.equal("seed text is reproducible", hud.get_seed_text(), "42")
    hud.set_seed_text_for_test("invalid")
    t.equal("invalid seed parse returns null", hud.parse_seed_text(), null)
    var rebuild_requests: Array[int] = []
    hud.seed_rebuild_requested.connect(func(seed: int) -> void: rebuild_requests.append(seed))
    hud.get_node("BottomBar/MarginContainer/HBoxContainer/RebuildButton").pressed.emit()
    t.equal("invalid seed restores last valid text", hud.get_seed_text(), "42")
    t.check("invalid seed emits no rebuild request", rebuild_requests.is_empty())

    var rig := CameraRig.new()
    t.approx("minimum zoom clamp", rig.clamp_distance(1.0), 5.5)
    t.approx("maximum zoom clamp", rig.clamp_distance(100.0), 13.0)
    t.approx("minimum pitch clamp", rig.clamp_pitch(deg_to_rad(-90.0)), deg_to_rad(-72.0))
    t.approx("maximum pitch clamp", rig.clamp_pitch(deg_to_rad(10.0)), deg_to_rad(-28.0))
    hud.free()
    rig.free()
```

- [ ] **Step 2: 运行 RED**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
```

- [ ] **Step 3: 创建底部工具栏场景和信号适配脚本**

`scenes/ui/demo_hud.tscn` 使用如下结构和显式鼠标配置：

```text
DemoHud (Control, full rect, mouse_filter=IGNORE)
└── BottomBar (PanelContainer, bottom center, mouse_filter=STOP,
    mouse_force_pass_scroll_events=false)
    └── MarginContainer (mouse_filter=IGNORE)
        └── HBoxContainer (mouse_filter=IGNORE)
            ├── GrassButton
            ├── MountainButton
            ├── RiverButton
            ├── ForestButton
            ├── VillageButton
            ├── Separator
            ├── SeedInput
            ├── RebuildButton
            └── RandomizeButton
```

五个按钮统一 `toggle_mode=true` 并引用同一个 `ButtonGroup`；文本分别为 `草地/山峰/河流/森林/村落`，草地初始按下。种子按钮文本为 `使用此种子重建` 与 `重新生成`。

`scripts/ui/demo_hud.gd`：

```gdscript
class_name DemoHud
extends Control

signal brush_selected(tile_type: int)
signal randomize_requested
signal seed_rebuild_requested(map_seed: int)

var current_brush: int = 0
var _displayed_seed: int = 0
@onready var bottom_bar: Control = $BottomBar
@onready var seed_input: LineEdit = $BottomBar/MarginContainer/HBoxContainer/SeedInput

func _ready() -> void:
    var buttons := ["GrassButton", "MountainButton", "RiverButton", "ForestButton", "VillageButton"]
    for tile_type in buttons.size():
        var button: Button = $BottomBar/MarginContainer/HBoxContainer.get_node(buttons[tile_type])
        button.pressed.connect(func() -> void: _select_brush(tile_type))
    $BottomBar/MarginContainer/HBoxContainer/RebuildButton.pressed.connect(_request_seed_rebuild)
    $BottomBar/MarginContainer/HBoxContainer/RandomizeButton.pressed.connect(func() -> void: randomize_requested.emit())

func _select_brush(tile_type: int) -> void:
    current_brush = tile_type
    brush_selected.emit(tile_type)

func parse_seed_text() -> Variant:
    var text := seed_input.text.strip_edges()
    return text.to_int() if text.is_valid_int() else null

func _request_seed_rebuild() -> void:
    var parsed: Variant = parse_seed_text()
    if parsed == null:
        restore_seed_text(_displayed_seed)
        return
    seed_rebuild_requested.emit(parsed)

func set_seed_text(map_seed: int) -> void:
    _displayed_seed = map_seed
    seed_input.text = str(map_seed)

func restore_seed_text(map_seed: int) -> void:
    set_seed_text(map_seed)

func get_seed_text() -> String:
    return seed_input.text

func set_seed_text_for_test(value: String) -> void:
    seed_input.text = value

func is_pointer_over_controls() -> bool:
    var hovered := get_viewport().gui_get_hovered_control()
    return hovered != null or bottom_bar.get_global_rect().has_point(get_viewport().get_mouse_position())
```

- [ ] **Step 4: 实现相机的分层输入与平滑轨道**

`scripts/camera/orbit_camera_rig.gd` 根类型为 `Node3D`，要求子节点名为 `Camera3D`。固定参数：距离 `8.5`、范围 `5.5..13.0`、俯仰 `-48°`、范围 `-72°..-28°`、旋转灵敏度 `0.006`、缩放步长 `0.75`。

- `_unhandled_input()` 只处理右键按下和滚轮；开始拖动后设置 `_dragging=true`。
- `_input()` 只在 `_dragging` 时处理鼠标移动与右键抬起；每次处理后调用 `get_viewport().set_input_as_handled()`，保证跨过工具栏仍连续。
- 滚轮更新目标距离；`_process()` 用指数阻尼更新 yaw、pitch、distance，并设置 `Camera3D.position` 后 `look_at(Vector3.ZERO)`。
- 提供 `clamp_distance(value)` 和 `clamp_pitch(value)`，运行时与测试必须调用同一实现。
- 不处理左键，不启用 `physics_object_picking`，不在 `_input()` 中启动右键拖动。

- [ ] **Step 5: 跑测试并提交**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
git add -- scenes/ui/demo_hud.tscn scripts/ui/demo_hud.gd scripts/camera/orbit_camera_rig.gd tests/test_controls.gd tests/run_tests.gd
git commit -m "feat: add desktop editing controls"
```

---

### Task 7: 集成 37 格可编辑主场景

**Files:**
- Create: `scripts/world/demo_world.gd`
- Modify: `scenes/main.tscn`（替换已提前创建、仅含根 `Node3D` 的空骨架）
- Create: `tests/test_main_scene.gd`
- Modify: `project.godot`

**Interfaces:**
- `DemoWorld` 是唯一协调器，持有模型与河图，接收 HUD 信号，执行固定刷新顺序。
- `collect_mountain_anchors()` 从 `TileView` 的实际几何读取值锚点。
- 地块拾取只在 `_unhandled_input()` 中由物理射线完成。

- [ ] **Step 1: 先写主场景冒烟测试**

创建独立入口 `tests/test_main_scene.gd`，不要把它加入逻辑套件；它需要运行帧和物理帧：

```gdscript
extends SceneTree

const TestContextScript = preload("res://tests/test_context.gd")
const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var t := TestContextScript.new()
    var packed: PackedScene = load("res://scenes/main.tscn")
    t.check("main scene loads", packed != null)
    if packed == null:
        print(t.summary())
        quit(1)
        return
    var main = packed.instantiate()
    root.add_child(main)
    await process_frame
    await physics_frame

    var world = main.get_node("DemoWorld")
    var hex_map: Node3D = world.get_node("HexMap")
    var tiles: Node3D = hex_map.get_node("Tiles")
    var actors: Node3D = hex_map.get_node("DynamicActors")
    t.equal("initial tile view count", tiles.get_child_count(), 37)
    t.equal("tiles container is identity", tiles.transform, Transform3D.IDENTITY)
    t.equal("actors container is identity", actors.transform, Transform3D.IDENTITY)
    for tile in tiles.get_children():
        t.equal("tile map position %s" % tile.coord, tile.position, HexGridModel.axial_to_map(tile.coord))
        t.equal("tile basis %s" % tile.coord, tile.basis, Basis.IDENTITY)

    var hud: Control = main.get_node("UI/DemoHud")
    t.equal("smoke HUD ignores blank area", hud.mouse_filter, Control.MOUSE_FILTER_IGNORE)
    var bar: Control = hud.get_node("BottomBar")
    t.equal("smoke bottom bar stops input", bar.mouse_filter, Control.MOUSE_FILTER_STOP)
    t.equal("smoke bottom bar stops scroll", bar.mouse_force_pass_scroll_events, false)

    var before_layout: Dictionary = world.model.snapshot()
    world.rebuild_from_seed(world.model.map_seed)
    t.equal("same seed rebuild is deterministic", world.model.snapshot(), before_layout)
    var sample: Vector2i = world.model.coords()[0]
    world.paint_tile(sample, HexGridModel.TileType.MOUNTAIN)
    t.equal("paint updates model", world.model.get_tile_type(sample), HexGridModel.TileType.MOUNTAIN)

    # 动态对象必须是 HexMap 的后代，否则对 HexMap 施加变换时会与地块错位。
    # 这里断言结构而不是坐标：改父节点的 transform 本来就不会改变子节点的局部
    # position，那种写法在挂错父节点时同样成立，什么都验证不了；而且 FishSchool
    # 的 _process() 每帧都在移动鱼，坐标类断言还会伪失败。
    var fish_root: Node3D = actors.get_node("FishRoot")
    var cloud_root: Node3D = actors.get_node("CloudRoot")
    # 不断言这两个根的 basis：FishSchool 会 look_at() 转向，CloudOrbit 会呼吸缩放。
    t.check("fish root is a descendant of hex map", hex_map.is_ancestor_of(fish_root))
    t.check("cloud root is a descendant of hex map", hex_map.is_ancestor_of(cloud_root))

    main.free()
    print(t.summary())
    quit(1 if t.failed > 0 else 0)
```

- [ ] **Step 2: 运行 RED，确认仅主场景尚不存在**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/test_main_scene.gd
```

- [ ] **Step 3: 将空主场景骨架替换为完整场景**

`scenes/main.tscn` 已提前创建且目前仅含根 `Node3D` 空骨架；本步骤完整替换其空骨架内容，并形成以下稳定路径：

```text
Main (Node3D)
├── DemoWorld (Node3D, demo_world.gd)
│   └── HexMap (Node3D, identity)
│       ├── Tiles (Node3D, identity)
│       └── DynamicActors (Node3D, identity)
│           ├── FishRoot (fish_school.tscn)
│           └── CloudRoot (cloud_orbit.tscn)
├── OrbitCameraRig (Node3D, orbit_camera_rig.gd)
│   └── Camera3D
├── DirectionalLight3D
├── WorldEnvironment
└── UI (CanvasLayer)
    └── DemoHud (demo_hud.tscn)
```

所有 `HexMap`、`Tiles`、`DynamicActors`、`FishRoot`、`CloudRoot` 的初始 `transform` 都保持 `Transform3D.IDENTITY`。相机设为 `current=true`；Viewport 的 `physics_object_picking` 不开启。

- [ ] **Step 4: 实现 `DemoWorld` 的创建、刷新与编辑事务**

`scripts/world/demo_world.gd` 的公开状态和入口：

```gdscript
class_name DemoWorld
extends Node3D

const HexGridModel = preload("res://scripts/world/hex_grid_model.gd")
const RiverNetwork = preload("res://scripts/world/river_network.gd")
const TileScene = preload("res://scenes/world/tile_view.tscn")

var model := HexGridModel.new()
var river_network := RiverNetwork.new()
var current_brush: int = HexGridModel.TileType.GRASS
var _tile_views: Dictionary = {}
var _hovered: Variant = null
@onready var tiles: Node3D = $HexMap/Tiles
@onready var fish = $HexMap/DynamicActors/FishRoot
@onready var cloud = $HexMap/DynamicActors/CloudRoot
@onready var hud = get_node("../UI/DemoHud")
@onready var camera: Camera3D = get_node("../OrbitCameraRig/Camera3D")
```

脚本挂在 `Main/DemoWorld`，因此 `../UI` 与 `../OrbitCameraRig` 均先返回同一个 `Main` 父节点再访问兄弟节点。实现时用场景树核对，不能改用脆弱的全局搜索。

执行顺序必须是：

1. `_ready()` 一次性按 `model.coords()` 创建 37 个 `TileView`，`add_child()` 到 `$HexMap/Tiles` 之后再调用 `configure()`，然后存入 `_tile_views`；连接 HUD 三个信号；最后只写一行 `_bootstrap.call_deferred()`，**不得在 `_ready()` 内直接生成地图**。
   `_bootstrap()` 调用 `rebuild_from_seed(1337)`。必须延迟一帧的原因是 Godot 的 ready 传播是"先递归全部子节点，再轮到自己"，同级按声明顺序，而 `DemoWorld` 是 `Main` 的第 0 个子节点、`UI` 在最后，因此 `DemoWorld._ready()` 早于 `DemoHud._ready()`。此时 `get_node("../UI/DemoHud")` 能取到节点（整棵树在任何 `_ready()` 之前就已建好），但 `DemoHud` 的 `@onready var seed_input` 仍是 `null`，直接调用 `hud.set_seed_text()` 会空实例崩溃。
   `TileView.refresh()` 依赖 `@onready var content/peak_marker/highlight`，所以 `add_child()` 必须早于任何 `refresh()`；`configure()` 不触碰 `@onready` 成员，顺序不敏感。
2. `rebuild_from_seed(map_seed)` 调用 `model.generate(map_seed)`，然后 `_sync_all_views()`、`river_network.rebuild(model)`、`fish.rebind(river_network)`、`cloud.rebind(collect_mountain_anchors())`、`hud.set_seed_text(model.map_seed)`。
3. `paint_tile(coord, tile_type)` 先调用 `model.set_tile_type()`；失败时立即返回 `false`。成功后仅调用 `_sync_views_for_edit(coord)` 刷新目标地块及其六个有效邻居，再按同样顺序重建河图、鱼和云，最后返回 `true`。37 格规模允许全量重建河图，但不应把单格绘制退化为全量地块视图刷新。
4. `_sync_all_views()` 遍历全部地块；`_sync_views_for_edit(coord)` 遍历 `coord` 与 `model.neighbors(coord)`。两者均通过 `model.river_mask(view_coord)` 取得六位掩码并调用 `TileView.refresh()`，不得在 `DemoWorld` 重复实现掩码算法。
5. `collect_mountain_anchors()` 遍历常驻 TileView，只对 `tile_type == MOUNTAIN` 调用 `get_peak_anchor_map()`，返回 `Array[Vector3]` 值副本。
6. 随机重建使用新的本地 `RandomNumberGenerator` 从完整 32 位正整数范围取值，不调用全局 `seed()`；指定种子解析失败由 HUD 恢复 `model.map_seed` 文本，地图不变。

拾取与悬停实现：

- `_unhandled_input(event)` 只在左键按下时调用 `_pick_tile(event.position)` 并绘制一次；按住拖动不连续绘制。
- `_pick_tile()` 用 `camera.project_ray_origin()` / `project_ray_normal()` 和 `get_world_3d().direct_space_state.intersect_ray()`；从命中的 `TileView.coord` 取坐标，不做坐标反算。
- `_process()` 先调用 `hud.is_pointer_over_controls()`；为真时清除当前高亮并跳过射线，否则更新悬停。
- 清除和替换悬停都经由 `TileView.set_highlighted()`；不得更换 TileView 节点。

- [ ] **Step 5: 集中配置环境参数并设置主场景**

使用 Task 2 已定义的天空色 `Color("#9eabb5")`、环境光色 `Color("#b8c1be")`、雾色 `Color("#aab4b8")`，并在 `StylePalette` 中增加：

```gdscript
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
```

在 `DemoWorld._ready()` 或 `Main` 场景初始化时调用该函数；主方向光旋转为 `(-55°, -35°, 0°)`，能量 `1.15`，开启阴影，颜色使用柔暖白。

修改 `project.godot`，保留已有项目名、图标与 Mobile 设置，只增加：

```ini
[application]

config/name="3D测试"
run/main_scene="res://scenes/main.tscn"
config/features=PackedStringArray("4.5", "Mobile")
config/icon="res://icon.svg"

[display]

window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"
```

不要重复 `[application]` 段；应把键合并到现有段落。

- [ ] **Step 6: 运行逻辑测试与主场景冒烟测试**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/test_main_scene.gd
if ($LASTEXITCODE -ne 0) { throw "main-scene smoke test failed" }
```

Expected: 两条命令的包装器退出码均为 `0`，无 parser error、missing resource、invalid node path 或持续刷新的运行时错误。

- [ ] **Step 7: 提交主场景集成**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/test_main_scene.gd
if ($LASTEXITCODE -ne 0) { throw "main-scene smoke test failed" }
git add -- project.godot scenes/main.tscn scripts/world/demo_world.gd scripts/world/style_palette.gd tests/test_main_scene.gd
git commit -m "feat: assemble editable procedural hex demo"
```

---

### Task 8: 带渲染验收、回归检查和文档收尾

**Files:**
- Modify only if a verified defect requires it: files listed in Tasks 4–7
- Modify: `docs/superpowers/plans/2026-08-07-procedural-hex-npr-demo.md` (check completed boxes during execution)

- [ ] **Step 1: 用带窗口启动验证 shader 与真实交互**

Run:

```powershell
& (powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\get-godot-path.ps1) --path . --editor
```

在编辑器中运行主场景并逐项检查：

1. 启动直接看到 37 格完整地图，恰有一座山峰，河流长度在 3–5 格。
2. 五类按钮选中态清楚，点击地块即时切换表现；按住左键拖动不会连刷。
3. 河流臂跨格连续；孤立河流显示池塘；鱼群能跨格且删除河流时不报错。
4. 云朵绕实际峰顶跨格运动；删除最后山峰时淡出，重新画山后恢复。
5. 右键环绕和滚轮缩放不绘制；工具栏上滚轮不缩放；右键拖过工具栏不中断。
6. 点击 HUD 空白区域可以绘制，点击 BottomBar 背景不会穿透；指针进入工具栏后高亮消失。
7. `重新生成` 更新种子文本；合法指定种子可复现；非法文本不改变地图并恢复当前种子。
8. 输出面板没有 shader 编译错误；水面有轻微流动，高亮可见；整体是低饱和柔彩低模而非高光塑料感。

发现问题时先把可自动化的回归写成失败测试，再做最小修复；纯视觉参数修正记录修改前后截图和对应常量，不改变架构契约。

- [ ] **Step 2: 执行最终机器验证**

关闭编辑器运行实例后执行：

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/test_main_scene.gd
if ($LASTEXITCODE -ne 0) { throw "main-scene smoke test failed" }
git status --short
git diff --check
```

Expected:

- 两个 Godot 测试包装器均退出 `0`。
- `git diff --check` 无输出。
- `git status --short` 中只允许出现本计划文件以及用户原有的无关未跟踪文件；不得意外加入 `.godot/`、`.codex/` 或 `tools/godot-mcp/node_modules/`。

- [ ] **Step 3: 核对设计契约，没有遗漏或擅自扩展**

```powershell
rg -n "run/main_scene|rendering_method|physics_object_picking" project.godot
rg -n "MOUSE_FILTER_IGNORE|MOUSE_FILTER_STOP|mouse_force_pass_scroll_events" scenes scripts tests
rg -n "global_position|global_transform" scripts/world scripts/actors
rg -n "CollisionObject3D.*input_event|\.input_event|func _input" scripts
rg -n "TODO|TBD|pass$|push_error\(\"not implemented" scripts scenes tests
```

Expected:

- 主场景与 Mobile renderer 配置存在。
- HUD/BottomBar 三项鼠标契约有场景配置和测试覆盖。
- 地图模型、河图、鱼群、云朵不读取全局变换；允许相机射线所在的协调代码使用全局世界 API。
- 唯一必要的 `_input()` 在相机拖动连续性实现中；无 `CollisionObject3D.input_event` 拾取。
- 没有占位实现。

- [ ] **Step 4: 若视觉验收产生修复，重跑验证后提交；否则不制造空提交**

```powershell
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "logic tests failed" }
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run-godot-test.ps1 -Script res://tests/test_main_scene.gd
if ($LASTEXITCODE -ne 0) { throw "main-scene smoke test failed" }
git add -- project.godot scenes scripts shaders tests
git commit -m "fix: polish procedural hex demo presentation"
```

只在确有验收修复时执行。提交前使用 `git diff --cached --name-only` 确认不包含 MCP 或其他无关文件。

- [ ] **Step 5: 最终对照完成标准**

完成定义：设计文档第 13 节七项全部有对应的自动化结果或人工视觉证据；不能用 headless 冒烟代替 shader 与画面验收，也不能用人工观察代替确定性、DFS、输入配置和场景结构测试。
