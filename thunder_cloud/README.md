# 像素雷云 Thunder Cloud

独立的 Godot 4.7 `@tool` 特效。参考 `notes/` 下《从几个椭圆到雷击乌云》字幕：几个椭圆叠出云团轮廓，平滑单纯形噪声（OpenSimplex2S）扰动边缘，按明暗编号上色，再接入 `lightning/` 的落雷实现云内放电。

## Demo

打开 `res://addons/vfx_collection/thunder_cloud/demo.tscn`，按 **F6**：

- 默认自动随机放电。点击场地把骷髅（落点）移到该位置并放电；**右键点云团**从该云团放电；**Strike / 空格** 单次放电，**Burst / B** 连续放电 3 次（每次换云内起点，落点不动），**Slow / S** 0.1 倍慢放。
- 右侧滑条调整噪声扰动、暗部分界线、漂移速度和放电影响范围；**Layout** 换随机种子并重新生成云团子节点（只影响本次运行），**Tree** 切换树状落雷。

## 放进游戏

实例化 `thunder_cloud.tscn`，节点原点位于画布中心。把 **Lightning** 指向一个 `lightning.tscn` 实例、**Strike Target** 指向落点，然后调用 `discharge()`（或打开 **Auto Discharge**）。闪电节点要排在雷云**前面**（先绘制），这样乌云会盖住闪电根部，看起来是从云里劈出来的。

```gdscript
@onready var cloud: ThunderCloud = $ThunderCloud

func strike(count := 1) -> void:
    cloud.discharge(count)
```

**选择起点云团**（选中云团后，在它的中下部随机取一点）：

- `discharge(count, sources)`：`sources` 传一块 CloudPuff 就固定从它放电，传多块则每次在其中随机；`discharge_from(puff)` 是单块的简写。
- 不传 `sources` 时，从勾选了 **Discharge Source** 的云团中随机（编辑器里中心画蓝色菱形标记）；一块都没勾选时，从打开暗部的前排云团中随机。
- `get_puff_at(global_point)` 返回该位置最前排的云团，可用于点选。Demo 里右键点云团即从它放电。

```gdscript
cloud.discharge_from($ThunderCloud/Puff3)
cloud.discharge(3, [$ThunderCloud/Puff1, $ThunderCloud/Puff4])  # 连放 3 次，每次在两块中随机
```

`discharge_started(start, target, puff)` 在每次放电开始时发出（全局坐标；`puff` 为起点云团，随机布局时为 null），`struck` 在闪电命中时发出，可接镜头震动。不连接闪电时只播放云内闪光。

## 实现

**两步渲染**：`cloud_state.gdshader` 在 `Canvas Size` 格的 SubViewport 上逐格计算，输出「云团编号 + 明暗编号」；`cloud_display.gdshader` 读取后选调色板颜色并叠加放电提亮，Sprite2D 以最近邻放大 **Pixel Size** 倍。

**椭圆判断**：`p = cell + 0.5` 是格子中心，`q = (p - center) / radius`，`dot(q, q) <= 1` 即在椭圆内。`radius` 是 `vec2`，分量是横向和纵向的**半轴**（中心到左右边缘、上下边缘的距离，不是长短轴的全长，也不区分哪个更长）。除以它相当于把椭圆横纵分别缩放成单位圆，所以之后的 `q` 都是「以该云团半径为单位」的相对坐标：中心为 0，边缘为 ±1。暗部分界线、亮部椭圆都在这个坐标系里定义，所以大小不同的云团可以共用同一套比例参数。云团有旋转时，先把 `p - center` 反向旋转再相除。

**噪声扰动**：每格取两次噪声（不同种子），`warp = (noise_A, noise_B) * 0.85`，分别控制左右和上下的偏移（单位为格），判断位置改为 `q = (p - center + warp) / radius`。偏移不到一格，所以只有边缘附近的格子会被填上或挖掉。噪声是 `opensimplex2s.gdshaderinc` 中移植的 OpenSimplex2S 2D，用整数哈希代替置换表。

**明暗编号**（1 暗部、2 主体、3 亮部）：

- 云内默认为 2。
- 暗部只作用于打开 **Has Shadow** 的前排云团：`edge = 0.57 + sin(q.x * 3.2 + phase) * 0.11 - q.x * 0.12`，`q.y > edge` 时为 1。`q.y` 在云团内取值 −1（顶）到 1（底），0.57 即分界线在中心下方 57% 纵向半径处，正弦让它起伏，`- q.x * 0.12` 让它向右上倾斜。
- 亮部：椭圆 A（中心 `(-0.15, -0.42)`，半径 `(0.65, 0.68)`）内、且不在更扁的椭圆 B（中心 `(0.23, -0.04)`，半径 `(0.6, 0.43)`）内时为 3。B 切掉 A 的右下方，留下沿云团左上边缘弯曲的亮带。移动 B 改变切口位置，缩放 B 控制亮带厚薄。

