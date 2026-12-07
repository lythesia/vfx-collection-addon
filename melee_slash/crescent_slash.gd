@tool
class_name CrescentSlash
extends Node2D
## Moving, double-tipped band. The ellipse is the fixed OUTER edge.
## Inner vertices contract radially in unit-circle space before ellipse scaling.

signal finished

const SLASH_SHADER = preload("res://addons/vfx_collection/melee_slash/crescent_palette.gdshader")
const DEFAULT_COLORS = [
    Color("392344"), Color("873e72"), Color("e77369"),
    Color("ffca83"), Color("fff7d6")]

@export_group("Palette")
## 1–5 colors ordered from inner/dark to outer/light; alpha is ignored.
@export var palette: PackedColorArray = PackedColorArray(DEFAULT_COLORS):
    set(value):
        palette = value.slice(0, 5) if not value.is_empty() else PackedColorArray(DEFAULT_COLORS)
        _dirty = true

@export_group("Ellipse")
@export var ellipse_center := Vector2.ZERO:
    set(value):
        ellipse_center = value
        _dirty = true
@export_range(4.0, 512.0, 0.5) var ellipse_radius: float = 52.0:
    set(value):
        ellipse_radius = clampf(value, 4.0, 512.0)
        _dirty = true
## Height / width. Radial thickness is stretched with the ellipse; pixels stay square.
@export_range(0.05, 4.0, 0.01) var ellipse_aspect_ratio: float = 0.55:
    set(value):
        ellipse_aspect_ratio = clampf(value, 0.05, 4.0)
        _dirty = true
@export_range(-180.0, 180.0, 1.0) var ellipse_rotation_degrees: float = 0.0:
    set(value):
        ellipse_rotation_degrees = value
        _dirty = true
@export_range(-360.0, 360.0, 1.0) var ellipse_start_angle_degrees: float = -140.0:
    set(value):
        ellipse_start_angle_degrees = value
        _dirty = true
## Signed angular travel: positive clockwise, negative counterclockwise.
@export_range(-360.0, 360.0, 1.0) var ellipse_sweep_degrees: float = 280.0:
    set(value):
        ellipse_sweep_degrees = clampf(value, -360.0, 360.0)
        _dirty = true

@export_group("Crescent Width")
## Maximum radial contraction as a fraction of the local ellipse radius.
## 0.5 requests halfway toward the center, not 0.5 pixels.
## Actual width is reduced when needed to keep the whole inner edge convex.
@export_range(0.01, 0.9, 0.01) var width_ratio: float = 0.55:
    set(value):
        width_ratio = clampf(value, 0.01, 0.9)
        _dirty = true
## Head position along the angular sweep at which the band is widest.
## Position this near the turn you want to emphasize; it is independent of curvature.
@export_range(0.05, 0.95, 0.01) var width_peak_position: float = 0.65:
    set(value):
        width_peak_position = clampf(value, 0.05, 0.95)
        _dirty = true
@export_range(0.0, 1.0, 0.01) var start_width_ratio: float = 0.15:
    set(value):
        start_width_ratio = clampf(value, 0.0, 1.0)
        _dirty = true
@export_range(0.0, 1.0, 0.01) var end_width_ratio: float = 0.15:
    set(value):
        end_width_ratio = clampf(value, 0.0, 1.0)
        _dirty = true
## 1 gives linear pointed ends. Larger values make longer, slimmer tips.
@export_range(1.0, 4.0, 0.05) var tip_power: float = 1.0:
    set(value):
        tip_power = clampf(value, 1.0, 4.0)
        _dirty = true

@export_group("Trail")
## Trail lifetime / swing time. Angular window, not a fixed distance.
@export_range(0.05, 1.0, 0.01) var trail_length: float = 0.5:
    set(value):
        trail_length = clampf(value, 0.05, 1.0)
        _dirty = true

@export_group("Animation")
## Total seconds INCLUDING the remaining trail's disappearance.
@export_range(0.05, 5.0, 0.01) var duration: float = 0.42:
    set(value):
        duration = clampf(value, 0.05, 5.0)
        _dirty = true
## Quantize animation time as well as the spatial pixel grid.
@export_range(1, 120, 1) var animation_fps: int = 30:
    set(value):
        animation_fps = clampi(value, 1, 120)
        _dirty = true
@export var autoplay: bool = false
@export var loop: bool = false
@export_range(0.0, 3.0, 0.05) var loop_delay: float = 0.35

