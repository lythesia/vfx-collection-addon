# 像素火焰：贴地、漂浮与正面覆盖

Godot 4.7，两个可独立实例化的 `@tool` 场景：

- `flame.tscn`：统一的火焰主体，根节点名为 `Flame`，默认 `z_index = 0`、**Base Profile = Floating**，底部闭合且随流动噪声变化，适合怪物、灵魂等特效。切换为 **Grounded** 即得到平底贴地火焰，适合地面、燃烧建筑等。不包含节点上下漂浮的位移动画。
- `flame_front.tscn`：局部、间歇的半透明正面覆盖，默认 `z_index = 2`、`Opacity = 0.4`。

打开 `demo.tscn` 按 F6，可对比贴地火焰、漂浮火焰、覆盖在占位物上的正面火焰、两层与占位物的组合。前两项都是 `flame.tscn` 的实例，只设置了不同的 Base Profile；组合示例显式使用 Grounded。按空格或点击 Flash 演示火焰短闪；灰色符文块只是展示遮挡关系的占位物，不是骷髅素材。

打开 `flash_demo.tscn` 按 F6 专门查看闪光：左侧为原色对照，中间自动循环短闪，右侧持续保持闪光峰值，便于观察暗边仍保留颜色、主体和亮芯变白。按空格或点击 Flash 可立即重播；关闭 Auto repeat 可只手动触发。根节点的 Hold Duration、Fade Duration、Repeat Interval 分别控制峰值停留、恢复时长和触发间隔。连续手动触发会终止上一个 Tween 后重播，避免动画叠加。

## 组合

实例化 `flame.tscn` 并选择 Base Profile，与正面覆盖场景和你的主体图像放在同一个 `Node2D` 下；对齐底部中心，使用相同的整数缩放。主体图像设为 `z_index = 1`。两个火焰根节点的 **Ordering → Z Index** 就是各层的层级参数。

正面覆盖也支持 **Base Profile**。与漂浮火焰配对时，把正面覆盖的 Base Profile 设为 Floating，并同步 Size Px、Base Width Px、Bottom Depth Px、Bottom Turbulence 等形态参数；原正面覆盖场景的默认设置保持不变。

三个节点应处于同一个 CanvasLayer，并注意父节点的相对 Z 值。每个火焰实例独立输出自己的 Sprite2D，没有把前后层合成在一张纹理中，因此外部主体可以插在两者之间。单独使用任意一层也不依赖另一层存在。

两个场景共用脚本、shader 和噪声 PNG，各自创建独立材质。修改一个实例不会改变其他实例；如果想让两层共同换色、改变尺寸或短闪，由组合场景同步设置。相同的形态、噪声参数和播放时间可保持火焰运动相关；需要严格同步时，对两层同一帧调用 `play()`。

## 尺寸与形态

- **Size Px**：最大绘制范围，单位为本地像素，默认 `32 × 48`。每个渲染像素对应一个本地单位。火焰高度会起伏，不保证每帧填满范围。
- **Base Profile**：在同一个场景中切换形态。Grounded 保留平底；Floating 用下半椭圆作为底部的最大包络，再用流动噪声扰动其轮廓及色带。Grounded 模式隐藏并停用 Bottom Depth Px、Bottom Turbulence，但保留它们的值；切回 Floating 后恢复使用。Base Width Px 在两种模式下始终可调。
- **Base Width Px**：底部全宽，默认 28px；漂浮模式下指圆弧底部上沿（椭圆赤道）的全宽，最下端自然收拢。绘制时不会超过 Size Px 的宽度。
- **Bottom Depth Px**：仅漂浮模式显示，控制圆弧底部的高度，默认 12px；越大底部越深圆，越小越扁。有效值不超过可用高度的一半，最下方留一行透明像素。下部的暗边、主体和亮芯一起闭合，不是仅用透明遮罩剪掉平底。
- **Bottom Turbulence**：仅漂浮模式显示，默认 0.8。与上方共享持续向上流动的噪声，越大底部轮廓和色带起伏越明显；0 恢复静态圆弧底部，也受总 Turbulence 控制。扰动在最大包络内变化，并向上平滑衔接，避免底部越界裁切或出现固定的接缝。
- **Top Taper**：0 不收窄两侧，1 向顶部完全收尖。高度方向仍有消隐约束，不会成为无限长的火柱。
- **Taper Curve**：越大越早收窄；越小越接近上方才明显收缩。
- **Turbulence**：噪声扰动强度；0 可检查未扰动的基底形状。

原点位于底部中心；改变高度不会移动底部。奇数宽度向整像素网格取整，中心最多偏半个本地像素。以根节点的整数 Scale 放大显示；修改 Size Px 才是在改变火焰造型所占的像素数。旋转和非整数缩放仍可能改变屏幕上的像素栅格。

## 调色板与短闪

