extends Node2D
## Demo 的控制面板，不是传送门组件的依赖。

const GROUND_Y := 316.0
const SKULL_PIXEL := 2.0
const SKULL = [
    ".#####.",
    "#######",
    "#..#..#",
    "#######",
    ".##.##.",
    ".#.#.#."]

@onready var big: WarpGate = $BigGate
@onready var small: WarpGate = $SmallGate

var _gates: Array[WarpGate] = []
var _pause_button: Button
var _period_label: Label
var _skull_visible: bool = true


func _ready() -> void:
    _gates = [big, small]
    _build_panel()
    small.flashed.connect(func():
        _skull_visible = false
        queue_redraw())
    small.recovered.connect(func():
        _skull_visible = true
        queue_redraw())
    queue_redraw()


func _teleport() -> void:
    for gate in _gates:
        gate.trigger()


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "PIXEL WARP GATE"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("f1ead6"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "T: teleport  ·  1-4: toggle ring / interior / shards / ground  ·  Space: pause  ·  ←/→: step"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var panel := VBoxContainer.new()
    panel.position = Vector2(464, 72)
    panel.size.x = 160
    panel.add_theme_constant_override("separation", 4)
    layer.add_child(panel)
    _add_slider(panel, "Outline wobble x3", 0.0, 0.12, 0.001, big.outline_wobble.x,
        func(value: float): _set_all(&"outline_wobble", Vector2(value, big.outline_wobble.y)))
    _add_slider(panel, "Band breathe", 0.0, 0.1, 0.001, big.band_breathe,
        func(value: float): _set_all(&"band_breathe", value))
    _add_slider(panel, "Line sway", 0.0, 0.1, 0.001, big.line_sway,
        func(value: float): _set_all(&"line_sway", value))
    _add_slider(panel, "Spike length", 0.0, 1.5, 0.01, big.spike_length,
        func(value: float): _set_all(&"spike_length", value))
    _add_slider(panel, "Progress", 0.0, 1.0, 0.001, 0.0,
        func(value: float):
            for gate in _gates:
                gate.progress = value)

    var periods := HBoxContainer.new()
    periods.add_theme_constant_override("separation", 4)
    panel.add_child(periods)
    for seconds in [3.0, 6.0, 12.0]:
        _add_button(periods, "%ds" % int(seconds), _set_period.bind(seconds))
    _period_label = Label.new()
    _period_label.add_theme_font_size_override("font_size", 11)
    periods.add_child(_period_label)
    _set_period(big.period)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 322)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _add_button(actions, "Teleport", _teleport)
    _pause_button = _add_button(actions, "Pause", _toggle_pause)
    _add_check(actions, "Ring", big.show_ring, func(value: bool): _set_all(&"show_ring", value))
    _add_check(actions, "Interior", big.show_interior, func(value: bool): _set_all(&"show_interior", value))
    _add_check(actions, "Shards", big.show_shards, func(value: bool): _set_all(&"show_shards", value))
    _add_check(actions, "Ground", big.show_ground, func(value: bool): _set_all(&"show_ground", value))


func _set_all(property: StringName, value: Variant) -> void:
    for gate in _gates:
        gate.set(property, value)


func _set_period(seconds: float) -> void:
    _set_all(&"period", seconds)
    _period_label.text = "T = %.0fs" % seconds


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


func _add_check(parent: Node, caption: String, initial: bool, toggled: Callable) -> CheckButton:
    var check := CheckButton.new()
    check.text = caption
    check.button_pressed = initial
    check.add_theme_font_size_override("font_size", 12)
    check.toggled.connect(toggled)
    parent.add_child(check)
    return check


func _unhandled_input(event: InputEvent) -> void:
    if not (event is InputEventKey and event.pressed):
        return
    match event.keycode:
        KEY_T: _teleport()
        KEY_SPACE: _toggle_pause()
        KEY_1: _set_all(&"show_ring", not big.show_ring)
        KEY_2: _set_all(&"show_interior", not big.show_interior)
        KEY_3: _set_all(&"show_shards", not big.show_shards)
        KEY_4: _set_all(&"show_ground", not big.show_ground)
        KEY_LEFT, KEY_RIGHT:
            var step := (1.0 if event.keycode == KEY_RIGHT else -1.0) / 60.0
            for gate in _gates:
                gate.progress = fposmod(gate.progress + step, 1.0)


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0b1220"))
    draw_rect(Rect2(16, 68, 432, GROUND_Y - 68), Color("111a2a"))
    for x in range(24, 448, 16):
        for y in range(76, int(GROUND_Y), 16):
            draw_rect(Rect2(x, y, 1, 1), Color("1f2b3e"))
    draw_rect(Rect2(16, GROUND_Y, 432, 1.0), Color("2c3a52"))
    if not _skull_visible:
        return
    var origin := Vector2(small.position.x + 56.0, GROUND_Y - SKULL.size() * SKULL_PIXEL)
    for row in range(SKULL.size()):
        var line: String = SKULL[row]
        for column in range(line.length()):
            if line[column] == "#":
                draw_rect(Rect2(origin + Vector2(column, row) * SKULL_PIXEL,
                    Vector2.ONE * SKULL_PIXEL), Color("d8cfb8"))
