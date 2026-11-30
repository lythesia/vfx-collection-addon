extends Node2D
## Demo：两个角色分别走进 5 倍和 2 倍的传送门。门恢复后角色回到原位，方便反复观察。

const GROUND_Y := 316.0
const KNIGHT = [
    "....kkkk....",
    "...kcccck...",
    "..kcccccck..",
    "..kcssssck..",
    "..ksesseak..",
    "..kssssssk..",
    "...kkcckk...",
    "..kccbbcck..",
    ".kcbbbbbbck.",
    ".ksbbmmbbsk.",
    ".kkbbbbbbkk.",
    "..kbbbbbbk..",
    "..kbbkkbbk..",
    "..kgk..kgk..",
    ".kggk..kggk.",
    ".kkkk..kkkk."]
const KNIGHT_COLORS = {
    "k": "1b1a2e", "c": "c0425b", "s": "f2c39b", "e": "26213a", "a": "26213a",
    "b": "3d5fb8", "m": "e0b44a", "g": "6b4a33"}

@onready var _pairs: Array = [
    [$BigActor, $BigEffect, $BigGate],
    [$SmallActor, $SmallEffect, $SmallGate]]

var _knight: Texture2D
var _logo: Texture2D
var _use_logo: bool = false
var _slow: bool = false
var _sprite_button: Button
var _slow_button: Button


func _ready() -> void:
    _knight = _make_knight()
    _logo = _make_logo()
    for pair in _pairs:
        var actor: Sprite2D = pair[0]
        var gate: WarpGate = pair[2]
        gate.recovered.connect(func(): actor.visible = true)
    _apply_sprite()
    _build_panel()
    queue_redraw()


func _warp() -> void:
    for pair in _pairs:
        var actor: Sprite2D = pair[0]
        var effect: WarpEffect = pair[1]
        if actor.visible and not effect.is_playing():
            effect.play(actor)


func _reset() -> void:
    for pair in _pairs:
        pair[0].visible = true


func _toggle_sprite() -> void:
    _use_logo = not _use_logo
    _apply_sprite()


func _apply_sprite() -> void:
    for pair in _pairs:
        var actor: Sprite2D = pair[0]
        actor.texture = _logo if _use_logo else _knight
        actor.position.y = GROUND_Y - actor.texture.get_height() * actor.scale.y * 0.5
    if _sprite_button:
        _sprite_button.text = "Sprite: Godot" if _use_logo else "Sprite: Knight"


func _toggle_slow() -> void:
    _slow = not _slow
    Engine.time_scale = 0.25 if _slow else 1.0
    _slow_button.text = "Slow ×0.25" if _slow else "Slow off"


func _make_knight() -> Texture2D:
    var image := Image.create_empty(KNIGHT[0].length(), KNIGHT.size(), false, Image.FORMAT_RGBA8)
    for y in range(KNIGHT.size()):
        var line: String = KNIGHT[y]
        for x in range(line.length()):
            if KNIGHT_COLORS.has(line[x]):
                image.set_pixel(x, y, Color(KNIGHT_COLORS[line[x]]))
    return ImageTexture.create_from_image(image)


## Godot 图标缩到 16×16 当像素占位图：半透明边缘二值化，
## 再从四边泛洪去掉深色圆角底板（只去与边缘相连的部分，眼珠保留）。
func _make_logo() -> Texture2D:
    var image := (load("res://icon.svg") as Texture2D).get_image()
    if image.is_compressed():
        image.decompress()
    image.convert(Image.FORMAT_RGBA8)
    @warning_ignore("integer_division")
    var plate := image.get_pixel(image.get_width() / 2, 4)
    image.resize(16, 16, Image.INTERPOLATE_BILINEAR)
    var stack: Array[Vector2i] = []
    for y in range(16):
        for x in range(16):
            var color := image.get_pixel(x, y)
            color.a = 1.0 if color.a > 0.5 else 0.0
            image.set_pixel(x, y, color)
            if x == 0 or y == 0 or x == 15 or y == 15:
                stack.append(Vector2i(x, y))
    while not stack.is_empty():
        var p: Vector2i = stack.pop_back()
        if p.x < 0 or p.y < 0 or p.x > 15 or p.y > 15:
            continue
        var color := image.get_pixelv(p)
        if color.a > 0.0 and color.get_luminance() > plate.get_luminance() + 0.08:
            continue
        image.set_pixelv(p, Color(0, 0, 0, 0))
        if color.a == 0.0:
            continue
        for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
            stack.append(p + step)
    return ImageTexture.create_from_image(image)


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "WARP EFFECT"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("f1ead6"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "T: warp  ·  R: reset  ·  G: switch sprite  ·  S: slow motion"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 324)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _add_button(actions, "Warp", _warp)
    _add_button(actions, "Reset", _reset)
    _sprite_button = _add_button(actions, "", _toggle_sprite)
    _slow_button = _add_button(actions, "Slow off", _toggle_slow)
    _apply_sprite()


func _add_button(parent: Node, caption: String, pressed: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.add_theme_font_size_override("font_size", 12)
    button.pressed.connect(pressed)
    parent.add_child(button)
    return button


func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed and not event.echo):
        return
    match event.keycode:
        KEY_T: _warp()
        KEY_R: _reset()
        KEY_G: _toggle_sprite()
        KEY_S: _toggle_slow()


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0b1220"))
    draw_rect(Rect2(16, 68, 608, GROUND_Y - 68), Color("111a2a"))
    for x in range(24, 624, 16):
        for y in range(76, int(GROUND_Y), 16):
            draw_rect(Rect2(x, y, 1, 1), Color("1f2b3e"))
    draw_rect(Rect2(16, GROUND_Y, 608, 1.0), Color("2c3a52"))
