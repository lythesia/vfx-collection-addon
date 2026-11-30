# Warp Effect

角色进入 `warp_gate` 的传送效果。打开 `warp_effect/demo.tscn` 运行：

- `T` / Warp：两个角色分别走进 5 倍和 2 倍的门
- `R` / Reset：角色立即回到原位（门恢复后也会自动回来）
- `G`：占位精灵在像素骑士和 16×16 的 Godot 图标之间切换
- `S`：0.25 倍慢放

## 用法

```gdscript
@onready var effect: WarpEffect = $WarpEffect   # Inspector 里把 Gate 指向 WarpGate

func enter_gate(actor: Sprite2D) -> void:
    effect.play(actor)                # 默认飞向 gate.get_center_position()
    await effect.vanished             # 门闪光这一帧：在这里执行真正的传送
```

`play()` 会隐藏原 `Sprite2D`，用替身演出，原节点位置不动；结束后由调用方决定何时显示回来。支持 `region`、`hframes / vframes`、`flip_h / flip_v` 和 `centered / offset`，不支持旋转。

格大小取精灵的全局缩放（例如缩放 2 就是每格 2 像素），所以精灵缩放和门的 `pixel_size` 一致时，效果和门的像素格一样大。

## 时间线

| 阶段 | 默认时长 | 内容 |
| --- | --- | --- |
| 变白 | 0.14s | 亮像素先过阈值：先浅蓝后骨白，过半后加浅蓝描边和青蓝光晕 |
| 变球 + 飞行 | 0.42s（变球 0.26s） | 精灵向球心收拢、球从球心长大；沿弧线 ease-in-out 飞向门心，身后拖彗尾 |
| 缩小 | = 门的 `charge_time`（0.25s） | 到达时触发门；球先膨胀 1 格（蓄力），再加速缩成 1 格光点，四周光点同时被吸入 |
| 闪光 | 0.3s | 光点消失与门闪光同一帧，十字星迅速张开再收回 |
| 余辉 | 0.54s（与闪光重叠） | 几颗光点闪烁着向外飘散、上浮，由骨白褪成青蓝 |

信号依次为 `started` → `arrived`（触发门）→ `vanished`（门闪光）→ `finished`。

## 实现要点

- **变白**（`warp_body.gdshader`）：热度 = 亮度 × 0.5 + 变白进度 × 1.25，超过 0.75 变浅蓝、超过 1 变骨白。变白进度为 0 时热度不超过 0.5，原图不受影响；进度为 1 时全部超过 1。所以亮像素先白、暗的轮廓线最后白，颜色始终只用调色板里的几种。
- **变球**：一个格子算作“在内”的条件是：在半径 `ball_radius × sphere` 的球内，或者按 `1 + sprite_pull × sphere` 倍放大采样坐标后（相当于精灵向球心缩小）仍落在不透明像素上，同时离球心不超过一个限制半径。这个限制半径从整张图的对角线收缩到球半径，所以 `sphere = 1` 时只剩圆球。描边和光晕都看上下左右四个邻格是否“在内”。
- **像素对齐**：替身的位置吸附到以起点为准的格子网格，所以精灵、球、拖尾、闪光共用一套格子。球半径的缩小也按格计算（3.5 → 4.5 → 0.5），不缩放贴图，最后剩下的是 1 格光点。
- **与门同步**：缩小阶段的时长直接取门的 `charge_time`，到达时调用 `gate.trigger()`，光点消失就落在门的 `flashed` 上。关闭 `trigger_gate` 或不指定 Gate 时改用自身的 `shrink_time`。

验证脚本（需要 GPU）：`godot --path . --script res://scripts/verify_warp_effect.gd`，各阶段截图存到 `/tmp/warp_effect_*.png`。
