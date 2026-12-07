class_name WarpEffect
extends Node2D
## 角色进门的传送效果：变白 → 一边变球一边飞向门心 → 蓄力膨胀后缩成一个光点 → 十字闪光与余辉。
## 播放时隐藏原 Sprite2D，用一个替身演出，原节点不会被移动；结束后由调用方决定何时显示回来。
## 全部按像素格绘制：格大小取精灵的全局缩放，位置吸附到以起点为准的格子网格。
## 指定 Gate 且开启 Trigger Gate 时，到达门心那一刻触发门的传送，
## 缩小时长改用门的 Charge Time，光点消失与门的闪光落在同一帧。

signal started
## 光点到达门心（此时触发门）。
signal arrived
## 光点消失（与门闪光同时）。
signal vanished
signal finished

const SHADER := preload("res://addons/vfx_collection/warp_effect/warp_body.gdshader")
## 替身四周多留的格数，用来画光晕。
const MARGIN := 2
## 缩小阶段前段的膨胀量（格）和所占比例。
const SWELL := 1.0
const SWELL_PORTION := 0.3
## 余辉持续时间是闪光的多少倍。
const AFTERGLOW_SCALE := 1.8
const AFTERGLOW_COUNT := 6

@export var gate: WarpGate
@export var trigger_gate: bool = true
## 开启时播放前从 Gate 复制调色板。
@export var use_gate_palette: bool = true

@export_group("Timing")
@export_range(0.02, 1.0, 0.01) var whiten_time: float = 0.14
## 变球和移动同时开始；变球先完成，之后以球形飞完剩下的路。
@export_range(0.05, 2.0, 0.01) var morph_time: float = 0.26
@export_range(0.05, 2.0, 0.01) var travel_time: float = 0.42
## 没有 Gate 或关闭 Trigger Gate 时使用。
@export_range(0.05, 2.0, 0.01) var shrink_time: float = 0.25
@export_range(0.05, 2.0, 0.01) var glint_time: float = 0.3
@export_range(0.0, 4.0, 0.01) var time_scale: float = 1.0

@export_group("Shape")
## 球半径（格）。
@export_range(0.5, 8.0, 0.5) var ball_radius: float = 3.5
## 变球时精灵向球心收缩的强度。
@export_range(0.0, 6.0, 0.1) var sprite_pull: float = 2.0
## 飞行弧线额外抬高的格数。
@export_range(0.0, 40.0, 0.5) var arc_height: float = 6.0
## 拖尾每个残影存在的秒数。
@export_range(0.0, 1.0, 0.01) var trail_time: float = 0.16
## 缩小时从四周吸入的光点数和起始距离（格，纵向再乘 1.5）。
@export_range(0, 24, 1) var spark_count: int = 8
@export_range(2.0, 24.0, 0.5) var spark_distance: float = 10.0
## 十字闪光横 / 纵臂长（格）。
@export var glint_size := Vector2i(6, 9)

@export_group("Palette")
@export var deep_color := Color("24428f")
@export var cyan_color := Color("3a99e0")
@export var light_color := Color("8ad4ff")
@export var bone_color := Color("f1ead6")

var _material := ShaderMaterial.new()
var _holder: Node2D
var _quad: ColorRect
var _sprite: Sprite2D
## 已播放秒数；< 0 表示没有在播放。
var _elapsed: float = -1.0
var _cell: float = 1.0
var _grid_origin := Vector2.ZERO
var _start := Vector2.ZERO
var _target := Vector2.ZERO
## 球心在替身本地坐标（格）中的位置。
var _ball_local := Vector2.ZERO
var _arrive_at: float = 0.0
var _vanish_at: float = 0.0
var _end_at: float = 0.0
var _arrived_sent: bool = false
var _vanished_sent: bool = false
## 拖尾残影：x, y 为格中心全局坐标，z 为半径（格），w 为记录时刻。
var _trail: Array[Vector4] = []
var _center := Vector2.ZERO


func _ready() -> void:
    _material.shader = SHADER
    _holder = Node2D.new()
    _holder.visible = false
    add_child(_holder, false, INTERNAL_MODE_FRONT)
    _quad = ColorRect.new()
    _quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _quad.material = _material
    _holder.add_child(_quad)


