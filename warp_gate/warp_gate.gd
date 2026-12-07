@tool
class_name WarpGate
extends Node2D
## 像素传送门：门环、门内漩涡、环绕碎片和门底光斑都在同一个低分辨率画布上逐格计算，
## 最近邻放大 Pixel Size 倍。四部分共用一个时间相位 P = TAU * 本轮进度，
## 所有正弦项都只用 P 的整数倍，所以每过一个 Period 画面无缝回到起点。
## 传送触发：蓄力 → 闪光 → 释放 → 恢复。只临时调整参数和转速倍率，恢复后接回原来的循环。

signal charge_started
## 闪光那一刻发出，适合在这里让角色消失、执行传送。
signal flashed
signal recovered

const SHADER := preload("res://addons/vfx_collection/warp_gate/warp_gate.gdshader")
## 蓄力时深色带变薄的量（比例距离）。
const CHARGE_BAND_SHRINK := 0.05
## 蓄力时门内纹理值的偏移（亮纹变多）。
const CHARGE_INTERIOR_BIAS := 0.5
## 闪光时尖角分界线降低的量。
const SURGE_SPIKE := 0.2
## 蓄力时碎片轨道收缩到的比例；释放时向外甩出的幅度、衰减和角频率。
const CHARGE_SHARD_SCALE := 0.82
const FLING_AMOUNT := 0.16
const FLING_DAMPING := 3.0
const FLING_FREQUENCY := 9.0
## 释放时地面光斑横纵半轴放大的比例。
const SURGE_GROUND_SCALE := Vector2(0.107, 0.6)

@export_group("Canvas")
## 画布格数。节点原点位于画布底边中点（门底地面）。
@export var canvas_size := Vector2i(32, 48):
    set(value):
        canvas_size = value.max(Vector2i(4, 4))
        _resize_canvas()
## 每格对应多少本地单位。
@export_range(1, 16, 1) var pixel_size: int = 1:
    set(value):
        pixel_size = maxi(value, 1)
        _resize_canvas()

@export_group("Timing")
## 一轮的秒数。改动时保留当前进度，不会跳帧。
@export_range(0.5, 30.0, 0.1, "or_greater") var period: float = 6.0
@export_range(0.0, 4.0, 0.01) var time_scale: float = 1.0
@export var playing: bool = true

@export_group("Layers")
@export var show_ring: bool = true
@export var show_interior: bool = true
@export var show_shards: bool = true
@export var show_ground: bool = true

@export_group("Ring")
## 椭圆中心和横纵半轴（格，从画布左上角算起）。
@export var gate_center := Vector2(16.0, 23.0)
@export var gate_radius := Vector2(10.5, 18.0)
## 伸缩幅度（格）。纵向半轴增加多少，中心就上移多少，基础椭圆底部不动。
@export var radius_breathe := Vector2(0.065, 0.13)
## 门环中心线的比例距离（1 为椭圆边界）。
@export_range(0.5, 1.2, 0.005) var ring_center: float = 0.94
## 三次 / 七次轮廓起伏加到中心线上的幅度（比例距离）。
@export var outline_wobble := Vector2(0.035, 0.015)
## 深色带比例差限值 = Band Width + 明暗值 × Band Breathe。
@export_range(0.02, 0.4, 0.005) var band_width: float = 0.15
@export_range(0.0, 0.1, 0.001) var band_breathe: float = 0.025
## 判断浅蓝 / 骨白前给偏差加的正弦偏移幅度。
@export_range(0.0, 0.1, 0.001) var line_sway: float = 0.032
## 外缘尖角：sin 超过分界线的部分 × Spike Length = 向外伸出的比例距离。
@export_range(0.0, 1.0, 0.01) var spike_threshold: float = 0.62
@export_range(0.0, 2.0, 0.01) var spike_length: float = 0.35

@export_group("Shards")
## 碎片轨道的横纵半轴（格），中心与门环相同。
@export var shard_orbit := Vector2(13.5, 20.5)
## 显影值 sin(2P + 错相) 低于它时隐藏：越大消失的时间越长。
@export_range(-1.0, 1.0, 0.01) var shard_visibility: float = -0.3

@export_group("Ground")
@export var ground_center := Vector2(16.0, 43.5)
@export var ground_radius := Vector2(14.0, 2.5)
## 波纹疏密：比例距离乘这个数再取正弦。
@export_range(1.0, 40.0, 0.5) var ripple_density: float = 18.0

