"""Export one Whiteout .blend model to USDZ + JSON metadata (+ baked clip JSON).

Usage (one .blend per Blender process):

    Blender -b <model.blend> -noaudio --factory-startup \
        --python tools/blender/export_usdz.py -- --out <dir> [--clips <dir>] [--id <id>]

Outputs
    <out>/<id>.usdz     Y-up USDZ, metres, origin as authored.
                         static: /ASSET_ROOT -> /ASSET_ROOT/<id>
                         rigged: /ASSET_ROOT -> /ASSET_ROOT/<bone> ... (+ tool_<x> nodes)
    <out>/<id>.json     metadata (bounds / triangles / materials / nodes / tools / actions)
    <clips>/<id>.json   baked clips, rigged models only

Conventions
    * Blender is Z-up; USD is Y-up.  The conversion is C: (x, y, z) -> (x, z, -y),
      applied here to the vertex data so the file needs no root rotation and a
      Blender -Y facing (building front) lands on +Z in the USD file.
    * USD prim names must be valid identifiers, so names are sanitised the same way
      Blender's own USD exporter does it ("hip.L" -> "hip_L", "Palette #C68A4E" ->
      "Palette__C68A4E").  The JSON files use the very same names, so they always
      match the prim names RealityKit will see.
    * The ink shell ("Outline" material) is dropped; every other face keeps the
      orientation the evaluated (modifier-applied) mesh has.
"""

import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, UsdUtils, Vt

# --------------------------------------------------------------------------- consts
INK_MATERIAL = "Outline"
ROOT_NAME = "ASSET_ROOT"
PALETTE_PREFIX = "Palette #"
LOOP_EPS = 1e-3

# Blender (x, y, z) -> USD Y-up (x, z, -y)
C = Matrix(((1.0, 0.0, 0.0, 0.0),
            (0.0, 0.0, 1.0, 0.0),
            (0.0, -1.0, 0.0, 0.0),
            (0.0, 0.0, 0.0, 1.0)))
C_INV = C.inverted()


def usd_ident(name):
    """Sanitise a name into a valid USD identifier (same rule as Blender's exporter)."""
    out = []
    for ch in name:
        if (ch.isascii() and ch.isalnum()) or ch == "_":
            out.append(ch)
        else:
            out.append("_")
    ident = "".join(out)
    if not ident or ident[0].isdigit():
        ident = "_" + ident
    return ident


def parse_args(argv):
    opts = {"out": None, "clips": None, "id": None}
    i = 0
    while i < len(argv):
        key = argv[i]
        if key.startswith("--"):
            name = key[2:]
            value = argv[i + 1] if i + 1 < len(argv) else None
            if name in opts:
                opts[name] = value
            else:
                raise SystemExit("unknown option %s" % key)
            i += 2
        else:
            i += 1
    return opts


# ------------------------------------------------------------------------- geometry
class Node(object):
    """One exported node: a merged mesh with per-face material names."""

    def __init__(self, name, bone=None):
        self.name = name
        self.bone = bone
        self.verts = []      # list[Vector], model space (Blender Z-up)
        self.faces = []      # list[tuple[int]]
        self.face_mats = []  # list[str]
        self.triangles = 0
        self.parts = []

    def add_part(self, verts, faces, face_mats, triangles, part_name):
        base = len(self.verts)
        self.verts.extend(verts)
        for f, m in zip(faces, face_mats):
            self.faces.append(tuple(base + i for i in f))
            self.face_mats.append(m)
        self.triangles += triangles
        self.parts.append(part_name)

    def bounds(self):
        if not self.verts:
            return None, None
        lo = [min(v[i] for v in self.verts) for i in range(3)]
        hi = [max(v[i] for v in self.verts) for i in range(3)]
        return lo, hi


def part_geometry(obj, deps):
    """Evaluated geometry of one object: verts in model space, ink faces removed."""
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    try:
        slots = []
        for source in (ev.data.materials if ev.data else None, obj.data.materials):
            if source:
                slots = [m.name if m else None for m in source]
                break
        mw = ev.matrix_world
        verts = [mw @ v.co for v in me.vertices]
        faces, face_mats = [], []
        for poly in me.polygons:
            name = slots[poly.material_index] if poly.material_index < len(slots) else None
            if name == INK_MATERIAL:
                continue
            faces.append(tuple(poly.vertices))
            face_mats.append(name)
        me.calc_loop_triangles()
        triangles = 0
        for tri in me.loop_triangles:
            poly = me.polygons[tri.polygon_index]
            name = slots[poly.material_index] if poly.material_index < len(slots) else None
            if name != INK_MATERIAL:
                triangles += 1
        return verts, faces, face_mats, triangles
    finally:
        ev.to_mesh_clear()


