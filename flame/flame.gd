@tool
class_name PixelFlame
extends Node2D
## Independent pixel flame layer, anchored at the bottom center.
## Body and front scenes share code and noise, not mutable materials.
## Base Profile selects grounded or floating shape within either scene.

const FLAME_SHADER = preload("res://addons/vfx_collection/flame/flame.gdshader")
const DEFAULT_NOISE = preload("res://addons/vfx_collection/flame/noise.png")
const DEFAULT_COLORS = [Color("913b46"), Color("f58a45"), Color("ffe6a1")]

@export_group("Shape")
enum BaseProfile { GROUNDED, FLOATING }
## Grounded reaches the bottom edge; Floating closes with a noisy rounded lobe.
@export var base_profile: BaseProfile = BaseProfile.GROUNDED:
    set(value):
        base_profile = value
        _dirty = true
        notify_property_list_changed()
## Maximum drawing area in local pixels. Flame tips move inside this area.
@export var size_px := Vector2i(32, 48):
    set(value):
        size_px = value.clamp(Vector2i(4, 4), Vector2i(512, 512))
        _dirty = true
## Full width at the base (the rounded lobe's equator when floating).
## Capped by Size Px when rendering.
@export_range(1.0, 512.0, 1.0) var base_width_px: float = 28.0:
    set(value):
        base_width_px = clampf(value, 1.0, 512.0)
        _dirty = true
## Floating only: height of the rounded bottom in pixels, capped at half the
## available height. One transparent pixel row is reserved below the lobe.
@export_range(1.0, 256.0, 1.0) var bottom_depth_px: float = 12.0:
    set(value):
        bottom_depth_px = clampf(value, 1.0, 256.0)
        _dirty = true
## Floating only: moving noise deforms the bottom outline and its color bands.
## 0 restores a static lower ellipse. Also multiplied by global Turbulence.
@export_range(0.0, 1.0, 0.01) var bottom_turbulence: float = 0.8:
    set(value):
        bottom_turbulence = clampf(value, 0.0, 1.0)
        _dirty = true
## 0 = no side taper; 1 = sides converge at the top.
@export_range(0.0, 1.0, 0.01) var top_taper: float = 0.7:
    set(value):
        top_taper = clampf(value, 0.0, 1.0)
        _dirty = true
## Higher values narrow the flame earlier as it rises.
@export_range(0.25, 4.0, 0.05) var taper_curve: float = 0.8:
    set(value):
        taper_curve = clampf(value, 0.25, 4.0)
        _dirty = true

@export_group("Palette")
## Exactly three colors: dark rim, body, bright core. Alpha is ignored.
@export var palette := PackedColorArray(DEFAULT_COLORS):
    set(value):
        palette = value.slice(0, 3)
        while palette.size() < 3:
            palette.append(DEFAULT_COLORS[palette.size()])
        _dirty = true
## Width of the dark band in the density field, not a constant pixel outline.
@export_range(0.01, 0.4, 0.01) var rim_threshold: float = 0.12:
    set(value):
        rim_threshold = clampf(value, 0.01, 0.4)
        _dirty = true
## Retain the saved property name for existing scenes. Inspector uses Core Size.
@export_storage var core_threshold: float = 0.48:
    set(value):
        core_threshold = clampf(value, 0.0, 1.0)
        _dirty = true
## Larger values grow the bright core without changing the outline or dark rim.
## 0 disables the core. A density control, not a literal area percentage.
@export_range(0.0, 1.0, 0.01) var core_size: float = 0.52:
    set(value):
        core_threshold = 1.0 - clampf(value, 0.0, 1.0)
    get:
        return 1.0 - core_threshold

@export_group("Noise / Motion")
## Shared baked grayscale noise. Custom textures should tile seamlessly.
@export var noise_texture: Texture2D = DEFAULT_NOISE:
    set(value):
        noise_texture = value
        _dirty = true
## Local pixels occupied by a whole noise tile. Smaller values give finer detail.
@export var noise_size_px := Vector2(96.0, 160.0):
    set(value):
        noise_size_px = value.max(Vector2(4.0, 4.0))
        _dirty = true
## Texture-space offset. Change per instance to avoid identical flames.
@export var noise_offset := Vector2.ZERO:
    set(value):
        noise_offset = value
        _dirty = true
