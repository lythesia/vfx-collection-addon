# 像素光带 Light Stripe

独立的 Godot 4.7 `@tool` 特效，只包含光带。参考项目 `notes/` 下《一条灵魂光带是怎么做出来的》字幕中的二次贝塞尔路线、弧长推进、带状网格、三色着色和终点吸收。不包含灵魂角色、粒子爆发或背景素材。

## Demo

打开 `res://addons/vfx_collection/light_stripe/demo.tscn`，按 **F6**：

- 拖动 A / C 两个十字，实时改变起点和终点。
- 右侧滑条调整弯曲、平均速度、ease-in 强度、匀速混合比例、长度、全宽、尾部收细。
- **Flip Y** 切换向上 / 向下；**Palette** 切换三组配色。
- **Replay / 空格** 重播，**Pause / P** 暂停与继续；**Scrub** 拖动查看完整生命周期。
- **Path** 开关辅助路径。端点十字和面板仅属于 demo。

## 放进游戏

实例化 `light_stripe.tscn`，选中根节点调参。展开 **Start / End** 两个 `Marker2D` 并移动它们；实例中可以启用「可编辑子节点」。也可以将 **Start Marker / End Marker** 指向其他 `Node2D`，脚本会转换到光带的本地坐标。节点移动时实时重建路径，当前光带会跟着新路线变形。

默认只在编辑器预览，游戏内由 `play()` 触发。需要自动播放时勾选 **Autoplay**，重复播放再勾选 **Loop**。每个实例拥有独立的网格和材质。

```gdscript
@onready var light_stripe: LightStripe = $LightStripe

func emit_stripe(from: Vector2, to: Vector2) -> void:
    $LightStripe/Start.global_position = from
    $LightStripe/End.global_position = to
    light_stripe.play()
```

`pause()` 保留当前帧，`resume()` 继续，`stop()` 清空，`seek(0.0 ~ 1.0)` 定位并暂停。`finished` 在尾部完全消失时发出，循环模式每轮发出一次。需要一次性实例时，可关闭 Loop 并将 `finished` 连接到 `queue_free()`。

## 参数

所有距离使用根节点本地单位，默认 1 单位 = 1 像素。缩放根节点会同时缩放外观与屏幕移动速度。

- **Control Position**：二次贝塞尔控制点 B 在线段 A→C 上的基准比例。
- **Control Offset X / Bend Height**：在该基准上附加 X / Y 偏移。`B = lerp(A, C, Control Position) + Vector2(Control Offset X, Bend Height)`。Godot 本地 Y 正方向向下，所以 **Bend Height < 0 向上，> 0 向下，= 0 无垂直偏移**。旋转根节点后，弯曲方向也随根节点旋转。B 是控制点，曲线通常不经过 B；端点等高时曲线最大垂直偏移约为 Bend Height 的一半。
- **Speed**：平均速度，像素/秒，总时长 = (路径长 + Stripe Length) / Speed。用累计弧长查找位置，避免直接插值贝塞尔 t 带来的速度不均。
- **Flight Ease / Linear Blend**：位移曲线 `head = 总距离 × lerp(ease(u, Flight Ease), u, Linear Blend)`，`u = t / 总时长`，只影响快慢分布，不改变总时长。`ease()` 为 Godot 内置函数：1 匀速，> 1 为 ease-in `u^c`（2 二次、3 三次），0 ~ 1 为 ease-out，< 0 为 ease-in-out。纯 ease-in 从静止起步；Linear Blend 把起步速度抬到 `Blend × 平均速度`，终速为 `(Blend + (1 - Blend) × c) × 平均速度`。
- **Stripe Length**：头部后方保留的固定路径长度。刚出生逐渐长出，抵达终点后逐渐缩短；允许长于整条路径。
- **Stripe Width**：最大全宽。头尾收口后实际最宽处可能稍小。
- **Tail Taper Power**：沿头→尾的宽度倍率为 `(1 - age)^power`。越大越早收细；越小主体越饱满、越靠近尾端才明显收尖。这是沿带子的收细速率，不是秒数。
- **Head Rounding Length**：头部短距离圆钝收口；**Absorption Length**：终点附近收口的距离，0 关闭。
- **Head Color / Body Color / Tail Color**：头部、主体、尾部三色；默认不透明硬切色，无模糊渐变。**Head / Tail Color Fraction** 控制头尾颜色所占的长度比例，剩余为主体。Alpha 可调，但透明混合后屏幕上会产生额外颜色。
- **Tail Dissolve**：尾尖少量断续像素的强度，0 关闭。
- **Pixel Size**：一个低分辨率像素对应的本地单位，越大像素越粗；**Animation Fps**：运动显示的采样率。
- **Preview Playing**：编辑器循环预览。关闭后用 **Preview Progress** 查看静帧；**Show Path Guide** 显示曲线和 B 控制点辅助线，仅编辑器可见。

形状使用带状三角网格，在透明低分辨率 `SubViewport` 中绘制，再由最近邻 `Sprite2D` 显示。画布随路径自动包围，网格不进行屏幕抗锯齿；建议保持整数缩放。没有添加 tests，提供运行 demo。极端短折返路径配合过大宽度可能使带子重叠，建议宽度远小于转弯半径。

参考：[原视频](https://www.bilibili.com/video/BV1x4hk6CE7S)、[Godot SubViewport 文档](https://docs.godotengine.org/en/stable/classes/class_subviewport.html)。
