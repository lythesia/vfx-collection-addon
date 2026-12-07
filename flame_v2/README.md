# Flame V2：PNG 轮廓、四色火焰

打开 `demo.tscn`，按 **F6**。左侧是项目原来的 `flame/flame.tscn`（原场景的默认漂浮配置），中间是新的贴地火焰，右侧是新的漂浮火焰；上下分别显示 3 倍和原始像素尺寸。

- **Space**：暂停 / 继续。
- **S**：V2 切换白色 PNG 原形 / 火焰效果。
- **R**：从头播放。

## 场景与算法

- `flame_v2.tscn`：grounded，原始形状为等腰三角形，底部中心为原点。读取 PNG 的 alpha，计算每行不透明区间到左右边界的距离，再叠加两层有正负值的噪声。两层默认强度为 10 和 3，第二层采样倍率为 2。左右摆动随高度增大，底边保持固定。
- `flame_float.tscn`：float，原始形状为下圆上尖的水滴 / 笋形。使用独立 shader 和包含下缘的二维近似距离场。`base_value = 1 - distance / radius`，加上随高度增强的零均值噪声，结果小于 `Cut Threshold`（默认 0.76）时显示。上部轮廓和内部颜色一起受扰动，允许出现断开的火舌。这里的 float 指轮廓悬空，不包含整个节点上下移动的动画。

两个独立场景直接挂载同一个 `flame_v2.gd`，共享加载、播放、调色盘和低分辨率渲染代码，各自创建材质和 SubViewport。float 场景通过隐藏的 `_floating_shape = true` 固定选择自己的距离场和 shader，Inspector 不提供切换场景类型的模式开关。默认噪声复用项目已有的 `res://addons/vfx_collection/flame/noise.png`；单独迁移 V2 时需要一并带上或替换该引用。

