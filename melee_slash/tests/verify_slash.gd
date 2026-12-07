extends SceneTree
## Run with --headless for logic checks, or --rendering-method gl_compatibility
## for GPU readback checks and a PNG contact sheet written to /tmp.

var failures: int = 0


func _initialize() -> void:
    call_deferred("_run")


func check(condition: bool, description: String) -> void:
    if not condition:
        failures += 1
        push_error(description)


func _run() -> void:
    var scene = load("res://addons/vfx_collection/melee_slash/melee_slash.tscn")
    var slash = scene.instantiate()
    # Geometry checks select their own model, independent of saved editor presets.
    slash.path_model = 0
    root.add_child(slash)
    slash.set_process(false)
    check(slash._mesh_instance.mesh == null, "Default runtime instance must be idle")
    slash._rebuild_mesh(0.4)
    check(slash._mesh_instance.mesh != null, "Mid-swing must contain geometry")
    var first_vertices: PackedVector2Array = slash._vertices.duplicate()
    slash.band_width = 7.0
    slash._rebuild_mesh(0.4)
    check(first_vertices != slash._vertices, "Width must change geometry")
    slash.band_width = 16.0
    slash.palette = PackedColorArray()
    check(slash.palette.size() == 5, "Empty palette must restore defaults")
    slash.palette = PackedColorArray([Color.RED, Color.GREEN, Color.BLUE,
        Color.WHITE, Color.BLACK, Color.YELLOW])
    check(slash.palette.size() == 5, "Palette must be capped at five colors")
    slash.palette = PackedColorArray([Color.CYAN])
    slash._refresh()
    check(slash._material.get_shader_parameter("color_count") == 1, "Single color palette supported")
    slash.palette = PackedColorArray()
    slash._refresh()
    var events := [0]
    slash.finished.connect(func(): events[0] += 1)
    slash.play()
    slash._process(slash.duration * 0.5)
    check(slash._mesh_instance.mesh != null, "play() must generate a visible swing")
    slash._process(slash.duration * 0.51)
    check(slash._mesh_instance.mesh == null, "Trail must disappear at total duration")
    check(events[0] == 1, "finished must fire once after the trail disappears")
    slash._process(1.0)
    check(events[0] == 1, "Idle must not emit finished again")
    slash.play()
    slash._process(0.1)
    slash.stop()
    check(slash._mesh_instance.mesh == null, "stop() must clear the mesh")
    slash.loop = true
    slash.play()
    slash._process(slash.duration + slash.loop_delay + 0.1)
    check(slash._playing and slash._elapsed < slash.duration, "Loop must restart")
    slash.stop()
    # Endpoints, sagitta and tangent must agree for lines, signed arcs and major arcs.
    slash.start_point = Vector2(-48, 7)
    slash.end_point = Vector2(48, 7)
    for height in [0.0, 0.0001, 0.001, -0.001, 12.0, -36.0, 48.0, -96.0, 512.0]:
        slash.arc_height = height
        check(slash._point(0.0).distance_to(slash.start_point) < 0.02, "Path must begin at A")
        check(slash._point(1.0).distance_to(slash.end_point) < 0.02, "Path must end at B")
        check(slash._point(0.5).distance_to(Vector2(0, 7 + height)) < 0.02, "Midpoint must match sagitta")
        for t in [0.1, 0.5, 0.9]:
            var finite_tangent: Vector2 = (slash._point(t + 0.0001) - slash._point(t - 0.0001)).normalized()
            check(finite_tangent.dot(slash._tangent(t)) > 0.99, "Analytic tangent must follow path")
            check(absf(slash._normal(t).dot(slash._tangent(t))) < 0.001, "Width must be perpendicular")
        slash.band_width = 96.0
        slash._configure_renderer()
        for progress in [0.001, 0.2, 0.49, 0.7, 0.999]:
            slash._rebuild_mesh(progress)
            for vertex in slash._vertices:
                check(vertex.is_finite(), "Extreme parameters must produce finite geometry")
                var viewport_point: Vector2 = vertex / slash.pixel_size + slash._mesh_instance.position
                check(Rect2(Vector2.ZERO, Vector2(slash._viewport.size)).has_point(viewport_point), "Viewport must contain every vertex")
    for endpoint in [Vector2(20, 80), Vector2(-40, 30), Vector2(35, -15)]:
        slash.start_point = Vector2(-20, -30)
        slash.end_point = endpoint
        slash.arc_height = 32.0
        var original_mid: Vector2 = slash._point(0.3)
        check(slash._point(0.0).distance_to(slash.start_point) < 0.01, "Rotated arc starts at A")
        check(slash._point(1.0).distance_to(endpoint) < 0.01, "Rotated arc ends at B")
        var old_start: Vector2 = slash.start_point
        slash.start_point = slash.end_point
        slash.end_point = old_start
        slash.arc_height = -slash.arc_height
        check(slash._point(0.7).distance_to(original_mid) < 0.01, "Swapping endpoints and H must reverse the same arc")
        slash.pixel_size = 3
        slash._configure_renderer()
        slash._rebuild_mesh(0.4)
        for vertex in slash._vertices:
            var viewport_point: Vector2 = vertex / slash.pixel_size + slash._mesh_instance.position
            check(Rect2(Vector2.ZERO, Vector2(slash._viewport.size)).has_point(viewport_point), "Rotated arc must fit pixel viewport")
    slash.pixel_size = 1
    slash.start_point = Vector2(-48, 7)
    slash.end_point = Vector2(48, 7)
    # Simple retains a flat front and leaves a newborn tail's width to aging alone.
    slash.arc_height = 0.0
    slash.band_width = 16.0
    check(slash._width_factor(0.6, 0.6, 0.6) > 0.0, "Simple front must retain a flat face")
    check(slash._width_factor(0.0, 0.2, 0.2) > 0.0, "Newborn tail must not have an artificial double-tip taper")
    slash._rebuild_mesh(0.3)
    for i in range(0, int(ceil(0.3 * (1.0 + slash.trail_length) * slash.segments)) * 4, 4):
        var midpoint: Vector2 = (slash._vertices[i] + slash._vertices[i + 1]) * 0.5
        check(absf(midpoint.y - 7.0) < 0.001, "Straight body must straddle the centerline")
    # Translation must not require a larger viewport or shift the path in world space.
    slash._configure_renderer()
    var previous_size: Vector2i = slash._viewport.size
    slash.start_point += Vector2(400, -200)
    slash.end_point += Vector2(400, -200)
    slash._configure_renderer()
    check(slash._viewport.size == previous_size, "Off-origin paths must not waste texture space")
    var p: Vector2 = slash._point(0.4)
    var reconstructed: Vector2 = (p / slash.pixel_size + slash._mesh_instance.position) * slash.pixel_size + slash._sprite.position
    check(reconstructed.is_equal_approx(p), "Viewport and sprite offsets must cancel exactly")
    slash.end_point = slash.start_point
    slash._rebuild_mesh(0.4)
    check(slash._mesh_instance.mesh == null, "Coincident endpoints must clear safely")
    slash.start_point = Vector2(-48, 0)
    slash.end_point = Vector2(48, 0)
    slash.arc_height = -36.0
    slash._configure_renderer()
    # A flat near-closed ellipse must be independent of the dormant A/B/H settings.
    slash.path_model = 1
    slash.start_point = Vector2.ZERO
    slash.end_point = Vector2.ZERO
    slash.ellipse_radius = 60.0
    slash.ellipse_aspect_ratio = 0.22
    slash.ellipse_start_angle_degrees = 10.0
    slash.ellipse_sweep_degrees = 340.0
    check(slash._point(0.0).distance_to(slash._point(1.0)) < 5.0, "Flat ellipse must allow close endpoints")
    check(slash._path_bounds().size.x > 119.0, "Close endpoints must not collapse the ellipse")
    check(slash._path_bounds().size.y < 27.0, "Ellipse must retain the requested flat aspect")
    var short_length: float = slash._path_length()
    slash.ellipse_aspect_ratio = 1.0
    check(slash._path_length() > short_length, "Editing shape must invalidate arc length cache")
    for ratio in [0.05, 0.22, 1.0, 3.0]:
        for sweep in [-360.0, -340.0, 35.0, 340.0, 360.0]:
            slash.ellipse_aspect_ratio = ratio
            slash.ellipse_sweep_degrees = sweep
            slash.ellipse_rotation_degrees = 37.0
            slash.ellipse_center = Vector2(300, -90)
            slash.band_width = 50.0
            slash._configure_renderer()
            for t in [0.1, 0.5, 0.9]:
                var tangent: Vector2 = (slash._point(t + 0.0001) - slash._point(t - 0.0001)).normalized()
                check(tangent.dot(slash._tangent(t)) > 0.99, "Ellipse tangent must follow sweep direction")
                check(absf(slash._normal(t).dot(slash._tangent(t))) < 0.001, "Ellipse width must follow true normal")
                check(slash._normal(t).dot(slash._point(t) - slash.ellipse_center) > 0.0, "Normal must remain outward for both directions")
            for progress in [0.1, 0.49, 0.9]:
                slash._rebuild_mesh(progress)
                check(slash._mesh_instance.mesh != null, "Near/full ellipses must not be treated as degenerate A/B paths")
                for vertex in slash._vertices:
                    check(vertex.is_finite(), "Ellipse geometry must stay finite")
                    var viewport_point: Vector2 = vertex / slash.pixel_size + slash._mesh_instance.position
                    check(Rect2(Vector2.ZERO, Vector2(slash._viewport.size)).has_point(viewport_point), "Rotated ellipse must fit viewport")
    slash.ellipse_sweep_degrees = 0.0
    slash._rebuild_mesh(0.4)
    check(slash._mesh_instance.mesh == null, "Zero sweep must clear safely")
    slash.path_model = 0
    slash.start_point = Vector2(-48, 0)
    slash.end_point = Vector2(48, 0)
    slash.band_width = 16.0
    slash._configure_renderer()
    if DisplayServer.get_name() != "headless":
        var sheet := Image.create(960, 560, false, Image.FORMAT_RGBA8)
        sheet.fill(Color("111522"))
        var samples := [0.10, 0.25, 0.40, 0.58, 0.76, 0.93]
        for i in range(samples.size()):
            slash._rebuild_mesh(samples[i])
            slash._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
            await process_frame
            await RenderingServer.frame_post_draw
            var capture: Image = slash._viewport.get_texture().get_image()
            check(not capture.is_empty(), "GPU must produce an image")
            var used := {}
            for y in range(capture.get_height()):
                for x in range(capture.get_width()):
                    var pixel := capture.get_pixel(x, y)
                    check(pixel.a == 0.0 or pixel.a == 1.0, "No semitransparent antialiasing pixels")
                    if pixel.a > 0.0:
                        used[pixel.to_html()] = true
            check(used.size() > 0 and used.size() <= 5, "Render must contain 1–5 opaque colors")
            capture.resize(capture.get_width() * 2, capture.get_height() * 2, Image.INTERPOLATE_NEAREST)
            sheet.blend_rect(capture, Rect2i(Vector2i.ZERO, capture.get_size()),
                Vector2i((i % 3) * 320, (i / 3) * 280) + (Vector2i(320, 280) - capture.get_size()) / 2)
        sheet.save_png("/tmp/melee-slash-contact-sheet.png")
        print("GPU palette, binary alpha and six animation snapshots checked")
    print("Slash verification failures: ", failures)
    slash.queue_free()
    await process_frame
    quit(1 if failures else 0)