@export_group("Teleport")
## 蓄力、闪光、释放与恢复各阶段的秒数。释放（光斑爆发、碎片甩出）发生在恢复的开头。
@export_range(0.02, 2.0, 0.01) var charge_time: float = 0.25
@export_range(0.01, 0.5, 0.01) var flash_time: float = 0.08
@export_range(0.1, 6.0, 0.05) var recover_time: float = 2.0
## 闪光时的转速倍率。之后按指数衰减，到恢复结束回到 1 倍。
@export_range(1.0, 12.0, 0.1) var swirl_boost: float = 4.0
## 闪光时各层提亮的调色板级数；闪光前半段再额外 +1。恢复时逐级退回。
@export_range(0, 5, 1) var ring_boost: int = 3
@export_range(0, 5, 1) var interior_boost: int = 2
@export_range(0, 5, 1) var ground_boost: int = 2
@export_tool_button("Teleport / 传送", "Play") var teleport_action: Callable = trigger

@export_group("Palette")
@export var void_color := Color("0b0c1c")
@export var gray_color := Color("343852")
@export var deep_color := Color("24428f")
@export var cyan_color := Color("3a99e0")
@export var light_color := Color("8ad4ff")
@export var bone_color := Color("f1ead6")

@export_group("Editor Preview")
@export var show_guides: bool = false:
    set(value):
        show_guides = value
        queue_redraw()
## 编辑器中关闭 Playing 后，拖动它查看一轮内的任意时刻。
@export_range(0.0, 1.0, 0.001) var preview_progress: float = 0.0

## 本轮进度 0~1。
var progress: float = 0.0
var _rect: ColorRect
var _material := ShaderMaterial.new()
## 传送已经过的秒数；< 0 表示没有在播放。
var _teleport_elapsed: float = -1.0
var _speed_from: float = 1.0
var _speed_peak: float = 1.0
var _flash_sent: bool = false
## 以下由 _update_teleport() 每帧算出，平时为原值。
var _speed: float = 1.0
var _tension: float = 0.0
var _surge: float = 0.0
var _shard_scale: float = 1.0
var _boosts := Vector3i.ZERO


func _ready() -> void:
    _material.shader = SHADER
    _rect = ColorRect.new()
    _rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _rect.material = _material
    add_child(_rect, false, INTERNAL_MODE_FRONT)
    _resize_canvas()
    _push_uniforms()


func _process(delta: float) -> void:
    var step := delta * time_scale if playing else 0.0
    _update_teleport(step)
    if playing:
        progress = fposmod(progress + step * _speed / period, 1.0)
    elif Engine.is_editor_hint():
        progress = preview_progress
    _push_uniforms()
    if Engine.is_editor_hint() and show_guides:
        queue_redraw()


## 共同时间相位 P。
func get_phase() -> float:
    return TAU * progress


## 门环椭圆中心的全局坐标（不含伸缩）。
func get_center_position() -> Vector2:
    return to_global((gate_center - Vector2(_origin())) * pixel_size)


## 播放一次传送：蓄力 → 闪光 → 释放 → 恢复。恢复中再次触发时从当前转速重新蓄力。
func trigger() -> void:
    _speed_from = _speed
    _speed_peak = maxf(swirl_boost, _speed)
    _teleport_elapsed = 0.0
    _flash_sent = false
    charge_started.emit()


func is_teleporting() -> bool:
    return _teleport_elapsed >= 0.0


func _update_teleport(step: float) -> void:
    if _teleport_elapsed < 0.0:
        return
    _teleport_elapsed += step
    var t := _teleport_elapsed
    var flash_at := charge_time
    var release_at := flash_at + flash_time
    var end_at := release_at + recover_time
    if t >= end_at:
        _teleport_elapsed = -1.0
        _speed = 1.0
        _tension = 0.0
        _surge = 0.0
        _shard_scale = 1.0
        _boosts = Vector3i.ZERO
        recovered.emit()
        return
    var base := Vector3i(ring_boost, interior_boost, ground_boost)
    if t < flash_at:
        var u := t / charge_time
        _tension = u * u
        _surge = 0.0
        _speed = lerpf(_speed_from, _speed_peak, _tension)
        _shard_scale = lerpf(1.0, CHARGE_SHARD_SCALE, _tension)
        _boosts = Vector3i(0, 0, 1 if u > 0.5 else 0)
        return
    if not _flash_sent:
        _flash_sent = true
        flashed.emit()
    _tension = 0.0
    if t < release_at:
        _surge = 1.0
        _speed = _speed_peak
        _shard_scale = CHARGE_SHARD_SCALE
        var impact := 1 if t - flash_at < flash_time * 0.5 else 0
        _boosts = base + Vector3i.ONE * impact
        return
    var since := t - release_at
    var left := 1.0 - since / recover_time
    _surge = left * left
    _speed = 1.0 + (_speed_peak - 1.0) * exp(-4.0 * (1.0 - left))
    _shard_scale = 1.0 + FLING_AMOUNT * exp(-FLING_DAMPING * since) * sin(FLING_FREQUENCY * since)
    _boosts = Vector3i(roundi(base.x * _surge), roundi(base.y * _surge), roundi(base.z * _surge))