不再通过 `flame_float.gd extends flame_v2.gd` 继承 `@tool` 脚本：实测 Godot 4.7.2 在给基类增加成员后，只重载基类时，派生实例可能继续使用旧成员布局并报 `Bad address index`，新建派生实例也可能失败。两个场景直接挂载公共脚本避免了这条触发路径。若从旧版本更新时编辑器已经报错，请保存需要保留的场景修改，再执行 **Project → Reload Current Project**，清除内存中的旧脚本和实例；无需删除 `.godot` 缓存。相关引擎问题见 [Godot #120374](https://github.com/godotengine/godot/issues/120374)。

实现以 `notes/让火焰烧起来 《五星地牢》开发日志04.srt` 为依据，并按实际预览反馈调整。两套 shader 现在共用 `advected_position()`，都向上流动：屏幕坐标 Y 向下，采样坐标使用 `p.y + time * speed`，因此可见纹理向上移动。两者默认 Flow Speed 都为 22 源像素/秒，Noise Size 不同，所以噪声块的大小不同。未取得视频画面，形态和默认参数是据字幕制作的版本，不是逐帧复刻。

## PNG 生成工作流

脚本只使用 Python 标准库，不需要 Pillow。项目根目录运行：

```sh
# 重建两个默认 PNG：32×52 形状，10px 运动留白。
python3 scripts/generate_flame_shapes.py

# 自定义贴地火焰，生成到新目录，不覆盖默认资源。
python3 scripts/generate_flame_shapes.py --kind grounded --width 48 --height 80 --padding 16 --output-dir flame_v2/textures/large

# 自定义漂浮火焰；belly 是从顶部算起的最宽处位置。
python3 scripts/generate_flame_shapes.py --kind float --width 40 --height 64 --padding 12 --belly 0.72 --output-dir flame_v2/textures/large
```

`Width / Height` 是形状包络尺寸，PNG 是白色、二值透明轮廓。贴地 PNG 只在左右和顶部留白，漂浮 PNG 四周留白。默认资源分别为 `52×62` 和 `52×72`；离散像素采样会让尖端、最宽行与几何包络相差不到约一个像素。输出目录相同时会覆盖对应名称的文件。

在场景根节点的 **Shape Texture** 中选择 PNG。可以自己画形状，RGB 不参与轮廓计算，alpha ≥ 0.5 为内部；PNG 必须有透明背景，建议关闭有损 / VRAM 压缩和 mipmaps。纹理改变或重新导入时重建距离场，不在每帧分析 PNG。距离场是运行时 / 编辑器内存中的 ImageTexture，不会额外生成必须管理的 PNG。

## 编辑器内调尺寸

Godot 本身可以用 `Image.create()` 创建图像并用 `save_png()` 写文件，也可以创建 `ImageTexture`，不受“不能按参数生成 PNG”的限制，见 [Image 官方文档](https://docs.godotengine.org/en/stable/classes/class_image.html)。本版本按离线 PNG 工作流实现，同时保留即时预览：

- **Render Size Px = (0, 0)**：使用 PNG 原始画布尺寸。
- **Render Size Px**：设置目标画布尺寸，立刻重新渲染同一份 PNG 轮廓，仍然每本地像素一个色块。单轴为 0 时该轴保持原尺寸。这个尺寸包含 PNG 的透明留白。
- **Node2D → Scale**：放大已有像素，推荐整数倍；不会增加轮廓的像素细节。
- 改变原始轮廓几何，例如水滴最宽处位置、留白比例或三角形高度，请重新运行生成器。渲染尺寸只是重采样，不能恢复小 PNG 本来没有的几何细节。

原点固定在 PNG 不透明包络的底部中心，调整渲染尺寸时仍对齐此处。浮焰侵蚀后实际底部可以略高于原点。噪声尺度、摆幅、色带深度均以源 PNG 像素计，改变 Render Size 会一起缩放；重新生成更大的 PNG 后，可能需要相应调整这些参数。

## 调色与预览

**Palette** 固定四格：`0 暗边 → 1 主体 → 2 热区 → 3 亮芯`。默认颜色依次变亮，缺少格数时补默认值、多余时截断。自定义颜色不会自动排序；颜色 alpha 不参与着色，整体透明度用 **Opacity**。

**Band Depths** 的 x/y/z 分别是进入主体、热区、亮芯所需的轮廓深度，shader 使用递增阈值。**Hot Height** 默认 0.70，热区只出现在下方 70%；**Core Height** 默认 0.35，亮芯只出现在下方 35%。深度和高度两个条件同时满足才会使用对应色阶。

两套 shader 在基础两层噪声之外，共用第三层 **Breakup** 侵蚀采样。它采用横向较宽、纵向较短的噪声单元，将噪声峰值转换成向上流动的缺口，从同一份轮廓密度中减去，所以既能切断火舌，也能分开内部热区；不是额外叠一层透明遮罩。底部 8% 不受这层影响，向上逐渐增强，到高度 70% 达到完整强度。

- **Breakup Strength** 默认 11，单位是源 PNG 像素的轮廓深度；越大越容易切断，0 关闭第三层。过大会让火焰变成零散小块。
- **Breakup Size Px** 默认 `(128, 96)`，表示整张噪声贴图覆盖的源像素尺寸，不是单个缺口的宽高。减小 Y 会增加纵向缺口密度；增大 X 会让缺口横向延伸，更容易切断火舌。过小的尺寸容易产生细碎噪点。
- **Noise Size Px / Broad Strength / Fine Strength** 控制原来的粗细两层，继续负责轮廓起伏。所有层使用同一向上平移坐标，然后再按各自尺度采样，不会因为采样倍率不同而改变运动方向或源像素流速。

左右摇动在 `flame_common.gdshaderinc` 的 `warped_position()` 中：`p.x -= sin(time * sway_speed - height * 4.5) * sway * height * height`。**Sway** 控制顶端幅度（grounded 默认 3 源像素，float 为 2），**Sway Speed** 控制角速度；高度平方让底部几乎不动、上部摆动明显。此函数也通过 **Height Pulse** 控制尖端高度起伏。这次噪声调整没有修改该函数或摇动参数。

**Show Source** 显示未经扰动的 PNG 白色原形。**Preview Playing / Preview Time** 控制编辑器播放或静帧预览；**Playing** 控制游戏内播放，`pause()` 冻结、`play()` 从头重播。动画默认 16fps，shader 不依赖全局 TIME。**Noise Offset / Phase Offset** 可用于错开多个实例。

两个场景都带有可选的 `Sparks` 子节点（原生 **GPUParticles2D**）。打开根节点 **Sparks Enabled** 即可启用；独立场景默认关闭，demo 的 grounded 打开。预设 7 个粒子、向上速度 17–28、寿命 1.3s，后半程淡出，颜色跟随调色盘第三格。粒子发射框和位置是独立预设，改变 Render Size 后可在子节点调整。粒子位置由 Godot 原生系统更新，不保证和火焰主体一样严格对齐每个屏幕像素。配置参考 [GPUParticles2D 文档](https://docs.godotengine.org/en/stable/classes/class_gpuparticles2d.html)。

## 验证

```sh
godot --headless --path . --log-file /tmp/flame-v2-smoke.log res://addons/vfx_collection/flame_v2/demo.tscn --quit-after 5

# 在内存里反复新增 / 删除两个成员，检查热重载中的新旧实例。
godot --headless --path . --log-file /tmp/flame-v2-reload.log --script res://scripts/verify_flame_v2_reload.gd

# 需要图形环境；headless 无法验证 shader 的真实渲染结果。
godot --path . --log-file /tmp/flame-v2-gpu.log --script res://scripts/verify_flame_v2.gd
```

GPU 检查原形 alpha 与 PNG 逐像素一致、64 个采样帧的四色 / 二值 alpha / 高度限制 / 动画变化、贴地底边固定、漂浮边缘留白，以及暂停、修改尺寸和实例隔离。还分别统计两种火焰的全体可见像素、热区与亮芯并集的连通区域：采用 8 邻接，斜角相接仍算连通；独立区域至少 3 像素才计为断开，避免把单像素噪点当成火舌。检查输出 `/tmp/flame-v2-demo.png` 和 `/tmp/flame-v2-filmstrip.png`。

热重载检查不修改磁盘上的脚本：连续 3 轮新增 / 移除成员（共 6 次 reload），检查已有与新建的 grounded / float 实例、对应 shader、时钟字段、Inspector 参数保留，以及内部渲染节点没有重复创建。
