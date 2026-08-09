# 程序化六边形山水 Demo 架构设计

## 1. 文档状态

- 日期：2026-08-07
- 修订：2026-08-07，架构评审后修订
- 引擎：Godot 4.5
- 渲染器：Mobile
- 目标平台：桌面优先
- 当前阶段：设计已确认，尚未进入实现

## 2. 目标

在现有空 Godot 工程中制作一个可编辑的小型 3D 场景，用一套最小但完整的系统演示：

1. 根据随机种子生成六边形低模地块。
2. 通过底部地块栏，把任意地块改为草地、山峰、河流、森林或村落。
3. 相邻河流地块自动连通，鱼群沿连通后的全局河网跨地块游动。
4. 云朵围绕山峰锚点运动，并可自然越过地块边界。
5. 使用低饱和柔彩、软阴影、轻雾和清晰轮廓形成舒适的非写实画面。
6. 支持鼠标操作镜头、重新生成地图和显示、复现当前随机种子。

本 Demo 的核心不是实现完整游戏规则，而是证明“模块化程序地块、世界级动态对象与统一非写实渲染”能够协同工作。

## 3. 非目标

第一版不包含：

- WFC、回溯或大规模世界生成。
- 地块库存、分数、资源和胜负条件。
- 存档、读档与地图导入导出。
- 移动端触摸输入和多分辨率移动 UI 适配。
- 完整水彩、纸张纤维、屏幕空间描边等重型后处理。
- 外部美术资产包、第三方插件或测试框架。
- 角色导航、战斗和复杂群体 AI。
- 鱼群路线与视觉水面的严格贴合（见 6.5）。

## 4. 用户体验

### 4.1 启动状态

启动主场景后，程序使用一个可见的整数种子生成半径为 3 的六边形地图，共 37 个地块。初始地图至少包含：

- 一座山峰，确保云朵演示可见。
- 一条长度 3 到 5 格的连续河流，确保鱼群跨地块运动可见。
- 草地、森林和村落作为视觉变化。

### 4.2 地块编辑

底部地块栏包含五个按钮：草地、山峰、河流、森林、村落。玩家先选择一种画笔，再用鼠标左键点击六边形地块进行替换。

编辑反馈按以下顺序发生：

1. 立即更新逻辑地块类型。
2. 刷新被编辑地块及其六个邻居的外观。
3. 重建河流连接图与鱼群路线。
4. 重新评估山峰锚点与云朵目标。

37 个地块规模很小，河流图采用全量重建以保持实现简单可靠；地块网格只更新局部七格。局部七格足以覆盖全部变化，因为河流外观只依赖六位直接邻接掩码。

### 4.3 镜头与按钮

- 鼠标左键：点击 UI，或在场景中绘制地块。绘制在按下瞬间触发一次，不支持按住拖动连续绘制。
- 鼠标右键拖动：环绕地图旋转镜头。
- 鼠标滚轮：缩放。
- 种子输入框：显示当前种子，可直接编辑。
- `重新生成`：抽取新随机种子重建地图，并把新种子写回输入框。
- `使用此种子重建`：读取输入框中的种子重建地图，用于验证确定性或复现指定地图。输入非法时保持当前地图不变并恢复输入框文本。

UI 捕获鼠标时不得把点击继续传递给地块编辑系统，具体机制见 6.8。

## 5. 总体架构

`HexGridModel` 是地图唯一的事实来源。地块场景、河流网络、鱼群、云朵和 UI 显示均为模型的派生结果。

```text
TilePalette / SeedInput / RegenerateButton
             |
             v
         DemoWorld
             |
             v
       HexGridModel
        /    |            \
       v     v             v
 TileView  RiverNetwork  get_mountain_coords()
     |        |              |
     |        v              v
     |   FishSchool      CloudOrbit
     |                       ^
     +--- get_peak_anchor_map() ---+

OrbitCameraRig --------> Camera3D
StylePalette ----------> WorldEnvironment + 全部材质
```

