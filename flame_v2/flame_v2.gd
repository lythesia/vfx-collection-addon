@tool
class_name PixelFlameV2
extends Node2D
## Shared PNG renderer. Scenes select independent grounded / float shaders.
## Origin is the PNG's opaque bottom center.
## All shader materials and render targets belong to the individual instance.

const ShapeField = preload("res://addons/vfx_collection/flame_v2/shape_field.gd")
const DEFAULT_SHAPE = preload("res://addons/vfx_collection/flame_v2/textures/grounded_shape.png")
const DEFAULT_NOISE = preload("res://addons/vfx_collection/flame/noise.png")
const DEFAULT_COLORS = [Color("71354b"), Color("df583e"), Color("ffa94f"), Color("fff2b0")]

@export_group("Shape PNG")
## White silhouette on transparent background; only alpha is read.
@export var shape_texture: Texture2D = DEFAULT_SHAPE:
    set(value):
        if shape_texture != null and shape_texture.changed.is_connected(_invalidate_shape):
            shape_texture.changed.disconnect(_invalidate_shape)
        shape_texture = value
        if shape_texture != null:
            shape_texture.changed.connect(_invalidate_shape)
        _invalidate_shape()
## (0, 0) uses the PNG dimensions. Other sizes resample the same shape in a
## low-resolution render target, so Inspector resizing retains 1-pixel steps.
@export var render_size_px := Vector2i.ZERO:
    set(value):
        render_size_px = value.clamp(Vector2i.ZERO, Vector2i(1024, 1024))
## Display the original PNG alpha without motion or colorization.
@export var show_source: bool = false

@export_group("Four Color Palette")
## Dark rim / body / hot region / bright core, in increasing brightness.
@export var palette := PackedColorArray(DEFAULT_COLORS):
    set(value):
        palette = value.slice(0, 4)
        while palette.size() < 4:
            palette.append(DEFAULT_COLORS[palette.size()])
## Distance thresholds in source PNG pixels; ordered automatically at render time.
@export var band_depths := Vector3(1.2, 4.0, 8.0)
@export_range(0.0, 1.0, 0.01) var hot_height: float = 0.7
@export_range(0.0, 1.0, 0.01) var core_height: float = 0.35
@export_range(0.0, 1.0, 0.01) var opacity: float = 1.0

@export_group("Noise and Motion")
@export var noise_texture: Texture2D = DEFAULT_NOISE
## Noise, sway and pulse are measured in source PNG pixels, independent of zoom.
@export var noise_size_px := Vector2(128.0, 192.0)
@export var noise_offset := Vector2.ZERO
@export_range(0.0, 40.0, 0.1) var broad_strength: float = 10.0
@export_range(0.0, 20.0, 0.1) var fine_strength: float = 3.0
## A third, wider and vertically shorter sample cuts rising gaps through tongues
## and hot regions. Full texture tile size in source PNG pixels.
@export var breakup_size_px := Vector2(128.0, 96.0)
## Subtracted contour depth. 0 disables this layer; base attachment is protected.
@export_range(0.0, 40.0, 0.1) var breakup_strength: float = 11.0
@export_range(0.0, 128.0, 0.5) var flow_speed: float = 22.0
@export_range(0.0, 16.0, 0.1) var sway: float = 3.0
@export_range(0.0, 12.0, 0.1) var sway_speed: float = 2.8
@export_range(0.0, 12.0, 0.1) var height_pulse: float = 2.0
@export_range(1, 60, 1) var animation_fps: int = 16
@export_range(0.0, 120.0, 0.01) var phase_offset: float = 0.0
@export var playing: bool = true

@export_group("Sparks")
## Optional GPUParticles2D child preset. Float defaults to disabled.
@export var sparks_enabled: bool = false

@export_group("Floating Erosion")
@export_range(0.0, 3.0, 0.01) var erosion: float = 1.2
## A pixel is visible when base value + height-weighted noise is below this.
@export_range(0.05, 1.0, 0.01) var cut_threshold: float = 0.76
@export_range(0.0, 1.0, 0.01) var bottom_noise: float = 0.08

@export_group("Editor Preview")
@export var preview_playing: bool = true:
    set(value):
        if preview_playing == value:
            return
        preview_playing = value
        if value:
            _preview_elapsed = preview_time
        else:
            preview_time = _preview_elapsed
@export_range(0.0, 120.0, 0.01) var preview_time: float = 0.0
@export_tool_button("Replay / 重播", "Play") var replay_action: Callable = play

var _shape_dirty: bool = true
var _field: Dictionary = {}
var _viewport: SubViewport
var _quad: ColorRect
var _sprite: Sprite2D
var _material: ShaderMaterial
var _settings_hash: int = 0
var _elapsed: float = 0.0
var _preview_elapsed: float = 0.0
var _last_time: float = -1.0

## Scene wiring, deliberately hidden from the Inspector. Both scenes attach
## this script DIRECTLY: adding exports to an inherited @tool base can leave
## derived instances with stale member indices during GDScript hot reload.
@export_storage var _floating_shape: bool = false


func _ready() -> void:
    if shape_texture != null and not shape_texture.changed.is_connected(_invalidate_shape):
        shape_texture.changed.connect(_invalidate_shape)
    _refresh()


