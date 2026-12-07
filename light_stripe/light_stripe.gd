@tool
class_name LightStripe
extends Node2D
## 三色像素光带。坐标、长度和速度均使用根节点的本地单位。

signal finished

const PALETTE_SHADER = preload("res://addons/vfx_collection/light_stripe/light_stripe.gdshader")

@export_group("Bezier Path")
@export_node_path("Node2D") var start_marker: NodePath = ^"Start"
@export_node_path("Node2D") var end_marker: NodePath = ^"End"
## B = lerp(Start, End, control_position) + (control_offset_x, bend_height)。
@export_range(0.0, 1.0, 0.01) var control_position: float = 0.18
@export_range(-512.0, 512.0, 1.0, "or_less", "or_greater") var control_offset_x: float = 0.0
## 本地 Y 轴偏移：负数向上，正数向下。不是曲线顶点的实际高度。
@export_range(-512.0, 512.0, 1.0, "or_less", "or_greater") var bend_height: float = -140.0

@export_group("Motion")
## 平均速度，单位：本地像素 / 秒，决定总时长。按弧长运动，不直接推进贝塞尔 t。
@export_range(1.0, 1000.0, 1.0, "or_greater") var speed: float = 200.0
## Godot ease() 曲线：1 匀速，>1 ease-in（u^c），0~1 ease-out，<0 ease-in-out。
@export_exp_easing var flight_ease: float = 2.5
## 与匀速的混合比例：0 为纯 ease，1 为匀速。ease-in 时即起步速度 / 平均速度。
@export_range(0.0, 1.0, 0.01) var linear_blend: float = 0.35
@export var autoplay: bool = false
@export var loop: bool = false
@export_range(0.0, 5.0, 0.05) var loop_delay: float = 0.45

@export_group("Stripe Shape")
## 头部后方保留的路径长度，不是动画时长。
@export_range(1.0, 512.0, 1.0, "or_greater") var stripe_length: float = 100.0
## 最大总宽度（不是半宽）。
@export_range(1.0, 128.0, 0.5, "or_greater") var stripe_width: float = 10.0
## 越大越早收细、尾巴越细长；小于 1 时主体更饱满，靠近尾端才收尖。
@export_range(0.15, 6.0, 0.05) var tail_taper_power: float = 0.65
## 头部从尖端展开到正常宽度的距离。
@export_range(0.5, 64.0, 0.5) var head_rounding_length: float = 4.0
## 靠近终点时的收口距离；0 关闭收口，但仍会裁掉终点外的部分。
@export_range(0.0, 128.0, 1.0) var absorption_length: float = 12.0

@export_group("Palette")
@export var head_color: Color = Color("e8fff4")
@export var body_color: Color = Color("58dfce")
@export var tail_color: Color = Color("277b94")
@export_range(0.01, 0.45, 0.01) var head_color_fraction: float = 0.18
@export_range(0.05, 0.5, 0.01) var tail_color_fraction: float = 0.32
## 尾尖少量像素断续；0 为连续轮廓。
@export_range(0.0, 1.0, 0.05) var tail_dissolve: float = 0.25

@export_group("Pixel Rendering")
## 每个渲染像素对应多少本地单位。建议根节点使用整数缩放。
@export_range(1, 8, 1) var pixel_size: int = 1
@export_range(1, 120, 1) var animation_fps: int = 30

@export_group("Editor Preview")
@export var show_path_guide: bool = true
@export var preview_playing: bool = true
## 包含尾巴完全进入终点的过程。关闭 Preview Playing 后拖动查看。
@export_range(0.0, 1.0, 0.001) var preview_progress: float = 0.45
@export_tool_button("Replay / 重播", "Play") var replay_action: Callable = play

var _viewport: SubViewport
var _mesh_instance: MeshInstance2D
var _sprite: Sprite2D
var _material: ShaderMaterial
var _points := PackedVector2Array()
var _distances := PackedFloat32Array()
var _path_length: float = 0.0
var _path_key: Array = []
var _render_key: Array = []
var _start := Vector2.ZERO
var _control := Vector2.ZERO
var _end := Vector2.ZERO
var _elapsed: float = 0.0
var _preview_elapsed: float = 0.0
var _playing: bool = false
var _has_played: bool = false
var _completed: bool = false


func _ready() -> void:
    _ensure_renderer()
    _update_path()
    if not Engine.is_editor_hint() and autoplay:
        play()
    _refresh()


func play() -> void:
    _elapsed = 0.0
    _preview_elapsed = 0.0
    _playing = true
    _has_played = true
    _completed = false
    if Engine.is_editor_hint():
        preview_playing = true
    _render_key.clear()


func pause() -> void:
    _playing = false