建议的主场景树：

```text
Main (Node3D)
├── WorldEnvironment
├── DirectionalLight3D
├── DemoWorld
│   └── HexMap                    # 地图空间根节点
│       ├── Tiles                 # 单位变换
│       │   └── TileView × 37
│       └── DynamicActors         # 单位变换
│           ├── FishRoot
│           └── CloudRoot
├── OrbitCameraRig
│   └── Camera3D
└── UI (CanvasLayer)
    └── DemoHud                   # 铺满视口，mouse_filter = IGNORE
        └── BottomBar             # 仅覆盖底部条，STOP，禁止滚轮继续传播
            ├── SeedInput
            ├── RegenerateButton
            ├── RebuildButton
            └── TilePalette
```

`HexGridModel`、`RiverNetwork` 和 `StylePalette` 不出现在场景树中：前两者是 `DemoWorld` 持有的 `RefCounted` 实例，后者是只包含样式常量与纯静态函数的脚本。场景树只承载需要变换、渲染或输入的节点。

### 5.1 坐标空间约定

全部程序化坐标使用同一个命名空间：**地图空间**，即 `HexMap` 节点的局部空间。文档中不再出现“世界坐标”这一说法，除非明确指全局空间。

- `HexGridModel` 与 `RiverNetwork` 是 `RefCounted`，不感知 `Node3D`，无法读取任何 `global_transform`。它们产出的一切坐标都是地图空间坐标。
- `Tiles` 与 `DynamicActors` 必须保持单位变换（无平移、旋转、缩放），因此它们子节点的 `position` 直接等于地图空间坐标，可以原样赋值，不需要任何转换。
- `TileView` 自身只允许平移，不允许旋转和缩放。
- 鱼群与云朵是 `HexMap` 的后代而不是它的兄弟。对 `HexMap` 或 `DemoWorld` 施加任何平移、旋转、缩放，都会让地块与动态对象一起移动，不会错位。这是把 `DynamicActors` 放在 `HexMap` 之下的唯一原因，也是本设计对该问题的全部答案。
- 唯一涉及全局空间的是相机与射线拾取。拾取命中后从 `TileView` 节点自身保存的 `coord` 读取轴向坐标，绝不反解坐标公式，因此两个空间不会在任何地方相遇。

## 6. 组件职责

### 6.1 `DemoWorld`

场景协调器，负责：

- 接收生成、重建和绘制命令。
- 持有 `HexGridModel` 与 `RiverNetwork` 两个 `RefCounted` 实例。
- 修改 `HexGridModel`。
- 在 `_unhandled_input()` 中完成地块拾取（见 6.8）。
- 通知地块显示、河流网络和动态对象刷新。
- 保证刷新顺序一致。

`HexMap`、`Tiles`、`DynamicActors` 是它下面无脚本的 `Node3D` 容器，构成 5.1 定义的地图空间。

`DemoWorld` 额外提供 `collect_mountain_anchors() -> Array[Vector3]`：遍历 `Tiles` 下的 37 个 `TileView`，取出类型为山峰者的 `get_peak_anchor_map()`。云朵锚点由此产生，模型不参与。

`DemoWorld` 不包含六边形数学、河流寻路或具体网格生成算法。

### 6.2 `HexGridModel`

纯逻辑数据模型，使用轴向坐标 `Vector2i(q, r)`，提供：

- 半径地图坐标枚举，按 `(q, r)` 字典序排序。
- 六邻居查询。
- `axial_to_map(coord) -> Vector3`，轴向坐标到地图空间坐标的转换。
- 地块类型的读取与修改。
- 基于整数种子的确定性初始生成。
- `get_mountain_coords() -> Array[Vector2i]`，返回全部山峰的轴向坐标。

模型只提供坐标，不提供锚点。峰顶高度随视觉变体变化，只有 `TileView` 知道实际几何，因此云朵锚点必须由视图层提供，见 6.3。

数据结构：