**遮挡**：Puffs 越靠后越在前排；着色器从前往后检查，找到第一块包含当前格的云团就停止，记录它的编号和明暗编号。

**布局**：云团是 ThunderCloud 的直接子节点 `CloudPuff`（继承 `Marker2D`），可以在 2D 视图里点选十字标记直接拖动：

- **位置** = 椭圆中心，**旋转** = 椭圆旋转，**Radius × Scale** = 横向 / 纵向半轴，全部用本地坐标。可以用缩放工具拖大小，调好后点 **Bake Scale** 把缩放并入 Radius。
- **子节点顺序 = 前后顺序**，越靠下越在前排；隐藏的节点不参与绘制，最多 16 块。
- **Has Shadow** 打开底部暗部（前排用），**Phase** 错开漂移节奏和分界线起伏。选中 ThunderCloud 且 **Show Guides** 打开时，每块会画出椭圆轮廓（前排橙色、后排蓝色）。
- 没有 CloudPuff 子节点时，按 **Layout Seed** 随机摆放（单位为格）：后排 **Back Count** 块高低错落的椭圆决定顶部轮廓，前排 **Front Count** 块更宽更扁的椭圆压在下方并打开暗部，两端小、中间大。**Bake Layout** 把随机布局生成为子节点（会替换已有的 CloudPuff 子节点，无法撤销），之后可以逐块拖动。

**翻滚**：每块云团按各自相位小幅漂移（**Drift Amplitude**），宽窄（**Breathe**）、旋转（**Wobble**）和亮部位置（**Highlight Sway**）轻微变化，噪声采样位置按 **Noise Velocity** 缓慢移动。幅度都很小，整体不会散开。

**放电**：一次放电共用一个云内起点（随机取前排云团的中下部）和触发时刻：

1. 云内预亮 **Pre Flash Duration** 秒，强度为 **Pre Flash Strength**。
2. 把闪电的 Start 移到起点、End 移到落点并播放；收到 `struck`（命中）时满亮，保持 **Flash Hold** 秒，再在 **Flash Fade** 秒内消退，与闪电余光大致同时结束。
3. 显示着色器通过云团编号找到对应云团：起点云团固定满亮；其他云团计算放电点到其中心的距离（以该云团半径为单位），1 倍半径内满亮，到 **Flash Reach** 倍半径时为 0。**Flash Reach = 1** 时只有起点云团发亮（起点云团被前排挡住的部分不显示，所以只有露出来的部分会亮）。再按明暗编号提升 **Flash Boost** 级调色板：暗 → 主体 → 亮 → 浅蓝 → 骨白，默认暗部只升一级，主体和亮部升两级，所以满亮时亮部变成骨白。

## 参数

- **Canvas**：画布格数与 **Pixel Size**。画布要比云大一圈，留出噪声和漂移的余量；拖出画布范围的部分会被裁掉。CloudPuff 用本地坐标，改 Pixel Size 只改变像素颗粒的粗细，云的大小不变（但 Canvas Size 是格数，要相应调整）。
- **Noise**：**Warp Amount** 为偏移上限（格），**Noise Scale** 为每格对应的噪声坐标（越大越碎）。
- **Shading**：上面几条公式里的常数，均按云团半径取比例。
- **Palette**：暗部 / 主体 / 亮部，以及放电用的浅蓝和骨白（与 Lightning 默认配色一致）。
- **Discharge**：**Burst Count** / **Burst Interval** 为一次 `discharge()` 连续放电的次数和间隔；**Time Scale** 只作用于雷云，慢放时要同时设置 Lightning 的 Time Scale。
- **Editor Preview**：**Show Guides** 显示画布边框和各云团椭圆（前排橙色、后排蓝色）；子节点画的是未加漂移的原始椭圆；**Discharge** 按钮在编辑器里只预览云内闪光，不移动闪电。

验证：`godot --path . --script res://scripts/verify_thunder_cloud.gd`（需要 GPU，不能 `--headless`），截图保存在 `/tmp/thunder_cloud_*.png`。

参考：[原视频](https://www.bilibili.com/video/BV1bCYc6BE1b)。
