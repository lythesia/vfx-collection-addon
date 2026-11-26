extends Node2D
## Demo 的控制面板与拖拽逻辑，不是光带组件的依赖。

@onready var stripe: LightStripe = $LightStripe
@onready var start: Marker2D = $LightStripe/Start
@onready var end: Marker2D = $LightStripe/End

var _dragging: Marker2D
var _paused: bool = false
var _guides: bool = true
var _pause_button: Button
var _scrubber: HSlider
var _bend_slider: HSlider
var _palette_index: int = 0


func _ready() -> void:
    _build_panel()
    queue_redraw()


func _process(_delta: float) -> void:
    if is_instance_valid(_scrubber) and not _paused:
        _scrubber.set_value_no_signal(stripe.get_progress())
    queue_redraw()


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "SOUL / LIGHT STRIPE"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("e8fff4"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "Drag A / C  ·  Space: replay  ·  P: pause"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var panel := VBoxContainer.new()
    panel.position = Vector2(420, 72)
    panel.size.x = 198
    panel.add_theme_constant_override("separation", 6)
    layer.add_child(panel)
    _bend_slider = _add_slider(panel, "Bend Y", -180.0, 180.0, 1.0, stripe.bend_height,
        func(value: float): stripe.bend_height = value)
    _add_slider(panel, "Avg speed", 20.0, 600.0, 1.0, stripe.speed,
        func(value: float): stripe.speed = value; _restart_if_playing())
    _add_slider(panel, "Ease in", 1.0, 6.0, 0.05, stripe.flight_ease,
        func(value: float): stripe.flight_ease = value; _restart_if_playing())
    _add_slider(panel, "Linear mix", 0.0, 1.0, 0.01, stripe.linear_blend,
        func(value: float): stripe.linear_blend = value; _restart_if_playing())
    _add_slider(panel, "Length", 8.0, 260.0, 1.0, stripe.stripe_length,
        func(value: float): stripe.stripe_length = value)
    _add_slider(panel, "Width", 2.0, 28.0, 0.5, stripe.stripe_width,
        func(value: float): stripe.stripe_width = value)
    _add_slider(panel, "Tail taper", 0.15, 4.0, 0.05, stripe.tail_taper_power,
        func(value: float): stripe.tail_taper_power = value)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 276)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _add_button(actions, "Replay", _replay)
    _pause_button = _add_button(actions, "Pause", _toggle_pause)
    _add_button(actions, "Flip Y", func(): _bend_slider.value = -_bend_slider.value)
    _add_button(actions, "Palette", _cycle_palette)
    var guides := CheckButton.new()
    guides.text = "Path"
    guides.button_pressed = true
    guides.add_theme_font_size_override("font_size", 12)
    guides.toggled.connect(func(value: bool): _guides = value)
    actions.add_child(guides)

    var timeline := HBoxContainer.new()
    timeline.position = Vector2(24, 320)
    timeline.size.x = 370
    layer.add_child(timeline)
    var caption := Label.new()
    caption.text = "Scrub"
    caption.add_theme_font_size_override("font_size", 12)
    timeline.add_child(caption)
    _scrubber = HSlider.new()
    _scrubber.min_value = 0.0
    _scrubber.max_value = 1.0
    _scrubber.step = 0.001
    _scrubber.value = 0.45
    _scrubber.custom_minimum_size.x = 305
    _scrubber.value_changed.connect(func(value: float):
        _paused = true
        _pause_button.text = "Resume"
        stripe.seek(value))
    timeline.add_child(_scrubber)


func _add_slider(parent: VBoxContainer, caption: String, minimum: float,
        maximum: float, step: float, initial: float, changed: Callable) -> HSlider:
    var row := HBoxContainer.new()
    parent.add_child(row)
    var label := Label.new()
    label.text = caption
    label.custom_minimum_size.x = 70
    label.add_theme_font_size_override("font_size", 12)
    row.add_child(label)
    var value_label := Label.new()
    value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    value_label.add_theme_font_size_override("font_size", 12)
    row.add_child(value_label)
    var slider := HSlider.new()
    slider.min_value = minimum
    slider.max_value = maximum
    slider.step = step
    slider.value = initial
    slider.custom_minimum_size = Vector2(198, 12)
    slider.value_changed.connect(func(value: float):
        value_label.text = "%.2f" % value if step < 1.0 else str(int(value))
        changed.call(value))
    value_label.text = "%.2f" % initial if step < 1.0 else str(int(initial))
    parent.add_child(slider)
    return slider


func _add_button(parent: Node, caption: String, pressed: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.add_theme_font_size_override("font_size", 12)
    button.pressed.connect(pressed)
    parent.add_child(button)
    return button


func _restart_if_playing() -> void:
    if not _paused:
        stripe.play()


func _replay() -> void:
    _paused = false
    _pause_button.text = "Pause"
    stripe.play()


func _toggle_pause() -> void:
    _paused = not _paused
    _pause_button.text = "Resume" if _paused else "Pause"
    if _paused:
        stripe.pause()
    else:
        stripe.resume()


func _cycle_palette() -> void:
    var palettes := [
        [Color("e8fff4"), Color("58dfce"), Color("277b94")],
        [Color("fff2d0"), Color("ffb15e"), Color("b74c63")],
        [Color("f9edff"), Color("c8a1ff"), Color("6959ab")]]
    _palette_index = (_palette_index + 1) % palettes.size()
    stripe.head_color = palettes[_palette_index][0]
    stripe.body_color = palettes[_palette_index][1]
    stripe.tail_color = palettes[_palette_index][2]


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_SPACE:
            _replay()
        elif event.keycode == KEY_P:
            _toggle_pause()
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if not event.pressed:
            _dragging = null
        else:
            for marker in [start, end]:
                if get_global_mouse_position().distance_to(marker.global_position) < 14.0:
                    _dragging = marker
    if event is InputEventMouseMotion and is_instance_valid(_dragging):
        if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
            _dragging = null
            return
        _dragging.global_position = get_global_mouse_position().clamp(Vector2(36, 84), Vector2(382, 242)).round()


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0e1724"))
    draw_rect(Rect2(16, 68, 384, 192), Color("141f2f"))
    for x in range(32, 400, 16):
        for y in range(80, 260, 16):
            draw_rect(Rect2(x, y, 1, 1), Color("263347"))
    if not is_instance_valid(stripe):
        return
    var a := start.position + stripe.position
    var c := end.position + stripe.position
    if _guides:
        var b := a.lerp(c, stripe.control_position) + Vector2(stripe.control_offset_x, stripe.bend_height)
        var points := PackedVector2Array()
        for i in range(81):
            var t := float(i) / 80.0
            points.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
        draw_polyline(points, Color("324b60"), 1.0)
    for point in [a, c]:
        draw_circle(point, 7, Color("607d8c"), false, 1.0)
        draw_line(point - Vector2(10, 0), point + Vector2(10, 0), Color("607d8c"))
        draw_line(point - Vector2(0, 10), point + Vector2(0, 10), Color("607d8c"))
    draw_string(ThemeDB.fallback_font, a + Vector2(-4, 23), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a7c4d0"))
    draw_string(ThemeDB.fallback_font, c + Vector2(-4, 23), "C", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("a7c4d0"))
