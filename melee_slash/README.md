# 像素斩击：圆弧、椭圆与新月

Godot 4.7，`@tool`、Node2D。实例化 `melee_slash.tscn` 并调用 `play()`。
打开 `demo.tscn` 按 F6，可同时对比 A/B/H 圆弧、扁长椭圆斩击和双尖新月斩击。

## 独立新月斩击

`crescent_slash.tscn` 使用独立的 `CrescentSlash` 工具脚本和 `crescent_palette.gdshader`。
与普通斩击共用 `play()` / `stop()` / `finished` 的调用方式，支持编辑器播放、暂停拖动进度以及参数即时更新。

椭圆是固定的**外缘**，head / tail 沿角度前进，决定每一帧的可见区间。
内缘在归一化圆中径向收缩，再拉伸、旋转为椭圆；收缩比例小于 1，不穿过中心。
这不是法线方向的等厚偏移，因此厚度不是恒定的垂直像素距离。
每帧还会检查内缘全部相邻线段的转向：如果请求的厚度使某处向相反方向弯曲，会统一降低该帧的收缩倍率。约束在归一化圆中求解，椭圆拉伸和旋转保持转向符号，因此支持扁椭圆和反向挥砍。
实现对每个转折求出厚度倍率对应的二次式，取首次触及限制的最小正根，并保留少量向外弯曲余量；不是只检查是否越过两端连线。
代价是短弧阶段可能明显变细、部分位置不足一个像素。Width Ratio 是请求的上限，达到曲率限制后继续调大不会继续增厚。

宽度分为两层控制：

- **Width Ratio**：最大径向收缩比例，默认 0.55；不是像素宽度。例如 0.5 表示最多收缩到局部半径的一半；实际还受内缘弯曲方向约束。
- **Width Peak Position**：head 到达整段角度行程的哪个位置时最宽，默认 0.65。手动对齐想强调的转弯处，不自动绑定曲率。
- **Start Width Ratio / End Width Ratio**：开始与结束时相对于最大宽度的倍率，默认均为 0.15。平滑增宽至峰值，再逐渐变窄。
- **Tip Power**：当前条带两端收尖的形状，默认 1；越大两端越细长。收尖按 tail 到 head 的实际近似弧长比例计算，二者宽度始终为 0。
- **Trail Length**：拖尾寿命 / 挥砍时间，默认 0.5，决定角度窗口长度。刚出现和最后消失时，窗口缩短也会带动整体收窄，避免末帧突然消失。

`Duration` 包含挥砍和拖尾消失：挥砍时间 = Duration / (1 + Trail Length)。
椭圆的中心、长短轴、旋转、起始角、正负扫过角度可独立配置；正值顺时针，负值逆时针。
`Palette` 支持 1–5 色，从内缘的暗色到外缘的亮色；颜色只由横向位置决定，与拖尾年龄无关。
像素渲染仍使用低分辨率 SubViewport 和最近邻放大；改变椭圆比例不拉伸像素网格。

```gdscript
@onready var crescent: CrescentSlash = $CrescentSlash

func attack() -> void:
    crescent.play()
```

打开 `demo.tscn`，右侧 **03 CRESCENT** 是新方案；示例使用 1.2 秒播放速度便于观察。
单独打开 `crescent_slash.tscn`，关闭 **Preview Playing** 后调节 **Preview Progress** 可检查各阶段轮廓。

```sh
godot --headless --path . --log-file /tmp/crescent-test.log --script res://addons/vfx_collection/melee_slash/tests/verify_crescent.gd
godot --headless --editor --path . --log-file /tmp/crescent-editor-test.log --script res://addons/vfx_collection/melee_slash/tests/verify_crescent.gd
```

测试覆盖早期内缘凹陷回归、全内缘同向弯曲、不同收尖强度与采样密度、双端闭合、固定外缘、极扁椭圆/最大厚度下的三角形朝向、反向轨迹、宽度峰值、弧长收尖、视口范围、播放生命周期与编辑器保存重载。

## 普通斩击的两种轨迹模式

根节点 **Path → Path Model** 选择模型。Inspector 只显示当前模型适用的参数；切换模型会保留另一套参数。

### Endpoint Arc：方便指定起终点的圆弧

- **Start Point / End Point**：中心线的起点 A、终点 B，本地坐标。
- **Arc Height**：曲线中点相对 AB 中点的垂直偏移（弓高）。0 为直线。A 在左、B 在右时，正值向下、负值向上。
- 可以在场景树选中 **Start / End / Bend** 标记拖动。Bend 会投影到 AB 的中垂线上。
- 实例的子标记需要启用 Editable Children 才能编辑；也可以直接修改根节点参数。
- 这一模型确定的是圆弧，不能独立设置长短轴。A、B 重合时不生成网格。