```gdscript
class_name HexGridModel
extends RefCounted

enum TileType { GRASS, MOUNTAIN, RIVER, FOREST, VILLAGE }

const DIRECTIONS: Array[Vector2i] = [
    Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
    Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
]

var map_seed: int
var _tiles: Dictionary  # Vector2i -> TileType
```

全项目统一引用 `HexGridModel.TileType.*`，不存在第二处枚举定义。种子字段命名为 `map_seed`，避免遮蔽 GDScript 的全局函数 `seed()`。

不引入 `HexTileData` 类：地块只有坐标和类型两个字段且没有行为，字典比包装类更直接，也更容易保证确定性遍历。

布局常量（全项目唯一定义处，位于 `HexGridModel`）：

- 朝向：尖顶 pointy-top，地块平铺于 XZ 平面，+Y 为上。
- `HEX_SIZE = 1.0`，即外接圆半径；地块基座厚度 `0.25`。
- 轴向到地图空间：`x = HEX_SIZE * sqrt(3) * (q + r / 2.0)`，`z = HEX_SIZE * 1.5 * r`，`y = 0`。
- 邻接掩码的 bit `i` 恒等于 `DIRECTIONS[i]`。

模型同时持有布局常量与坐标转换是有意的取舍：让唯一的六边形数学实现集中在一处，避免视图层和测试各写一份而随时间漂移。这不违反“纯数据模型”，因为地图空间是一个纯数学约定，不依赖任何 `Node3D`。

第一版不保存视觉变体编号。视觉变体通过地图种子和地块坐标派生，避免增加第二份可变状态。

### 6.3 `TileView`

每个逻辑地块对应一个显示节点，负责：

- 显示六边形基座。
- 根据地块类型创建或切换低模内容。
- 根据 `map_seed` 与自身 `coord` 取得稳定的轻微颜色偏移，并应用到该地块的材质副本。
- 根据邻居掩码生成河流分支。
- 显示悬停与选中高亮。
- 保存自身的轴向坐标 `coord`，供射线拾取命中后直接读取。
- 提供用于点击拾取的碰撞体。
- `get_peak_anchor_map() -> Vector3`，暴露山峰峰顶锚点的地图空间坐标，等于 `position + _peak_marker.position`。非山峰地块调用时返回失败。

地块通过六位邻接掩码描述河流连接：

```text
bit 0..5 = 对应方向的邻居是否也是河流
```

强制约束：生成第 `i` 条连接臂时，其朝向必须由 `axial_to_map(coord + DIRECTIONS[i]) - axial_to_map(coord)` 实时计算，禁止写死角度常量。这样掩码位序、方向表与几何朝向在结构上不可能失配，而不是靠人工核对。由于 `TileView` 不允许旋转和缩放，地图空间的方向向量可以直接用作局部朝向。

对外只暴露坐标值而不暴露节点引用，避免其他系统持有已释放对象。

河流地块包含中心水面，并向所有有效方向生成连接臂。孤立河流显示为小池塘，从而保证任何编辑结果都能正常表现。

### 6.4 `TilePalette`

底部工具栏只维护当前画笔类型并发出选择信号。它不直接修改地图，也不持有地块节点引用。

五个按钮共用同一个 `ButtonGroup` 且 `toggle_mode = true`，当前画笔始终有可见的按下态；启动时默认选中草地。

### 6.5 `RiverNetwork`

`RefCounted` 数据结构，不是场景节点。从全部河流地块重新构建无向图：

- 每个河流地块中心是一个节点。
- 相邻河流地块之间创建一条边。
- 连通分量形成一套鱼群可用的路径网络。
- 图中的边提供地图空间起点、终点和长度。`FishRoot` 是 `DynamicActors` 的子节点且祖先保持单位变换，因此这些值可以直接赋给鱼的 `position`。

第一版不要求视觉水面和鱼群路线共用同一张曲线网格。视觉河流由各地块的连接臂组成；鱼群在地块中心之间使用平滑插值，跨越边界时不会停顿。

