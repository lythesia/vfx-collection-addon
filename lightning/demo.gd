extends Node2D
## Demo 的控制面板与点击落雷逻辑，不是落雷组件的依赖。

const GROUND_Y := 300.0
const ARENA := Rect2(16, 68, 432, 232)
const PALETTES = [
    [Color("f1ead6"), Color("8ad4ff"), Color("3d8fc4"), Color("284a80")],
    [Color("fff4d8"), Color("ffd36b"), Color("d9803a"), Color("8a3b2e")],
    [Color("f6ecff"), Color("c9a2ff"), Color("7f5bd1"), Color("43307e")]]

@onready var single: Lightning = $Single
@onready var tree: Lightning = $Tree

var _slow: bool = false
var _loop: bool = true
var _palette_index: int = 0
var _slow_button: Button


func _ready() -> void:
    _build_panel()
    for bolt in _bolts():
        bolt.play()
    queue_redraw()


func _bolts() -> Array[Lightning]:
    return [single, tree]


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "PIXEL LIGHTNING"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("f1ead6"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "Click arena: strike  ·  Space: replay  ·  S: slow ×0.1"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var panel := VBoxContainer.new()
    panel.position = Vector2(464, 72)
    panel.size.x = 160
    panel.add_theme_constant_override("separation", 4)
    layer.add_child(panel)
    _add_slider(panel, "Spread", 0.0, 120.0, 1.0, single.spread,
        func(value: float): _set_all("spread", value))
    _add_slider(panel, "Jitter", 0.0, 4.0, 0.1, single.jitter,
        func(value: float): _set_all("jitter", value))
    _add_slider(panel, "Long branch from", 1.0, 7.0, 1.0, tree.long_branch_from,
        func(value: float): tree.long_branch_from = int(value))
    _add_slider(panel, "Short branch from", 1.0, 7.0, 1.0, tree.short_branch_from,
        func(value: float): tree.short_branch_from = int(value))
    _add_slider(panel, "Long branch spread", 0.0, 80.0, 1.0, tree.long_branch_spread,
        func(value: float): tree.long_branch_spread = value)
    _add_slider(panel, "Long branch drop", 0.1, 1.0, 0.01, tree.long_branch_drop,
        func(value: float): tree.long_branch_drop = value)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 318)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _add_button(actions, "Replay", _replay)
    _slow_button = _add_button(actions, "Slow", _toggle_slow)
    _add_button(actions, "Palette", _cycle_palette)
    _add_check(actions, "Tree", tree.branches_enabled, func(value: bool): tree.branches_enabled = value)
    _add_check(actions, "2nd", single.second_discharge,
        func(value: bool): _set_all("second_discharge", value))
    _add_check(actions, "Loop", _loop, _set_loop)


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


func _add_check(parent: Node, caption: String, initial: bool, toggled: Callable) -> void:
    var check := CheckButton.new()
    check.text = caption
    check.button_pressed = initial
    check.add_theme_font_size_override("font_size", 12)
    check.toggled.connect(toggled)
    parent.add_child(check)


func _set_all(property: StringName, value: Variant) -> void:
    for bolt in _bolts():
        bolt.set(property, value)


func _replay() -> void:
    for bolt in _bolts():
        bolt.play()


func _toggle_slow() -> void:
    _slow = not _slow
    _slow_button.text = "Normal" if _slow else "Slow"
    _set_all("time_scale", 0.1 if _slow else 1.0)


func _set_loop(value: bool) -> void:
    _loop = value
    _set_all("loop", value)
    if value:
        _replay()


func _cycle_palette() -> void:
    _palette_index = (_palette_index + 1) % PALETTES.size()
    var colors: Array = PALETTES[_palette_index]
    for bolt in _bolts():
        bolt.highlight_color = colors[0]
        bolt.main_color = colors[1]
        bolt.glow_color = colors[2]
        bolt.fade_color = colors[3]


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_SPACE:
            _replay()
        elif event.keycode == KEY_S:
            _toggle_slow()
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        var mouse := get_global_mouse_position()
        if not ARENA.has_point(mouse):
            return
        var x := clampf(roundf(mouse.x / 2.0) * 2.0, ARENA.position.x + 64.0, ARENA.end.x - 64.0)
        var bolt := single if absf(x - single.position.x) <= absf(x - tree.position.x) else tree
        bolt.position.x = x
        bolt.play()


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0b1220"))
    draw_rect(ARENA, Color("111a2a"))
    for x in range(int(ARENA.position.x) + 8, int(ARENA.end.x), 16):
        for y in range(int(ARENA.position.y) + 8, int(GROUND_Y), 16):
            draw_rect(Rect2(x, y, 1, 1), Color("1f2b3e"))
    draw_rect(Rect2(ARENA.position.x, GROUND_Y + 1.0, ARENA.size.x, 1.0), Color("2c3a52"))
    draw_rect(Rect2(ARENA.position.x, GROUND_Y + 2.0, ARENA.size.x, 6.0), Color("161f30"))