@export_group("Pixel Rendering")
## World units per rendered pixel. Use integer node scales to keep edges crisp.
@export_range(1, 8, 1) var pixel_size: int = 1:
    set(value):
        pixel_size = clampi(value, 1, 8)
        _dirty = true
@export_range(16, 256, 1) var segments: int = 96:
    set(value):
        segments = clampi(value, 16, 256)
        _dirty = true

@export_group("Editor Preview")
@export var show_path_guide: bool = true:
    set(value):
        show_path_guide = value
        queue_redraw()

## Only affects the editor. Disable to scrub Preview Progress.
@export var preview_playing: bool = true:
    set(value):
        preview_playing = value
        _preview_elapsed = 0.0
        _dirty = true
## 0 = start; 1 = completely gone, including trail.
@export_range(0.0, 1.0, 0.001) var preview_progress: float = 0.4:
    set(value):
        preview_progress = clampf(value, 0.0, 1.0)
        _dirty = true
@export_tool_button("Replay / 重播", "Play") var replay_action: Callable = play

var _ellipse_length_key: Array = []
var _ellipse_distances := PackedFloat32Array()
var _dirty: bool = true
var _preview_elapsed: float = 0.0
var _elapsed: float = 0.0
var _playing: bool = false
var _finished_emitted: bool = false
var _last_progress: float = -1.0
var _curvature_width_scale: float = 1.0
var _viewport: SubViewport
var _mesh_instance: MeshInstance2D
var _sprite: Sprite2D
var _material: ShaderMaterial
var _vertices := PackedVector2Array()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()



func _ready() -> void:
    _ensure_renderer()
    if not Engine.is_editor_hint() and autoplay:
        play()
    _refresh()


func play() -> void:
    _elapsed = 0.0
    _preview_elapsed = 0.0
    _finished_emitted = false
    _playing = true
    if Engine.is_editor_hint():
        preview_playing = true
    _dirty = true


func stop() -> void:
    _playing = false
    _elapsed = 0.0
    if Engine.is_editor_hint():
        preview_playing = false
        preview_progress = 1.0
    _dirty = true
    if is_instance_valid(_mesh_instance):
        _mesh_instance.mesh = null


func _process(delta: float) -> void:
    if Engine.is_editor_hint():
        if preview_playing:
            _preview_elapsed = fmod(_preview_elapsed + delta, duration + maxf(loop_delay, 0.0))
    elif _playing:
        _elapsed += delta
        if _elapsed >= duration and not _finished_emitted:
            _finished_emitted = true
            finished.emit()
        if _elapsed >= duration + maxf(loop_delay, 0.0):
            if loop:
                _elapsed = fmod(_elapsed, duration + maxf(loop_delay, 0.0))
                _finished_emitted = false
            else:
                _playing = false
    _refresh()


func _refresh() -> void:
    _ensure_renderer()
    var progress: float = 1.0
    if Engine.is_editor_hint():
        progress = _timed_progress(_preview_elapsed) if preview_playing else preview_progress
    elif _playing:
        progress = _timed_progress(_elapsed)
    if not _dirty and is_equal_approx(progress, _last_progress):
        return
    if _dirty:
        _configure_renderer()
    _rebuild_mesh(progress)
    _last_progress = progress
    _dirty = false
    _viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _timed_progress(seconds: float) -> float:
    if seconds >= duration:
        return 1.0
    return floorf(seconds * animation_fps) / animation_fps / duration # make progress quantized by fps, not by `seconds / duration`


func _ensure_renderer() -> void:
    if is_instance_valid(_viewport):
        return
    # Internal, unowned children never become part of the saved scene.
    _viewport = get_node_or_null("_CrescentViewport") as SubViewport
    _sprite = get_node_or_null("_CrescentPixels") as Sprite2D
    if _viewport == null:
        _viewport = SubViewport.new()
        _viewport.name = "_CrescentViewport"
        add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
        _mesh_instance = MeshInstance2D.new()
        _mesh_instance.name = "Mesh"
        _viewport.add_child(_mesh_instance)
    else:
        _mesh_instance = _viewport.get_node("Mesh") as MeshInstance2D
    if _sprite == null:
        _sprite = Sprite2D.new()
        _sprite.name = "_CrescentPixels"
        add_child(_sprite, false, Node.INTERNAL_MODE_BACK)
    _material = ShaderMaterial.new()
    _material.shader = SLASH_SHADER
    _mesh_instance.material = _material
    _viewport.transparent_bg = true
    _viewport.disable_3d = true
    _viewport.msaa_2d = Viewport.MSAA_DISABLED
    _viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
    _sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _sprite.texture = _viewport.get_texture()
    _dirty = true


