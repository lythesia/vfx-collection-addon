@tool
class_name MeleeSlash
extends Node2D
## Procedural pixel slash with endpoint-arc and independently shaped ellipse modes.
## The node origin is the transform pivot; it need not be the circle center.
## Colors are ordered darkest to brightest; alpha is deliberately ignored.

signal finished

const SLASH_SHADER = preload("res://addons/vfx_collection/melee_slash/slash_palette.gdshader")
const DEFAULT_COLORS = [
    Color("392344"), Color("873e72"), Color("e77369"),
    Color("ffca83"), Color("fff7d6")]

@export_group("Palette")
## 1–5 colors, darkest first. Empty restores defaults; excess entries are removed.
@export var palette: PackedColorArray = PackedColorArray(DEFAULT_COLORS):
    set(value):
        palette = value.slice(0, 5) if not value.is_empty() else PackedColorArray(DEFAULT_COLORS)
        _dirty = true

@export_group("Path")
enum PathModel { ENDPOINT_ARC, ELLIPSE }
## Endpoint Arc uses A/B/H; Ellipse separates shape from start/sweep angles.
@export var path_model: PathModel = PathModel.ENDPOINT_ARC:
    set(value):
        path_model = value
        _dirty = true
        _handles_dirty = true
        notify_property_list_changed()
## Centerline endpoints, in local coordinates. Drag Start / End markers in the editor.
@export var start_point := Vector2(-48.0, 0.0):
    set(value):
        start_point = value
        _dirty = true
        _handles_dirty = true
@export var end_point := Vector2(48.0, 0.0):
    set(value):
        end_point = value
        _dirty = true
        _handles_dirty = true
## Signed midpoint offset from the chord. Zero = straight; positive = right-hand side
## of A -> B (downward for a horizontal rightward chord).
@export_range(-512.0, 512.0, 0.5) var arc_height: float = -36.0:
    set(value):
        arc_height = clampf(value, -512.0, 512.0)
        _dirty = true
        _handles_dirty = true
## Total thickness, split equally around the centerline.
@export_range(1.0, 96.0, 0.5) var band_width: float = 16.0:
    set(value):
        band_width = clampf(value, 1.0, 96.0)
        _dirty = true

@export_group("Ellipse")
@export var ellipse_center := Vector2.ZERO:
    set(value):
        ellipse_center = value
        _dirty = true
@export_range(4.0, 512.0, 0.5) var ellipse_radius: float = 60.0:
    set(value):
        ellipse_radius = clampf(value, 4.0, 512.0)
        _dirty = true
## Height / width. This changes the path, not the sprite's scale or band thickness.
@export_range(0.05, 4.0, 0.01) var ellipse_aspect_ratio: float = 0.3:
    set(value):
        ellipse_aspect_ratio = clampf(value, 0.05, 4.0)
        _dirty = true
@export_range(-180.0, 180.0, 1.0) var ellipse_rotation_degrees: float = 0.0:
    set(value):
        ellipse_rotation_degrees = value
        _dirty = true
@export_range(-360.0, 360.0, 1.0) var ellipse_start_angle_degrees: float = -80.0:
    set(value):
        ellipse_start_angle_degrees = value
        _dirty = true
## Signed angular travel: positive clockwise, negative counterclockwise.
@export_range(-360.0, 360.0, 1.0) var ellipse_sweep_degrees: float = 320.0:
    set(value):
        ellipse_sweep_degrees = clampf(value, -360.0, 360.0)
        _dirty = true

@export_group("Front")
## Distance over which the simple flat front narrows to 80% thickness.
@export_range(1.0, 128.0, 0.5) var front_tip_length: float = 14.0:
    set(value):
        front_tip_length = clampf(value, 1.0, 128.0)
        _dirty = true

@export_group("Trail")
## Trail lifetime / swing time. Longer lifetime creates a longer trail.
@export_range(0.05, 1.0, 0.01) var trail_length: float = 0.55:
    set(value):
        trail_length = clampf(value, 0.05, 1.0)
        _dirty = true
@export_range(0.2, 4.0, 0.05) var taper_power: float = 1.2:
    set(value):
        taper_power = clampf(value, 0.2, 4.0)
        _dirty = true

@export_group("Accents")
@export var outer_line_enabled: bool = true:
    set(value):
        outer_line_enabled = value
        _dirty = true