func _process(delta: float) -> void:
    if Engine.is_editor_hint():
        if preview_playing:
            _preview_elapsed += delta
    elif playing:
        _elapsed += delta
    _refresh()
    var sparks := get_node_or_null("Sparks") as GPUParticles2D
    if sparks != null:
        sparks.visible = sparks_enabled and not show_source
        sparks.emitting = sparks_enabled and not show_source
        sparks.modulate = Color(palette[2].r, palette[2].g, palette[2].b, opacity)
        var active := preview_playing if Engine.is_editor_hint() else playing
        sparks.speed_scale = 1.0 if active else 0.0


func play() -> void:
    _elapsed = 0.0
    _preview_elapsed = 0.0
    preview_time = 0.0
    playing = true
    preview_playing = true


func pause() -> void:
    playing = false
    preview_playing = false


func _is_floating() -> bool:
    return _floating_shape


func _shader() -> Shader:
    if _floating_shape:
        return preload("res://addons/vfx_collection/flame_v2/flame_float.gdshader")
    return preload("res://addons/vfx_collection/flame_v2/flame_v2.gdshader")


func _invalidate_shape() -> void:
    _shape_dirty = true


func _ensure_renderer() -> void:
    if is_instance_valid(_viewport):
        return
    _viewport = SubViewport.new()
    _viewport.name = "_FlameViewport"
    _viewport.transparent_bg = true
    _viewport.disable_3d = true
    _viewport.msaa_2d = Viewport.MSAA_DISABLED
    _viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
    add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
    _quad = ColorRect.new()
    _quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
    _viewport.add_child(_quad)
    _material = ShaderMaterial.new()
    _material.shader = _shader()
    _quad.material = _material
    _sprite = Sprite2D.new()
    _sprite.name = "_FlamePixels"
    _sprite.centered = false
    _sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _sprite.texture = _viewport.get_texture()
    add_child(_sprite, false, Node.INTERNAL_MODE_BACK)
    _shape_dirty = true


func _refresh() -> void:
    _ensure_renderer()
    var rebuilt := _shape_dirty
    if _shape_dirty:
        _field = ShapeField.build(shape_texture, _is_floating()) if shape_texture != null else {}
        _shape_dirty = false
        if _field.is_empty():
            push_warning("Flame V2: Shape Texture needs a readable PNG with nonempty alpha.")
    _sprite.visible = not _field.is_empty()
    if _field.is_empty():
        _viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
        return
    var settings := [render_size_px, show_source, palette, band_depths, hot_height,
        core_height, opacity, noise_texture, noise_size_px, noise_offset, broad_strength,
        fine_strength, breakup_size_px, breakup_strength, flow_speed, sway, sway_speed, height_pulse, erosion, cut_threshold, bottom_noise]
    var settings_hash := hash(settings)
    var changed := rebuilt or settings_hash != _settings_hash
    if changed:
        _configure_renderer()
        _settings_hash = settings_hash
    var seconds := _elapsed
    if Engine.is_editor_hint():
        seconds = _preview_elapsed if preview_playing else preview_time
    var fps := maxi(animation_fps, 1)
    var sampled := floorf((seconds + phase_offset) * fps) / fps
    if changed or not is_equal_approx(sampled, _last_time):
        _material.set_shader_parameter("animation_time", sampled)
        _viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
        _last_time = sampled


func _configure_renderer() -> void:
    var source_size: Vector2 = _field.size
    var target := Vector2i(source_size)
    if render_size_px.x > 0:
        target.x = maxi(render_size_px.x, 4)
    if render_size_px.y > 0:
        target.y = maxi(render_size_px.y, 4)
    _viewport.size = target
    _quad.size = Vector2(target)
    # Anchor the opaque bottom, not the transparent margin of the float PNG.
    _sprite.position = Vector2(-floorf(target.x * 0.5), -roundf(float(_field.bottom) / source_size.y * target.y))
    _sprite.self_modulate = Color(1, 1, 1, clampf(opacity, 0.0, 1.0))
    _material.set_shader_parameter("shape_field", _field.texture)
    _material.set_shader_parameter("source_size", source_size)
    _material.set_shader_parameter("shape_top", _field.top)
    _material.set_shader_parameter("shape_bottom", _field.bottom)
    _material.set_shader_parameter("shape_radius", _field.radius)
    _material.set_shader_parameter("palette", palette)
    var rim := maxf(band_depths.x, 0.01)
    var hot := maxf(band_depths.y, rim + 0.01)
    _material.set_shader_parameter("band_depths", Vector3(rim, hot, maxf(band_depths.z, hot + 0.01)))
    _material.set_shader_parameter("noise_texture", noise_texture if noise_texture != null else DEFAULT_NOISE)
    _material.set_shader_parameter("noise_size_px", noise_size_px.max(Vector2.ONE))
    _material.set_shader_parameter("breakup_size_px", breakup_size_px.max(Vector2.ONE))
    for key in ["show_source", "hot_height", "core_height", "noise_offset", "broad_strength",
        "fine_strength", "breakup_strength", "flow_speed", "sway", "sway_speed", "height_pulse"]:
        _material.set_shader_parameter(key, get(key))
    if _is_floating():
        for key in ["erosion", "cut_threshold", "bottom_noise"]:
            _material.set_shader_parameter(key, get(key))


func _validate_property(property: Dictionary) -> void:
    if property.name in ["erosion", "cut_threshold", "bottom_noise"] and not _is_floating():
        property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR
