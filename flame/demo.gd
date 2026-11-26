extends Node2D
## Example orchestration belongs here, outside the reusable flame scenes.

var _flash_tween: Tween


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
        flash()
        get_viewport().set_input_as_handled()


func flash() -> void:
    if _flash_tween != null and _flash_tween.is_valid():
        _flash_tween.kill()
    _flash_tween = create_tween().set_parallel(true)
    for flame: PixelFlame in [$Grounded, $Floating, $FrontOnly/Front, $Combined/Body, $Combined/Front]:
        flame.flash_strength = 1.0
        _flash_tween.tween_property(flame, "flash_strength", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
