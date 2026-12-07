@tool
extends SceneTree

var failures := 0


func _initialize() -> void:
    call_deferred("_run")


func check(condition: bool, message: String) -> void:
    if not condition:
        failures += 1
        push_error(message)


func check_inner_curvature(slash: Node2D) -> void:
    var vertices: PackedVector2Array = slash._vertices
    if vertices.is_empty():
        return
    var inner := PackedVector2Array()
    for i in range(0, vertices.size(), 4):
        inner.append(vertices[i])
    inner.append(vertices[-1])
    # Check actual rendered edges after undoing ellipse stretching for a stable
    # tolerance. The determinant is positive, so the turn direction is unchanged.
    for i in range(inner.size()):
        inner[i] = (inner[i] - slash.ellipse_center).rotated(-deg_to_rad(slash.ellipse_rotation_degrees)) / slash._ellipse_axes()
    for i in range(1, inner.size() - 1):
        var turn := (inner[i] - inner[i - 1]).cross(inner[i + 1] - inner[i]) * signf(slash.ellipse_sweep_degrees)
        check(turn >= -0.0000001, "Whole inner edge must bend in ellipse direction")


func _run() -> void:
    if Engine.is_editor_hint():
        await create_timer(1.0).timeout
    var slash = load("res://addons/vfx_collection/melee_slash/crescent_slash.tscn").instantiate()
    root.add_child(slash)
    slash.set_process(false)
    slash.preview_playing = false
    # Reproduce the reported early-frame inward bulge independently of saved presets.
    slash.ellipse_aspect_ratio = 0.35
    slash.ellipse_start_angle_degrees = -94.0
    slash.ellipse_sweep_degrees = 180.0
    slash.width_ratio = 0.81
    slash.width_peak_position = 0.4
    slash.trail_length = 1.0
    for progress in [0.2, 0.22, 0.3, 0.4]:
        slash._rebuild_mesh(progress)
        check_inner_curvature(slash)
        if progress <= 0.22:
            check(slash._curvature_width_scale < 1.0, "Reported excessive width must be constrained")
    # Tip profile and sample count affect curvature; verify beyond the default preset.
    for tip in [1.0, 2.0, 4.0]:
        for sample_count in [16, 96, 256]:
            slash.tip_power = tip
            slash.segments = sample_count
            for step in range(1, 100):
                slash._rebuild_mesh(float(step) / 100.0)
                check_inner_curvature(slash)
    slash.tip_power = 1.0
    slash.segments = 96
    check(is_equal_approx(slash._stage_width(0.0), slash.start_width_ratio), "Start width")
    check(is_equal_approx(slash._stage_width(slash.width_peak_position), 1.0), "Peak width")
    check(is_equal_approx(slash._stage_width(1.0), slash.end_width_ratio), "End width")
    # Thin ellipses + high width used to fold with normal offsets. Check the actual
    # triangulation stays consistently wound, inside the ellipse, and center-safe.
    for aspect in [0.05, 0.3, 1.0, 4.0]:
        for sweep in [-360.0, -210.0, 210.0, 360.0]:
            slash.ellipse_aspect_ratio = aspect
            slash.ellipse_sweep_degrees = sweep
            slash.ellipse_rotation_degrees = 37.0
            slash.ellipse_center = Vector2(13.0, -7.0)
            slash.width_ratio = 0.9
            slash.trail_length = 1.0
            slash._configure_renderer()
            for progress in [0.001, 0.1, 0.325, 0.5, 0.7, 0.999]:
                slash._rebuild_mesh(progress)
                check_inner_curvature(slash)
                var vertices: PackedVector2Array = slash._vertices
                check(not vertices.is_empty(), "Active frame geometry")
                check(vertices[0].is_equal_approx(vertices[1]), "Tail must close exactly")
                check(vertices[-1].is_equal_approx(vertices[-2]), "Head must close exactly")
                for i in range(0, vertices.size(), 4):
                    for k in [0, 1, 2, 3]:
                        var q: Vector2 = (vertices[i + k] - slash.ellipse_center).rotated(-deg_to_rad(37.0)) / slash._ellipse_axes()
                        check(q.length() >= 0.0999 and q.length() <= 1.0001, "Radial contraction stays inside ellipse, outside center")
                        if k == 1 or k == 2:
                            check(absf(q.length() - 1.0) < 0.0001, "Fixed elliptical outer edge")
                        var pixel: Vector2 = vertices[i + k] / slash.pixel_size + slash._mesh_instance.position
                        check(Rect2(Vector2.ZERO, Vector2(slash._viewport.size)).has_point(pixel), "Viewport contains geometry")
                    for tri in [[0, 1, 2], [0, 2, 3]]:
                        var area := (vertices[i + tri[1]] - vertices[i + tri[0]]).cross(vertices[i + tri[2]] - vertices[i + tri[0]])
                        check(area * signf(sweep) >= -0.0001, "No reversed/folded triangles")
    for progress in [0.0, 1.0]:
        slash._rebuild_mesh(progress)
        check(slash._mesh_instance.mesh == null, "Start/end empty")
    slash.ellipse_sweep_degrees = 0.0
    slash._rebuild_mesh(0.4)
    check(slash._mesh_instance.mesh == null, "Zero sweep empty")
    slash.ellipse_sweep_degrees = 280.0
    slash.ellipse_aspect_ratio = 0.55
    slash.trail_length = 0.5
    # Arc-distance midpoint must receive the maximum tip envelope, not angle midpoint.
    var tail := 0.1
    var head := 0.6
    var target: float = (slash._distance_along(tail) + slash._distance_along(head)) * 0.5
    var low := tail
    var high := head
    for i in range(24):
        var middle := (low + high) * 0.5
        if slash._distance_along(middle) < target:
            low = middle
        else:
            high = middle
    check(is_equal_approx(slash._contraction((low + high) * 0.5, tail, head), slash.width_ratio * slash._stage_width(head)), "Tips use arc distance")
    slash.palette = PackedColorArray([Color.CYAN])
    slash._refresh()
    check(slash._material.get_shader_parameter("color_count") == 1, "Single color palette")
    slash.palette = PackedColorArray()
    check(slash.palette.size() == 5, "Default palette restoration")
    slash.palette = PackedColorArray([Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.BLACK, Color.CYAN])
    check(slash.palette.size() == 5, "Five color limit")
    if Engine.is_editor_hint():
        slash.preview_progress = 0.4
        slash._process(0.0)
        var previous: PackedVector2Array = slash._vertices.duplicate()
        slash.width_ratio = 0.3
        slash._process(0.0)
        check(previous != slash._vertices, "Paused editor responds to width edits")
        previous = slash._vertices.duplicate()
        slash.ellipse_rotation_degrees = -20.0
        slash._process(0.0)
        check(previous != slash._vertices, "Paused editor responds to ellipse edits")
        var packed := PackedScene.new()
        check(packed.pack(slash) == OK, "Scene packs")
        check(packed.get_state().get_node_count() == 1, "Internal renderer not serialized")
        var restored = packed.instantiate()
        root.add_child(restored)
        check(restored.width_ratio == slash.width_ratio and restored.ellipse_rotation_degrees == slash.ellipse_rotation_degrees, "Settings survive reload")
        restored.queue_free()
    else:
        var events := [0]
        slash.finished.connect(func(): events[0] += 1)
        slash.play()
        slash._process(slash.duration * 0.4)
        check(slash._mesh_instance.mesh != null, "play generates mesh")
        slash._process(slash.duration * 0.61)
        check(slash._mesh_instance.mesh == null and events[0] == 1, "Finish clears and emits once")
        slash._process(2.0)
        check(events[0] == 1, "Idle does not repeat finished")
        slash.loop = true
        slash.play()
        slash._process(slash.duration + slash.loop_delay + slash.duration * 0.4)
        check(slash._playing and slash._mesh_instance.mesh != null, "Loop restarts")
        slash.stop()
        slash._process(0.1)
        check(slash._mesh_instance.mesh == null, "stop stays empty")
    var demo = load("res://addons/vfx_collection/melee_slash/demo.tscn").instantiate()
    root.add_child(demo)
    check(demo.get_node("SimpleArc").path_model == 0, "Arc demo explicitly uses endpoint mode")
    check(demo.has_node("Crescent"), "Shared demo contains crescent")
    demo.queue_free()
    slash.queue_free()
    await process_frame
    print("Crescent verification failures: ", failures)
    quit(1 if failures > 0 else 0)