func resume() -> void:
    if _has_played:
        _playing = true
    else:
        play()


func stop() -> void:
    _playing = false
    _has_played = false
    _elapsed = 0.0
    _render_key.clear()
    _refresh()


## 按完整生命周期定位并暂停，可用于运行时预览。
func seek(progress: float) -> void:
    _update_path()
    _elapsed = clampf(progress, 0.0, 1.0) * get_duration()
    _has_played = true
    _playing = false
    _completed = progress >= 1.0
    _refresh()


func get_duration() -> float:
    return (_path_length + maxf(stripe_length, 1.0)) / maxf(speed, 1.0)


## 归一化位移曲线：u ∈ [0, 1] → [0, 1]，导数即相对平均速度的倍率。
func ease_progress(u: float) -> float:
    u = clampf(u, 0.0, 1.0)
    # ease(u, 0) 恒为 0，会让光带停在起点。
    var eased := u if is_zero_approx(flight_ease) else ease(u, flight_ease)
    return lerpf(eased, u, linear_blend)


func get_progress() -> float:
    return clampf(_elapsed / get_duration(), 0.0, 1.0) if _has_played else 0.0


func _process(delta: float) -> void:
    _update_path()
    var duration := get_duration()
    var cycle := duration + maxf(loop_delay, 0.0)
    if Engine.is_editor_hint():
        if preview_playing:
            _preview_elapsed = fposmod(_preview_elapsed + delta, cycle)
    elif _playing:
        _elapsed += delta
        if _elapsed >= duration and not _completed:
            _completed = true
            if not loop:
                _playing = false
            finished.emit()
            if not is_inside_tree() or is_queued_for_deletion():
                return
        if loop and _elapsed >= cycle:
            _elapsed = fposmod(_elapsed, cycle)
            _completed = false
    _refresh()


func _update_path() -> void:
    var start_node := get_node_or_null(start_marker) as Node2D
    var end_node := get_node_or_null(end_marker) as Node2D
    var key := [start_node, end_node, control_position, control_offset_x, bend_height]
    if is_instance_valid(start_node) and is_instance_valid(end_node):
        key.append(to_local(start_node.global_position))
        key.append(to_local(end_node.global_position))
    if key == _path_key:
        return
    _path_key = key
    _points.clear()
    _distances.clear()
    _path_length = 0.0
    _render_key.clear()
    queue_redraw()
    if not is_instance_valid(start_node) or not is_instance_valid(end_node):
        return
    _start = to_local(start_node.global_position)
    _end = to_local(end_node.global_position)
    _control = _start.lerp(_end, control_position) + Vector2(control_offset_x, bend_height)
    # 采样密度跟随路径长度；缓存累计弧长，再用二分查找定位。
    var polygon_length := _start.distance_to(_control) + _control.distance_to(_end)
    var count := clampi(ceili(polygon_length / 1.5), 32, 4096)
    for i in range(count + 1):
        var t := float(i) / count
        var point := _start.lerp(_control, t).lerp(_control.lerp(_end, t), t)
        if i > 0:
            _path_length += point.distance_to(_points[-1])
        _points.append(point)
        _distances.append(_path_length)


func _point_at(distance: float) -> Vector2:
    var low := 0
    var high := _distances.size() - 1
    while high - low > 1:
        var middle := (low + high) >> 1
        if _distances[middle] < distance:
            low = middle
        else:
            high = middle
    var span := maxf(_distances[high] - _distances[low], 0.00001)
    return _points[low].lerp(_points[high], clampf((distance - _distances[low]) / span, 0.0, 1.0))


func _ensure_renderer() -> void:
    if is_instance_valid(_viewport):
        return
    # 内部节点不写入 tscn；脚本热重载时复用它们。
    _viewport = get_node_or_null("_StripeViewport") as SubViewport
    _sprite = get_node_or_null("_StripePixels") as Sprite2D
    if _viewport == null:
        _viewport = SubViewport.new()
        _viewport.name = "_StripeViewport"
        add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
        _mesh_instance = MeshInstance2D.new()
        _mesh_instance.name = "Mesh"
        _viewport.add_child(_mesh_instance)
    else:
        _mesh_instance = _viewport.get_node("Mesh") as MeshInstance2D
    if _sprite == null:
        _sprite = Sprite2D.new()
        _sprite.name = "_StripePixels"
        add_child(_sprite, false, Node.INTERNAL_MODE_BACK)
    _material = ShaderMaterial.new()
    _material.shader = PALETTE_SHADER
    _mesh_instance.material = _material
    _viewport.disable_3d = true
    _viewport.transparent_bg = true
    _viewport.msaa_2d = Viewport.MSAA_DISABLED
    _viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
    _sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _sprite.centered = false
    _sprite.texture = _viewport.get_texture()