## 对 Sprite 播放一次传送。Target 默认取 Gate 的门心，没有 Gate 时原地消失。
func play(sprite: Sprite2D, target := Vector2.INF) -> void:
    _sprite = sprite
    var texture := sprite.texture
    var rect := _source_rect(sprite)
    var used := Rect2i(Vector2i.ZERO, rect.size)
    var image := texture.get_image()
    if image != null:
        if image.is_compressed():
            image.decompress()
        used = image.get_region(rect).get_used_rect()
    if sprite.flip_h:
        used.position.x = rect.size.x - used.end.x
    if sprite.flip_v:
        used.position.y = rect.size.y - used.end.y
    var ball_texel := (Vector2(used.position) + Vector2(used.size) * 0.5).floor() + Vector2(0.5, 0.5)
    var top_left := sprite.offset - (Vector2(rect.size) * 0.5 if sprite.centered else Vector2.ZERO)
    _ball_local = top_left + ball_texel
    _cell = maxf(absf(sprite.global_scale.x), 0.001)
    _start = sprite.global_position + (_ball_local * sprite.global_scale).rotated(sprite.global_rotation)
    _grid_origin = _start - Vector2.ONE * 0.5 * _cell
    if target.is_finite():
        _target = target
    elif gate != null:
        _target = gate.get_center_position()
    else:
        _target = _start

    _quad.position = top_left - Vector2.ONE * MARGIN
    _quad.size = Vector2(rect.size + Vector2i.ONE * MARGIN * 2)
    if use_gate_palette and gate != null:
        deep_color = gate.deep_color
        cyan_color = gate.cyan_color
        light_color = gate.light_color
        bone_color = gate.bone_color
    var m := _material
    m.set_shader_parameter(&"sprite_texture", texture)
    m.set_shader_parameter(&"texture_size", Vector2(texture.get_size()))
    m.set_shader_parameter(&"source_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
    m.set_shader_parameter(&"flip", [sprite.flip_h, sprite.flip_v])
    m.set_shader_parameter(&"margin", float(MARGIN))
    m.set_shader_parameter(&"ball_center", ball_texel)
    m.set_shader_parameter(&"sprite_pull", sprite_pull)
    m.set_shader_parameter(&"cyan_color", cyan_color)
    m.set_shader_parameter(&"light_color", light_color)
    m.set_shader_parameter(&"bone_color", bone_color)

    var shrink := gate.charge_time if gate != null and trigger_gate else shrink_time
    _arrive_at = whiten_time + travel_time
    _vanish_at = _arrive_at + shrink
    _end_at = _vanish_at + glint_time * AFTERGLOW_SCALE
    _arrived_sent = false
    _vanished_sent = false
    _trail.clear()
    _elapsed = 0.0
    sprite.visible = false
    _holder.visible = true
    _update()
    started.emit()


func is_playing() -> bool:
    return _elapsed >= 0.0


func _process(delta: float) -> void:
    if _elapsed < 0.0:
        return
    _elapsed += delta * time_scale
    _update()


func _source_rect(sprite: Sprite2D) -> Rect2i:
    var rect := Rect2i(Vector2i.ZERO, Vector2i(sprite.texture.get_size()))
    if sprite.region_enabled:
        rect = Rect2i(sprite.region_rect)
    @warning_ignore("integer_division")
    var frame := rect.size / Vector2i(sprite.hframes, sprite.vframes)
    return Rect2i(rect.position + frame * sprite.frame_coords, frame)


func _update() -> void:
    var t := _elapsed
    if t >= _end_at:
        _elapsed = -1.0
        _holder.visible = false
        _trail.clear()
        queue_redraw()
        finished.emit()
        return

    var white := clampf(t / whiten_time, 0.0, 1.0)
    var sphere_u := clampf((t - whiten_time) / morph_time, 0.0, 1.0)
    var sphere := sphere_u * sphere_u * (3.0 - 2.0 * sphere_u)
    var move := ease(clampf((t - whiten_time) / travel_time, 0.0, 1.0), -2.0)
    var radius := ball_radius
    var shrink_u := clampf((t - _arrive_at) / (_vanish_at - _arrive_at), 0.0, 1.0)
    if shrink_u < SWELL_PORTION:
        radius += SWELL * sin(PI * 0.5 * shrink_u / SWELL_PORTION)
    else:
        var k := (shrink_u - SWELL_PORTION) / (1.0 - SWELL_PORTION)
        radius = lerpf(ball_radius + SWELL, 0.5, k * k)

    var path := _start.lerp(_target, move) + Vector2(0.0, -arc_height * _cell * sin(PI * move))
    _center = _snap(path)
    _holder.global_transform = Transform2D(0.0, Vector2.ONE * _cell, 0.0, _center - _ball_local * _cell)
    _holder.visible = t < _vanish_at
    var m := _material
    m.set_shader_parameter(&"white", white)
    m.set_shader_parameter(&"sphere", sphere)
    m.set_shader_parameter(&"ball_radius", radius)
    m.set_shader_parameter(&"show_rim", radius >= 1.5)
    m.set_shader_parameter(&"show_halo", radius >= 0.9)

    if t > whiten_time and t < _arrive_at:
        _trail.append(Vector4(_center.x, _center.y, maxf(ball_radius * sphere, 1.0), t))
    while not _trail.is_empty() and t - _trail[0].w > trail_time:
        _trail.pop_front()

    if t >= _arrive_at and not _arrived_sent:
        _arrived_sent = true
        if gate != null and trigger_gate:
            gate.trigger()
        arrived.emit()
    if t >= _vanish_at and not _vanished_sent:
        _vanished_sent = true
        vanished.emit()
    queue_redraw()


## 吸附到格中心。
func _snap(p: Vector2) -> Vector2:
    return _grid_origin + (((p - _grid_origin) / _cell).floor() + Vector2(0.5, 0.5)) * _cell


func _cell_of(p: Vector2) -> Vector2i:
    return Vector2i(((p - _grid_origin) / _cell).floor())


func _draw_cell(cell: Vector2i, color: Color) -> void:
    draw_rect(Rect2(_grid_origin + Vector2(cell) * _cell, Vector2.ONE * _cell), color)


func _draw_disc(center: Vector2i, radius: float, color: Color) -> void:
    var reach := ceili(radius)
    for y in range(-reach, reach + 1):
        for x in range(-reach, reach + 1):
            if Vector2(x, y).length() < radius:
                _draw_cell(center + Vector2i(x, y), color)


## 稳定的伪随机 0~1。
func _hash(i: int, salt: float) -> float:
    return fposmod(sin(i * 12.9898 + salt * 78.233) * 43758.5453, 1.0)


func _draw() -> void:
    if _elapsed < 0.0:
        return
    draw_set_transform_matrix(global_transform.affine_inverse())
    var t := _elapsed
    for sample in _trail:
        var k := (t - sample.w) / trail_time
        var color := light_color if k < 0.34 else (cyan_color if k < 0.67 else deep_color)
        _draw_disc(_cell_of(Vector2(sample.x, sample.y)), sample.z * (1.0 - k * 0.6), color)

    var center := _cell_of(_center)
    if t >= _arrive_at and t < _vanish_at:
        _draw_sparks(center, (t - _arrive_at) / (_vanish_at - _arrive_at))
    if t >= _vanish_at:
        var u := (t - _vanish_at) / glint_time
        _draw_afterglow(center, (t - _vanish_at) / (glint_time * AFTERGLOW_SCALE))
        if u < 1.0:
            _draw_glint(center, sin(PI * sqrt(u)))


## 从四周向球心吸入的光点，全部在消失那一刻到达。
func _draw_sparks(center: Vector2i, u: float) -> void:
    for i in range(spark_count):
        var delay := 0.4 * _hash(i, 1.0)
        var p := clampf((u - delay) / (1.0 - delay), 0.0, 1.0)
        if p <= 0.0 or p >= 1.0:
            continue
        var angle := TAU * (i + 0.6 * _hash(i, 2.0)) / spark_count
        var dir := Vector2(cos(angle), sin(angle) * 1.5)
        var dist := spark_distance * (0.7 + 0.3 * _hash(i, 3.0)) * (1.0 - p * p)
        _draw_cell(center + Vector2i((dir * (dist + 1.2)).round()), cyan_color)
        _draw_cell(center + Vector2i((dir * dist).round()), light_color)


## 十字星：门此时正在闪光、背景偏亮，所以臂以骨白为主，只有尖端浅蓝；最亮时加四个斜角点。
func _draw_glint(center: Vector2i, strength: float) -> void:
    var arms := Vector2i((Vector2(glint_size) * strength).round())
    for axis in [Vector2i.RIGHT, Vector2i.DOWN]:
        var length: int = arms.x if axis == Vector2i.RIGHT else arms.y
        for k in range(1, length + 1):
            var color := light_color if k == length and length > 1 else bone_color
            _draw_cell(center + axis * k, color)
            _draw_cell(center - axis * k, color)
    if strength > 0.6:
        for corner in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
            _draw_cell(center + corner, bone_color)
            _draw_cell(center + corner * 2, light_color)
    _draw_cell(center, bone_color)


## 余辉：几颗光点向外飘散并缓缓上浮，闪烁着由骨白褪成青蓝。
func _draw_afterglow(center: Vector2i, u: float) -> void:
    var drift := 1.0 - (1.0 - u) * (1.0 - u)
    for i in range(AFTERGLOW_COUNT):
        if (int(_elapsed * 24.0) + i) % 3 == 0:
            continue
        var angle := TAU * (i + 0.5 * _hash(i, 4.0)) / AFTERGLOW_COUNT
        var dist := 2.0 + (6.0 + 4.0 * _hash(i, 5.0)) * drift
        var offset := Vector2(cos(angle), sin(angle) * 1.3) * dist + Vector2(0.0, -3.0 * u)
        var color := bone_color if u < 0.3 else (light_color if u < 0.6 else cyan_color)
        _draw_cell(center + Vector2i(offset.round()), color)