@export_range(0.0, 2.0, 0.01) var turbulence: float = 1.2:
    set(value):
        turbulence = clampf(value, 0.0, 2.0)
        _dirty = true
## Upward noise motion in local pixels per second.
@export_range(0.0, 256.0, 0.5) var rise_speed: float = 24.0:
    set(value):
        rise_speed = clampf(value, 0.0, 256.0)
        _dirty = true
## Seconds added to the clock; use together with Noise Offset for variation.
@export_range(0.0, 120.0, 0.01) var phase_offset: float = 0.0:
    set(value):
        phase_offset = maxf(value, 0.0)
        _dirty = true
@export_range(1, 60, 1) var animation_fps: int = 16:
    set(value):
        animation_fps = clampi(value, 1, 60)
        _dirty = true
## Runtime playback. False freezes the current frame, without hiding it.
@export var playing: bool = true

@export_group("Front Coverage")
## Preset enabled in flame_front.tscn. Both scenes remain independent.
@export var front_overlay: bool = false:
    set(value):
        front_overlay = value
        _dirty = true
        notify_property_list_changed()
## Uniform transparency, applied once on the final Sprite2D.
@export_range(0.0, 1.0, 0.01) var opacity: float = 1.0:
    set(value):
        opacity = clampf(value, 0.0, 1.0)
        _dirty = true
## Normalized center within Size Px. (0, 0) is top-left, (1, 1) bottom-right.
@export var coverage_center := Vector2(0.5, 0.64):
    set(value):
        coverage_center = value.clamp(Vector2.ZERO, Vector2.ONE)
        _dirty = true
## Ellipse width/height as fractions of Size Px; zero disables coverage.
@export var coverage_size := Vector2(0.72, 0.55):
    set(value):
        coverage_size = value.clamp(Vector2.ZERO, Vector2.ONE)
        _dirty = true
## Higher values yield fewer, smaller passing tongues. 1 hides the overlay.
@export_range(0.0, 1.0, 0.01) var coverage_threshold: float = 0.52:
    set(value):
        coverage_threshold = clampf(value, 0.0, 1.0)
        _dirty = true

@export_group("Flash")
## Drive externally with a Tween / AnimationPlayer. Does not change alpha or shape.
@export_range(0.0, 1.0, 0.01) var flash_strength: float = 0.0:
    set(value):
        flash_strength = clampf(value, 0.0, 1.0)
        _flash_dirty = true
@export var flash_color := Color.WHITE:
    set(value):
        flash_color = value
        _flash_dirty = true
## Dark rim / body / bright core response, respectively.
@export var flash_weights := Vector3(0.15, 1.0, 1.0):
    set(value):
        flash_weights = value.clamp(Vector3.ZERO, Vector3.ONE)
        _flash_dirty = true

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
## Seconds to inspect when Preview Playing is disabled.
@export_range(0.0, 120.0, 0.01) var preview_time: float = 0.0
@export_tool_button("Replay / 重播", "Play") var replay_action: Callable = play

var _dirty: bool = true
var _flash_dirty: bool = true
var _elapsed: float = 0.0
var _preview_elapsed: float = 0.0
var _last_time: float = -1.0
var _viewport: SubViewport
var _quad: ColorRect
var _sprite: Sprite2D
var _material: ShaderMaterial


func _ready() -> void:
    _ensure_renderer()
    _refresh()


func _process(delta: float) -> void:
    if Engine.is_editor_hint():
        if preview_playing:
            _preview_elapsed += delta
    else:
        if playing:
            _elapsed += delta
    _refresh()


func play() -> void:
    _elapsed = 0.0
    _preview_elapsed = 0.0
    playing = true
    if Engine.is_editor_hint():
        preview_time = 0.0
        preview_playing = true
    _dirty = true


func pause() -> void:
    playing = false
    if Engine.is_editor_hint():
        preview_playing = false