# ------------------------------------------------------------------------ materials
def material_info(mat):
    """name / hex / base colour / roughness / metallic / emission for one material."""
    info = {"name": mat.name, "hex": "", "base": (0.8, 0.8, 0.8), "rough": 0.85,
            "metal": 0.0, "emission": 0.0, "emission_color": (0.0, 0.0, 0.0)}
    if mat.name.startswith(PALETTE_PREFIX):
        info["hex"] = mat.name[len(PALETTE_PREFIX):].strip().upper()
    bsdf = None
    if mat.use_nodes and mat.node_tree:
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                bsdf = node
                break
    if bsdf:
        col = bsdf.inputs["Base Color"].default_value
        info["base"] = (col[0], col[1], col[2])
        info["rough"] = float(bsdf.inputs["Roughness"].default_value)
        info["metal"] = float(bsdf.inputs["Metallic"].default_value)
        info["emission"] = float(bsdf.inputs["Emission Strength"].default_value)
        ecol = bsdf.inputs["Emission Color"].default_value
        info["emission_color"] = (ecol[0], ecol[1], ecol[2])
    return info


# -------------------------------------------------------------------------- the clips
def bake_clips(arm, actions, track_nodes, node_bone, fps):
    """Sample every action into per-node local transforms (rest relative, Y-up)."""
    scn = bpy.context.scene
    arm.data.pose_position = "POSE"
    clips = {}
    for act in actions:
        arm.animation_data_create()
        arm.animation_data.action = act
        first, last = act.frame_range
        frames = list(range(int(math.ceil(first)), int(math.floor(last)) + 1))
        tracks = dict((node, []) for node in track_nodes)
        for frame in frames:
            scn.frame_set(frame)
            deps = bpy.context.evaluated_depsgraph_get()
            arm_ev = arm.evaluated_get(deps)
            deltas = {}
            for bname in node_bone.values():
                if bname in deltas:
                    continue
                pb = arm_ev.pose.bones[bname]
                t_frame = arm.matrix_world @ pb.matrix
                t_rest = arm.matrix_world @ arm.data.bones[bname].matrix_local
                deltas[bname] = C @ (t_frame @ t_rest.inverted()) @ C_INV
            for node in track_nodes:
                m = deltas[node_bone[node]]
                t = m.to_translation()
                q = m.to_quaternion()
                tracks[node].append([round(t.x, 4), round(t.y, 4), round(t.z, 4),
                                     round(q.x, 4), round(q.y, 4), round(q.z, 4), round(q.w, 4)])
        diff = 0.0
        for node in track_nodes:
            a, b = tracks[node][0], tracks[node][-1]
            for x, y in zip(a, b):
                diff = max(diff, abs(x - y))
        clips[act.name] = {"frames": len(frames), "loop": diff <= LOOP_EPS, "tracks": tracks}
        print("CLIP %s frames=%d loop=%s loopdiff=%.6f" % (act.name, len(frames),
                                                          clips[act.name]["loop"], diff))
    return clips


