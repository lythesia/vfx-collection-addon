@tool
class_name GroundLightSpot
extends Node2D
## 像素地面光斑：在低分辨率画布上逐格计算一圈圈向外扩的椭圆波纹，最近邻放大 Pixel Size 倍。
## 时间相位 P = TAU * 本轮进度，正弦里只用 P 的整数倍，每过一个 Period 画面无缝回到起点。
## 默认参数与 WarpGate 的门底光斑逐格一致：两者原点和 Pixel Size 相同时，光斑正好重合。

const SHADER := preload("res://addons/vfx_collection/ground_light_spot/ground_light_spot.gdshader")

@export_group("Canvas")
## 画布格数。节点原点位于画布底边中点（地面）。
@export var canvas_size := Vector2i(32, 9):
    set(value):
        canvas_size = value.max(Vector2i(2, 2))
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

@export_group("Spot")
## 椭圆中心和横纵半轴（格，从画布左上角算起）。
@export var spot_center := Vector2(16.0, 4.5)
@export var spot_radius := Vector2(14.0, 2.5)
## 波纹疏密：比例距离乘这个数再取正弦。
@export_range(1.0, 40.0, 0.5) var ripple_density: float = 18.0
## 整体提亮的调色板级数，超过骨白按骨白算。
@export_range(0, 3, 1) var boost: int = 0

@export_group("Opacity")
## 外圈深蓝、中圈青蓝、内圈浅蓝的不透明度。
@export_range(0.0, 1.0, 0.01) var deep_alpha: float = 0.5
@export_range(0.0, 1.0, 0.01) var cyan_alpha: float = 0.75
@export_range(0.0, 1.0, 0.01) var light_alpha: float = 1.0
## Boost 每提亮一级增加的不透明度，结果上限为 1。
@export_range(0.0, 1.0, 0.01) var boost_alpha: float = 0.25

@export_group("Palette")
## 不透明度由 Opacity 组控制，这里只取颜色。
@export_color_no_alpha var deep_color := Color("24428f")
@export_color_no_alpha var cyan_color := Color("3a99e0")
@export_color_no_alpha var light_color := Color("8ad4ff")
## 只在 Boost 把浅蓝推高一级时出现。
@export_color_no_alpha var bone_color := Color("f1ead6")

@export_group("Editor Preview")
@export var show_guides: bool = false:
    set(value):
        show_guides = value
        queue_redraw()
## 编辑器中关闭 Playing 后，拖动它查看一轮内的任意时刻。
@export_range(0.0, 1.0, 0.001) var preview_progress: float = 0.0

## 本轮进度 0~1。多个光斑想同步时设相同的值。
var progress: float = 0.0
var _rect: ColorRect
var _material := ShaderMaterial.new()


func _ready() -> void:
    _material.shader = SHADER
    _rect = ColorRect.new()
    _rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _rect.material = _material
    add_child(_rect, false, INTERNAL_MODE_FRONT)
    _resize_canvas()
    _push_uniforms()


func _process(delta: float) -> void:
    if playing:
        progress = fposmod(progress + delta * time_scale / period, 1.0)
    elif Engine.is_editor_hint():
        progress = preview_progress
    _push_uniforms()
    if Engine.is_editor_hint() and show_guides:
        queue_redraw()


## 共同时间相位 P。
func get_phase() -> float:
    return TAU * progress


## 光斑椭圆中心的全局坐标。
func get_center_position() -> Vector2:
    return to_global((spot_center - Vector2(_origin())) * pixel_size)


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
    m.set_shader_parameter(&"center", spot_center)
    m.set_shader_parameter(&"radius", spot_radius)
    m.set_shader_parameter(&"ripple_density", ripple_density)
    m.set_shader_parameter(&"boost", boost)
    m.set_shader_parameter(&"deep_alpha", deep_alpha)
    m.set_shader_parameter(&"cyan_alpha", cyan_alpha)
    m.set_shader_parameter(&"light_alpha", light_alpha)
    m.set_shader_parameter(&"boost_alpha", boost_alpha)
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
    var points := PackedVector2Array()
    for k in range(49):
        var theta := TAU * k / 48.0
        points.append((spot_center - origin + Vector2(cos(theta), sin(theta)) * spot_radius) * pixel_size)
    draw_polyline(points, Color(0.55, 0.75, 0.9, 0.5), 1.0)