已知并接受的局限：在河流转弯处，经过地块中心的平滑曲线会向弯道外侧鼓出，鱼可能短暂越出连接臂。该表现在本 Demo 中不视为缺陷，人工验收不检查这一点，后续也不应为此引入共享曲线网格。

### 6.6 `FishSchool`

鱼群是全局动态对象，不挂在地块节点下。每群鱼保存：

- 当前河流图节点。
- 下一节点。
- 当前边上的归一化进度。
- 速度、转向偏移和个体相位。

到达节点后，从除来路外的有效边中确定性选择下一条边；死胡同时掉头。选择使用一个独立的 `RandomNumberGenerator`，种子为 `map_seed ^ 0x5F15`。

河网重建后，对每群鱼：

- 计算全图最近的河流节点 `n`。若 `distance(fish, n) <= 2 * 相邻地块间距`，绑定到 `n` 并把边进度重置为 0。
- 超出该距离，或图为空时，在 0.3 秒内淡出并暂停；下次存在河流时在最近节点淡入。
- 若只有孤立池塘，使用地块内部的小型环游路径。

鱼群使用少量实例化低模鱼，不实现碰撞、避障或真实群集算法。

### 6.7 `CloudOrbit`

云朵同样是全局动态对象。它围绕一个山峰锚点沿椭圆轨道运动，并通过高度起伏、缩放和透明度变化制造轻盈感。

`rebind(anchors: Array[Vector3])` 接收地图空间锚点，由 `DemoWorld.collect_mountain_anchors()` 提供，不持有任何 `TileView` 节点引用。`CloudRoot` 与 `Tiles` 同在 `HexMap` 之下且祖先保持单位变换，因此锚点可以直接用作局部坐标。

山峰被删除时，云朵寻找最近的其他山峰；若不存在山峰，则淡出并暂停。重新出现山峰后再淡入并绑定。

### 6.8 `OrbitCameraRig` 与输入约定

相机系统独立处理右键环绕和滚轮缩放，限制俯仰角和距离，始终围绕地图中心观察。左键保留给 UI 与地块编辑。

全项目统一的输入约定：

- 地块拾取在 `DemoWorld._unhandled_input()` 中完成：由 `Camera3D.project_ray_origin()` 和 `project_ray_normal()` 发射射线，用 `PhysicsDirectSpaceState3D.intersect_ray()` 查询地块碰撞体。命中后从 `TileView.coord` 读取轴向坐标，绝不反解坐标公式。
- 禁止使用 `CollisionObject3D.input_event` 信号，禁止在 `_input()` 中做拾取，`Viewport` 的 `physics_object_picking` 保持关闭。

#### `mouse_filter` 分配

这是本设计中最容易出错的一点，必须逐节点指定，不能依赖默认值：

- `DemoHud` 根 `Control` 铺满视口，**必须设为 `MOUSE_FILTER_IGNORE`**。`STOP` 会让它把自身矩形内的鼠标事件全部标记为已处理，而它的矩形就是整个屏幕，结果是地块拾取和镜头操作永远收不到事件，Demo 完全不可交互。
- 只有真正需要吞掉输入的节点设为 `STOP`：`BottomBar` 面板（防止点击工具栏背景时绘制到其后方的地块），以及 `Button`、`LineEdit` 等控件本身（它们的默认值即 `STOP`）。
- `BottomBar.mouse_force_pass_scroll_events` **必须显式设为 `false`**。Godot 对该属性的默认值是 `true`；若不覆盖，即使 `BottomBar.mouse_filter = STOP`，滚轮事件仍可能沿 Control 父链继续传播并最终到达 `_unhandled_input()`，导致指针位于工具栏上方时镜头意外缩放。
- 其余仅用于布局、覆盖空白区域的透明容器一律显式设为 `IGNORE`。
- 父节点为 `IGNORE` 不会影响子节点接收输入，因此“根节点 `IGNORE` + 控件 `STOP`”是可行且推荐的组合。

