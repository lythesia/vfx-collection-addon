@tool
class_name ThunderCloud
extends Node2D
## 像素雷云：几块椭圆云团叠成轮廓，噪声扰动边缘，按明暗编号上色；可连接 Lightning 从云内放电。
## 两步渲染：状态着色器在低分辨率画布上记录每格的云团编号和明暗编号，
## 显示着色器读取后选调色板颜色并叠加放电提亮，最近邻放大 Pixel Size 倍。
## 放电时间轴：云内预亮 → 闪电劈下、命中时满亮 → 与闪电余光一起消退。

## start / target 为全局坐标；puff 为起点所在的云团（随机布局时为 null）。
signal discharge_started(start: Vector2, target: Vector2, puff: CloudPuff)
signal struck

const MAX_PUFFS := 16
const STATE_SHADER := preload("res://addons/vfx_collection/thunder_cloud/cloud_state.gdshader")
const DISPLAY_SHADER := preload("res://addons/vfx_collection/thunder_cloud/cloud_display.gdshader")
## 没有连接闪电（或在编辑器中预览）时，从预亮结束到命中的秒数。
const FALLBACK_STRIKE_DELAY := 0.025
## 闪电迟迟没有发出 struck 时，最多等待的秒数。
const STRUCK_TIMEOUT := 0.5

@export_group("Canvas")
## 低分辨率画布的格数。节点原点位于画布中心。
@export var canvas_size := Vector2i(120, 56):
    set(value):
        canvas_size = value.max(Vector2i(8, 8))
        _resize_canvas()
## 每格对应多少本地单位。CloudPuff 子节点用本地坐标，改变它只改变像素颗粒的粗细。
@export_range(1, 8, 1) var pixel_size: int = 2:
    set(value):
        pixel_size = maxi(value, 1)
        _resize_canvas()

@export_group("Layout")
## 有 CloudPuff 子节点时使用子节点（手动摆放）；没有时按下面的参数随机摆放（单位为格）。
@export var layout_seed: int = 7
## 后排：高低错落、决定顶部轮廓的云团，没有暗部。
@export_range(1, 8, 1) var back_count: int = 5
## 前排：更宽更扁的云团，打开暗部。
@export_range(0, 8, 1) var front_count: int = 3
## 云团中心横向分布的总宽度（格）。两端的云团小，中间的大。
@export_range(8.0, 200.0, 1.0, "or_greater") var cloud_width: float = 80.0
## 后排 / 前排中间最大云团的半轴（格）。
@export var back_radius := Vector2(13.0, 11.0)
@export var front_radius := Vector2(18.0, 8.0)
## 后排云团中心额外随机上移的上限（格），让顶部有高有低。
@export_range(0.0, 10.0, 0.5) var height_jitter: float = 3.0
## 把随机布局生成为 CloudPuff 子节点（会替换已有的 CloudPuff 子节点）。
@export_tool_button("Bake Layout / 生成子节点", "Edit") var bake_layout_action: Callable = bake_layout
@export_tool_button("New Seed / 换一组", "RandomNumberGenerator") var reseed_action: Callable = reseed_layout

@export_group("Motion")
@export var motion_enabled: bool = true
## 整体节奏倍率。
@export_range(0.0, 4.0, 0.05) var motion_speed: float = 1.0
## 各云团上下左右漂移的幅度（格）。
@export var drift_amplitude := Vector2(1.0, 0.7)
## 宽窄变化比例。
@export_range(0.0, 0.2, 0.005) var breathe_amount: float = 0.04
## 旋转摆动（弧度）。
@export_range(0.0, 0.3, 0.005) var wobble_amount: float = 0.03
## 亮部椭圆的横向摆动（云团半径比例）。
@export_range(0.0, 0.2, 0.005) var highlight_sway: float = 0.04
## 噪声采样位置的移动速度（噪声坐标 / 秒）。
@export var noise_velocity := Vector2(0.12, -0.04)

@export_group("Noise")
## 噪声带来的判断位置移动量上限（格）。
@export_range(0.0, 4.0, 0.05) var warp_amount: float = 0.85
## 噪声采样频率：每格对应的噪声坐标。越大轮廓起伏越碎。
@export_range(0.01, 1.0, 0.01) var noise_scale: float = 0.18
@export var noise_seed: int = 0

