@tool
class_name Lightning
extends Node2D
## 像素落雷：单雷 / 树状落雷。形状参数以「渲染像素」为单位，Start / End 标记使用本地坐标。
## 时间轴：劈落 → 亮闪（骨白 + 亮片）→ 触地亮核与火花 → 余光逐级变暗。

signal struck
signal finished

const PRESET_BENDS = [
    Vector2(0.25, 0.16), Vector2(-0.2, 0.29), Vector2(0.05, 0.41), Vector2(-0.3, 0.53),
    Vector2(0.1, 0.66), Vector2(-0.12, 0.78), Vector2(0.15, 0.89)]
const PRESET_SPARKS = [Vector2(-5, -4), Vector2(5, -3), Vector2(-2, -9), Vector2(3, -10)]
const NOISE_SIZE := 64
const HIDDEN_LEVEL := 4

@export_group("Trunk")
@export_node_path("Node2D") var start_marker: NodePath = ^"Start"
@export_node_path("Node2D") var end_marker: NodePath = ^"End"
## 中间折点（不含起点和落点）：x = 横向幅度的倍数，正数向右；y = 起点到落点的下落比例 0~1。
## 生成时按 y 从上到下连接。
@export var bend_points: PackedVector2Array = PackedVector2Array(PRESET_BENDS)
## 横向幅度（像素）。所有折点的 x 都乘以它；越大折角越向两侧展开，起点和落点不动。
@export_range(0.0, 256.0, 1.0, "or_greater") var spread: float = 40.0
## 每次生成时中间点 X / Y 各自的随机偏移上限（像素）。取整后仍保留大轮廓。
@export_range(0.0, 4.0, 0.1) var jitter: float = 1.0
## 0 = 每次播放重新随机；其他值每次生成相同形状。
@export var random_seed: int = 0
@export_tool_button("Reset Bends / 恢复预设", "Reload") var reset_bends_action: Callable = reset_bends

@export_group("Branches")
## 开启后为树状落雷：1 条长分支 + 主干上的反侧短分支 + 长分支下半段的小侧枝。
@export var branches_enabled: bool = false:
    set(value):
        branches_enabled = value
        notify_property_list_changed()
## 长分支起点的主干点序号：0 = 起点，1 = 第一个中间折点……
## 所有分支都继承起点折点处入射段的横向方向（从左折向右的折点，分支向左）。
@export_range(1, 16, 1) var long_branch_from: int = 3
## 主干上短分支起点的序号。小侧枝起点由程序在长分支下半段随机选择。
@export_range(1, 16, 1) var short_branch_from: int = 2
## 长分支终点相对起点的横向距离（像素）。
@export_range(0.0, 128.0, 1.0, "or_greater") var long_branch_spread: float = 30.0
## 长分支下落到地面的比例；1 = 触地并产生较小的触地火花。
@export_range(0.1, 1.0, 0.01) var long_branch_drop: float = 1.0
## 短分支终点相对起点的偏移（像素）：x 向展开方向，y 向下。末端到达地面时也会产生小火花。
@export var short_branch_reach := Vector2(10.0, 16.0)
## 分支等分后中间点的交替横移（像素，按展开方向镜像）。元素个数 = 中间点数。
@export var long_branch_zigzag := PackedFloat32Array([3.0, -2.0, 3.0])
@export var short_branch_zigzag := PackedFloat32Array([2.0, -1.0])

@export_group("Palette")
## 高亮：贯通瞬间的主干、亮片和触地亮核。
@export var highlight_color := Color("f1ead6")
## 主体：亮闪后的主干、长分支和火花。
@export var main_color := Color("8ad4ff")
## 余光第一级（青蓝），也是短分支的亮闪颜色。
@export var glow_color := Color("3d8fc4")
## 余光第二级（深蓝），之后隐藏。
@export var fade_color := Color("284a80")