#### 右键环绕的拖动连续性

- `OrbitCameraRig` 在 `_unhandled_input()` 中处理右键**按下**以开始拖动，保证 UI 对初始点击仍有优先权。
- 进入拖动状态后，鼠标移动与右键抬起改为在 `_input()` 中处理，处理完调用 `get_viewport().set_input_as_handled()`。若仍留在 `_unhandled_input()`，光标划过 `BottomBar` 时移动事件会被面板吞掉，旋转在拖动中途中断。
- 滚轮位于 `BottomBar` 上方时由面板截断、不缩放；该行为依赖上文明确设置的 `mouse_force_pass_scroll_events = false`，不能依赖引擎默认值。

#### 悬停高亮

- 每帧射线检测前先判断指针是否位于 UI 之上，是则跳过检测并清除高亮。
- 判据优先使用 `get_viewport().gui_get_hovered_control() != null`；若该 API 在目标版本不可用，退化为判断鼠标位置是否落在 `BottomBar.get_global_rect()` 内。

只要 `mouse_filter` 按上述分配，“UI 吞掉点击”就是引擎保证的结果，而不是需要各处手工判断的约定。

## 7. 生成规则

初始生成使用 `RandomNumberGenerator` 并显式设置整数种子。顺序上先满足约束最强的河流，再放置约束最弱的山峰，两者不会互相覆盖。河流路径使用完整 DFS 回溯；随机数只决定候选探索顺序，不限制搜索次数，因此不会因为某次随机选择进入死路而误判失败：

```text
1. 枚举半径 3 的全部 37 个轴向坐标，按 (q, r) 字典序排序，固定后续所有遍历顺序。
2. 生成河流：
   a. 目标长度 L = 3 + rng.randi_range(0, 2)。
   b. 取出 18 个边缘坐标（到中心的六边距离等于 3），先按 (q, r) 排序，
      再用当前 rng 做一次确定性洗牌，形成起点探索顺序。
   c. 对每个起点执行 DFS。路径保存有序坐标数组和 visited 集合；路径长度达到 L 时成功。
   d. 每层只考虑“在地图内且不在 visited 中”的邻居。候选先按 (q, r) 排序，
      再按方向权重做无放回随机选择：直行权重 3、转向 60 度权重 2、
      转向 120 度或更大权重 1；第一步全部权重相同。
   e. 某候选的递归分支失败时，从路径与 visited 中撤销该坐标，继续尝试本层剩余候选。
      只有本层全部候选都失败时才向上一层回溯；不存在“最多回退 N 次”的截断。
   f. 一个起点的完整搜索空间耗尽后才尝试下一个起点。半径 3 且 L <= 5 时必然存在简单路径；
      若所有起点仍返回失败，说明实现违反了地图连通性不变量，生成器使用固定的边缘到中心路径
      `[(0,-3), (0,-2), (0,-1), (0,0), (0,1)]` 的前 L 项作为安全回退，绝不让合法种子触发运行时断言。
3. 生成山峰：从“到中心的六边距离不超过 2 且不是河流”的坐标中抽取 1 个。
   河流最长 5 格，内圈有 19 格，候选集恒不为空。
4. 剩余地块按权重分配：草地 6、森林 3、村落 1。
```

DFS 的随机候选顺序使用同一个显式播种的 rng，且每次构造候选前都先按坐标排序，因此同一种子具有确定结果，不受 `Dictionary` 遍历顺序影响。山峰和河流由前置规则保证，不依赖概率碰运气。

## 8. 非写实渲染设计

视觉方向采用“北境柔彩低模”：

