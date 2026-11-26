extends Node2D
## Demo 的控制面板与点击放电逻辑，不是雷云组件的依赖。

const GROUND_Y := 300.0
const ARENA := Rect2(16, 68, 432, 232)
const SKULL_PIXEL := 2.0
const SKULL = [
    ".#####.",
    "#######",
    "#..#..#",
    "#######",
    ".##.##.",
    ".#.#.#."]

@onready var cloud: ThunderCloud = $ThunderCloud
@onready var bolt: Lightning = $Lightning
@onready var target: Marker2D = $Target

var _slow: bool = false
var _slow_button: Button
var _flash: float = 0.0


func _ready() -> void:
    _build_panel()
    cloud.struck.connect(func(): _flash = 1.0)
    queue_redraw()


func _process(delta: float) -> void:
    if _flash > 0.0:
        _flash = maxf(_flash - delta * 6.0, 0.0)
        queue_redraw()


func _build_panel() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "PIXEL THUNDER CLOUD"
    title.position = Vector2(24, 14)
    title.add_theme_font_size_override("font_size", 20)
    title.add_theme_color_override("font_color", Color("f1ead6"))
    layer.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "Click: move skull + strike  ·  Right-click puff: strike from it  ·  Space  ·  B: burst  ·  S: slow"
    subtitle.position = Vector2(24, 42)
    subtitle.add_theme_font_size_override("font_size", 12)
    subtitle.modulate = Color("92a7b5")
    layer.add_child(subtitle)

    var panel := VBoxContainer.new()
    panel.position = Vector2(464, 72)
    panel.size.x = 160
    panel.add_theme_constant_override("separation", 4)
    layer.add_child(panel)
    _add_slider(panel, "Warp", 0.0, 3.0, 0.05, cloud.warp_amount,
        func(value: float): cloud.warp_amount = value)
    _add_slider(panel, "Noise scale", 0.02, 0.6, 0.01, cloud.noise_scale,
        func(value: float): cloud.noise_scale = value)
    _add_slider(panel, "Shadow edge", -0.2, 1.0, 0.01, cloud.shadow_edge,
        func(value: float): cloud.shadow_edge = value)
    _add_slider(panel, "Fold", 0.0, 0.4, 0.01, cloud.fold_amplitude,
        func(value: float): cloud.fold_amplitude = value)
    _add_slider(panel, "Motion speed", 0.0, 4.0, 0.05, cloud.motion_speed,
        func(value: float): cloud.motion_speed = value)
    _add_slider(panel, "Flash reach", 1.0, 5.0, 0.05, cloud.flash_reach,
        func(value: float): cloud.flash_reach = value)

    var actions := HBoxContainer.new()
    actions.position = Vector2(24, 318)
    actions.add_theme_constant_override("separation", 6)
    layer.add_child(actions)
    _add_button(actions, "Strike", func(): cloud.discharge(1))
    _add_button(actions, "Burst", func(): cloud.discharge(3))
    _slow_button = _add_button(actions, "Slow", _toggle_slow)
    _add_button(actions, "Layout", _new_layout)
    _add_check(actions, "Auto", cloud.auto_discharge, func(value: bool): cloud.auto_discharge = value)
    _add_check(actions, "Tree", bolt.branches_enabled, func(value: bool): bolt.branches_enabled = value)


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
        value_label.text = "%.2f" % value
        changed.call(value))
    value_label.text = "%.2f" % initial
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


func _new_layout() -> void:
    cloud.reseed_layout()
    cloud.bake_layout()


func _toggle_slow() -> void:
    _slow = not _slow
    _slow_button.text = "Normal" if _slow else "Slow"
    cloud.time_scale = 0.1 if _slow else 1.0
    bolt.time_scale = cloud.time_scale


func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_SPACE: cloud.discharge(1)
            KEY_B: cloud.discharge(3)
            KEY_S: _toggle_slow()
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
        var puff := cloud.get_puff_at(get_global_mouse_position())
        if puff != null:
            cloud.discharge_from(puff)
        return
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        var mouse := get_global_mouse_position()
        if not ARENA.has_point(mouse):
            return
        target.position.x = clampf(roundf(mouse.x / 2.0) * 2.0, ARENA.position.x + 16.0, ARENA.end.x - 16.0)
        queue_redraw()
        cloud.discharge(1)


func _draw() -> void:
    draw_rect(Rect2(0, 0, 640, 360), Color("0b1220"))
    draw_rect(ARENA, Color("111a2a").lerp(Color("1d2a40"), _flash * 0.6))
    for x in range(int(ARENA.position.x) + 8, int(ARENA.end.x), 16):
        for y in range(int(ARENA.position.y) + 8, int(GROUND_Y), 16):
            draw_rect(Rect2(x, y, 1, 1), Color("1f2b3e"))
    draw_rect(Rect2(ARENA.position.x, GROUND_Y + 1.0, ARENA.size.x, 1.0), Color("2c3a52"))
    draw_rect(Rect2(ARENA.position.x, GROUND_Y + 2.0, ARENA.size.x, 6.0), Color("161f30"))
    var origin := Vector2(target.position.x - SKULL[0].length() * SKULL_PIXEL * 0.5, target.position.y)
    for row in range(SKULL.size()):
        var line: String = SKULL[row]
        for column in range(line.length()):
            if line[column] == "#":
                draw_rect(Rect2(origin + Vector2(column, row) * SKULL_PIXEL,
                    Vector2.ONE * SKULL_PIXEL), Color("d8cfb8"))