# -------------------------------------------------------------------------- usd write
def write_usdz(path, nodes, mats, xform_nodes=()):
    """Author the USD stage and package it as .usdz."""
    base = os.path.splitext(os.path.basename(path))[0]
    tmp = os.path.join(os.path.dirname(path), base + ".usdc")
    if os.path.exists(tmp):
        os.remove(tmp)
    layer = Sdf.Layer.CreateNew(tmp)
    stage = Usd.Stage.Open(layer)
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1.0)

    root = UsdGeom.Xform.Define(stage, "/" + ROOT_NAME)
    stage.SetDefaultPrim(root.GetPrim())
    root_xf = UsdGeom.Xformable(root)
    root_xf.AddTransformOp(UsdGeom.XformOp.PrecisionDouble).Set(Gf.Matrix4d(1.0))

    mat_scope = UsdGeom.Scope.Define(stage, "/_materials")
    mat_paths = {}
    for name in sorted(mats):
        info = mats[name]
        usd_name = usd_ident(name)
        mat_path = Sdf.Path("/_materials/" + usd_name)
        mat_paths[name] = mat_path
        mat = UsdShade.Material.Define(stage, mat_path)
        shader = UsdShade.Shader.Define(stage, mat_path.AppendChild("PreviewSurface"))
        shader.CreateIdAttr("UsdPreviewSurface")
        shader.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*info["base"]))
        shader.CreateInput("roughness", Sdf.ValueTypeNames.Float).Set(info["rough"])
        shader.CreateInput("metallic", Sdf.ValueTypeNames.Float).Set(info["metal"])
        shader.CreateInput("opacity", Sdf.ValueTypeNames.Float).Set(1.0)
        shader.CreateInput("emissiveColor", Sdf.ValueTypeNames.Color3f).Set(
            Gf.Vec3f(*info["emission_color"]) if info["emission"] > 0 else Gf.Vec3f(0.0, 0.0, 0.0))
        shader.CreateInput("emissiveIntensity", Sdf.ValueTypeNames.Float).Set(info["emission"])
        mat.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), "surface")

    for node in nodes:
        prim_path = Sdf.Path("/" + ROOT_NAME).AppendChild(usd_ident(node.name))
        mesh = UsdGeom.Mesh.Define(stage, prim_path)
        points = [Gf.Vec3f(*(C @ v)) for v in node.verts]
        mesh.CreatePointsAttr(Vt.Vec3fArray(points))
        mesh.CreateFaceVertexCountsAttr(Vt.IntArray([len(f) for f in node.faces]))
        flat = []
        for f in node.faces:
            flat.extend(f)
        mesh.CreateFaceVertexIndicesAttr(Vt.IntArray(flat))
        if points:
            lo = [min(p[i] for p in points) for i in range(3)]
            hi = [max(p[i] for p in points) for i in range(3)]
            mesh.CreateExtentAttr(Vt.Vec3fArray([Gf.Vec3f(*lo), Gf.Vec3f(*hi)]))
        mesh.CreateDoubleSidedAttr(True)
        if node.name in xform_nodes:
            xf = UsdGeom.Xformable(mesh)
            xf.AddTransformOp(UsdGeom.XformOp.PrecisionDouble).Set(Gf.Matrix4d(1.0))

        # faces grouped per material -> GeomSubset bindings
        groups = {}
        for idx, mname in enumerate(node.face_mats):
            groups.setdefault(mname, []).append(idx)
        if len(groups) > 1:
            UsdGeom.Subset.SetFamilyType(mesh, "materialBind", UsdGeom.Tokens.face)
            for mname, idxs in groups.items():
                subset = UsdGeom.Subset.CreateGeomSubset(
                    mesh, usd_ident(mname), UsdGeom.Tokens.face, Vt.IntArray(idxs),
                    familyName="materialBind", familyType=UsdGeom.Tokens.face)
                UsdShade.MaterialBindingAPI.Apply(subset.GetPrim())
                subset.GetPrim().CreateRelationship("material:binding", custom=False).SetTargets(
                    [mat_paths[mname]])
        elif len(groups) == 1:
            mname = list(groups)[0]
            UsdShade.MaterialBindingAPI.Apply(mesh.GetPrim()).Bind(
                UsdShade.Material(stage.GetPrimAtPath(mat_paths[mname])))

    if os.path.exists(path):
        os.remove(path)
    layer.Save()
    UsdUtils.CreateNewUsdzPackage(tmp, path)
    os.remove(tmp)
    return os.path.getsize(path)