@export_group("Timing")
## 劈落：显示线从起点扫到落点的秒数。
@export_range(0.001, 0.5, 0.001, "or_greater") var strike_duration: float = 0.025
## 贯通后主干保持骨白的秒数。亮片只在劈落和这段时间显示。
@export_range(0.0, 0.5, 0.001, "or_greater") var flash_duration: float = 0.03
## 余光：主干保持主体色的秒数。
@export_range(0.0, 1.0, 0.005, "or_greater") var main_hold: float = 0.06
## 较弱的第二次放电：骨白亮闪后整道闪电熄灭 Discharge Gap 秒，再只用主体色显示
## 同一条主干像素线（无分支、无亮片），然后进入余光。关闭时亮闪后直接进入余光。
@export var second_discharge: bool = false
@export_range(0.0, 0.5, 0.005, "or_greater") var discharge_gap: float = 0.03
## 余光：青蓝、深蓝每级的秒数。分支比主干早一级消失。
@export_range(0.0, 1.0, 0.005, "or_greater") var afterglow_step: float = 0.04
## 触地亮核和火花的总时长，从贯通瞬间开始计时。
@export_range(0.01, 1.0, 0.005, "or_greater") var impact_duration: float = 0.06
## 播放速度倍率，便于慢放观察；同时作用于编辑器预览和运行时。
@export_range(0.01, 4.0, 0.01) var time_scale: float = 1.0
@export var autoplay: bool = false
@export var loop: bool = false
@export_range(0.0, 5.0, 0.05) var loop_delay: float = 0.6

@export_group("Flash Sliver")
## 在转向最大的折点沿下一段取一小段，平移 1 像素，用骨白显示。
@export var sliver_enabled: bool = true
@export_range(1, 12, 1) var sliver_length: int = 3

@export_group("Impact")
## 落点亮核为 3×4 矩形；以下为附加的细线和横条（像素）。
@export_range(0, 12, 1) var impact_spike_height: int = 4
@export_range(0, 12, 1) var impact_left_bar: int = 3
@export_range(0, 12, 1) var impact_right_bar: int = 4
## 横条所在行：0 = 矩形顶行，3 = 底行。左右默认错开。
@export_range(0, 3, 1) var impact_left_bar_row: int = 1
@export_range(0, 3, 1) var impact_right_bar_row: int = 2
## 火花最终位移（像素）。y 最小（最高）的一半先隐藏。
@export var spark_offsets: PackedVector2Array = PackedVector2Array(PRESET_SPARKS)
## 分支落点火花的位移倍率。
@export_range(0.0, 1.0, 0.05) var branch_spark_scale: float = 0.5

@export_group("Pixel Rendering")
## 每个渲染像素对应多少本地单位。建议根节点使用整数缩放。
@export_range(1, 8, 1) var pixel_size: int = 1

@export_group("Editor Preview")
@export var show_guides: bool = true
@export var preview_playing: bool = true
## 关闭 Preview Playing 后拖动查看（0 ~ 1 为完整生命周期）。
@export_range(0.0, 1.0, 0.001) var preview_progress: float = 0.15
@export_tool_button("Replay / 重播", "Play") var replay_action: Callable = play

var _rng := RandomNumberGenerator.new()
var _bend_noise := PackedVector2Array()
var _branch_noise := PackedFloat32Array()
var _twig_pick: float = 0.0
var _noise_version: int = 0
var _geometry_key: Array = []
var _trunk := PackedVector2Array()
## 每项：{ "pixels": PackedVector2Array, "level": int }，按绘制顺序排列，主干最后。
var _paths: Array[Dictionary] = []
var _sliver := PackedVector2Array()
## 每项：{ "point": Vector2, "small": bool }
var _impacts: Array[Dictionary] = []
var _top_y: float = 0.0
var _ground_y: float = 0.0
var _elapsed: float = 0.0
var _preview_elapsed: float = 0.0
var _playing: bool = false
var _has_played: bool = false
var _struck_emitted: bool = false
var _finished_emitted: bool = false


func _ready() -> void:
    _reroll()
    if not Engine.is_editor_hint() and autoplay:
        play()
    _rebuild_if_needed()
    queue_redraw()


## 重新随机形状并从头播放。
func play() -> void:
    _reroll()
    _elapsed = 0.0
    _preview_elapsed = 0.0
    _playing = true
    _has_played = true
    _struck_emitted = false
    _finished_emitted = false
    if Engine.is_editor_hint():
        preview_playing = true
    queue_redraw()


func stop() -> void:
    _playing = false
    _has_played = false
    _elapsed = 0.0
    queue_redraw()


func reset_bends() -> void:
    bend_points = PackedVector2Array(PRESET_BENDS)


func is_playing() -> bool:
    return _playing


## 完整生命周期（未乘 time_scale）。
func get_duration() -> float:
    var afterglow := _second_discharge_start() + main_hold + afterglow_step * 2.0
    return maxf(afterglow, strike_duration + impact_duration)


