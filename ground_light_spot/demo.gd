extends Node2D
## Demo 的控制面板，不是光斑组件的依赖。

const GROUND_Y := 220.0

@onready var big: GroundLightSpot = $BigSpot
@onready var small: GroundLightSpot = $SmallSpot

var _spots: Array[GroundLightSpot] = []
var _pause_button: Button
var _boost_slider: HSlider


func _ready() -> void:
    _spots = [big, small]
    _build_panel()
    queue_redraw()


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "PIXEL GROUND LIGHT SPOT"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("f1ead6"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "↑/↓: boost  ·  Space: pause  ·  ←/→: step"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var panel := VBoxContainer.new()
    panel.position = Vector2(464, 72)
    panel.size.x = 160
    panel.add_theme_constant_override("separation", 4)
    layer.add_child(panel)
    _add_slider(panel, "Deep alpha", 0.0, 1.0, 0.01, big.deep_alpha,
        func(value: float): _set_all(&"deep_alpha", value))
    _add_slider(panel, "Cyan alpha", 0.0, 1.0, 0.01, big.cyan_alpha,
        func(value: float): _set_all(&"cyan_alpha", value))
    _add_slider(panel, "Light alpha", 0.0, 1.0, 0.01, big.light_alpha,
        func(value: float): _set_all(&"light_alpha", value))
    _add_slider(panel, "Boost alpha", 0.0, 1.0, 0.01, big.boost_alpha,
        func(value: float): _set_all(&"boost_alpha", value))
    _boost_slider = _add_slider(panel, "Boost", 0.0, 3.0, 1.0, big.boost,
        func(value: float): _set_all(&"boost", int(value)))
    _add_slider(panel, "Ripple density", 1.0, 40.0, 0.5, big.ripple_density,
        func(value: float): _set_all(&"ripple_density", value))
    _add_slider(panel, "Progress", 0.0, 1.0, 0.001, 0.0,
        func(value: float):
            for spot in _spots:
                spot.progress = value)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 322)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _pause_button = _add_button(actions, "Pause", _toggle_pause)


func _set_all(property: StringName, value: Variant) -> void:
    for spot in _spots:
        spot.set(property, value)


func _toggle_pause() -> void:
    var playing := not big.playing
    _set_all(&"playing", playing)
    _pause_button.text = "Pause" if playing else "Play"


func _add_slider(parent: VBoxContainer, caption: String, minimum: float,
        maximum: float, step: float, initial: float, changed: Callable) -> HSlider:
    var row := HBoxContainer.new()
    parent.add_child(row)
    var label := Label.new()
    label.text = caption
    label.add_theme_font_size_override("font_size", 11)
    row.add_child(label)
    var value_label := Label.new()
    value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    value_label.add_theme_font_size_override("font_size", 11)
    row.add_child(value_label)
    var slider := HSlider.new()
    slider.min_value = minimum
    slider.max_value = maximum
    slider.step = step
    slider.value = initial
    slider.custom_minimum_size = Vector2(160, 12)
    slider.value_changed.connect(func(value: float):
        value_label.text = "%.3f" % value
        changed.call(value))
    value_label.text = "%.3f" % initial
    parent.add_child(slider)
    return slider


func _add_button(parent: Node, caption: String, pressed: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.add_theme_font_size_override("font_size", 12)
    button.pressed.connect(pressed)
    parent.add_child(button)
    return button


func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed):
        return
    match event.keycode:
        KEY_SPACE: _toggle_pause()
        KEY_UP: _boost_slider.value += 1.0
        KEY_DOWN: _boost_slider.value -= 1.0
        KEY_LEFT, KEY_RIGHT:
            var step := (1.0 if event.keycode == KEY_RIGHT else -1.0) / 60.0
            for spot in _spots:
                spot.progress = fposmod(spot.progress + step, 1.0)


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0b1220"))
    draw_rect(Rect2(16, 68, 432, 248), Color("111a2a"))
    # 竖条纹衬底，让半透明的外圈能看出来。
    for x in range(16, 448, 16):
        draw_rect(Rect2(x, GROUND_Y - 60.0, 8, 60.0), Color("1f2b3e"))
    draw_rect(Rect2(16, GROUND_Y, 432, 1.0), Color("2c3a52"))