@export_range(0.0, 16.0, 0.5) var outer_line_gap: float = 3.0:
    set(value):
        outer_line_gap = clampf(value, 0.0, 16.0)
        _dirty = true
@export_range(1.0, 8.0, 0.5) var outer_line_width: float = 1.0:
    set(value):
        outer_line_width = clampf(value, 1.0, 8.0)
        _dirty = true
@export var leading_edge_enabled: bool = true:
    set(value):
        leading_edge_enabled = value
        _dirty = true
## Length of the bright overlay measured backward from the front, within the path.
@export_range(1.0, 12.0, 0.5) var leading_edge_length: float = 3.0:
    set(value):
        leading_edge_length = clampf(value, 1.0, 12.0)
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
var _handles_dirty: bool = true
var _dirty: bool = true
var _preview_elapsed: float = 0.0
var _elapsed: float = 0.0
var _playing: bool = false
var _finished_emitted: bool = false
var _last_progress: float = -1.0
var _viewport: SubViewport
var _mesh_instance: MeshInstance2D
var _sprite: Sprite2D
var _material: ShaderMaterial
var _vertices := PackedVector2Array()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()


func _ready() -> void:
    _sync_editor_handles()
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
        _sync_editor_handles()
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
    _viewport = get_node_or_null("_SlashViewport") as SubViewport
    _sprite = get_node_or_null("_SlashPixels") as Sprite2D
    if _viewport == null:
        _viewport = SubViewport.new()
        _viewport.name = "_SlashViewport"
        add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
        _mesh_instance = MeshInstance2D.new()
        _mesh_instance.name = "Mesh"
        _viewport.add_child(_mesh_instance)
    else:
        _mesh_instance = _viewport.get_node("Mesh") as MeshInstance2D
    if _sprite == null:
        _sprite = Sprite2D.new()
        _sprite.name = "_SlashPixels"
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
    # Use exact cardinal extrema, then expand for thickness and accents. Align the
    # minimum to the pixel grid so resizing the texture does not shift the artwork.
    var bounds := _path_bounds().grow(band_width * 0.5 + outer_line_gap + outer_line_width + 3.0)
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


func _validate_property(property: Dictionary) -> void:
    var name: String = property.name
    if (name.begins_with("ellipse_") and path_model != PathModel.ELLIPSE
            or name in ["start_point", "end_point", "arc_height"] and path_model != PathModel.ENDPOINT_ARC):
        property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR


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
    if path_model != PathModel.ELLIPSE:
        return t * _path_length()
    _ensure_ellipse_distances()
    var offset := clampf(t, 0.0, 1.0) * 256.0
    var index := mini(int(offset), 255)
    return lerpf(_ellipse_distances[index], _ellipse_distances[index + 1], offset - index)


func _before_head(head: float, distance: float) -> float:
    if path_model != PathModel.ELLIPSE:
        return maxf(0.0, head - distance / _path_length())
    var target := maxf(0.0, _distance_along(head) - distance)
    var low := 0.0
    var high := head
    for i in range(16):
        var middle := (low + high) * 0.5
        if _distance_along(middle) < target:
            low = middle
        else:
            high = middle
    return (low + high) * 0.5


func _is_straight() -> bool:
    return absf(arc_height) < 0.001 or start_point.distance_to(end_point) < 0.001


func _chord_normal() -> Vector2:
    var direction := (end_point - start_point).normalized()
    return Vector2(-direction.y, direction.x)


func _arc_sweep() -> float:
    return -4.0 * atan2(2.0 * arc_height, start_point.distance_to(end_point))


func _circle_center() -> Vector2:
    var chord_length := start_point.distance_to(end_point)
    var offset := arc_height * 0.5 - chord_length * chord_length / (8.0 * arc_height)
    return (start_point + end_point) * 0.5 + _chord_normal() * offset


func _path_length() -> float:
    if path_model == PathModel.ELLIPSE:
        _ensure_ellipse_distances()
        return _ellipse_distances[-1]
    if _is_straight():
        return start_point.distance_to(end_point)
    return start_point.distance_to(_circle_center()) * absf(_arc_sweep())


