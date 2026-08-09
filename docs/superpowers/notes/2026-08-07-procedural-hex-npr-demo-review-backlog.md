# 程序化六边形山水 Demo 实施计划评审遗留项

## 文档状态

- 日期：2026-08-07
- 来源：对 `docs/superpowers/plans/2026-08-07-procedural-hex-npr-demo.md` 的评审
- 权威规格：`docs/superpowers/specs/2026-08-07-procedural-hex-npr-demo-design.md`
- 验证环境：`tools/godot.local.psd1` 配置的 Godot 可执行文件，`4.5.1.stable.custom_build.f62fdbde1`

评审共发现 4 个阻塞缺陷和以下遗留项。**4 个阻塞缺陷已直接修入实施计划**，本文档只记录不阻塞开工的部分，供实现期逐条消化。

## 1. 已修入计划的阻塞缺陷（仅存档，无需再处理）

| 编号 | 问题 | 修法 |
| --- | --- | --- |
| B1 | `river_network.gd` 的 `var current := pending.pop_front()` 是硬解析错误 | 改为 `var current: Vector2i = ...`，并在 Global Constraints 增加通用规则 |
| B2 | `TileView` 无法调用 `axial_to_map()`（无模型实例且该方法非静态） | `axial_to_map()` / `hex_distance()` 改 `static func`，全项目统一静态调用 |
| B3 | `DemoWorld._ready()` 早于 `DemoHud._ready()`，`set_seed_text()` 空实例崩溃 | 首次生成改为 `_bootstrap.call_deferred()` |
| B4 | 冒烟测试的 HexMap 变换断言既是同义反复又必然失败 | 改为 `hex_map.is_ancestor_of()` 结构断言 |

## 2. 实现期需要补齐的设计细节

### 2.1 河流臂的位置与长轴未定义（优先级最高）

计划只给了臂的长宽，没给位置和长轴方向，会直接导致每个河流接缝出现可见裂口——而这正是规格第 11 节人工验收里"河流跨越地块边界时连续且没有明显裂缝"要检查的项。

- 臂长 `HEX_SIZE * sqrt(3) * 0.56 ≈ 0.970`，而地块中心到边的距离是 `sqrt(3) / 2 ≈ 0.866`。若盒体中心放在地块中心，只能伸到 `0.485`，离边界还差 `0.381`。
- 需要沿方向偏移约 `0.485`，使臂跨过 `0.866` 的边界并与邻格的臂重叠约 `0.104`。
- `rotation.y = atan2(dir.x, dir.z)` 会把盒体的 **+Z 轴**对齐到方向上，因此 `size` 必须写成 `Vector3(0.54, 高度, 0.970)`，长边在 Z 而不是 X。
- 中心水面盘半径 `0.48`，与臂的起点 `0.0` 有重叠，中心不会露底。

### 2.2 `StylePalette.base_color()` 使用裸数字匹配类型

```gdscript
match tile_type:
    1: return MOUNTAIN
    2: return WATER
```

违反规格"全项目统一引用 `HexGridModel.TileType`，不存在第二处枚举定义"。`hex_grid_model.gd` 不引用 `StylePalette`，反向 preload 没有循环依赖，直接改成 `HexGridModel.TileType.MOUNTAIN` 等。

### 2.3 枚举与 int 混用可能触发警告

`tile_view.gd` 的 `var tile_type := HexGridModel.TileType.GRASS` 之后被 `next_type: int` 赋值，`demo_world.gd` 的 `current_brush` 同理，会触发 `INT_AS_ENUM_WITHOUT_CAST`。

鉴于本构建连 `inference_on_variant` 都是 Error 级，警告策略应在动手前定死：要么把这些变量直接声明为 `int`，要么写显式 `as` 转换，不要留到实现中途才发现等级。

### 2.4 `Highlight` 缺少 Y 位置

半径 `1.03`、高 `0.03` 的六棱柱若放在 `y = 0`，会与基座顶面 z-fighting。需要给一个明确的抬升量（基座顶面在 `y = 0`，建议 `y = 0.016` 左右使其恰好浮在表面）。

## 3. 流程与可维护性

### 3.1 测试与提交没有按退出码门控

Task 3 Step 4、Task 5 Step 5、Task 6 Step 5 把 Godot 运行和 `git commit` 放在同一个 PowerShell 块里。测试失败时 `git commit` 照样执行。

建议统一改为：

```powershell
& (.\tools\get-godot-path.ps1) --headless --path . --script res://tests/run_tests.gd
if ($LASTEXITCODE -ne 0) { throw "tests failed" }
git add -- ...
git commit -m "..."
```

### 3.2 测试输出量过大

`TestContext.check()` 每条断言都打一行 `[PASS]`：