@export_group("Shading")
## 暗部分界线在云团中心下方的位置（纵向半径的比例）。只作用于打开暗部的云团。
@export_range(-1.0, 1.0, 0.01) var shadow_edge: float = 0.57
## 分界线正弦起伏的幅度和频率。
@export_range(0.0, 0.5, 0.01) var fold_amplitude: float = 0.11
@export_range(0.0, 12.0, 0.1) var fold_frequency: float = 3.2
## 分界线倾斜：越大右侧暗部越高。
@export_range(-0.5, 0.5, 0.01) var shadow_tilt: float = 0.12
## 亮部 = 在椭圆 A 内且不在椭圆 B 内。中心和半径都按云团半径取比例。
@export var highlight_a_center := Vector2(-0.15, -0.42)
@export var highlight_a_radius := Vector2(0.65, 0.68)
@export var highlight_b_center := Vector2(0.23, -0.04)
@export var highlight_b_radius := Vector2(0.6, 0.43)

@export_group("Palette")
@export var dark_color := Color("262b44")
@export var main_color := Color("3f4766")
@export var light_color := Color("68739a")
## 放电提亮后的浅蓝和骨白，与 Lightning 默认配色一致。
@export var flash_color := Color("8ad4ff")
@export var core_color := Color("f1ead6")

@export_group("Flash")
## 闪电劈下前云内预亮的强度和时长。
@export_range(0.0, 1.0, 0.01) var pre_flash_strength: float = 0.5
@export_range(0.0, 0.5, 0.005, "or_greater") var pre_flash_duration: float = 0.06
## 命中后满亮保持的秒数，以及之后线性消退到 0 的秒数。
@export_range(0.0, 0.5, 0.005, "or_greater") var flash_hold: float = 0.06
@export_range(0.01, 1.0, 0.005, "or_greater") var flash_fade: float = 0.16
## 起点云团固定满亮；其他云团按自身半径计算到放电点的距离，1 倍半径内满亮，
## Flash Reach 倍半径外不受影响。设为 1 时只有起点云团发亮。
@export_range(1.0, 6.0, 0.05) var flash_reach: float = 2.5
## 满亮时暗部 / 主体 / 亮部分别提升的调色板级数（暗 → 主体 → 亮 → 浅蓝 → 骨白）。
@export var flash_boost := Vector3(1.0, 2.0, 2.0)

@export_group("Discharge")
## 放电时把它的 Start 移到云内起点、End 移到 Strike Target，再播放。
@export var lightning: Lightning:
    set(value):
        if is_instance_valid(lightning) and lightning.struck.is_connected(_on_lightning_struck):
            lightning.struck.disconnect(_on_lightning_struck)
        lightning = value
        if is_instance_valid(lightning):
            lightning.struck.connect(_on_lightning_struck)
## 落点。为空时保留闪电 End 原来的位置。
@export var strike_target: Node2D
## 一次 discharge() 连续放电的次数和间隔。每次重新选云内起点，落点不变。
@export_range(1, 8, 1) var burst_count: int = 1
@export_range(0.05, 2.0, 0.01, "or_greater") var burst_interval: float = 0.3
## 运行时按随机间隔自动放电。
@export var auto_discharge: bool = false
@export var auto_interval := Vector2(1.2, 2.6)
## 播放速度倍率，同时作用于漂移和放电；不会改动 Lightning 自己的倍率。
@export_range(0.01, 4.0, 0.01) var time_scale: float = 1.0

@export_group("Editor Preview")
@export var show_guides: bool = true:
    set(value):
        show_guides = value
        queue_redraw()
        for puff in get_puff_nodes():
            puff.queue_redraw()
@export var preview_playing: bool = true
@export_tool_button("Discharge / 放电", "Play") var discharge_action: Callable = discharge

