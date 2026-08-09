# 青绿矿物重彩与粒子云强化设计

日期：2026-08-09  
状态：用户已批准实现
适用项目：my-first-summer-game

## 1. 背景

当前演示已经具备锁定的 14 色青绿山水色板、低模六边形地形、静态宣纸覆盖和统一 HUD 配色，但实机画面仍主要读成“浅色低模场景”：

- 主体像素集中在偏亮、低饱和的中高调，森林、山体、草地、浅水与村落的层级被压平。
- 环境光、雾和 Filmic 色调映射共同抬高暗部，削弱了局部结构对比。
- 现有世界材质只是 `StandardMaterial3D + DIFFUSE_TOON + 0.94–1.0` 的低对比噪声纹理，没有真正实现矿物颜料晕染、方向笔触与边缘积墨。
- 全屏宣纸层通过亮米色 Alpha 混合进一步漂白暗部。
- 水面仍有规则、数字化的高光条纹。
- 云由四个低模球组成，读感接近棉花糖模型，而不是疏松的水墨云气。

用户通过视觉伴随页选择并确认方案 B：**青绿矿物重彩**。目标是提高局部结构对比和矿物色层次，同时保持温润、疏朗、古雅与 Mobile 友好，避免演变成粗黑赛璐璐或高成本后处理。

## 2. 目标

1. 默认镜头下，草地、森林、山峰、河流和村落能够一眼分层。
2. 近景可见低频矿物晕染、方向性干笔与轻微边缘积墨；远景仍读成清楚的大色块。
3. 阴影保持柔边，但暗部不再被环境光与雾抬成浅灰。
4. 全屏纸纹只提供静态纤维，不承担主要手绘感，也不再漂白画面。
5. 水体读成浅水/深水的墨洗流痕，不出现镜面高光与规则亮条。
6. 云改为疏松的双层粒子云，围绕真实山峰锚点运行，无烟尾、无发光、无粒子残留。
7. 保留现有 14 个基础色、地图生成、绘制操作、37 格结构、相机和 HUD 行为。

建议的实机画面目标：

- 世界主体平均亮度约为 `0.62–0.68`。
- 世界主体平均饱和度约为 `0.22–0.28`。
- 默认缩放下，浅水/草地、村落/草地和森林/草地均具备明确的视觉分离。

这些数值用于截图对照和调参，不作为脆弱的逐像素单元测试。

## 3. 非目标

- 不复制《千里山河录》或《迷雾北境》的具体资产、构图、图标或标志性内容。
- 不引入新的基础色相、照片纹理、付费资产或外部下载。
- 不增加全屏深度/法线描边、SSR、Glow、SDFGI、色差、运动模糊或体积雾。
- 不修改地图生成概率、山峰数量、河网逻辑、交互规则或镜头控制。
- 不为本轮工作增加高面数模型、骨骼动画或复杂 VFX 系统。

## 4. 锁定视觉语言

基础色继续严格来自现有 `StylePalette.LOCKED_COLORS`：

`#D7D1BF, #AAB5AE, #8EA883, #3F6654, #4B746C, #76978C, #6C9AAA, #3D6572, #C8B08C, #915F52, #C5A04A, #A34F3F, #293A35, #EEE7D7`

允许通过光照、Alpha、与 `INK`/`CLOUD` 的受控混合产生明暗层级，但不得引入新的色相。地块的稳定随机色差继续限制在现有的 ±4% 范围内。

最终表面语言由三层组成：

1. **大尺度矿物晕染**：同一表面出现约 12–18% 的低频颜料浓淡变化。
2. **方向性干笔/皴擦**：沿固定世界方向产生约 5–9% 的细长笔触，不随相机漂移。
3. **边缘颜料沉积**：在侧坡、掠射视角和明暗交界处混入约 10–22% 的墨色，不形成连续粗黑外轮廓。

## 5. 世界材质架构

### 5.1 新共享 Shader

新增 `res://shaders/hand_painted_surface.gdshader`。

`StylePalette.make_flat_material()` 与 `make_tile_material()` 改为返回独立的 `ShaderMaterial`。每个地块实例仍拥有独立材质参数，避免刷新一个地块时串改相邻地块。

Shader 的公开参数至少包括：

- `base_color`
- `light_tint`
- `shadow_tint`
- `ink_color`
- `wash_texture`
- `wash_scale`
- `wash_strength`
- `brush_scale`
- `brush_strength`
- `ink_strength`

所有颜色参数由 `StylePalette` 设置。Shader 文件中的默认色只作为编辑器回退值，正常运行不依赖默认值。

### 5.2 纹理映射

继续使用确定性生成的共享 `NoiseTexture2D`，尺寸提升为 `256×256`，灰度范围扩大到约 `0.82–1.0`。

Shader 使用世界坐标和表面主法线选择主投影平面：

