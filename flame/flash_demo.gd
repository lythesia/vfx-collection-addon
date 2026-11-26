extends Node2D
## Flash timing belongs to the caller; the reusable flame only exposes strength.

@export_group("Flash Timing")
@export_range(0.0, 0.5, 0.01) var hold_duration: float = 0.06
@export_range(0.05, 2.0, 0.01) var fade_duration: float = 0.24
@export_range(0.5, 10.0, 0.1) var repeat_interval: float = 1.6

@onready var _flame: PixelFlame = $Flashing
@onready var _timer: Timer = $AutoTimer
@onready var _auto: CheckButton = $AutoFlash
@onready var _state: Label = $FlashState

var _flash_tween: Tween


func _ready() -> void:
    if _auto.button_pressed:
        _timer.start(0.7)


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
        flash()
        get_viewport().set_input_as_handled()


func flash() -> void:
    if _flash_tween != null and _flash_tween.is_valid():
        _flash_tween.kill()
    _flame.flash_strength = 1.0
    _state.text = "FLASH"
    _flash_tween = create_tween()
    _flash_tween.tween_interval(hold_duration)
    _flash_tween.tween_callback(func() -> void: _state.text = "FADING")
    _flash_tween.tween_property(_flame, "flash_strength", 0.0, fade_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    _flash_tween.tween_callback(func() -> void: _state.text = "READY")
    if _auto.button_pressed:
        _timer.start(maxf(repeat_interval, hold_duration + fade_duration + 0.3))


func _on_auto_toggled(enabled: bool) -> void:
    if enabled:
        _timer.start(0.7)
    else:
        _timer.stop()
