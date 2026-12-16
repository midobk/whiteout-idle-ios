"""Print the structure of a .blend file: objects, meshes, materials, rigs, actions.

Run:  Blender -b <file.blend> --python inspect_blend.py
Read-only: never saves the file.
"""
import bpy
import sys

print("=== FILE", bpy.data.filepath)
print("=== BLENDER", bpy.app.version_string)
scn = bpy.context.scene
print("=== SCENE", scn.name, "unit_scale", scn.unit_settings.scale_length, "fps", scn.render.fps)
print("=== ACTIONS", [(a.name, tuple(a.frame_range)) for a in bpy.data.actions])
print("=== COLLECTIONS", [c.name for c in bpy.data.collections])


def bounds(obj):
    pts = [obj.matrix_world @ __import__("mathutils").Vector(c) for c in obj.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    return lo, hi


for obj in bpy.data.objects:
    line = f"OBJ {obj.name!r} type={obj.type} parent={obj.parent.name if obj.parent else None}"
    if obj.parent_type:
        line += f" parent_type={obj.parent_type} parent_bone={obj.parent_bone}"
    line += f" loc={tuple(round(v, 3) for v in obj.location)} rot={tuple(round(v, 3) for v in obj.rotation_euler)} scale={tuple(round(v, 3) for v in obj.scale)}"
    line += f" hide_render={obj.hide_render} visible={obj.visible_get()}"
    if obj.type == "MESH":
        me = obj.data
        lo, hi = bounds(obj)
        line += (f"\n    MESH verts={len(me.vertices)} polys={len(me.polygons)} mats={[m.name if m else None for m in me.materials]}"
                 f" vgroups={[g.name for g in obj.vertex_groups]}"
                 f" modifiers={[(m.type, getattr(m, 'object', None) and m.object.name) for m in obj.modifiers]}"
                 f" bounds_lo={tuple(round(v, 2) for v in lo)} bounds_hi={tuple(round(v, 2) for v in hi)}"
                 f" uv={[u.name for u in me.uv_layers]} color_attrs={[a.name for a in me.color_attributes]}")
    elif obj.type == "ARMATURE":
        line += f"\n    ARMATURE bones={[(b.name, b.parent.name if b.parent else None) for b in obj.data.bones]}"
    elif obj.type in {"LIGHT", "CAMERA", "EMPTY"}:
        line += f" data={obj.data.name if obj.data else None}"
    print(line)

for mat in bpy.data.materials:
    info = f"MAT {mat.name!r} use_nodes={mat.use_nodes} blend={mat.blend_method} backface_culling={mat.use_backface_culling}"
    if mat.use_nodes and mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                bc = n.inputs["Base Color"]
                info += f"\n    PRINCIPLED base={tuple(round(v, 3) for v in bc.default_value)} linked={bc.is_linked} rough={round(n.inputs['Roughness'].default_value, 3)} metallic={round(n.inputs['Metallic'].default_value, 3)} emission={tuple(round(v, 3) for v in n.inputs['Emission Color'].default_value)} strength={round(n.inputs['Emission Strength'].default_value, 3)}"
            elif n.type not in {"OUTPUT_MATERIAL"}:
                info += f"\n    NODE {n.type} {n.name!r}"
    print(info)

for img in bpy.data.images:
    print("IMG", img.name, img.size[:], "packed" if img.packed_file else "file", img.filepath)
print("=== END")