func _refresh() -> void:
    _ensure_renderer()
    var seconds := _elapsed
    if Engine.is_editor_hint():
        seconds = _preview_elapsed if preview_playing else preview_time
    var sampled_time := floorf((seconds + phase_offset) * animation_fps) / animation_fps
    if not _dirty and not _flash_dirty and is_equal_approx(sampled_time, _last_time):
        return
    if _dirty:
        _configure_renderer()
    if _flash_dirty:
        _material.set_shader_parameter("flash_strength", flash_strength)
        _material.set_shader_parameter("flash_color", flash_color)
        _material.set_shader_parameter("flash_weights", flash_weights)
    _material.set_shader_parameter("animation_time", sampled_time)
    _last_time = sampled_time
    _dirty = false
    _flash_dirty = false
    _viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _ensure_renderer() -> void:
    if is_instance_valid(_viewport) and is_instance_valid(_material):
        return
    # Unowned internal nodes are not saved into scene instances by the editor.
    _viewport = get_node_or_null("_FlameViewport") as SubViewport
    _sprite = get_node_or_null("_FlamePixels") as Sprite2D
    if _viewport == null:
        _viewport = SubViewport.new()
        _viewport.name = "_FlameViewport"
        add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
        _quad = ColorRect.new()
        _quad.name = "FlameQuad"
        _quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _viewport.add_child(_quad)
    else:
        _quad = _viewport.get_node("FlameQuad") as ColorRect
    if _sprite == null:
        _sprite = Sprite2D.new()
        _sprite.name = "_FlamePixels"
        add_child(_sprite, false, Node.INTERNAL_MODE_BACK)
    _material = ShaderMaterial.new()
    _material.shader = FLAME_SHADER
    _quad.material = _material
    _viewport.transparent_bg = true
    _viewport.disable_3d = true
    _viewport.msaa_2d = Viewport.MSAA_DISABLED
    _viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
    _sprite.centered = false
    _sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    _sprite.texture = _viewport.get_texture()
    _dirty = true
    _flash_dirty = true


func _configure_renderer() -> void:
    _viewport.size = size_px
    _quad.size = Vector2(size_px)
    # Integer placement keeps odd widths on the same grid as even widths.
    _sprite.position = Vector2(-floorf(size_px.x * 0.5), -size_px.y)
    _sprite.self_modulate = Color(1.0, 1.0, 1.0, opacity)
    _material.set_shader_parameter("size_px", Vector2(size_px))
    _material.set_shader_parameter("floating_base", base_profile == BaseProfile.FLOATING)
    _material.set_shader_parameter("bottom_depth_px", minf(bottom_depth_px, (size_px.y - 2.0) * 0.5))
    _material.set_shader_parameter("bottom_turbulence", bottom_turbulence)
    _material.set_shader_parameter("base_width_px", minf(base_width_px, size_px.x))
    _material.set_shader_parameter("top_taper", top_taper)
    _material.set_shader_parameter("taper_curve", taper_curve)
    _material.set_shader_parameter("palette", palette)
    _material.set_shader_parameter("rim_threshold", rim_threshold)
    _material.set_shader_parameter("core_threshold", maxf(core_threshold, rim_threshold + 0.01))
    _material.set_shader_parameter("core_enabled", core_size > 0.0)
    _material.set_shader_parameter("noise_texture", noise_texture if noise_texture != null else DEFAULT_NOISE)
    _material.set_shader_parameter("noise_size_px", noise_size_px)
    _material.set_shader_parameter("noise_offset", noise_offset)
    _material.set_shader_parameter("turbulence", turbulence)
    _material.set_shader_parameter("rise_speed", rise_speed)
    _material.set_shader_parameter("front_overlay", front_overlay)
    _material.set_shader_parameter("coverage_center", coverage_center)
    _material.set_shader_parameter("coverage_size", coverage_size)
    _material.set_shader_parameter("coverage_threshold", coverage_threshold)


func _validate_property(property: Dictionary) -> void:
    if str(property.name).begins_with("coverage_") and not front_overlay:
        property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR
    if property.name in ["bottom_depth_px", "bottom_turbulence"] and base_profile != BaseProfile.FLOATING:
        property.usage = int(property.usage) & ~PROPERTY_USAGE_EDITOR
    if property.name == "core_size":
        # Editor-facing inverse of core_threshold; store only the original backing
        # property so serialization cannot save two conflicting size controls.
        property.usage = int(property.usage) & ~PROPERTY_USAGE_STORAGE
