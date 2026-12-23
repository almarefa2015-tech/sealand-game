# Blender script: keep one root object (and its children) of a glTF/GLB, shrink its textures,
# and export it as a small .glb for the phone.
# Run: blender -b --factory-startup -P ph_extract.py -- in.glb ROOT_NAME out.glb 512
# ROOT_NAME "*" keeps everything.
import bpy, sys
a = sys.argv[sys.argv.index("--") + 1:]
src, root_name, dst, size = a[0], a[1], a[2], int(a[3])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
roots = [o for o in bpy.context.scene.objects if o.parent is None]
keep = set()
for o in roots:
    if root_name == "*" or o.name == root_name or o.name.startswith(root_name + "."):
        keep.add(o)
        keep.update(o.children_recursive)
if not keep:
    print("NO ROOT", root_name, [o.name for o in roots])
    sys.exit(1)
for o in list(bpy.context.scene.objects):
    if o not in keep:
        bpy.data.objects.remove(o, do_unlink=True)
for o in keep:
    o.location = (0, 0, 0) if o.parent is None else o.location
for img in bpy.data.images:
    if img.size[0] > size or img.size[1] > size:
        w, h = img.size
        k = size / max(w, h)
        img.scale(max(1, int(w * k)), max(1, int(h * k)))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=dst, use_selection=True, export_format="GLB",
                          export_image_format="JPEG", export_jpeg_quality=82, export_apply=True)
print("EXPORTED", dst)