- `test_generation.gd`：200 个种子 × 3 条断言 ≈ 600 行
- `test_hex_grid.gd`：37 坐标 × 至多 6 邻居 ≈ 174 行
- `test_style_palette.gd`：49 坐标 × 2 条 ≈ 98 行

多个 RED 步骤要求操作者确认"新失败只有 X"，这个信噪比下很难做到。建议 `check()` 只在失败时打印，通过的只累加计数，最后由 `summary()` 输出总数。

### 3.3 `FALLBACK_RIVER` 是与约束矛盾的死代码

Global Constraints 写着"河流生成必须使用完整 DFS 回溯；不得重新引入有限次数随机重试作为正确性条件"，但 `hex_grid_model.gd` 里保留了 `FALLBACK_RIVER` 兜底常量。37 格从边缘出发的 DFS 必然能找到 3–5 长度的简单路径，这段代码不可达。建议删除，或降级为 `assert` 失败而不是静默兜底。

### 3.4 `river_mask()` 逻辑重复

`HexGridModel.river_mask()` 已经实现，Task 7 Step 4 第 4 条却要求 `DemoWorld._sync_all_views()` 自己再算一遍六位掩码。直接调用模型方法即可。

### 3.5 任务文件清单与 `git add` 不一致

- Task 7 的 Files 清单漏了 `scripts/world/style_palette.gd`，但 Step 5 修改了它、Step 7 也 `git add` 了它。
- Task 4 的 `git add` 带上了 `scripts/world/style_palette.gd`，但 Task 4 并不修改它。

### 3.6 `visual_variant` 分布倾斜

`visual_variant()` 是 `tile_tint_index() % 3`，输入范围 `0..4`，导致变体 0 和 1 的出现概率是变体 2 的两倍。纯观感问题，视觉验收时若觉得地块重复感强可以回来改。

## 4. 已实机验证的结论（不必再怀疑）

以下几项在 `4.5.1.stable.custom_build.f62fdbde1` 上实测确认，避免实现期重复论证。

| 项 | 结论 |
| --- | --- |
| `Viewport.gui_get_hovered_control()` | **存在**。`ClassDB.class_has_method()` 与实例 `has_method()` 均为 `true`，headless 下可正常调用并返回 `null`。`is_pointer_over_controls()` 的首选判据可以直接用，退化方案只作保险 |
| 色偏哈希的五档覆盖 | **成立**。计划中 7×7 采样覆盖全部 5 档；对真实 37 格坐标、种子 `0/1/42/1337/99991` 也都覆盖 5 档。`test_style_palette.gd` 的 `seen.size() == 5` 断言可以保留 |
| `static func` 六边数学 | **可用**。无实例情况下 `HexGridModel.axial_to_map()` / `hex_distance()` 调用正常，B2 的修法成立 |
| 显式类型 + `pop_front()` | **可用**。`var current: Vector2i = pending.pop_front()` 正常解析执行，B1 的修法成立 |
| `inference_on_variant` 等级 | **默认为 Error 而非 Warning**。报错原文：`Parse Error: The variable type is being inferred from a Variant value, so it will be typed as Variant. (Warning treated as error.)` |
| `const X = preload(...)` 与 `class_name X` 共存 | **合法**。探针脚本用此写法顺利通过解析阶段，成员名冲突检查未拦截 |
| headless 退出噪声 | 每次 headless 退出都会打印两行 `ERROR: Condition "p_format_loader.is_null()" is true.`。空项目 `--import` 时同样出现，与项目代码无关，判定结果时忽略 |

## 5. 静态核对无误、不需改动的部分

记录下来是为了避免后续重复审查：

- `test_river_network.gd` 的全部期望值正确。特别是删除 `(1, 0)` 后是 3 个连通分量——因为 `(0,0)` 与 `(1,-1)` 的差正好是 `DIRECTIONS[1]`，两者仍相邻，这一点很容易算错。
- DFS 回溯测试的期望路径 `["start", "good", "finish"]` 正确。
- `CylinderMesh` 设 `radial_segments = 6` 时首个顶点落在 `+Z`，恰好就是坐标公式需要的尖顶朝向，不需要额外旋转。**建议在代码里加一行注释说明这是刻意依赖的行为**，免得后人"修正"它。
- Godot 4 的 `Dictionary` 与 `Array` 的 `==` 是按值比较，因此 `snapshot()` 相等断言和路径相等断言都成立。
- `run_tests.gd` 用运行时 `load()` 而非 `preload` 加载各套件是正确选择：套件文件内部的 `preload` 失败只会让该套件返回 `null`，运行器仍能继续并打印汇总，各 RED 步骤描述的行为得以成立。
- `PathSearch` 的 `Callable` 默认值 `Callable()` 配合 `is_valid()` 判断可用。
- 半径 3 共 37 格、内圈 19 格、边缘 18 格，与计划中各处数字一致。