func _process(delta: float) -> void:
    var step := delta * time_scale
    var cycle := get_duration() + loop_delay
    if Engine.is_editor_hint():
        if preview_playing:
            _preview_elapsed += step
            if _preview_elapsed >= cycle:
                _preview_elapsed = 0.0
                _reroll()
    elif _playing:
        _elapsed += step
        if not _struck_emitted and _elapsed >= strike_duration:
            _struck_emitted = true
            struck.emit()
        if not _finished_emitted and _elapsed >= get_duration():
            _finished_emitted = true
            finished.emit()
            if not is_inside_tree() or is_queued_for_deletion():
                return
            if not loop:
                _playing = false
        if loop and _elapsed >= cycle:
            play()
    else:
        return
    _rebuild_if_needed()
    queue_redraw()


func _reroll() -> void:
    if random_seed != 0:
        _rng.seed = random_seed
    else:
        _rng.randomize()
    _bend_noise.resize(NOISE_SIZE)
    _branch_noise.resize(NOISE_SIZE)
    for i in range(NOISE_SIZE):
        _bend_noise[i] = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
        _branch_noise[i] = _rng.randf_range(-1.0, 1.0)
    _twig_pick = _rng.randf()
    _noise_version += 1


func _validate_property(property: Dictionary) -> void:
    var property_name: String = property.name
    if not branches_enabled and (property_name.begins_with("long_branch")
            or property_name.begins_with("short_branch")):
        property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR


#region Geometry

func _marker_grid(path: NodePath) -> Variant:
    var node := get_node_or_null(path) as Node2D
    if not is_instance_valid(node):
        return null
    return (to_local(node.global_position) / pixel_size).round()


func _rebuild_if_needed() -> void:
    var start: Variant = _marker_grid(start_marker)
    var end: Variant = _marker_grid(end_marker)
    var key := [start, end, bend_points, spread, jitter, _noise_version, branches_enabled,
        long_branch_from, short_branch_from, long_branch_spread, long_branch_drop,
        short_branch_reach, long_branch_zigzag, short_branch_zigzag, sliver_enabled, sliver_length]
    if key == _geometry_key:
        return
    _geometry_key = key
    _trunk.clear()
    _paths.clear()
    _sliver.clear()
    _impacts.clear()
    if start == null or end == null or end.y - start.y < 2.0:
        return
    _build(start, end)


func _build(start: Vector2, end: Vector2) -> void:
    _top_y = start.y
    _ground_y = end.y
    var bends := Array(bend_points)
    bends.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
    _trunk.append(start)
    for i in range(bends.size()):
        var bend: Vector2 = bends[i]
        var point := start.lerp(end, clampf(bend.y, 0.0, 1.0)) + Vector2(bend.x * spread, 0.0)
        point += _bend_noise[i % NOISE_SIZE] * jitter
        point.y = clampf(point.y, start.y, end.y)
        _trunk.append(point.round())
    _trunk.append(end)

    if branches_enabled and _trunk.size() > 2:
        var last_bend := _trunk.size() - 2
        var long_index := clampi(long_branch_from, 1, last_bend)
        var origin := _trunk[long_index]
        var side := _inherited_side(_trunk, long_index)
        var long_end := Vector2(origin.x + side * long_branch_spread,
            lerpf(origin.y, _ground_y, long_branch_drop)).round()
        var long_points := _branch(origin, long_end, side, long_branch_zigzag, 0)
        var short_index := clampi(short_branch_from, 1, last_bend)
        var short_origin := _trunk[short_index]
        var short_side := _inherited_side(_trunk, short_index)
        var short_points := _branch(short_origin, _short_end(short_origin, short_side), short_side,
            short_branch_zigzag, 16)
        var twig_index := _twig_index(long_points)
        var twig_origin := long_points[twig_index]
        var twig_side := _inherited_side(long_points, twig_index)
        var twig_points := _branch(twig_origin, _short_end(twig_origin, twig_side), twig_side,
            short_branch_zigzag, 32)
        for points in [short_points, twig_points]:
            _add_path(points, 2)
        _add_path(long_points, 1)
        for points in [long_points, short_points, twig_points]:
            if points[-1].y >= _ground_y:
                _impacts.append({"point": points[-1], "small": true})
    _add_path(_trunk, 0)
    _impacts.append({"point": end, "small": false})
    if sliver_enabled:
        _build_sliver()


## 分支继承折点处入射段的横向方向：从上往下看，向左走来再折向右的折点，分支向左生长。
## 入射段竖直时取出射段的反向。
func _inherited_side(points: PackedVector2Array, index: int) -> float:
    var incoming := points[index].x - points[index - 1].x
    if incoming != 0.0:
        return signf(incoming)
    if index + 1 >= points.size():
        return 1.0
    var outgoing := points[index + 1].x - points[index].x
    return -1.0 if outgoing > 0.0 else 1.0


