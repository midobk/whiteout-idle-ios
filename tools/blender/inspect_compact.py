"""Compact structure dump for a .blend: one line per object, then materials and actions.

Run:  Blender -b <file.blend> --python inspect_compact.py
Read-only: never saves the file.
"""
import bpy
from mathutils import Vector


def bounds(obj):
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    return lo, hi


arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
print(f"== {bpy.path.basename(bpy.data.filepath)} actions={[(a.name, round(a.frame_range[0]), round(a.frame_range[1])) for a in bpy.data.actions]}"
      f" bones={[b.name for b in arm.data.bones] if arm else None}")
for obj in sorted(bpy.data.objects, key=lambda o: (o.type, o.name)):
    if obj.type == "MESH":
        lo, hi = bounds(obj)
        mats = [m.name if m else None for m in obj.data.materials]
        mods = [m.type + (":" + m.name if m.type == "NODES" else "") for m in obj.modifiers]
        print(f"  MESH {obj.name!r:28} bone={obj.parent_bone or '-':8} v={len(obj.data.vertices):4} mats={mats} mods={mods} "
              f"lo=({lo[0]:.2f},{lo[1]:.2f},{lo[2]:.2f}) hi=({hi[0]:.2f},{hi[1]:.2f},{hi[2]:.2f}) hide_render={obj.hide_render}")
    elif obj.type == "EMPTY":
        print(f"  EMPTY {obj.name!r} loc=({obj.location.x:.2f},{obj.location.y:.2f},{obj.location.z:.2f}) parent={obj.parent.name if obj.parent else None}")
    elif obj.type in {"LIGHT", "CAMERA"}:
        print(f"  {obj.type} {obj.name!r}")
for mat in bpy.data.materials:
    if mat.name == "Outline":
        continue
    p = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes and mat.node_tree else None
    if p:
        print(f"  MAT {mat.name!r} base={tuple(round(v, 3) for v in p.inputs['Base Color'].default_value[:3])} "
              f"emis={round(p.inputs['Emission Strength'].default_value, 2)} rough={round(p.inputs['Roughness'].default_value, 2)}")
print(f"  MATERIALS {sorted(m.name for m in bpy.data.materials)}")
