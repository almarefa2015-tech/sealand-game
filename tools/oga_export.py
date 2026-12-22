# Blender script: export every top-level object of the opened .blend to its own .glb
# and render a small preview contact sheet. Run: blender -b file.blend -P oga_export.py -- outdir
import bpy, sys, os, math
out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out, exist_ok=True)
scene = bpy.context.scene
roots = [o for o in scene.objects if o.parent is None and o.type in {"MESH", "EMPTY"}]
names = []
for o in roots:
    meshes = [o] + [c for c in o.children_recursive]
    if not any(m.type == "MESH" for m in meshes):
        continue
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = o
    safe = "".join(ch if ch.isalnum() or ch in "-_" else "_" for ch in o.name)
    path = os.path.join(out, safe + ".glb")
    try:
        bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB",
                                  export_image_format="JPEG", export_jpeg_quality=85, export_apply=True)
        names.append(safe)
    except Exception as e:
        print("EXPORT FAIL", o.name, e)
# preview: whole scene from a camera, workbench (no GPU needed)
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "TEXTURE"
scene.render.resolution_x = 1600
scene.render.resolution_y = 1000
cam_data = bpy.data.cameras.new("pcam")
cam = bpy.data.objects.new("pcam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
bpy.ops.object.select_all(action="SELECT")
# frame all
import mathutils
pts = []
for o in scene.objects:
    if o.type == "MESH":
        pts += [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
if pts:
    mn = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (mn + mx) / 2; r = (mx - mn).length
    cam.location = c + mathutils.Vector((r * 0.6, -r * 0.6, r * 0.45))
    d = c - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    cam_data.clip_end = r * 10
scene.render.filepath = os.path.join(out, "_preview.png")
bpy.ops.render.render(write_still=True)
open(os.path.join(out, "_list.txt"), "w").write("\n".join(names))
print("EXPORTED", len(names))