func _refresh() -> void:
    _ensure_renderer()
    var duration := get_duration()
    var seconds := _elapsed
    if Engine.is_editor_hint():
        seconds = _preview_elapsed if preview_playing else preview_progress * duration
    elif not _has_played:
        seconds = 0.0
    var distance := _path_length + maxf(stripe_length, 1.0)
    var head := distance
    if seconds < duration:
        var time := floorf(seconds * maxi(animation_fps, 1)) / maxi(animation_fps, 1)
        head = distance * ease_progress(time / duration)
    var key := [head, stripe_length, stripe_width, tail_taper_power, head_rounding_length,
        absorption_length, pixel_size, head_color, body_color, tail_color,
        head_color_fraction, tail_color_fraction, tail_dissolve, show_path_guide]
    if key == _render_key:
        return
    _render_key = key
    queue_redraw()
    if _points.size() < 2 or _path_length < 0.001:
        _mesh_instance.mesh = null
    else:
        _configure_renderer()
        _rebuild_mesh(head)
    _viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _configure_renderer() -> void:
    var bounds := Rect2(_points[0], Vector2.ZERO)
    for point in _points:
        bounds = bounds.expand(point)
    bounds = bounds.grow(maxf(stripe_width, 1.0) * 0.5 + 2.0 * maxi(pixel_size, 1))
    var pixel := float(maxi(pixel_size, 1))
    var minimum := (bounds.position / pixel).floor() * pixel
    var maximum := (bounds.end / pixel).ceil() * pixel
    _viewport.size = Vector2i((maximum - minimum) / pixel).max(Vector2i(2, 2))
    _mesh_instance.position = -minimum / pixel
    _mesh_instance.scale = Vector2.ONE / pixel
    _sprite.position = minimum
    _sprite.scale = Vector2.ONE * pixel
    _material.set_shader_parameter("head_color", head_color)
    _material.set_shader_parameter("body_color", body_color)
    _material.set_shader_parameter("tail_color", tail_color)
    _material.set_shader_parameter("head_fraction", head_color_fraction)
    _material.set_shader_parameter("tail_fraction", tail_color_fraction)
    _material.set_shader_parameter("tail_dissolve", tail_dissolve)


func _rebuild_mesh(head: float) -> void:
    var length := maxf(stripe_length, 1.0)
    var tail := maxf(0.0, head - length)
    var front := minf(head, _path_length)
    if front - tail < 0.001:
        _mesh_instance.mesh = null
        return
    var count := clampi(ceili((front - tail) / (maxi(pixel_size, 1) * 0.5)), 8, 2048)
    var vertices := PackedVector2Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for i in range(count + 1):
        var distance := lerpf(tail, front, float(i) / count)
        var behind := maxf(head - distance, 0.0)
        var age := clampf(behind / length, 0.0, 1.0)
        var center := _point_at(distance)
        var tangent := _point_at(minf(distance + 0.5, _path_length)) - _point_at(maxf(distance - 0.5, 0.0))
        var normal := tangent.normalized().orthogonal()
        var taper := pow(1.0 - age, maxf(tail_taper_power, 0.01))
        var cap := clampf(behind / maxf(head_rounding_length, 0.01), 0.0, 1.0)
        var rounded_head := sqrt(maxf(0.0, 1.0 - (1.0 - cap) * (1.0 - cap)))
        # 起点也逐渐展开；到终点收口。裁切不重映射 age，避免吸收时色带跳变。
        var birth := clampf(distance / maxf(stripe_width * 0.5, 0.5), 0.0, 1.0)
        var absorption := 1.0
        if absorption_length > 0.0:
            absorption = sqrt(clampf((_path_length - distance) / absorption_length, 0.0, 1.0))
        var half_width := maxf(stripe_width, 1.0) * 0.5 * taper * rounded_head * birth * absorption
        vertices.append(center + normal * half_width)
        vertices.append(center - normal * half_width)
        uvs.append(Vector2(age, 0.0))
        uvs.append(Vector2(age, 1.0))
        if i < count:
            var base := i * 2
            indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 1, base + 3, base + 2]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    _mesh_instance.mesh = mesh


func _draw() -> void:
    if not Engine.is_editor_hint() or not show_path_guide or _points.size() < 2:
        return
    draw_polyline(_points, Color(0.4, 0.75, 0.85, 0.25), 1.0)
    draw_dashed_line(_start, _control, Color(0.6, 0.7, 0.8, 0.3), 1.0, 4.0)
    draw_dashed_line(_control, _end, Color(0.6, 0.7, 0.8, 0.3), 1.0, 4.0)
    draw_circle(_control, 3.0, Color("dfba76"), false, 1.0)