func _short_end(origin: Vector2, side: float) -> Vector2:
    var target := origin + Vector2(side * short_branch_reach.x, maxf(short_branch_reach.y, 1.0))
    target.y = minf(target.y, _ground_y)
    return target.round()


func _branch(origin: Vector2, end: Vector2, side: float, zigzag: PackedFloat32Array,
        noise_base: int) -> PackedVector2Array:
    var points := PackedVector2Array([origin])
    var count := zigzag.size() + 1
    for i in range(1, count):
        var point := origin.lerp(end, float(i) / count)
        point.x += side * zigzag[i - 1] + _branch_noise[(noise_base + i) % NOISE_SIZE] * jitter
        points.append(point.round())
    points.append(end)
    return points


## 长分支下半段内的中间折点，随机选一个作为小侧枝起点。
func _twig_index(points: PackedVector2Array) -> int:
    var candidates: Array[int] = []
    var half := (points[0].y + points[-1].y) * 0.5
    for i in range(1, points.size() - 1):
        if points[i].y >= half:
            candidates.append(i)
    if candidates.is_empty():
        return maxi(points.size() - 2, 1)
    return candidates[mini(int(_twig_pick * candidates.size()), candidates.size() - 1)]


func _add_path(points: PackedVector2Array, level: int) -> void:
    var pixels := PackedVector2Array()
    for i in range(points.size() - 1):
        _rasterize(points[i], points[i + 1], pixels)
    _paths.append({"pixels": pixels, "level": level})


func _build_sliver() -> void:
    var best := -1
    var best_turn := -1.0
    for i in range(1, _trunk.size() - 1):
        var into := (_trunk[i] - _trunk[i - 1]).normalized()
        var out_of := (_trunk[i + 1] - _trunk[i]).normalized()
        if into == Vector2.ZERO or out_of == Vector2.ZERO:
            continue
        var turn := acos(clampf(into.dot(out_of), -1.0, 1.0))
        if turn > best_turn:
            best_turn = turn
            best = i
    if best < 0:
        return
    var incoming := _trunk[best] - _trunk[best - 1]
    var outgoing := _trunk[best + 1] - _trunk[best]
    # 沿入射方向的外侧平移；接近水平的段改为向上平移，避免与原线重叠。
    var shift := Vector2(-1.0 if incoming.x < 0.0 else 1.0, 0.0)
    if absf(outgoing.x) > absf(outgoing.y):
        shift = Vector2(0.0, -1.0)
    var pixels := PackedVector2Array()
    _rasterize(_trunk[best], _trunk[best + 1], pixels)
    for i in range(mini(sliver_length, pixels.size())):
        _sliver.append(pixels[i] + shift)


## Bresenham 1 像素折线，跳过与上一段相接的重复像素。
func _rasterize(a: Vector2, b: Vector2, out: PackedVector2Array) -> void:
    var x0 := int(a.x)
    var y0 := int(a.y)
    var x1 := int(b.x)
    var y1 := int(b.y)
    var dx := absi(x1 - x0)
    var dy := -absi(y1 - y0)
    var sx := 1 if x0 < x1 else -1
    var sy := 1 if y0 < y1 else -1
    var error := dx + dy
    while true:
        var pixel := Vector2(x0, y0)
        if out.is_empty() or out[-1] != pixel:
            out.append(pixel)
        if x0 == x1 and y0 == y1:
            break
        var doubled := error * 2
        if doubled >= dy:
            error += dy
            x0 += sx
        if doubled <= dx:
            error += dx
            y0 += sy

#endregion


#region Drawing

func _current_time() -> float:
    if Engine.is_editor_hint():
        return _preview_elapsed if preview_playing else preview_progress * get_duration()
    return _elapsed if _has_played else -1.0


## 余光（或第二次放电）开始的时刻。
func _second_discharge_start() -> float:
    var start := strike_duration + flash_duration
    return start + discharge_gap if second_discharge else start


## 0 = 高亮，1 = 主体，2 = 青蓝，3 = 深蓝，4 = 隐藏。分支在此基础上加自身亮度级。
func _phase(time: float) -> int:
    var edge := strike_duration + flash_duration
    if time < edge:
        return 0
    if second_discharge:
        edge += discharge_gap
        if time < edge:
            return HIDDEN_LEVEL
    edge += main_hold
    if time < edge:
        return 1
    edge += afterglow_step
    if time < edge:
        return 2
    edge += afterglow_step
    return 3 if time < edge else HIDDEN_LEVEL