var _viewport: SubViewport
var _state_rect: ColorRect
var _sprite: Sprite2D
var _state_material := ShaderMaterial.new()
var _display_material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _layout_key: Array = []
## 每项：{ "center", "radius", "rotation", "has_shadow", "phase" }，单位为格，相对画布中心。
var _generated: Array[Dictionary] = []
var _shapes := PackedVector4Array()
var _params := PackedVector4Array()
var _count: int = 0
var _clock: float = 0.0
## 每项：{ "time": float, "sources": Array[CloudPuff] }
var _queue: Array[Dictionary] = []
## 与 _shapes 一一对应的 CloudPuff 节点；随机布局时为 null。
var _active_nodes: Array[CloudPuff] = []
## 当前放电起点云团在 _shapes 中的序号；-1 表示没有。
var _source_index: int = -1
var _auto_timer: float = 0.0
## 当前放电已经过的秒数；< 0 表示没有放电。
var _flash_elapsed: float = -1.0
var _hit_at: float = INF
var _bolt_fired: bool = false
## 云内起点，单位为格，相对画布中心。
var _start_cell := Vector2.ZERO


func _ready() -> void:
    _rng.randomize()
    _state_material.shader = STATE_SHADER
    _display_material.shader = DISPLAY_SHADER
    _shapes.resize(MAX_PUFFS)
    _params.resize(MAX_PUFFS)
    _build_canvas()
    _auto_timer = _rng.randf_range(0.3, 0.8)
    _update_puffs()
    _push_uniforms()


func _build_canvas() -> void:
    _viewport = SubViewport.new()
    _viewport.transparent_bg = true
    _viewport.disable_3d = true
    _viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    _viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
    add_child(_viewport, false, INTERNAL_MODE_FRONT)
    _state_rect = ColorRect.new()
    _state_rect.material = _state_material
    _viewport.add_child(_state_rect)
    _sprite = Sprite2D.new()
    _sprite.centered = false
    _sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _sprite.show_behind_parent = true
    _sprite.material = _display_material
    _sprite.texture = _viewport.get_texture()
    add_child(_sprite, false, INTERNAL_MODE_FRONT)
    _resize_canvas()


func _resize_canvas() -> void:
    if _viewport == null:
        return
    _viewport.size = canvas_size
    _state_rect.size = Vector2(canvas_size)
    _sprite.scale = Vector2.ONE * pixel_size
    _sprite.position = - Vector2(_origin()) * pixel_size


func _origin() -> Vector2i:
    @warning_ignore("integer_division")
    return canvas_size / 2


## 连续放电 count 次，每次重新选择云内起点。
## sources 为空时从勾选 Discharge Source 的云团中随机（都没勾选则从前排随机）；
## 传一块即固定从它放电，传多块则每次在其中随机。
func discharge(count: int = burst_count, sources: Array[CloudPuff] = []) -> void:
    _queue.clear()
    for i in range(maxi(count, 1)):
        _queue.append({"time": _clock + i * burst_interval, "sources": sources.duplicate()})


## 从指定云团放电一次。
func discharge_from(puff: CloudPuff) -> void:
    discharge(1, [puff])


## 全局坐标处最前排的可见云团（按当前漂移后的椭圆判断，不含噪声扰动）；没有时返回 null。
func get_puff_at(global_point: Vector2) -> CloudPuff:
    var p := to_local(global_point) / pixel_size + Vector2(_origin())
    for i in range(_count - 1, -1, -1):
        if _active_nodes[i] == null:
            continue
        var shape := _shapes[i]
        var q := (p - Vector2(shape.x, shape.y)).rotated(-_params[i].y) / Vector2(shape.z, shape.w)
        if q.dot(q) <= 1.0:
            return _active_nodes[i]
    return null


func is_discharging() -> bool:
    return _flash_elapsed >= 0.0 or not _queue.is_empty()


## 把随机布局生成为 CloudPuff 子节点，替换已有的 CloudPuff 子节点，之后可在编辑器里拖动调整。
func bake_layout() -> void:
    for puff in get_puff_nodes():
        remove_child(puff)
        puff.queue_free()
    var scene_owner: Node = self
    if Engine.is_editor_hint() and is_inside_tree():
        var root := get_tree().edited_scene_root
        if root != null and root != self:
            scene_owner = root
    var index := 1
    for data in _generated_layout():
        var puff := CloudPuff.new()
        puff.name = "Puff%d" % index
        puff.position = data.center * pixel_size
        puff.rotation = data.rotation
        puff.radius = data.radius * pixel_size
        puff.has_shadow = data.has_shadow
        puff.phase = data.phase
        add_child(puff)
        puff.owner = scene_owner
        index += 1


## 换一组随机布局。只在没有 CloudPuff 子节点时生效。
func reseed_layout() -> void:
    layout_seed = randi() % 100000