- 同一低模面只需对同一纹理进行两个尺度采样。
- 低频采样负责矿物颜料云斑。
- 高频、非等比缩放采样负责方向性干笔。
- 不使用三张外部贴图或昂贵的六次三平面采样。
- 地图移动、相机旋转和同种子重建时纹理保持静止。

### 5.3 柔和三层明暗

Shader 在自定义光照中把漫反射分为柔和的三层：

- 暗层约 `0.54`
- 中层约 `0.78`
- 亮层约 `1.0`

层级边界通过 `smoothstep` 与低频颜料噪声扰动，不产生硬切卡通色阶。材质保持 `METALLIC = 0`、`SPECULAR = 0`、`ROUGHNESS = 1`。

阴影仍由现有 `DirectionalLight3D` 提供；边缘积墨只强化结构，不替代真实遮挡关系。

### 5.4 类型契约调整

`TileView._surface_material` 和 `get_surface_material()` 改为 `ShaderMaterial`。现有测试不再读取 `albedo_color`，改为读取 `base_color` Shader 参数，并继续验证：

- 相邻地块材质实例不共享。
- 刷新一个地块不会修改另一个地块的参数。
- 相同种子重建得到相同参数。

## 6. 环境、光照与纸纹

`StylePalette.configure_environment()` 锁定为：

- `ambient_light_energy = 0.42`
- `fog_density = 0.008`
- `fog_height_density = 0.05`
- `tonemap_mode = Environment.TONE_MAPPER_LINEAR`
- 背景、环境光和雾色继续分别使用 `PAPER` 与 `MIST`

`StylePalette.configure_sun()` 调整为：

- 颜色继续使用 `CLOUD`
- 能量约 `1.05`
- 光源角约 `1.0`
- 阴影模糊约 `1.0`
- 镜面强度保持 `0`

这些设置提高方向光与环境光之间的层级，但不使用纯黑阴影或硬边午间光。

`res://shaders/paper_overlay.gdshader` 改为乘法式静态纤维：

- 使用 `blend_mul`，只轻微压暗，不向亮米色混合。
- 低频纸浆斑驳、纵横纤维与细颗粒合计约 2–3.5%。
- 不读取屏幕深度或法线。
- 不使用 `TIME`。
- `PaperOverlay` 继续位于世界与 HUD 之间，保持 `MOUSE_FILTER_IGNORE` 和 `FOCUS_NONE`。

## 7. 水体设计

重写 `res://shaders/stylized_water.gdshader`：

- 仅使用 `WATER_SHALLOW`、`WATER_DEEP`、`PAPER` 半透明岸缘和 `INK`。
- 关闭镜面、金属和照片式法线。
- 用两层低频噪声扭曲世界空间流向，打断当前规则正弦亮条。
- 允许使用缓慢 `TIME` 推进水流，但流速低、无高频闪烁。
- 浅水与深水保持明显层次，岸缘只做柔和颜料渗开，不产生白色泡沫。

## 8. 双层粒子云

### 8.1 节点结构

保留场景路径和外部节点：

```text
CloudRoot (Node3D, cloud_orbit.gd)
└─ Visuals (Node3D)
   ├─ ShadowParticles (GPUParticles3D)
   └─ BodyParticles (GPUParticles3D)
```

旧的四个 `SphereMesh` 云块全部移除。

### 8.2 粒子配置

两层总量固定为 28 粒左右：

- `BodyParticles`：约 18 粒，使用 `CLOUD #EEE7D7`。
- `ShadowParticles`：约 10 粒，使用 `MIST #AAB5AE`，位置略低。

共同配置：

- `local_coords = true`
- `one_shot = false`
- `trail_enabled = false`
- `cast_shadow = OFF`
- 固定且足够大的 `visibility_aabb`
- `draw_passes = 1`
- `QuadMesh + StandardMaterial3D`
- `BILLBOARD_PARTICLES`
- Alpha 混合、Unshaded、无 Emission
- 零重力、无碰撞、无湍流
- 生命周期约 3–4 秒，极低初速度和少量缩放随机

### 8.3 水墨笔刷贴图

`cloud_orbit.gd` 在运行时确定性生成一张 `64×64` Alpha 笔刷：

- 中心较实。
- 边缘由低频扰动形成破口。
- 内部带少量不透明度颗粒。
- RGB 由粒子材质提供，贴图只控制 Alpha。
- Body 与 Shadow 使用独立材质实例，避免淡出状态串改。

不写入外部 PNG，不依赖导入流程。

### 8.4 生命周期与 API

以下公共 API 保持不变：

- `rebind(anchors: Array[Vector3])`
- `clear()`
- `fade_out()`
- `is_active()`
- `advance_for_test(delta: float)`

行为约定：

