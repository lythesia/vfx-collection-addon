@tool
extends SceneTree


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    await create_timer(1.0).timeout
    assert(Engine.is_editor_hint(), "Run this check with --editor")
    var slash = load("res://addons/vfx_collection/melee_slash/melee_slash.tscn").instantiate()
    slash.path_model = 0
    root.add_child(slash)
    slash.preview_playing = false
    slash.preview_progress = 0.4
    slash._process(0.0)
    assert(slash._mesh_instance.mesh != null, "Editor scrubbing must draw")
    var old_vertices: PackedVector2Array = slash._vertices.duplicate()
    slash.arc_height = 60.0
    slash._process(0.0)
    assert(old_vertices != slash._vertices, "Parameter edits must update a paused preview")
    slash.palette = PackedColorArray([Color.RED, Color.WHITE])
    slash._process(0.0)
    assert(slash._material.get_shader_parameter("color_count") == 2)
    slash.preview_progress = 1.0
    slash._process(0.0)
    assert(slash._mesh_instance.mesh == null, "Editor end frame must clear")
    slash.play()
    slash._process(0.15)
    assert(slash._mesh_instance.mesh != null, "Editor replay must advance")
    # Native marker movement updates exported geometry, and Inspector values update markers.
    slash.get_node("Start").position = Vector2(-70, 10)
    slash._process(0.0)
    assert(slash.start_point == Vector2(-70, 10), "Dragging Start must edit A")
    slash.get_node("Bend").position = (slash.start_point + slash.end_point) * 0.5
    slash._process(0.0)
    assert(is_zero_approx(slash.arc_height), "Dragging Bend to chord must create a line")
    slash.end_point = Vector2(90, 20)
    slash._process(0.0)
    assert(slash.get_node("End").position == slash.end_point, "Inspector must update End marker")
    slash.path_model = 1
    slash.ellipse_aspect_ratio = 0.2
    slash.ellipse_sweep_degrees = 340.0
    slash.preview_playing = false
    slash.preview_progress = 0.3
    slash._process(0.0)
    assert(slash._mesh_instance.mesh != null, "Ellipse must preview")
    assert(not slash.get_node("Start").visible, "Arc handles must be hidden in ellipse mode")
    var ellipse_vertices: PackedVector2Array = slash._vertices.duplicate()
    slash.ellipse_aspect_ratio = 0.35
    slash._process(0.0)
    assert(ellipse_vertices != slash._vertices, "Paused ellipse must respond to aspect edits")
    slash.path_model = 0
    slash._process(0.0)
    assert(slash.get_node("Start").visible and slash.start_point == Vector2(-70, 10), "Switching back must restore editable arc")
    slash.path_model = 1
    slash._process(0.0)
    var packed := PackedScene.new()
    assert(packed.pack(slash) == OK)
    assert(packed.get_state().get_node_count() == 4, "Internal rendering nodes must not serialize")
    var restored = packed.instantiate()
    root.add_child(restored)
    assert(restored.start_point == slash.start_point and restored.end_point == slash.end_point)
    assert(restored.path_model == slash.path_model and restored.ellipse_aspect_ratio == slash.ellipse_aspect_ratio and restored.arc_height == slash.arc_height)
    restored.queue_free()
    print("Editor preview, live parameter edits, replay and serialization checks passed")
    slash.queue_free()
    await process_frame
    quit()