## 参与绘制的 CloudPuff 子节点，按绘制顺序（越靠后越在前排）。
func get_puff_nodes() -> Array[CloudPuff]:
    var result: Array[CloudPuff] = []
    for child in get_children():
        if child is CloudPuff:
            result.append(child)
    return result


## 本地坐标下的一个随机云内起点（所选云团的中下部），规则同 discharge() 的 sources。
func pick_discharge_point(sources: Array[CloudPuff] = []) -> Vector2:
    return _random_point_in(_pick_source_index(sources)) * pixel_size


func _process(delta: float) -> void:
    var step := delta * time_scale
    if Engine.is_editor_hint() and not preview_playing:
        step = 0.0
    _clock += step
    if auto_discharge and not Engine.is_editor_hint() and not is_discharging():
        _auto_timer -= step
        if _auto_timer <= 0.0:
            _auto_timer = _rng.randf_range(auto_interval.x, maxf(auto_interval.x, auto_interval.y))
            discharge()
    while not _queue.is_empty() and _clock >= _queue[0].time:
        var sources: Array[CloudPuff] = []
        sources.assign(_queue.pop_front().sources)
        _begin_discharge(sources)
    if _flash_elapsed >= 0.0:
        _flash_elapsed += step
        if not _bolt_fired and _flash_elapsed >= pre_flash_duration:
            _fire_bolt()
        if _hit_at == INF and _flash_elapsed >= pre_flash_duration + STRUCK_TIMEOUT:
            _hit_at = _flash_elapsed
    _update_puffs()
    _push_uniforms()
    if Engine.is_editor_hint():
        queue_redraw()


#region Layout

## 当前参与绘制的云团数据（单位为格）。有 CloudPuff 子节点时读取子节点，否则使用随机布局。
func _active_puffs() -> Array[Dictionary]:
    var nodes := get_puff_nodes()
    if nodes.is_empty():
        var key := [layout_seed, back_count, front_count, cloud_width, back_radius, front_radius,
            height_jitter]
        if key != _layout_key:
            _layout_key = key
            _generated = _generated_layout()
        return _generated
    var result: Array[Dictionary] = []
    for puff in nodes:
        if puff.visible and result.size() < MAX_PUFFS:
            result.append(_puff_data(puff.position / pixel_size, puff.get_effective_radius() / pixel_size,
                puff.rotation, puff.has_shadow, puff.phase, puff))
    return result


func _puff_data(center: Vector2, radius: Vector2, angle: float, shadow: bool, phase: float,
        node: CloudPuff = null) -> Dictionary:
    return {"center": center, "radius": radius, "rotation": angle, "has_shadow": shadow,
        "phase": phase, "node": node}


## 后排几块高低错落的椭圆决定顶部轮廓，前排更宽更扁的椭圆压在下面并打开暗部。
## 两端小、中间大；后排按大小排序，大的在前。
func _generated_layout() -> Array[Dictionary]:
    var rng := RandomNumberGenerator.new()
    rng.seed = layout_seed
    var front_line := (back_radius.y * 1.75 + height_jitter - front_radius.y) * 0.5
    var back: Array[Dictionary] = []
    for i in range(back_count):
        var u := clampf((i + 0.5 + rng.randf_range(-0.2, 0.2)) / back_count, 0.0, 1.0)
        var size := lerpf(0.55, 1.0, sin(PI * u))
        var radius := back_radius * size * rng.randf_range(0.88, 1.12)
        var center := Vector2((u - 0.5) * cloud_width,
            front_line - radius.y * 0.75 - rng.randf_range(0.0, height_jitter))
        back.append(_puff_data(center, radius, rng.randf_range(-0.12, 0.12), false,
            rng.randf_range(0.0, TAU)))
    back.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.radius.y < b.radius.y)
    var result: Array[Dictionary] = back
    for i in range(front_count):
        var u := clampf((i + 0.5 + rng.randf_range(-0.15, 0.15)) / front_count, 0.0, 1.0)
        var size := lerpf(0.7, 1.0, sin(PI * u))
        var radius := front_radius * size * rng.randf_range(0.9, 1.1)
        var center := Vector2((u - 0.5) * cloud_width * 0.72, front_line + rng.randf_range(-1.0, 1.0))
        result.append(_puff_data(center, radius, rng.randf_range(-0.06, 0.06), true,
            rng.randf_range(0.0, TAU)))
    return result.slice(0, MAX_PUFFS)