### Ellipse：扁长、端点接近的斩击

- **Ellipse Center**：椭圆中心，本地坐标。
- **Ellipse Radius**：未旋转时的水平半径。
- **Ellipse Aspect Ratio**：高度 / 宽度，例如 0.22 是很扁的椭圆，1 是正圆。
- **Ellipse Rotation Degrees**：椭圆自身的旋转。
- **Ellipse Start Angle Degrees**：起始参数角，0 度位于椭圆右端。
- **Ellipse Sweep Degrees**：扫过角度，正值顺时针，负值逆时针；±360 为完整一圈，0 不绘制。

示例：Radius = 60、Aspect Ratio = 0.22、Start Angle = 10、Sweep = 340。
轨迹约 120×26.4 本地单位，起终点相距约 4.6 单位，但仍保留几乎整圈椭圆。

这里高宽比只改变路径，不会像缩放整个 Sprite 那样把带宽和像素也一起压扁。
Ellipse 模式使用角度推进，和原椭圆实现一致；前端经过长轴和短轴附近时实际线速度不同。
高亮和前端收窄长度通过缓存的近似弧长计算，单位仍是本地像素。
此模式通过 Inspector 调参；A/B/H 的 Start、End、Bend 标记隐藏，防止误以为它们仍在控制椭圆。

## 宽度、前端和拖尾

只保留 **Simple 简单收窄**，无尖锐或双尖模式，也没有新增突刺专用效果。

- **Band Width**：总厚度，中心线两侧各展开一半。圆弧/椭圆急弯处会限制宽度，避免内侧偏移穿过曲率中心。
- **Front Tip Length**：前端轻微收窄区域的长度；前端保留 80% 厚度，不闭合成点。
- **Trail Length**：拖尾寿命 / 挥砍时间。Ellipse 模式下对应保留最近的一段角度轨迹，不是固定世界距离。
- **Taper Power**：轨迹变旧后的收窄程度。尾部只依靠年龄收窄，不再叠加人为双尖轮廓。
- **Outer Line Enabled / Gap / Width**：外侧细线的开关、间隙和宽度。
- **Leading Edge Enabled / Length**：前端亮边开关和覆盖长度。亮边在主体轮廓内部，挥砍结束时撤去。

## 预览与播放

关闭 **Editor Preview → Preview Playing** 后，拖动 **Preview Progress** 查看任意阶段；Replay 恢复播放。
**Show Path Guide** 显示编辑器轨迹辅助线，不进入游戏画面。
修改路径、颜色、宽度等参数会立即更新暂停或播放中的预览。

- **Palette**：1–5 色，按从暗到亮排列；空数组恢复默认，多余颜色截断，忽略 Alpha。
- **Duration**：挥砍加收尾的总时间。挥砍时间 = Duration / (1 + Trail Length)。
- **Animation Fps**：动画采样帧率。
- **Pixel Size**：每个渲染像素占多少本地单位；1 与普通 1px 素材对应。最终使用整数倍缩放保持像素块均匀。
- **Autoplay / Loop / Loop Delay**：运行时自动播放、循环和轮次间隔。

```gdscript
@onready var slash: MeleeSlash = $MeleeSlash

func attack() -> void:
    slash.path_model = MeleeSlash.PathModel.ELLIPSE
    slash.ellipse_radius = 60
    slash.ellipse_aspect_ratio = 0.22
    slash.ellipse_start_angle_degrees = 10
    slash.ellipse_sweep_degrees = 340
    slash.play()
```

`stop()` 清空；`finished` 在整轮结束时发出。节点原点是旋转/缩放枢轴。
主场景保留之前设置的 5 秒时长；demo 单独使用 1.2 秒。

## 实现与验证

三角形网格、离散调色盘 Shader、低分辨率 SubViewport、最近邻 Sprite2D。
椭圆使用真实曲线法线，视口覆盖旋转后的椭圆范围及弧带余量；近闭合/完整一圈不会按 A/B 重合误判成空路径。

```sh
godot --headless --path . --log-file /tmp/slash-test.log --script res://addons/vfx_collection/melee_slash/tests/verify_slash.gd
godot --headless --editor --path . --log-file /tmp/slash-editor-test.log --script res://addons/vfx_collection/melee_slash/tests/verify_editor.gd
```

覆盖圆弧/直线与椭圆位置、正反方向、法线、近闭合轨迹、极端高宽比、网格范围、播放生命周期，以及编辑器参数更新、模式切换和保存重载。
图形环境可额外去掉 `--headless`、添加 `--rendering-method gl_compatibility`，运行 `verify_slash.gd` 检查 GPU 调色盘和透明度。