func _point(t: float) -> Vector2:
    if path_model == PathModel.ELLIPSE:
        var angle := _ellipse_angle(t)
        return ellipse_center + (Vector2(cos(angle), sin(angle)) * _ellipse_axes()).rotated(deg_to_rad(ellipse_rotation_degrees))
    if _is_straight():
        return start_point.lerp(end_point, t)
    # Evaluate relative to the arc midpoint to avoid subtracting a distant center
    # from a huge radius for nearly straight arcs. cos(a)-1 = -2*sin(a/2)^2.
    var chord := end_point - start_point
    var half_angle := _arc_sweep() * (t - 0.5)
    var signed_radius := arc_height * 0.5 + chord.length_squared() / (8.0 * arc_height)
    var x := -signed_radius * sin(half_angle)
    var y := arc_height - 2.0 * signed_radius * pow(sin(half_angle * 0.5), 2.0)
    return (start_point + end_point) * 0.5 + chord.normalized() * x + _chord_normal() * y


func _tangent(t: float) -> Vector2:
    if path_model == PathModel.ELLIPSE:
        var angle := _ellipse_angle(t)
        return (Vector2(-sin(angle), cos(angle)) * _ellipse_axes()).normalized().rotated(deg_to_rad(ellipse_rotation_degrees)) * signf(ellipse_sweep_degrees)
    if _is_straight():
        return (end_point - start_point).normalized()
    return (end_point - start_point).normalized().rotated(_arc_sweep() * (t - 0.5))


func _normal(t: float) -> Vector2:
    if path_model == PathModel.ELLIPSE:
        var angle := _ellipse_angle(t)
        return (Vector2(cos(angle), sin(angle)) / _ellipse_axes()).normalized().rotated(deg_to_rad(ellipse_rotation_degrees))
    var tangent := _tangent(t)
    # Outward side of a circle; for a line use the chord's positive normal.
    var side := 1.0 if arc_height >= 0.0 else -1.0
    return Vector2(-tangent.y, tangent.x) * side


func _path_bounds() -> Rect2:
    if path_model == PathModel.ELLIPSE:
        # Conservative full-ellipse bounds also cover near-closed and reversed arcs.
        var axes := _ellipse_axes()
        var rotation_angle := deg_to_rad(ellipse_rotation_degrees)
        var u := Vector2(axes.x, 0.0).rotated(rotation_angle)
        var v := Vector2(0.0, axes.y).rotated(rotation_angle)
        var extent := Vector2(Vector2(u.x, v.x).length(), Vector2(u.y, v.y).length())
        return Rect2(ellipse_center - extent, extent * 2.0)
    var bounds := Rect2(start_point, Vector2.ZERO).expand(end_point)
    if _is_straight():
        return bounds
    var center := _circle_center()
    var initial_angle := (start_point - center).angle()
    var sweep := _arc_sweep()
    for angle in [0.0, PI * 0.5, PI, PI * 1.5]:
        var distance := fposmod((angle - initial_angle) * signf(sweep), TAU)
        if distance <= absf(sweep):
            bounds = bounds.expand(_point(distance / absf(sweep)))
    return bounds


func _sync_editor_handles() -> void:
    if not Engine.is_editor_hint():
        return
    var a := get_node_or_null("Start") as Marker2D
    var b := get_node_or_null("End") as Marker2D
    var bend := get_node_or_null("Bend") as Marker2D
    if a == null or b == null or bend == null:
        return
    for marker in [a, b, bend]:
        marker.visible = path_model == PathModel.ENDPOINT_ARC
    if path_model == PathModel.ELLIPSE:
        # Keep A/B/H intact so switching models restores the user's previous arc.
        _handles_dirty = true
        return
    if not _handles_dirty:
        # Child transforms provide native editor dragging and undo/redo.
        if not a.position.is_equal_approx(start_point) or not b.position.is_equal_approx(end_point):
            start_point = a.position
            end_point = b.position
        else:
            var expected := (start_point + end_point) * 0.5 + _chord_normal() * arc_height
            if not bend.position.is_equal_approx(expected):
                arc_height = (bend.position - (start_point + end_point) * 0.5).dot(_chord_normal())
    a.position = start_point
    b.position = end_point
    bend.position = (start_point + end_point) * 0.5 + _chord_normal() * arc_height
    _handles_dirty = false


func _draw() -> void:
    if not Engine.is_editor_hint() or not show_path_guide:
        return
    var points := PackedVector2Array()
    for i in range(65):
        points.append(_point(float(i) / 64.0))
    draw_polyline(points, Color(0.3, 0.8, 1.0, 0.5), 1.0)
    draw_line(_point(0.0), _point(1.0), Color(0.3, 0.8, 1.0, 0.25), 1.0)


