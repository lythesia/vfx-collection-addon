# 像素地面光斑 Ground Light Spot

独立的 Godot 4.7 `@tool` 特效，从 `warp_gate` 的门底光斑拆出：在 32×9 的画布上逐格计算一圈圈向外扩的椭圆波纹，最近邻放大。默认参数与 WarpGate 的光斑逐格一致，`warp_gate` 本身不依赖它。

## Demo

打开 `res://addons/vfx_collection/ground_light_spot/demo.tscn`，按 **F6**。左边放大 5 倍，右边游戏尺寸（2 倍），背后的竖条纹用来看半透明。

- 右侧滑条调整三圈的不透明度、每级提亮增加的不透明度、提亮级数、波纹疏密和当前进度。
- **Pause / 空格** 暂停，**← / →** 逐帧，**↑ / ↓** 调提亮级数。

## 放进游戏

实例化 `ground_light_spot.tscn`，节点原点位于画布底边中点（地面）。**Pixel Size** 控制放大倍数，**Period** 控制一轮时长（默认 6 秒）。与 WarpGate 原点和 Pixel Size 相同时，两者的光斑正好重合；想同步时给它们设相同的 `progress`。

## 实现

一个 canvas_item 着色器逐格计算（`p = 格子 + 0.5`）：`q = (p − 中心) / 半轴`，`g = |q|`，`g > 1` 透明。`w = sin(18g − 2P + sin(3a))`，`a` 为 `q` 的角度：`18g` 形成一圈圈椭圆，`−2P` 让波纹向外扩，`sin(3a)` 让波纹沿圆周起伏。

- 外圈深蓝，不透明度 **Deep Alpha**（0.5）；
- `g < 0.85` 且 `w > 0.25` 青蓝，**Cyan Alpha**（0.75）；
- `g < 0.55` 且 `w > 0.8` 浅蓝，**Light Alpha**（1.0）。

**提亮**：**Boost** 把每格的色级整级上移（深蓝 → 青蓝 → 浅蓝 → 骨白，超过骨白按骨白算），不透明度仍按原来那一圈取，再加 `Boost × Boost Alpha`（0.25），上限 1。WarpGate 传送时光斑的变化就是 Boost 2~3 级加上半轴放大到 (15.5, 4)，默认画布能装下。

**无缝循环**：`P = TAU × 本轮进度`，时间项只有 `−2P`，进度从 1 回到 0 时画面回到起点。

## 参数

- **Canvas**：画布格数和放大倍数。
- **Timing**：**Period** 一轮秒数，**Time Scale** 播放倍率，**Playing** 关闭后在编辑器里拖 **Preview Progress** 查看任意时刻。
- **Spot**：椭圆中心、半轴（格）、波纹疏密和提亮级数。
- **Opacity**：三圈的不透明度和每级提亮增加的不透明度。
- **Palette**：深蓝、青蓝、浅蓝、骨白（骨白只在提亮时出现），与 WarpGate 默认配色一致。颜色不带 alpha，不透明度统一由 Opacity 控制。
- **Editor Preview**：**Show Guides** 画出画布边框和光斑椭圆。

验证：`godot --path . --script res://scripts/verify_ground_light_spot.gd`（需要 GPU，不能 `--headless`）。脚本把只显示光斑的 WarpGate 和本组件逐像素比较（多个进度、Boost 0~3、传送时的半轴放大），检查进度 0 与 1 是否一致，截图保存在 `/tmp/ground_light_spot_*.png`。