#endregion


#region Animation & uniforms

## 每块云团小幅漂移、宽窄和亮部轻微变化；频率按相位错开，整体不会散开。
func _update_puffs() -> void:
    var list := _active_puffs()
    _count = list.size()
    _active_nodes.resize(_count)
    for i in range(_count):
        _active_nodes[i] = list[i].node
    var origin := Vector2(_origin())
    var t := _clock * motion_speed if motion_enabled else 0.0
    for i in range(MAX_PUFFS):
        if i >= _count:
            _shapes[i] = Vector4(0.0, 0.0, 1.0, 1.0)
            _params[i] = Vector4.ZERO
            continue
        var puff := list[i]
        var phase: float = puff.phase
        var base_radius: Vector2 = puff.radius
        var rate := 0.75 + 0.5 * fposmod(phase * 0.618 + i * 0.37, 1.0)
        var center: Vector2 = puff.center + origin + Vector2(
            sin(t * rate + phase) * drift_amplitude.x,
            sin(t * rate * 1.31 + phase * 2.0) * drift_amplitude.y)
        var breathe := sin(t * rate * 0.87 + phase * 3.0) * breathe_amount
        var radius := Vector2(base_radius.x * (1.0 + breathe), base_radius.y * (1.0 - breathe * 0.5))
        var angle: float = puff.rotation + sin(t * rate * 0.6 + phase) * wobble_amount
        var sway := sin(t * rate * 0.7 + phase * 1.7) * highlight_sway
        _shapes[i] = Vector4(center.x, center.y, maxf(radius.x, 0.5), maxf(radius.y, 0.5))
        _params[i] = Vector4(1.0 if puff.has_shadow else 0.0, angle, phase + t * rate * 0.5, sway)


func _push_uniforms() -> void:
    if _viewport == null:
        return
    var state := _state_material
    state.set_shader_parameter(&"canvas_size", Vector2(canvas_size))
    state.set_shader_parameter(&"puff_count", _count)
    state.set_shader_parameter(&"puff_shapes", _shapes)
    state.set_shader_parameter(&"puff_params", _params)
    state.set_shader_parameter(&"warp_amount", warp_amount)
    state.set_shader_parameter(&"noise_scale", noise_scale)
    state.set_shader_parameter(&"noise_offset", noise_velocity * (_clock if motion_enabled else 0.0))
    state.set_shader_parameter(&"noise_seed", noise_seed)
    state.set_shader_parameter(&"shadow_edge", shadow_edge)
    state.set_shader_parameter(&"fold_amplitude", fold_amplitude)
    state.set_shader_parameter(&"fold_frequency", fold_frequency)
    state.set_shader_parameter(&"shadow_tilt", shadow_tilt)
    state.set_shader_parameter(&"highlight_a_center", highlight_a_center)
    state.set_shader_parameter(&"highlight_a_radius", highlight_a_radius)
    state.set_shader_parameter(&"highlight_b_center", highlight_b_center)
    state.set_shader_parameter(&"highlight_b_radius", highlight_b_radius)
    var display := _display_material
    display.set_shader_parameter(&"dark_color", dark_color)
    display.set_shader_parameter(&"main_color", main_color)
    display.set_shader_parameter(&"light_color", light_color)
    display.set_shader_parameter(&"flash_color", flash_color)
    display.set_shader_parameter(&"core_color", core_color)
    display.set_shader_parameter(&"puff_shapes", _shapes)
    display.set_shader_parameter(&"flash_point", _start_cell + Vector2(_origin()) + Vector2(0.5, 0.5))
    display.set_shader_parameter(&"flash_source", _source_index)
    display.set_shader_parameter(&"flash_strength", _flash_strength())
    display.set_shader_parameter(&"flash_reach", flash_reach)
    display.set_shader_parameter(&"flash_boost", flash_boost)

#endregion


#region Discharge

func _begin_discharge(sources: Array[CloudPuff]) -> void:
    _source_index = _pick_source_index(sources)
    _start_cell = _random_point_in(_source_index)
    _flash_elapsed = 0.0
    _hit_at = INF
    _bolt_fired = false
    var puff: CloudPuff = _active_nodes[_source_index] if _source_index >= 0 else null
    discharge_started.emit(to_global(_start_cell * pixel_size), _target_global(), puff)