func _configure_renderer() -> void:
    # The band stays inside the ellipse; reserve a small raster margin. Align the
    # minimum to the pixel grid so resizing the texture does not shift the artwork.
    var bounds := _path_bounds().grow(2.0)
    var minimum := (bounds.position / pixel_size).floor() * pixel_size
    var maximum := (bounds.end / pixel_size).ceil() * pixel_size
    _viewport.size = Vector2i((maximum - minimum) / pixel_size).max(Vector2i(2, 2))
    _mesh_instance.position = -minimum / pixel_size
    _mesh_instance.scale = Vector2.ONE / pixel_size
    _sprite.centered = false
    _sprite.position = minimum
    _sprite.scale = Vector2.ONE * pixel_size
    queue_redraw()
    var colors := palette.duplicate()
    while colors.size() < 5:
        colors.append(colors[-1])
    _material.set_shader_parameter("palette", colors)
    _material.set_shader_parameter("color_count", palette.size())


func _ellipse_angle(t: float) -> float:
    return deg_to_rad(ellipse_start_angle_degrees + ellipse_sweep_degrees * t)


func _ellipse_axes() -> Vector2:
    return Vector2(ellipse_radius, ellipse_radius * ellipse_aspect_ratio)


func _ensure_ellipse_distances() -> void:
    var key := [ellipse_radius, ellipse_aspect_ratio, ellipse_start_angle_degrees, ellipse_sweep_degrees]
    if key == _ellipse_length_key:
        return
    _ellipse_length_key = key
    _ellipse_distances.resize(257)
    _ellipse_distances[0] = 0.0
    var axes := _ellipse_axes()
    var previous := Vector2(cos(_ellipse_angle(0.0)), sin(_ellipse_angle(0.0))) * axes
    for i in range(1, 257):
        var angle := _ellipse_angle(float(i) / 256.0)
        var point := Vector2(cos(angle), sin(angle)) * axes
        _ellipse_distances[i] = _ellipse_distances[i - 1] + previous.distance_to(point)
        previous = point


func _distance_along(t: float) -> float:
    _ensure_ellipse_distances()
    var offset := clampf(t, 0.0, 1.0) * 256.0
    var index := mini(int(offset), 255)
    return lerpf(_ellipse_distances[index], _ellipse_distances[index + 1], offset - index)


func _point(t: float) -> Vector2:
    var angle := _ellipse_angle(t)
    return ellipse_center + (Vector2(cos(angle), sin(angle)) * _ellipse_axes()).rotated(deg_to_rad(ellipse_rotation_degrees))


func _path_bounds() -> Rect2:
    var axes := _ellipse_axes()
    var rotation_angle := deg_to_rad(ellipse_rotation_degrees)
    var u := Vector2(axes.x, 0.0).rotated(rotation_angle)
    var v := Vector2(0.0, axes.y).rotated(rotation_angle)
    var extent := Vector2(Vector2(u.x, v.x).length(), Vector2(u.y, v.y).length())
    return Rect2(ellipse_center - extent, extent * 2.0)


func _stage_width(head: float) -> float:
    if head <= width_peak_position:
        return lerpf(start_width_ratio, 1.0, smoothstep(0.0, width_peak_position, head))
    return lerpf(1.0, end_width_ratio, smoothstep(width_peak_position, 1.0, head))


func _contraction(t: float, tail: float, head: float) -> float:
    # Exact zero at BOTH moving tips, including when the head reaches the endpoint.
    if t <= tail or t >= head:
        return 0.0
    var span := _distance_along(head) - _distance_along(tail)
    if span < 0.00001:
        return 0.0
    var u := clampf((_distance_along(t) - _distance_along(tail)) / span, 0.0, 1.0)
    var tips := pow(maxf(0.0, sin(PI * u)), tip_power)
    # Growing and dying windows narrow continuously instead of popping to full width.
    var window_scale := clampf((head - tail) / trail_length, 0.0, 1.0)
    return width_ratio * _stage_width(head) * tips * window_scale


func _inner_point(t: float, tail: float, head: float, width_scale: float = 1.0) -> Vector2:
    # Affine image of a radial unit-circle strip. All radii stay positive, so
    # ordered samples cannot fold inward across the center, even on a flat ellipse.
    return ellipse_center + (_point(t) - ellipse_center) * (1.0 - _contraction(t, tail, head) * width_scale)