# ------------------------------------------------------------------------------ main
def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = parse_args(argv)
    if not opts["out"]:
        raise SystemExit("usage: --out <dir> [--clips <dir>] [--id <id>]")
    model_id = opts["id"] or os.path.splitext(os.path.basename(bpy.data.filepath))[0]
    out_dir = opts["out"]
    clips_dir = opts["clips"]
    os.makedirs(out_dir, exist_ok=True)

    scn = bpy.context.scene
    fps = int(round(scn.render.fps / (scn.render.fps_base or 1.0)))
    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    rigged = arm is not None
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    # ---- geometry -------------------------------------------------
    nodes = []
    node_bone = {}
    tools = {}
    if rigged:
        # rest pose first: the exported vertices are the rest-pose model space
        arm.data.pose_position = "REST"
        bpy.context.view_layer.update()
        deps = bpy.context.evaluated_depsgraph_get()
        bone_names = [b.name for b in arm.data.bones]
        by_bone = dict((b, Node(b, b)) for b in bone_names)
        tool_parts = {}
        for obj in meshes:
            if not (obj.parent is arm and obj.parent_type == "BONE"):
                continue
            bone = obj.parent_bone
            if obj.hide_render:
                prefix = obj.name.split(" ")[0].lower()
                tool_parts.setdefault(prefix, []).append(obj)
                continue
            verts, faces, face_mats, tris = part_geometry(obj, deps)
            by_bone[bone].add_part(verts, faces, face_mats, tris, obj.name)
        for prefix, objs in sorted(tool_parts.items()):
            node = Node("tool_" + prefix)
            bones = set(o.parent_bone for o in objs)
            node.bone = sorted(bones)[0]
            for obj in objs:
                verts, faces, face_mats, tris = part_geometry(obj, deps)
                node.add_part(verts, faces, face_mats, tris, obj.name)
            by_bone[node.name] = node
            tools[node.name] = node.bone
        for bone in bone_names:
            if by_bone[bone].faces:
                nodes.append(by_bone[bone])
                node_bone[bone] = bone
        for name in sorted(by_bone):
            node = by_bone[name]
            if name.startswith("tool_"):
                nodes.append(node)
                node_bone[name] = node.bone
        # the armature must not be exported, only the merged meshes
        arm.data.pose_position = "POSE"
        bpy.context.view_layer.update()
    else:
        deps = bpy.context.evaluated_depsgraph_get()
        node = Node(model_id)
        for obj in meshes:
            verts, faces, face_mats, tris = part_geometry(obj, deps)
            node.add_part(verts, faces, face_mats, tris, obj.name)
        nodes.append(node)

    # ---- materials ------------------------------------------------
    used = {}
    for node in nodes:
        for mname in node.face_mats:
            if mname and mname not in used:
                mat = bpy.data.materials.get(mname)
                used[mname] = material_info(mat) if mat else {
                    "name": mname, "hex": "", "base": (0.8, 0.8, 0.8), "rough": 0.85,
                    "metal": 0.0, "emission": 0.0, "emission_color": (0.0, 0.0, 0.0)}

    # ---- bounds / triangles ---------------------------------------
    lo = [min((C @ v)[i] for node in nodes for v in node.verts) for i in range(3)]
    hi = [max((C @ v)[i] for node in nodes for v in node.verts) for i in range(3)]
    triangles = sum(node.triangles for node in nodes)

    # ---- usdz ------------------------------------------------------
    xform_nodes = set(node.name for node in nodes) if rigged else set()
    usdz_path = os.path.join(out_dir, model_id + ".usdz")
    size = write_usdz(usdz_path, nodes, used, xform_nodes)

    # ---- metadata --------------------------------------------------
    meta = {
        "id": model_id,
        "rigged": rigged,
        "bounds": {"min": [round(v, 6) for v in lo], "max": [round(v, 6) for v in hi]},
        "triangles": triangles,
        "materials": [{"name": used[m]["name"], "hex": used[m]["hex"],
                       "emission": round(used[m]["emission"], 4)}
                      for m in sorted(used)],
        "nodes": [ROOT_NAME] + [node.name for node in nodes],
    }

    # ---- clips -----------------------------------------------------
    actions = []
    if rigged:
        actions = [a for a in bpy.data.actions if not a.name.endswith(".draft")]
        actions.sort(key=lambda a: a.name)
        meta["tools"] = dict((k, tools[k]) for k in sorted(tools))
        meta["actions"] = [a.name for a in actions]
        track_nodes = [node.name for node in nodes]
        clips = bake_clips(arm, actions, track_nodes, node_bone, fps)
        clips_payload = {"id": model_id, "fps": fps, "nodes": track_nodes, "clips": clips}
        if clips_dir:
            os.makedirs(clips_dir, exist_ok=True)
            with open(os.path.join(clips_dir, model_id + ".clips.json"), "w") as fh:
                json.dump(clips_payload, fh, separators=(",", ":"))
                fh.write("\n")

    with open(os.path.join(out_dir, model_id + ".json"), "w") as fh:
        json.dump(meta, fh, indent=1)
        fh.write("\n")

    print("EXPORTED id=%s rigged=%s nodes=%d tris=%d verts=%d materials=%d usdz=%.1fKB"
          % (model_id, rigged, len(nodes) + 1, triangles,
             sum(len(n.verts) for n in nodes), len(used), size / 1024.0))


main()