**Palette** 固定三个条目：索引 0 暗边、1 主体、2 亮芯。缺少条目时补默认色，多余条目截断，颜色 Alpha 不参与着色。主体使用三档硬切色；正面覆盖与背景透明混合后，屏幕上自然会出现额外颜色。

**Rim Threshold** 控制密度场中的暗边宽度，并非恒定像素厚度的描边。

**Core Size** 控制亮芯的大小，默认 0.52：越大亮芯越大，0 完全关闭亮芯，1 扩展到保留暗边后的最大范围。它只调整三色分区，不改变透明度或火焰外轮廓；不是宽高像素值，也不是精确的面积占比。

具体判定是：密度超过 `max(1 - core_size, rim_threshold + 0.01)` 的可见区域使用亮芯色，其余按主体/暗边着色。旧版本的 `Core Threshold` 与它方向相反，默认阈值 0.48 对应现在的 Core Size 0.52；原保存字段 `core_threshold` 仍然保留，加载已有场景不会丢失这个设置。底部噪声也参与密度计算，因此焰芯下缘会一起流动。

**Flash Strength** 为 0–1；按 **Flash Weights** 的 x/y/z 分别驱动暗边、主体、亮芯向 **Flash Color** 混合。默认权重 `(0.15, 1, 1)`，闪光峰值时主体与亮芯变白、暗边只稍微提亮。闪光不改变形状或透明度，不对外部物体做任何处理。

在外部组合脚本中触发一次短闪，例如：

```gdscript
func flash_flames() -> void:
    var tween := create_tween().set_parallel(true)
    for flame in [$Flame, $FlameFront]:
        flame.flash_strength = 1.0
        tween.tween_property(flame, "flash_strength", 0.0, 0.24)
```

如果允许重复触发，应先终止上次的闪光 Tween，避免多个 Tween 同时写同一属性；可参考 `demo.gd`。上冲、回弹、吸收轨迹由外部父节点管理。

## 正面覆盖

`flame_front.tscn` 启用 **Front Overlay**，在完整火焰的形状内额外裁出流动斑块，而非简单地复制整个主体并降低透明度。

- **Opacity**：整层透明度，在输出 Sprite2D 上只应用一次。
- **Coverage Center**：覆盖椭圆的中心，使用绘制范围的归一化坐标，左上 `(0, 0)`、右下 `(1, 1)`。
- **Coverage Size**：覆盖椭圆宽高占绘制范围的比例；任一分量为 0 时隐藏覆盖。
- **Coverage Threshold**：越大越稀疏、越少出现；1 完全隐藏覆盖。
- 使用根节点 **Visible** 可以独立开关任意一层。

低透明度和局部覆盖有助于保留主体可读性，但不会识别眼窝、鼻孔或牙缝。若必须完全避开这些位置，后续需要主体相关的保护遮罩或最终细节层。背面火焰也会透过主体图像中真正透明的孔洞。

## 噪声与动画

所有实例默认读取预先烘焙的 `noise.png`，运行时不生成噪声。该纹理由 Godot `FastNoiseLite` / `NoiseTexture2D` 生成，为 256×256 可平铺灰度图。shader 平滑采样噪声，再在独立低分辨率 SubViewport 中生成二值透明、三色的火焰，最后以最近邻显示。噪声无需使用最近邻采样。

- **Noise Size Px**：一整张噪声贴图占用的本地像素尺寸；越小细节越密。
- **Noise Offset / Phase Offset**：不同实例的空间偏移和时间偏移，避免多个火焰完全相同。默认不自动随机化，便于配对和复现。
- **Rise Speed**：噪声向上运动的像素速度。
- **Animation Fps**：火焰运动的时间采样率，默认 16；闪光强度可以独立逐帧更新。
- **Playing**：游戏内播放开关；关闭时保留当前帧。
- **Preview Playing / Preview Time**：编辑器播放或按秒查看静帧；静止时修改形态、颜色、闪光也会刷新。
- `play()` 从头播放；`pause()` 冻结当前帧。动画使用脚本累计时间，随场景暂停，不依赖 shader 的全局 `TIME`。

可选：修改 `bake_noise.gd` 的种子等参数后重新烘焙，命令会覆盖共享 PNG（无需在游戏中执行）：

```sh
godot --headless --path . --script res://addons/vfx_collection/flame/bake_noise.gd
```

生成器的无缝选项与异步完成方式参考 [Godot NoiseTexture2D 文档](https://docs.godotengine.org/en/4.7/classes/class_noisetexture2d.html)。

## 范围

实现参考字幕中的“向上流动噪声 → 底部宽度与顶部收缩 → 暗边/主体/亮芯 → 小范围正面覆盖 → 短闪”。它是可调的通用火焰实现，不包含骷髅素材、主体轮廓自动包裹、骨头受光、吸收运动或轨迹；未添加 tests。