func _color(level: int) -> Color:
    match level:
        0: return highlight_color
        1: return main_color
        2: return glow_color
    return fade_color


func _draw() -> void:
    if Engine.is_editor_hint() and show_guides:
        _draw_guides()
    var time := _current_time()
    if time < 0.0 or _paths.is_empty():
        return
    var reveal := lerpf(_top_y, _ground_y, clampf(time / strike_duration, 0.0, 1.0))
    var phase := _phase(time)
    var trunk_only := second_discharge and time >= _second_discharge_start()
    for path in _paths:
        var level: int = phase + path.level
        if level >= HIDDEN_LEVEL or trunk_only and path.level > 0:
            continue
        var color := _color(level)
        for pixel in path.pixels:
            if pixel.y <= reveal:
                _pixel(pixel, color)
    if phase == 0:
        for pixel in _sliver:
            if pixel.y <= reveal:
                _pixel(pixel, highlight_color)
    var impact_time := time - strike_duration
    if impact_time >= 0.0 and impact_time < impact_duration:
        for impact in _impacts:
            _draw_impact(impact.point, impact.small, impact_time / impact_duration)


func _draw_impact(point: Vector2, small: bool, progress: float) -> void:
    var dim := 1 if small else 0
    var x := point.x
    var y := point.y
    if progress < 0.3:
        var core_color := _color(dim)
        if small:
            _block(x, y - 1.0, 1, 2, core_color)
            _block(x - 1.0, y, 3, 1, core_color)
        else:
            _block(x - 1.0, y - 3.0, 3, 4, core_color)
            _block(x, y - 3.0 - impact_spike_height, 1, impact_spike_height, core_color)
            _block(x - 1.0 - impact_left_bar, y - 3.0 + impact_left_bar_row, impact_left_bar, 1, core_color)
            _block(x + 2.0, y - 3.0 + impact_right_bar_row, impact_right_bar, 1, core_color)
    elif progress < 0.5:
        if small:
            _block(x, y, 1, 1, _color(2))
        else:
            _block(x - 1.0, y - 1.0, 2, 2, _color(1))
    # 先快后慢：1 - (1 - p)^3。
    var travel := 1.0 - pow(1.0 - progress, 3.0)
    var scale_factor := branch_spark_scale if small else 1.0
    var origin := point + Vector2(0.0, -1.0 if small else -2.0)
    var spark_color := _color(1 + dim if progress < 0.5 else 2 + dim)
    var upper_limit := _upper_spark_limit()
    for offset in spark_offsets:
        if progress >= 0.6 and offset.y <= upper_limit:
            continue
        _pixel((origin + offset * scale_factor * travel).round(), spark_color)


## y 最小的一半火花在后段先隐藏；返回这一半中最大的 y。
func _upper_spark_limit() -> float:
    if spark_offsets.size() < 2:
        return -INF
    var heights := Array(spark_offsets).map(func(offset: Vector2) -> float: return offset.y)
    heights.sort()
    return heights[(spark_offsets.size() >> 1) - 1]


func _pixel(pixel: Vector2, color: Color) -> void:
    draw_rect(Rect2(pixel * pixel_size, Vector2.ONE * pixel_size), color)


func _block(x: float, y: float, width: int, height: int, color: Color) -> void:
    if width > 0 and height > 0:
        draw_rect(Rect2(Vector2(x, y) * pixel_size, Vector2(width, height) * pixel_size), color)


func _draw_guides() -> void:
    var start: Variant = _marker_grid(start_marker)
    var end: Variant = _marker_grid(end_marker)
    if start == null or end == null:
        return
    var center := Vector2.ONE * pixel_size * 0.5
    var bends := Array(bend_points)
    bends.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
    var guide := PackedVector2Array([start * pixel_size + center])
    for bend in bends:
        var point: Vector2 = start.lerp(end, clampf(bend.y, 0.0, 1.0)) + Vector2(bend.x * spread, 0.0)
        guide.append(point * pixel_size + center)
    guide.append(end * pixel_size + center)
    draw_polyline(guide, Color(0.55, 0.75, 0.9, 0.25), 1.0)
    draw_dashed_line(guide[0], guide[-1], Color(0.6, 0.7, 0.8, 0.2), 1.0, 4.0)
    for i in range(1, guide.size() - 1):
        draw_circle(guide[i], 2.0, Color(0.87, 0.73, 0.46, 0.5), false, 1.0)

#endregion