func _origin() -> Vector2i:
    @warning_ignore("integer_division")
    return Vector2i(canvas_size.x / 2, canvas_size.y)


func _resize_canvas() -> void:
    if _rect == null:
        return
    _rect.size = Vector2(canvas_size * pixel_size)
    _rect.position = -Vector2(_origin() * pixel_size)
    queue_redraw()


func _push_uniforms() -> void:
    if _rect == null:
        return
    var m := _material
    m.set_shader_parameter(&"canvas_size", Vector2(canvas_size))
    m.set_shader_parameter(&"phase", get_phase())
    m.set_shader_parameter(&"show_ring", show_ring)
    m.set_shader_parameter(&"show_interior", show_interior)
    m.set_shader_parameter(&"show_shards", show_shards)
    m.set_shader_parameter(&"show_ground", show_ground)
    m.set_shader_parameter(&"gate_center", gate_center)
    m.set_shader_parameter(&"gate_radius", gate_radius)
    m.set_shader_parameter(&"radius_breathe", radius_breathe)
    m.set_shader_parameter(&"ring_center", ring_center)
    m.set_shader_parameter(&"outline_wobble", outline_wobble)
    m.set_shader_parameter(&"band_width", band_width - CHARGE_BAND_SHRINK * _tension)
    m.set_shader_parameter(&"band_breathe", band_breathe)
    m.set_shader_parameter(&"line_sway", line_sway)
    m.set_shader_parameter(&"spike_threshold", spike_threshold)
    m.set_shader_parameter(&"spike_length", spike_length * (1.0 - _tension))
    m.set_shader_parameter(&"spike_surge", SURGE_SPIKE * _surge)
    m.set_shader_parameter(&"shard_orbit", shard_orbit * _shard_scale)
    m.set_shader_parameter(&"shard_visibility", shard_visibility)
    m.set_shader_parameter(&"ground_center", ground_center)
    m.set_shader_parameter(&"ground_radius", ground_radius * (Vector2.ONE + SURGE_GROUND_SCALE * _surge))
    m.set_shader_parameter(&"ripple_density", ripple_density)
    m.set_shader_parameter(&"ring_boost", _boosts.x)
    m.set_shader_parameter(&"interior_boost", _boosts.y)
    m.set_shader_parameter(&"ground_boost", _boosts.z)
    m.set_shader_parameter(&"interior_bias", CHARGE_INTERIOR_BIAS * _tension)
    m.set_shader_parameter(&"void_color", void_color)
    m.set_shader_parameter(&"gray_color", gray_color)
    m.set_shader_parameter(&"deep_color", deep_color)
    m.set_shader_parameter(&"cyan_color", cyan_color)
    m.set_shader_parameter(&"light_color", light_color)
    m.set_shader_parameter(&"bone_color", bone_color)


func _draw() -> void:
    if not Engine.is_editor_hint() or not show_guides:
        return
    var origin := Vector2(_origin())
    draw_rect(Rect2(-origin * pixel_size, Vector2(canvas_size) * pixel_size),
        Color(0.6, 0.7, 0.8, 0.25), false, 1.0)
    _draw_ellipse(gate_center - origin, gate_radius, Color(0.55, 0.75, 0.9, 0.5))
    _draw_ellipse(gate_center - origin, gate_radius * ring_center, Color(0.87, 0.73, 0.46, 0.6))
    _draw_ellipse(gate_center - origin, shard_orbit, Color(0.6, 0.9, 0.7, 0.4))
    _draw_ellipse(ground_center - origin, ground_radius, Color(0.55, 0.75, 0.9, 0.5))


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
    var points := PackedVector2Array()
    for k in range(49):
        var theta := TAU * k / 48.0
        points.append((center + Vector2(cos(theta), sin(theta)) * radius) * pixel_size)
    draw_polyline(points, color, 1.0)