func _target_global() -> Vector2:
    if is_instance_valid(strike_target):
        return strike_target.global_position
    if is_instance_valid(lightning):
        var end := lightning.get_node_or_null(lightning.end_marker) as Node2D
        if end != null:
            return end.global_position
    return global_position


## 候选云团优先级：sources 中可见的云团 → 勾选 Discharge Source 的云团 → 前排云团 → 全部。
## 返回在 _shapes 中的序号；没有云团时为 -1。
func _pick_source_index(sources: Array[CloudPuff] = []) -> int:
    var candidates: Array[int] = []
    for i in range(_count):
        if _active_nodes[i] != null and _active_nodes[i] in sources:
            candidates.append(i)
    if candidates.is_empty():
        for i in range(_count):
            if _active_nodes[i] != null and _active_nodes[i].discharge_source:
                candidates.append(i)
    if candidates.is_empty():
        for i in range(_count):
            if _params[i].x > 0.5:
                candidates.append(i)
    if candidates.is_empty():
        for i in range(_count):
            candidates.append(i)
    if candidates.is_empty():
        return -1
    return candidates[_rng.randi() % candidates.size()]


## 在序号为 index 的云团中下部随机取一点（格，相对画布中心）。
func _random_point_in(index: int) -> Vector2:
    if index < 0:
        return Vector2.ZERO
    var shape := _shapes[index]
    var point := Vector2(shape.x + _rng.randf_range(-0.35, 0.35) * shape.z,
        shape.y + _rng.randf_range(0.1, 0.4) * shape.w)
    return (point - Vector2(_origin())).floor()


## 两次放电共用同一个起点：闪电的 Start 跟随云内起点，End 跟随落点。
func _fire_bolt() -> void:
    _bolt_fired = true
    if Engine.is_editor_hint() or not is_instance_valid(lightning):
        _hit_at = pre_flash_duration + FALLBACK_STRIKE_DELAY
        if not Engine.is_editor_hint():
            struck.emit()
        return
    var start := lightning.get_node_or_null(lightning.start_marker) as Node2D
    var end := lightning.get_node_or_null(lightning.end_marker) as Node2D
    if start != null:
        start.global_position = to_global(_start_cell * pixel_size)
    if end != null:
        end.global_position = _target_global()
    lightning.play()


func _on_lightning_struck() -> void:
    if _bolt_fired and _hit_at == INF:
        _hit_at = _flash_elapsed
        struck.emit()


func _flash_strength() -> float:
    if _flash_elapsed < 0.0:
        return 0.0
    if _flash_elapsed < _hit_at:
        return pre_flash_strength
    var since := _flash_elapsed - _hit_at - flash_hold
    if since < 0.0:
        return 1.0
    var strength := 1.0 - since / flash_fade
    if strength <= 0.0:
        _flash_elapsed = -1.0
        return 0.0
    return strength

#endregion


func _draw() -> void:
    if not Engine.is_editor_hint() or not show_guides:
        return
    var origin := Vector2(_origin())
    draw_rect(Rect2(-origin * pixel_size, Vector2(canvas_size) * pixel_size),
        Color(0.6, 0.7, 0.8, 0.25), false, 1.0)
    # CloudPuff 子节点自己绘制轮廓；这里只画随机布局的椭圆。
    var guide_count := _count if get_puff_nodes().is_empty() else 0
    for i in range(guide_count):
        var shape := _shapes[i]
        var angle: float = _params[i].y
        var points := PackedVector2Array()
        for k in range(33):
            var theta := TAU * k / 32.0
            var offset := Vector2(cos(theta) * shape.z, sin(theta) * shape.w).rotated(angle)
            points.append((Vector2(shape.x, shape.y) - origin + offset) * pixel_size)
        var color := Color(0.87, 0.73, 0.46, 0.6) if _params[i].x > 0.5 else Color(0.55, 0.75, 0.9, 0.45)
        draw_polyline(points, color, 1.0)
    if _flash_elapsed >= 0.0:
        draw_circle(_start_cell * pixel_size, 3.0, Color(1.0, 1.0, 1.0, 0.8), false, 1.0)
