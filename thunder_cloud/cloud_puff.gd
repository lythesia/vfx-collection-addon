@tool
class_name CloudPuff
extends Marker2D
## 雷云中的一块椭圆云团，作为 ThunderCloud 的直接子节点。可在 2D 视图里点选十字标记拖动。
## 位置 = 椭圆中心，旋转 = 椭圆旋转，Radius × Scale = 横向 / 纵向半轴，均为本地坐标（与 Pixel Size 无关）。
## 子节点顺序即绘制顺序：越靠后越在前排。隐藏的节点不参与绘制。

## 横向 / 纵向半轴（中心到左右边缘、上下边缘的距离）。也可以直接用缩放工具调整。
@export var radius := Vector2(12.0, 9.0):
    set(value):
        radius = value.max(Vector2.ONE)
        queue_redraw()
## 前排云团打开：底部压暗。
@export var has_shadow: bool = false:
    set(value):
        has_shadow = value
        queue_redraw()
## 加入默认的放电起点池：discharge() 不指定云团时，从勾选的云团中随机挑一块。
## 一块都没勾选时，从打开暗部的前排云团中随机。
@export var discharge_source: bool = false:
    set(value):
        discharge_source = value
        queue_redraw()
## 起伏相位：错开各云团的运动节奏，也用于暗部分界线的正弦起伏。
@export_range(0.0, 6.2832, 0.01) var phase: float = 0.0
@export_tool_button("Bake Scale / 缩放并入半径", "ToolScale") var bake_scale_action: Callable = bake_scale


## 把当前缩放并入 Radius，缩放恢复为 1。
func bake_scale() -> void:
    radius *= scale.abs()
    scale = Vector2.ONE


func get_cloud() -> ThunderCloud:
    return get_parent() as ThunderCloud


func get_effective_radius() -> Vector2:
    return radius * scale.abs()


func _notification(what: int) -> void:
    if what == NOTIFICATION_PARENTED or what == NOTIFICATION_UNPARENTED:
        update_configuration_warnings()


func _get_configuration_warnings() -> PackedStringArray:
    if get_cloud() == null:
        return PackedStringArray(["CloudPuff 需要作为 ThunderCloud 的直接子节点。"])
    return PackedStringArray()


func _draw() -> void:
    if not Engine.is_editor_hint():
        return
    var cloud := get_cloud()
    if cloud == null or not cloud.show_guides:
        return
    var points := PackedVector2Array()
    for k in range(49):
        var theta := TAU * k / 48.0
        points.append(Vector2(cos(theta) * radius.x, sin(theta) * radius.y))
    var color := Color(0.87, 0.73, 0.46, 0.7) if has_shadow else Color(0.55, 0.75, 0.9, 0.6)
    draw_polyline(points, color, -1.0)
    if discharge_source:
        var mark := PackedVector2Array([Vector2(0, -3), Vector2(3, 0), Vector2(0, 3), Vector2(-3, 0)])
        draw_colored_polygon(mark, Color(0.54, 0.83, 1.0, 0.9))