- 低饱和蓝灰天空、灰绿地表和柔和水色。
- 低面数几何体与经过控制的清晰轮廓。
- 一个主方向光，使用柔和阴影。
- 轻量环境雾弱化远处对比度。Mobile 渲染器不支持体积雾，只使用 `Environment` 的深度雾。
- 材质禁用金属感，降低高光强度和锐度。
- 地块颜色根据 `map_seed` 与轴向坐标产生稳定的轻微逐地块偏移，但不改变地块类型识别。它是离散的坐标哈希结果，不采样地图空间或全局空间噪声，因此移动 `HexMap` 不会改变配色。
- 水面使用低频颜色波动、缓慢 UV 流动和微弱边缘亮色。
- 云朵使用半透明低模体或交叉贴片，避免昂贵体积云。

全部色板、雾参数和光照参数集中定义在静态脚本 `StylePalette` 中。`DemoWorld`、`TileView` 和 UI 在创建或配置运行时资源时读取这些值；`.tres` 资源不被描述为能自动绑定脚本常量。调整整体色调时只需要改一个文件。

首版优先使用 Godot 标准空间材质、顶点色和 `WorldEnvironment`。自定义 spatial shader 的作用域严格限定为水面动画和选中高亮；地块基座与全部低模内容一律使用 `StandardMaterial3D`。这样能保留 Godot 阴影与 Mobile 渲染兼容性，也避免把所有表现押在一个复杂全屏 Shader 上。

### 8.1 轻微逐地块颜色偏移

`StylePalette` 提供五档乘数：

```gdscript
const TILE_TINT_MULTIPLIERS: Array[float] = [0.96, 0.98, 1.0, 1.02, 1.04]

static func tile_tint_index(map_seed: int, coord: Vector2i) -> int:
    var mixed := map_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
    mixed ^= mixed >> 13
    return int(posmod(mixed, TILE_TINT_MULTIPLIERS.size()))
```

同一地块内的基座、山峰、树木和建筑统一使用同一档乘数，保持局部色彩关系；水面保留独立水色，不参与该乘数。偏移只改变明度约 ±4%，不改变材质类别、透明度、金属度或粗糙度。

`TileView` 刷新类型时，从 `StylePalette` 取得基础色和乘数，复制本地使用的 `StandardMaterial3D` 后修改 `albedo_color`。禁止直接修改共享材质资源，否则一个地块的偏移会污染使用同一资源的其他地块。37 个常驻地块允许持有少量材质副本，不为此引入材质缓存或自定义地表 shader。

颜色偏移只依赖 `map_seed` 和 `coord`：相同种子重建必须得到相同偏移；编辑地块类型时，同一坐标保留相同的相对明暗；移动、旋转或缩放 `HexMap` 不会改变偏移。

画面舒适度主要来自统一色板、比例、轮廓和运动节奏，不依赖纸纹、强描边或高成本后处理。

## 9. 数据流

### 9.1 重新生成

```text
用户点击重新生成或使用此种子重建
→ DemoWorld 确定种子
→ HexGridModel.generate(seed)
→ 全量同步 TileView
→ RiverNetwork.rebuild(model)
→ FishSchool.rebind(network)
→ CloudOrbit.rebind(DemoWorld.collect_mountain_anchors())
→ UI 更新种子输入框文本
```

云朵锚点必须在 `TileView` 同步完成之后采集，因为它取自地块的实际几何而非模型推算。

37 个 `TileView` 在启动时一次性创建并常驻。“全量同步”只修改类型与外观，不销毁也不新建节点。这样既避免重新生成时的一次性卡顿，也从根本上排除了其他系统持有已释放节点的可能。

### 9.2 编辑地块

```text
用户选择画笔并点击地块
→ TilePalette 提供当前 TileType
→ DemoWorld 修改 HexGridModel
→ 刷新目标地块与六邻居
→ 重建 RiverNetwork
→ FishSchool 重新绑定
→ CloudOrbit 在需要时用重新采集的锚点绑定
```

### 9.3 每帧更新

静态地块不实现 `_process()`。每帧 CPU 工作仅包含：

- 镜头输入与阻尼平滑。
- 悬停高亮射线检测，每帧一次，命中结果发生变化时才更新材质参数。
- 少量鱼群的路径进度推进。
- 云朵轨道位移与淡入淡出。