func _rebuild_mesh(progress: float) -> void:
    _vertices.clear()
    _uvs.clear()
    _indices.clear()
    if progress <= 0.0 or progress >= 1.0 or _path_length() < 0.001:
        _mesh_instance.mesh = null
        return
    # A segment is born at t and expires at t + trail_length.
    var clock_position := progress * (1.0 + trail_length)
    var head := minf(clock_position, 1.0)
    var tail := maxf(clock_position - trail_length, 0.0)
    var count := maxi(2, ceili((head - tail) * segments))
    _add_strip(tail, head, clock_position, count, false)
    if outer_line_enabled:
        _add_strip(tail, head, clock_position, count, true)
    if leading_edge_enabled and clock_position < 1.0:
        # Overlay the existing contour, never extend past the requested endpoint.
        var cap_start := maxf(tail, _before_head(head, leading_edge_length))
        var cap_count := maxi(2, ceili((head - cap_start) * segments))
        _add_strip(cap_start, head, clock_position, cap_count, false, true)
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = _vertices
    arrays[Mesh.ARRAY_TEX_UV] = _uvs
    arrays[Mesh.ARRAY_INDEX] = _indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    _mesh_instance.mesh = mesh


func _safe_width(t: float) -> float:
    if path_model == PathModel.ELLIPSE:
        # Local curvature limits inward offsets at the tightly curved ellipse ends.
        var axes := _ellipse_axes()
        var angle := _ellipse_angle(t)
        var speed_squared := pow(axes.x * sin(angle), 2.0) + pow(axes.y * cos(angle), 2.0)
        var curvature_radius := pow(speed_squared, 1.5) / (axes.x * axes.y)
        return minf(band_width, 1.9 * curvature_radius)
    if _is_straight():
        return band_width
    # Each side gets half the width. Keep the inner offset inside the circle radius.
    return minf(band_width, start_point.distance_to(_circle_center()) * 1.9)


func _width_factor(t: float, head: float, clock_position: float) -> float:
    var fresh := clampf(1.0 - (clock_position - t) / trail_length, 0.0, 1.0)
    var from_head := maxf(0.0, _distance_along(head) - _distance_along(t))
    var shape := lerpf(0.8, 1.0, clampf(from_head / front_tip_length, 0.0, 1.0))
    return pow(fresh, taper_power) * shape


func _add_strip(tail: float, head: float, clock_position: float, count: int,
        line: bool, highlight: bool = false) -> void:
    for i in range(count):
        var a := lerpf(tail, head, float(i) / count)
        var b := lerpf(tail, head, float(i + 1) / count)
        var fresh_a := clampf(1.0 - (clock_position - a) / trail_length, 0.0, 1.0)
        var fresh_b := clampf(1.0 - (clock_position - b) / trail_length, 0.0, 1.0)
        var wa := _width_factor(a, head, clock_position)
        var wb := _width_factor(b, head, clock_position)
        var half_a := _safe_width(a) * wa * 0.5
        var half_b := _safe_width(b) * wb * 0.5
        var outer_a := _point(a) + _normal(a) * half_a
        var outer_b := _point(b) + _normal(b) * half_b
        var inner_a := _point(a) - _normal(a) * half_a
        var inner_b := _point(b) - _normal(b) * half_b
        if line:
            # Follow the body edge and let old trail segments narrow away.
            inner_a = outer_a + _normal(a) * outer_line_gap * wa
            inner_b = outer_b + _normal(b) * outer_line_gap * wb
            outer_a = inner_a + _normal(a) * outer_line_width * wa
            outer_b = inner_b + _normal(b) * outer_line_width * wb
        var inner_uv := 1.0 if line else 0.0
        if highlight:
            _add_quad(inner_a, outer_a, outer_b, inner_b,
                Vector2.ONE, Vector2.ONE, Vector2.ONE, Vector2.ONE)
        else:
            _add_quad(inner_a, outer_a, outer_b, inner_b,
                Vector2(inner_uv, fresh_a), Vector2(1.0, fresh_a),
                Vector2(1.0, fresh_b), Vector2(inner_uv, fresh_b))


func _add_quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2,
        uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2) -> void:
    var index := _vertices.size()
    _vertices.append_array(PackedVector2Array([a, b, c, d]))
    _uvs.append_array(PackedVector2Array([uv_a, uv_b, uv_c, uv_d]))
    _indices.append_array(PackedInt32Array([index, index + 1, index + 2, index, index + 2, index + 3]))