func _first_positive_root(a: float, b: float, c: float) -> float:
    # The turn starts positive at width scale 0. Its first positive root is the
    # first forbidden width; later roots must not let a concave interval through.
    if absf(a) < 0.0000000001:
        return -c / b if b < -0.0000000001 else INF
    var discriminant := b * b - 4.0 * a * c
    if discriminant < 0.0:
        return INF
    # Stable quadratic formula, avoiding cancellation for a nearly linear turn.
    var q := -0.5 * (b + (1.0 if b >= 0.0 else -1.0) * sqrt(discriminant))
    if is_zero_approx(q):
        return INF
    var root_a := q / a
    var root_b := c / q
    return minf(root_a if root_a > 0.0 else INF, root_b if root_b > 0.0 else INF)


func _convex_width_scale(tail: float, head: float, count: int) -> float:
    # Work BEFORE ellipse stretching: a positive affine transform preserves the
    # sign of every turn. Use the exact mesh samples, including both pointed ends.
    var outer := PackedVector2Array()
    var inset := PackedVector2Array()
    var middle_angle := _ellipse_angle((tail + head) * 0.5)
    for i in range(count + 1):
        var t := lerpf(tail, head, float(i) / count)
        var angle := _ellipse_angle(t) - middle_angle
        var point := Vector2(cos(angle), sin(angle))
        outer.append(point)
        inset.append(point * _contraction(t, tail, head))
    var scale_limit := 1.0
    var direction := signf(ellipse_sweep_degrees)
    for i in range(1, count):
        var before := outer[i] - outer[i - 1]
        var after := outer[i + 1] - outer[i]
        var inset_before := inset[i] - inset[i - 1]
        var inset_after := inset[i + 1] - inset[i]
        var outer_turn := before.cross(after) * direction
        # Below floating-point precision the visible window is subpixel anyway.
        if outer_turn <= 0.0:
            continue
        # cross(before - k*inset_before, after - k*inset_after) is quadratic.
        # Retain 10% of the original positive turn so the result still bows outward
        # rather than merely sitting at a straight/inflection boundary.
        var a := inset_before.cross(inset_after) * direction / outer_turn
        var b := -(inset_before.cross(after) + before.cross(inset_after)) * direction / outer_turn
        scale_limit = minf(scale_limit, _first_positive_root(a, b, 0.9))
    # A small margin absorbs float error at the limiting sample.
    return scale_limit * 0.98 if scale_limit < 1.0 else 1.0


func _rebuild_mesh(progress: float) -> void:
    _vertices.clear()
    _uvs.clear()
    _indices.clear()
    _curvature_width_scale = 1.0
    if progress <= 0.0 or progress >= 1.0 or absf(ellipse_sweep_degrees) < 0.001:
        _mesh_instance.mesh = null
        return
    var clock_position := progress * (1.0 + trail_length)
    var head := minf(clock_position, 1.0)
    var tail := maxf(clock_position - trail_length, 0.0)
    # At least one segment per 2 degrees keeps the elliptical outline smooth.
    var count := maxi(2, ceili((head - tail) * maxf(segments, absf(ellipse_sweep_degrees) * 0.5)))
    _curvature_width_scale = _convex_width_scale(tail, head, count)
    for i in range(count):
        var a := lerpf(tail, head, float(i) / count)
        var b := lerpf(tail, head, float(i + 1) / count)
        _add_quad(_inner_point(a, tail, head, _curvature_width_scale), _point(a), _point(b),
            _inner_point(b, tail, head, _curvature_width_scale),
            Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = _vertices
    arrays[Mesh.ARRAY_TEX_UV] = _uvs
    arrays[Mesh.ARRAY_INDEX] = _indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    _mesh_instance.mesh = mesh


func _draw() -> void:
    if not Engine.is_editor_hint() or not show_path_guide:
        return
    var points := PackedVector2Array()
    for i in range(65):
        points.append(_point(float(i) / 64.0))
    draw_polyline(points, Color(0.3, 0.8, 1.0, 0.5), 1.0)
    draw_line(_point(0.0), _point(1.0), Color(0.3, 0.8, 1.0, 0.25), 1.0)


func _add_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2,
        uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2) -> void:
    var index := _vertices.size()
    _vertices.append_array(PackedVector2Array([a, b, c, d]))
    _uvs.append_array(PackedVector2Array([uv_a, uv_b, uv_c, uv_d]))
    _indices.append_array(PackedInt32Array([index, index + 1, index + 2, index, index + 2, index + 3]))