水面流动与环境微动画完全由 shader 的 `TIME` 驱动，不占用 CPU 每帧预算，也不需要任何 `_process()`。

## 10. 容错与边界情况

- 点击地图外部：不修改模型。
- 点击或滚动 `BottomBar` 及其中控件：UI 消费输入，`_unhandled_input()` 不会被调用，因此不会绘制其后方的地块，也不会缩放镜头。
- 点击 HUD 的空白区域：`DemoHud` 根节点为 `IGNORE`，事件正常落到 `_unhandled_input()`，绘制照常生效。
- 右键拖动镜头时光标划过 `BottomBar`：旋转不中断，见 6.8。
- 指针位于 UI 之上：跳过悬停高亮射线检测并清除当前高亮。
- 把河流改成其他类型：重建河网，鱼群按 6.6 的阈值重新绑定或淡出。
- 删除最后一座山：云朵淡出；重新放置山峰后恢复。
- 孤立河流：显示池塘并允许鱼群局部环游。
- 同一种子重建：必须得到完全一致的地块类型布局和视觉变体。确定性范围仅覆盖地块类型布局与视觉变体，动态对象的运行时位置不参与一致性校验。
- 地块类型与坐标无效：模型拒绝修改并返回失败，不产生半更新状态。
- 种子输入框内容非法：保持当前地图不变，并把输入框恢复为当前种子。
- 自定义 shader 只影响水面动画与选中高亮，失效时最坏结果是水面失去流动、高亮失去描边，不会造成物体不可见，因此不实现运行时材质回退机制。

## 11. 测试设计

项目不引入第三方测试插件。纯逻辑测试使用一个继承 `SceneTree` 的无界面测试入口运行：

```powershell
godot --headless --path . --script res://tests/run_tests.gd
```

`run_tests.gd` 的契约：每个用例输出 `[PASS] 名称` 或 `[FAIL] 名称: 原因`，结束时打印 `N passed, M failed`，然后以 `quit(1)` 表示存在失败、`quit(0)` 表示全部通过。没有退出码，13 节的完成标准就无法机器校验。

自动化测试至少覆盖：

1. 半径 3 的六边地图恰好包含 37 个坐标。
2. 中心格有 6 个有效邻居，边界格不会返回地图外坐标。
3. `axial_to_map()` 保持相邻距离一致。
4. 方向表自洽：对全部 6 个方向，`axial_to_map(coord + DIRECTIONS[i])` 与 `axial_to_map(coord)` 的距离等于相邻间距，且 6 个方向角两两相差 60 度。
5. 相同种子生成相同布局，不同种子能产生不同布局。使用固定种子常量 `[1, 42, 1337, 99991]`，不使用随机种子，避免不稳定测试。
6. 遍历种子 0 到 199，每个都满足“恰有一座山峰”与“存在一条长度 3 到 5 格的连续河流”。
7. 对全部 18 个边缘起点和目标长度 3、4、5 分别运行 DFS，结果长度正确、坐标不重复，且相邻路径元素的六边距离恒为 1；另构造一次先探索死路的候选顺序，验证算法确实回溯后找到路径。
8. `StylePalette.tile_tint_index()` 对相同种子和坐标返回相同结果，结果始终位于 0 到 4；固定坐标样本覆盖五档乘数，避免实现退化为所有地块同色。
9. 河流图正确识别连通分量、分叉和死胡同。
10. 编辑地块后，模型类型与河流图结果一致。
11. 没有河流或没有山峰时，动态对象进入合法的隐藏状态。

另提供一个无界面场景冒烟测试，加载 `res://scenes/main.tscn` 并运行若干帧，验证没有脚本错误、缺失资源或无效节点引用，并额外断言 5.1 的坐标空间约定与 6.8 的 `mouse_filter` 分配：