- `rebind()` 复制传入锚点数组，调用方后续修改数组不影响云。
- 继续选择距离当前位置最近的山峰并保留轨道相位。
- 从 inactive 恢复时先设置 `emitting = true`，再调用 `restart()`。
- active 状态下切换锚点不调用 `restart()`，避免粒子闪烁或突然爆发。
- `clear()` 与空锚点重绑立即停止发射，现有材质在 0.3 秒内淡出，之后隐藏并停止处理。
- `advance_for_test()` 只确定性推进根节点轨道和淡出，不尝试推进 GPU 粒子模拟。

## 9. 数据流

地图生成或玩家绘制地块后：

1. `DemoWorld` 刷新受影响的 `TileView`。
2. `TileView` 从 `StylePalette` 获取独立的手绘 `ShaderMaterial`。
3. `DemoWorld` 重建 `RiverNetwork`。
4. 鱼群继续绑定河网。
5. `DemoWorld.collect_mountain_anchors()` 返回地图局部坐标值数组。
6. `CloudOrbit.rebind()` 复制锚点并选择最近目标。
7. 粒子云在 `CloudRoot` 的地图局部空间内围绕目标运行。

整个流程不保留 `TileView` 引用，也不把粒子放到地图坐标系之外。

## 10. 错误与性能边界

- Shader 通过 `preload()` 绑定；路径或语法错误必须在脚本/场景加载阶段暴露，不静默回退为默认材质。
- 公开 Shader 参数由测试校验，避免重命名后运行时静默失效。
- 每次重建只更新或重启现有两个粒子发射器，不新增第三个发射器。
- 重复 `rebind()` 不增加材质、纹理、粒子节点或信号连接。
- 手绘表面每像素使用一个共享噪声纹理的两个尺度采样，不增加全屏深度/法线采样。
- 粒子总量不超过 32，绘制层数固定为 2。
- Mobile 渲染路径、MSAA 2× 和现有 UI 输入分层继续保留。

## 11. 自动化验证

### 11.1 StylePalette 与材质

- 锁定 14 色数组保持完全一致。
- `make_tile_material()` 返回 `ShaderMaterial`，Shader 路径准确。
- 所有颜色参数来自锁定色或其允许的光照变体。
- 材质无镜面、无金属、无 `TIME`。
- 噪声纹理共享、尺寸 `256×256`、确定性生成。
- 环境光、雾、Linear 色调映射和太阳参数符合本设计。
- 相邻地块材质实例隔离，刷新不串色。

### 11.2 PaperOverlay 与水体

- PaperOverlay 全屏、低于 HUD、输入穿透、不可聚焦。
- Paper shader 使用乘法混合且不包含 `TIME`。
- 水体参数来自 `StylePalette`，镜面为零，浅水/深水均可追踪。

### 11.3 粒子云

- `Visuals` 下恰好有 `ShadowParticles` 与 `BodyParticles` 两个 `GPUParticles3D`。
- 不再存在旧云体 `MeshInstance3D`。
- 粒子总量不超过 32；两层都使用本地坐标、无 trail、无投影。
- draw pass 是 Quad，材质为 Alpha/Mix、Billboard/Unshaded。
- 笔刷贴图中心 Alpha 高于边缘，且 Alpha 分布并非纯圆形常量。
- `rebind()` 后 active 且 emitting；空锚点后立即停止 emitting，0.31 秒后隐藏。
- 修改调用方锚点数组不会改变云已保存的锚点。
- 重复重绑不增加节点或材质。

### 11.4 主场景回归

固定种子 `1、42、1337、99991` 连续重建：

- 每次保持 37 个 `TileView`。
- 地图模型保持 37 个坐标。
- 山峰锚点存在时云 active/emitting。
- `CloudRoot` 仍是 `HexMap/DynamicActors` 后代。
- 发射器数始终为 2。
- 删除所有山峰后停止发射并淡出；重新添加山峰后恢复。
- 非平凡 `HexMap` 变换下，云仍保持地图局部坐标关系。

## 12. 实机验收

完成代码验证后必须在 SummerEngine 中实际运行并执行：

1. 使用相同种子和默认相机截图，比较改动前后亮度、饱和度与五类地块层级。
2. 拉近相机确认矿物晕染、方向干笔和边缘积墨依附表面，不随相机漂移。
3. 观察水面至少数秒，确认流痕缓慢、不规则、无镜面亮条。
4. 观察粒子云绕山运行，确认其轮廓疏松、无烟尾、无裁切、无突然爆发。
5. 连续重建 `1、42、1337、99991`，确认粒子不累积、不残留旧锚点。
6. 删除所有山峰再恢复，确认云停止发射、淡出并重新出现。
7. 读取 SummerEngine console、debugger errors、debugger warnings 与 diagnostics。

通过标准：

- 画面首先读成宣纸上的青绿矿物重彩，而不是默认 3D Toon。
- 对比明显增强，但没有纯黑硬阴影、粗黑描边或霓虹饱和。
- 粒子云读成水墨云气，而不是球体、烟雾或发光特效。
- 自动化测试全部通过，且没有项目脚本或运行时错误。
