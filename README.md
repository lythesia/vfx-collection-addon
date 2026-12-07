# VFX Collection

Godot 4.7 像素特效合集，每个目录是一个独立的 `@tool` 特效，带 `demo.tscn` 和说明文档。

| 目录 | 类 | 内容 |
|---|---|---|
| `flame/` | `PixelFlame` | 四色像素火焰 |
| `flame_v2/` | `PixelFlameV2` | PNG 轮廓驱动的火焰，地面 / 悬浮两种场景 |
| `ground_light_spot/` | `GroundLightSpot` | 地面椭圆波纹光斑 |
| `light_stripe/` | `LightStripe` | 贝塞尔路径光带 |
| `lightning/` | `Lightning` | 单雷 / 树状落雷 |
| `melee_slash/` | `MeleeSlash`、`CrescentSlash` | 近战斩击 |
| `thunder_cloud/` | `ThunderCloud` | 雷云，可连接 Lightning 放电 |
| `warp_effect/` | `WarpEffect` | 精灵进出传送门的扭曲效果 |
| `warp_gate/` | `WarpGate` | 像素传送门 |

## 安装

本仓库必须放在项目的 `res://addons/vfx_collection/`，所有内部引用都是这个绝对路径。推荐用 git submodule：

```bash
git submodule add git@github.com:lythesia/vfx-collection-addon.git addons/vfx_collection
```

不需要在项目设置里启用插件，打开项目后 `class_name` 自动注册。之后实例化场景即可，例如 `res://addons/vfx_collection/warp_gate/warp_gate.tscn`。

拉取最新版本：

```bash
git submodule update --remote addons/vfx_collection
git commit -am "Update vfx addon"
```

## 依赖

大部分特效互不依赖，以下几个例外：

- `warp_effect` 需要 `warp_gate`；
- `thunder_cloud` 需要 `lightning`；
- `flame_v2` 的默认噪声用 `flame/noise.png`；
- `warp_effect/demo.gd` 用项目根目录的 `res://icon.svg` 当占位图（只影响 demo）。

## 开发

本仓库在宿主项目 vfx-collection 里以 submodule 形式开发。各特效 README 中提到的 `scripts/verify_*.gd` 验证脚本和 `notes/` 参考字幕都在宿主项目里。
