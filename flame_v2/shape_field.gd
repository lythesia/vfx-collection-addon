@tool
extends RefCounted
## Convert PNG alpha to a signed contour field once when the texture changes.
## Grounded: distance to the edge of each opaque horizontal run.
## Float: approximate Euclidean distance (two-pass chamfer), including bottom.

static func build(texture: Texture2D, floating: bool) -> Dictionary:
    var source := texture.get_image()
    if source == null or source.is_empty():
        return {}
    if source.is_compressed() and source.decompress() != OK:
        return {}
    var w := source.get_width()
    var h := source.get_height()
    # One transparent border for the floating distance transform.
    var stride := w + 2
    var mask := PackedByteArray()
    mask.resize(stride * (h + 2))
    var top := h
    var bottom := -1
    for y in h:
        for x in w:
            if source.get_pixel(x, y).a >= 0.5:
                mask[(y + 1) * stride + x + 1] = 1
                top = mini(top, y)
                bottom = maxi(bottom, y)
    if bottom < top:
        return {}
    var field := Image.create(w, h, false, Image.FORMAT_RF)
    var radius := 1.0
    if floating:
        var inside := _distance(mask, stride, h + 2, 0)
        var outside := _distance(mask, stride, h + 2, 1)
        for y in h:
            for x in w:
                var i := (y + 1) * stride + x + 1
                var distance := inside[i] - 0.5 if mask[i] == 1 else 0.5 - outside[i]
                radius = maxf(radius, distance)
                field.set_pixel(x, y, Color(distance, 0, 0))
    else:
        for y in h:
            # The nearest horizontal alpha transition preserves holes in custom masks.
            var edges := PackedInt32Array()
            for x in range(w + 1):
                if mask[(y + 1) * stride + x] != mask[(y + 1) * stride + x + 1]:
                    edges.append(x)
            for x in w:
                var distance := float(w)
                for edge in edges:
                    distance = minf(distance, absf(x + 0.5 - edge))
                if mask[(y + 1) * stride + x + 1] == 0:
                    distance = -distance
                radius = maxf(radius, distance)
                field.set_pixel(x, y, Color(distance, 0, 0))
    return {"texture": ImageTexture.create_from_image(field), "size": Vector2(w, h),
        "top": float(top), "bottom": float(bottom + 1), "radius": radius}


static func _distance(mask: PackedByteArray, w: int, h: int, target: int) -> PackedFloat32Array:
    var d := PackedFloat32Array()
    d.resize(mask.size())
    for i in mask.size():
        d[i] = 0.0 if mask[i] == target else 100000.0
    for y in h:
        for x in w:
            var i := y * w + x
            if x > 0:
                d[i] = minf(d[i], d[i - 1] + 1.0)
            if y > 0:
                d[i] = minf(d[i], d[i - w] + 1.0)
                if x > 0:
                    d[i] = minf(d[i], d[i - w - 1] + sqrt(2.0))
                if x + 1 < w:
                    d[i] = minf(d[i], d[i - w + 1] + sqrt(2.0))
    for y in range(h - 1, -1, -1):
        for x in range(w - 1, -1, -1):
            var i := y * w + x
            if x + 1 < w:
                d[i] = minf(d[i], d[i + 1] + 1.0)
            if y + 1 < h:
                d[i] = minf(d[i], d[i + w] + 1.0)
                if x > 0:
                    d[i] = minf(d[i], d[i + w - 1] + sqrt(2.0))
                if x + 1 < w:
                    d[i] = minf(d[i], d[i + w + 1] + sqrt(2.0))
    return d
