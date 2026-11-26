extends Node2D

var _paused := false
var _source := false


func _ready() -> void:
    RenderingServer.set_default_clear_color(Color("131722"))
    _label("FLAME / PNG CONTOUR STUDY", Vector2(18, 8), 19)
    _label("SPACE  pause     S  source PNG     R  replay", Vector2(18, 34), 12)
    _label("V1 / EXISTING", Vector2(28, 66), 13)
    _label("V2 / GROUNDED", Vector2(217, 66), 13)
    _label("V2 / FLOAT", Vector2(444, 66), 13)
    _label("3x", Vector2(16, 217), 11)
    _label("1x", Vector2(16, 310), 11)
    queue_redraw()


func _label(text: String, at: Vector2, font_size: int) -> void:
    var label := Label.new()
    label.text = text
    label.position = at
    label.add_theme_font_size_override("font_size", font_size)
    label.modulate = Color("b7becf")
    add_child(label)


func _draw() -> void:
    draw_line(Vector2(18, 247), Vector2(620, 247), Color("31394c"))
    for x in [85, 280, 490]:
        draw_line(Vector2(x - 12, 237), Vector2(x + 12, 237), Color("414b60"))


func _unhandled_key_input(event: InputEvent) -> void:
    if not event.is_pressed() or event.is_echo():
        return
    if event.keycode == KEY_SPACE:
        _paused = not _paused
        for child in get_children():
            if child is PixelFlameV2 or child is PixelFlame:
                child.playing = not _paused
    elif event.keycode == KEY_S:
        _source = not _source
        for child in get_children():
            if child is PixelFlameV2:
                child.show_source = _source
    elif event.keycode == KEY_R:
        _paused = false
        for child in get_children():
            if child is PixelFlameV2 or child is PixelFlame:
                child.play()
