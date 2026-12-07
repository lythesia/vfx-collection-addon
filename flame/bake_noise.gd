extends SceneTree
## Optional offline bake. Runtime scenes load noise.png, never this generator.
## godot --headless --path . --script res://addons/vfx_collection/flame/bake_noise.gd


func _initialize() -> void:
    call_deferred("_bake")


func _bake() -> void:
    var noise := FastNoiseLite.new()
    noise.seed = 7319
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.frequency = 0.028
    noise.fractal_octaves = 3
    noise.fractal_gain = 0.5
    var texture := NoiseTexture2D.new()
    texture.width = 256
    texture.height = 256
    texture.generate_mipmaps = false
    texture.seamless = true
    texture.seamless_blend_skirt = 0.2
    texture.noise = noise
    await texture.changed
    var result := texture.get_image().save_png("res://addons/vfx_collection/flame/noise.png")
    if result != OK:
        push_error("Could not save flame/noise.png: %s" % error_string(result))
        quit(1)
        return
    print("Baked shared seamless flame/noise.png (256 x 256, seed 7319)")
    quit()