- `Tiles` 与 `DynamicActors` 的 `transform` 等于 `Transform3D.IDENTITY`。
- 全部 37 个 `TileView` 的 `position` 等于 `model.axial_to_map(coord)`，且 `basis` 等于 `Basis.IDENTITY`。
- 任意两个相邻地块不共享同一个可变 `StandardMaterial3D` 实例；刷新其中一个地块的颜色偏移不会改变另一个地块的 `albedo_color`。
- 给 `HexMap` 施加一个非平凡变换后再跑若干帧，云朵与鱼群相对地块的位置保持不变。这是对“动态对象必须是 `HexMap` 后代”这条约定的回归测试。
- `DemoHud` 根 `Control` 的 `mouse_filter` 等于 `MOUSE_FILTER_IGNORE`。
- `BottomBar.mouse_filter` 等于 `MOUSE_FILTER_STOP`，且 `mouse_force_pass_scroll_events` 等于 `false`。这两条输入断言共同防止“地图完全点不动”和“在工具栏上滚动却缩放镜头”两类回归。

注意：`--headless` 使用 dummy 渲染驱动，不会真正编译 shader。冒烟测试只能发现脚本错误、缺失资源和无效节点引用，无法发现 shader 错误；shader 正确性由人工视觉验收覆盖。

人工视觉验收包括：

- 左键绘制五类地块均有即时反馈，当前画笔按钮有可见的选中态。
- 河流跨越地块边界时连续且没有明显裂缝。
- 鱼群能够从一个地块游到另一个地块。
- 云朵能够围绕山峰并越过地块边界。
- 删除河流和山峰时动态对象不会报错或停在空中。
- 右键环绕与滚轮缩放不触发绘制；指针位于底部工具栏上方时滚轮不缩放镜头。
- 点击 HUD 空白区域仍能正常绘制地块；点击底部工具栏背景不会绘制其后方的地块。
- 在场景中按下右键后把光标拖过底部工具栏，镜头旋转全程不中断。
- 指针移到工具栏上时，地块悬停高亮消失。
- 带渲染启动时无 shader 编译错误，水面流动与选中高亮表现正常。
- 整体画面符合低饱和柔彩低模方向。

## 12. 建议文件边界

```text
project.godot            # 必须设置 run/main_scene="res://scenes/main.tscn"
scenes/main.tscn
scenes/world/tile_view.tscn
scenes/actors/fish_school.tscn
scenes/actors/cloud_orbit.tscn
scenes/ui/demo_hud.tscn
scripts/world/demo_world.gd
scripts/world/hex_grid_model.gd
scripts/world/tile_view.gd
scripts/world/river_network.gd
scripts/world/style_palette.gd
scripts/actors/fish_school.gd
scripts/actors/cloud_orbit.gd
scripts/camera/orbit_camera_rig.gd
scripts/ui/demo_hud.gd
shaders/stylized_water.gdshader
shaders/tile_highlight.gdshader
tests/run_tests.gd
tests/test_hex_grid.gd
tests/test_generation.gd
tests/test_river_network.gd
tests/test_main_scene.gd
```

所有资源路径统一使用小写全路径，文档中的引用也必须与磁盘大小写完全一致，避免导出或在区分大小写的文件系统上失效。

每个脚本只承担一种职责。低模网格可以由 `TileView` 调用的小型几何辅助模块生成；若实现阶段发现该代码超过单一职责，再提取为 `procedural_mesh_factory.gd`，不提前建立空抽象。

## 13. 完成标准

满足以下条件时，Demo 可视为完成：

- 项目启动后直接进入可操作的主场景。
- 初始地图满足山峰和连续河流约束。
- 五种画笔、重新生成和指定种子重建均可使用，指定种子能复现同一张地图。
- 河流连接、鱼群跨格运动和云朵绕山运动在编辑后仍保持有效。
- 桌面镜头操作与地块绘制没有输入冲突。
- 自动化逻辑测试与主场景冒烟测试全部通过，测试入口退出码为 0。
- Godot 无脚本解析错误、缺失资源错误或持续刷新的运行时错误。
- 人工检查确认画面达到低饱和柔彩低模的目标方向。
