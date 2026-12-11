"""Author the pilot and style-board models. Run with Blender's Python."""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_common import SOURCE
from wi_rig import material, outlined

MODELS = SOURCE / 'blender' / 'models'


def blank():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24
    root = bpy.data.objects.new('ASSET_ROOT', None)
    bpy.context.scene.collection.objects.link(root)
    return root


def mesh(name, vertices, faces, tint, parent, ink=0):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.data.materials.append(material(tint))
    if ink:
        outlined(obj, ink)
    return obj


def finish(name, tint, parent, scale, bevel=0, ink=0):
    obj = bpy.context.object
    obj.name = name
    obj.parent = parent
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material(tint))
    if bevel:
        modifier = obj.modifiers.new('Cut corners', 'BEVEL')
        modifier.width = bevel
        modifier.segments = 1
    if ink:
        outlined(obj, ink)
    return obj


def block(name, center, size, tint, parent, bevel=.018, ink=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    return finish(name, tint, parent, size, bevel, ink)


def facet(name, center, radii, tint, parent, detail=2, ink=0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=1, location=center)
    return finish(name, tint, parent, radii, ink=ink)


def strut(name, start, end, width, depth, tint, parent, bevel=.012, ink=0):
    a, b = Vector(start), Vector(end)
    obj = block(name, (a + b) / 2, (width, depth, (b-a).length), tint, parent, bevel, ink)
    obj.rotation_euler = (b-a).to_track_quat('Z', 'Y').to_euler()
    return obj


def enamel():
    surface = material('FFC24A').node_tree.nodes.get('Principled BSDF')
    surface.inputs['Emission Color'].default_value = material('FFC24A').diffuse_color
    surface.inputs['Emission Strength'].default_value = 2
    return 'FFC24A'


def cabin(root):
    wood, frame, roof, snow = 'C68A4E', '7A4A2A', 'B5483B', 'F4F8FC'
    # The toe of the front step establishes the footprint origin.
    block('Foundation', (0, 1.31, .11), (3.55, 2.26, .22), '8A96A3', root, .055, .016)
    for i in range(8):
        z = .28 + .185 * i
        block('Cedar log', (0, 1.29, z), (3.51 + .07 * (i % 2), 2.12, .188),
              wood if i % 3 != 1 else frame, root, .024)
    for x in (-1.70, 1.70):
        for y in (.23, 2.35):
            block('Corner post', (x, y, .91), (.17, .17, 1.54), frame, root, .022)
    for y, back in ((.19, .34), (2.42, 2.27)):
        verts = [(-1.72,y,1.57),(1.72,y,1.57),(0,y,2.69),
                 (-1.72,back,1.57),(1.72,back,1.57),(0,back,2.69)]
        mesh('Gable', verts, [(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)], wood, root)
    for side in (-1, 1):
        for j in range(8):
            y = .02 + .34 * j
            strut('Red standing seam', (side*1.91,y,1.56),(0,y,2.80), .33, .105, roof, root, .018)
        strut('Gable rake', (side*1.97,-.025,1.57),(0,-.025,2.84), .115, .13, frame, root, ink=.016)
        for j in range(6):
            y = .05 + .43*j
            end = .56 if (j+side) % 3 else .88
            verts = [(0,y,2.88), (side*end,y,2.88-end*.62), (side*(end+.14),y+.18,2.88-(end+.14)*.62),
                     (side*(end+.03),y+.46,2.88-(end+.03)*.62),(0,y+.47,2.89)]
            obj = mesh('Roof snow', verts, [tuple(range(5)) if side == 1 else (4,3,2,1,0)], snow, root)
            mod = obj.modifiers.new('Drift depth', 'SOLIDIFY')
            mod.thickness = .054
    block('Ridge', (0, 1.27, 2.83), (.13, 2.77, .12), roof, root, .033)
    block('Gable beam', (0, .135, 1.63), (3.52, .13, .15), frame, root)
    for x in (-.76, .76):
        strut('Gable brace', (x,.11,1.65),(0,.11,2.40), .08, .075, frame, root)
    block('Chimney', (-1.04, 1.83, 2.52), (.47, .52, 1.03), '8A96A3', root, .044, .016)
    for k in range(3):
        block('Chimney course', (-1.04, 1.83, 2.40 + .2*k), (.49, .54, .047), 'C9D9EA', root)
    block('Chimney crown', (-1.04, 1.83, 3.04), (.60, .62, .16), '1E2A3A', root, .04)
    block('Chimney frost', (-1.10, 1.87, 3.12), (.48, .47, .09), snow, root, .04)
    block('Top step', (0, .06, .16), (1.14, .42, .16), frame, root, .028)
    block('Bottom step', (0, .025, .065), (1.30, .29, .13), '8A96A3', root, .031)
    block('Door casing', (0, -.025, 1.65), (1.10, .23, 2.96), frame, root, .038, .016)
    block('Door', (0, -.158, 1.65), (.92, .065, 2.82), '2F5D50', root, .025)
    for x in (-.30, -.10, .10, .30):
        block('Door plank seam', (x, -.195, 1.65), (.022, .025, 2.75), '1F3F38', root, .005)
    block('Door latch', (.33, -.222, 1.12), (.09, .063, .09), 'FFC94A', root, .018)
    for side in (-1, 1):
        strut('Entry gable roof', (side*.64,-.01,3.08), (0,-.01,3.38),
              .11, .61, roof, root, .019)
        strut('Entry gable rake', (side*.65,-.319,3.08), (0,-.319,3.38),
              .078, .075, frame, root, ink=.016)
    mesh('Entry gable',
         [(-.57,-.278,3.075),(.57,-.278,3.075),(0,-.278,3.35)], [(0,1,2)], wood, root)
    for x in (-1.10, 1.10):
        block('Window trim', (x, .153, 1.05), (.64, .18, .58), frame, root, .045, .016)
        block('Warm glass', (x, .05, 1.05), (.47, .034, .43), enamel(), root, .021)
        block('Mullion', (x, .016, 1.05), (.054, .05, .46), frame, root, .01)
        block('Sash', (x, .014, 1.05), (.49, .045, .055), frame, root, .01)
        block('Snowy sill', (x, .032, .79), (.66, .21, .063), snow, root, .026)
    block('Blue camp crest', (0, -.296, 3.19), (.20, .070, .17), '3E7CB1', root, .035, .016)
    mesh('Mountain inlay', [(-.068,-.334,3.151),(.068,-.334,3.151),(0,-.334,3.228)],
         [(0,1,2)], snow, root)
    for obj in root.children:
        obj.location.y += .12


def pine(root):
    strut('Pine trunk', (0,0,.01),(.015,0,2.30), .17, .18, '7A4A2A', root, ink=.016)
    for index, (bottom, radius, top) in enumerate(((.35,.65,1.46),(.84,.54,1.85),(1.28,.41,2.21),(1.72,.28,2.60))):
        for snowy in (False, True):
            z = bottom + (.14 if snowy else 0)
            ring = radius * (.96 if snowy else 1)
            verts = [(math.cos(j*math.tau/9+.24*index)*ring, math.sin(j*math.tau/9+.24*index)*ring,
                      z + (.075 if j % 2 else 0)) for j in range(9)]
            verts.append((.015, 0, top+(.011 if snowy else 0)))
            faces = [tuple(reversed(range(9))), *((j,(j+1)%9,9) for j in range(9))]
            mesh('Snow cap' if snowy else 'Needled bough', verts, faces,
                 'F4F8FC' if snowy else ('2F5D50' if index % 2 else '1F3F38'), root, 0 if snowy else .016)


def chief(root):
    red, fur, leather, dark = 'C8382F', '5A3B2A', '7A4A2A', '1E2A3A'
    legs = {'L': -.181, 'R': .181}
    # Each body part attaches rigidly to a shared skeletal hierarchy.
    setup = [('body', (0,0,.76), (0,0,1.32), None),
             ('head', (0,0,1.36), (0,0,1.83), 'body')]
    for suffix, x in legs.items():
        setup.extend([
            (f'hip.{suffix}', (x,0,.76),(x,0,.40),'body'),
            (f'shin.{suffix}', (x,0,.40),(x,0,.135),f'hip.{suffix}'),
            (f'arm.{suffix}', (x*1.67,0,1.33),(x*2.08,0,.98),'body'),
            (f'hand.{suffix}', (x*2.08,0,.98),(x*2.24,0,.86),f'arm.{suffix}'),
        ])
    skeleton = bpy.data.armatures.new('Humanoid')
    rig = bpy.data.objects.new('Humanoid', skeleton)
    bpy.context.scene.collection.objects.link(rig)
    rig.parent = root
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name, start, end, parent in setup:
        bone = skeleton.edit_bones.new(name)
        bone.head, bone.tail = start, end
        if parent:
            bone.parent = skeleton.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')

    def attach(bone, *objects):
        bpy.context.view_layer.update()
        for obj in objects:
            world = obj.matrix_world.copy()
            obj.parent = rig
            obj.parent_type = 'BONE'
            obj.parent_bone = bone
            obj.matrix_world = world

    attach('body',
           facet('Down parka', (0,0,1.09), (.344,.25,.43), red, root, ink=.016),
           facet('Fur hem', (0,0,.80), (.307,.23,.13), fur, root, ink=.016),
           facet('Back pack', (0,.232,1.145), (.225,.122,.273), leather, root, ink=.016),
           block('Belt', (0,-.218,.94), (.49,.062,.082), dark, root),
           block('Brass buckle', (0,-.256,.94), (.122,.045,.084), 'FFC94A', root))
    for x in (-.14,.14):
        attach('body', strut('Parka pocket', (x,-.224,1.02),(x,-.238,1.18), .102,.053,'B5483B',root))
    attach('head',
           facet('Parka hood', (0,.026,1.635), (.302,.254,.262), red, root, ink=.016),
           facet('Fur ruff', (0,-.102,1.625), (.267,.185,.231), fur, root),
           facet('Face', (0,-.210,1.625), (.180,.104,.159), 'E9D8B5', root),
           facet('Nose', (0,-.300,1.608), (.055,.047,.04), 'C68A4E', root),
           facet('Moustache', (0,-.282,1.557), (.109,.052,.033), '5A3B2A', root),
           facet('Warm scarf knot', (.09,-.172,1.444), (.124,.103,.068), 'F2B33D', root))
    for x in (-.069,.069):
        attach('head', block('Eye', (x,-.299,1.664), (.028,.029,.033), dark, root, .008))
    for suffix, x in legs.items():
        s = 1 if x > 0 else -1
        attach(f'hip.{suffix}', facet('Wool trouser', (x,0,.57), (.158,.143,.227), '3E6FA8', root, ink=.016))
        attach(f'shin.{suffix}',
               block('Insulated boot', (x,-.052,.175), (.267,.363,.30), fur, root, .058, .016),
               block('Boot sole', (x,-.057,.043), (.27,.372,.082), dark, root, .024))
        attach(f'arm.{suffix}', strut('Parka sleeve', (s*.276,0,1.38),(s*.376,0,.967), .192,.209,red,root,.05,.016))
        attach(f'hand.{suffix}', facet('Fur mitten', (s*.397,-.025,.925), (.105,.112,.108), fur, root, ink=.016))

    pose = rig.pose.bones
    animation = rig.animation_data_create()
    for name, length in (('idle', 18), ('walk', 16)):
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        animation.action = action
        for index in range(length + 1):
            phase = index * math.tau / length
            wave = math.sin(phase)
            stride = name == 'walk'
            body = pose['body']
            body.location = (0, (.085 * abs(wave) if stride else .012 * (1 - math.cos(phase))), 0)
            body.keyframe_insert('location', frame=index)
            for suffix, sign in [('L', 1), ('R', -1)]:
                swing = sign * wave
                crossing = sign * math.cos(phase)
                for bone, angle in [
                    (f'hip.{suffix}', .63*swing if stride else 0),
                    (f'shin.{suffix}', -.73*max(0,swing) - .11*max(0,crossing) if stride else 0),
                    (f'arm.{suffix}', -.49*swing if stride else .045*swing),
                    (f'hand.{suffix}', .14*wave + .12*crossing if stride else 0),
                    ('head', .05*wave if stride else .025*wave),
                ]:
                    part = pose[bone]
                    part.rotation_mode = 'XYZ'
                    part.rotation_euler.x = angle
                    part.keyframe_insert('rotation_euler', frame=index)
        animation.action = None
    bpy.context.scene.frame_set(0)
    for part in pose:
        part.location = (0,0,0)
        part.rotation_euler = (0,0,0)


MODELING = {'bld_townhall_t1': cabin, 'chr_chief': chief, 'prp_pine_a': pine}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', nargs='*', choices=MODELING)
    args = parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    MODELS.mkdir(exist_ok=True)
    for name in args.assets or MODELING:
        root = blank()
        MODELING[name](root)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS / f'{name}.blend'), compress=True)


if __name__ == '__main__':
    main()
