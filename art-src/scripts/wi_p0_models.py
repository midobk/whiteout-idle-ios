"""Author B4 actions on the shared humanoid and bear rigs."""

import argparse
import sys
import math
from pathlib import Path

import bpy
from mathutils import Euler, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_models import MODELS, blank, block, chief, facet, mesh, strut
from wi_rig import camera_only_ink, material


def bind(obj, rig, bone):
    bpy.context.view_layer.update()
    transform = obj.matrix_world.copy()
    obj.parent = rig
    obj.parent_type = 'BONE'
    obj.parent_bone = bone
    obj.matrix_world = transform


def worker(root, job):
    chief(root)
    rig = next(obj for obj in root.children if obj.type == 'ARMATURE')
    coat, patch, height = {
        'lumberjack': ('2E8C8C', '2F5D50', 1.8),
        'villager': ('6F6A8F', '3E6FA8', 1.7),
    }[job]
    replacements = {
        'Palette #C8382F': material(coat),
        'Palette #B5483B': material(patch),
        'Palette #F2B33D': material('C68A4E' if job == 'lumberjack' else 'E9D8B5'),
    }
    for obj in rig.children:
        for slot in obj.material_slots:
            if slot.material and slot.material.name in replacements:
                slot.material = replacements[slot.material.name]
    if job == 'lumberjack':
        block_strap = strut('Leather tool strap', (-.16,-.22,1.36), (.15,-.24,.99),
                            .09,.048,'7A4A2A',root)
        bind(block_strap, rig, 'body')
        pouch = block('Tool pouch', (.27,-.02,.84), (.17,.23,.24), '7A4A2A', root, .035, .016)
        bind(pouch, rig, 'body')
    else:
        scarf = strut('Long scarf end', (.11,-.24,1.44), (.19,-.24,1.13),
                      .12,.05,'E9D8B5',root)
        bind(scarf, rig, 'head')
        for x in (-.14,.14):
            sleeve = facet('Shearling cuff', (x*2.83,0,.995), (.103,.109,.078), 'B9B2A6', root)
            bind(sleeve, rig, 'arm.L' if x < 0 else 'arm.R')
    root.scale = (height / 1.9,) * 3


def bear(root):
    fur, shade, dark = 'EDE6D6', 'B9B2A6', '1E2A3A'
    definitions = [
        ('trunk', (0,.35,.80), (0,-.37,.93), None),
        ('head', (0,-.55,1.03), (0,-1.12,.90), 'trunk'),
    ]
    for side, sign in [('L', -1), ('R', 1)]:
        for end, y in [('front', -.55), ('rear', .65)]:
            x = sign*.32
            upper = f'{end}.{side}'
            definitions.extend([
                (upper, (x,y,.89), (x,y-.03,.40), 'trunk'),
                (f'{upper}.paw', (x,y-.03,.40), (x,y-.12,.12), upper),
            ])
    data = bpy.data.armatures.new('Bear')
    rig = bpy.data.objects.new('Bear', data)
    bpy.context.scene.collection.objects.link(rig)
    rig.parent = root
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name, head, tail, parent in definitions:
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
        if parent:
            bone.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')

    for name, center, size, tint in [
        ('Torso', (0,.23,.83), (.51,.93,.46), fur),
        ('Shoulder hump', (0,-.29,.87), (.49,.51,.43), fur),
        ('Rump', (0,.73,.77), (.48,.44,.40), fur),
        ('Tail', (0,1.085,.77), (.13,.105,.11), shade),
        ('Neck', (0,-.55,.94), (.39,.42,.38), fur),
    ]:
        bind(facet(name, center, size, tint, root, detail=2, ink=.016), rig, 'trunk')
    for name, center, size, tint, ink in [
        ('Head', (0,-.865,1.00), (.345,.35,.285), fur, .016),
        ('Muzzle', (0,-1.19,.87), (.206,.225,.147), fur, .016),
        ('Jaw', (0,-1.08,.805), (.229,.24,.15), shade, 0),
        ('Nose', (0,-1.388,.906), (.115,.056,.079), dark, 0),
    ]:
        bind(facet(name, center, size, tint, root, detail=2, ink=ink), rig, 'head')
    for side, sign in [('L', -1), ('R', 1)]:
        bind(facet('Round ear', (sign*.254,-.75,1.238), (.113,.101,.114), fur, root, ink=.016), rig, 'head')
        bind(facet('Ear lining', (sign*.265,-.828,1.251), (.066,.033,.069), shade, root), rig, 'head')
        bind(facet('Eye', (sign*.196,-1.097,1.041), (.041,.031,.033), dark, root), rig, 'head')
        for end, y in [('front', -.55), ('rear', .65)]:
            x = sign*.32
            upper = f'{end}.{side}'
            bind(facet('Upper leg', (x,y,.647), (.171,.188,.33), fur, root, ink=.016), rig, upper)
            bind(facet('Lower leg', (x,y-.06,.293), (.128,.151,.203), shade, root), rig, f'{upper}.paw')
            bind(block('Paw', (x,y-.16,.084), (.229,.325,.164), fur, root, .059, .016), rig, f'{upper}.paw')


def axe(root, rig, action):
    if any(obj.get('wi_action') == action for obj in root.children_recursive):
        return
    shaft = strut('Axe handle', (.40,.055,.97), (.40,-.49,.98), .047,.048,'C68A4E',root,.009)
    polygon = [(-.35,1.03),(-.47,1.10),(-.60,1.09),(-.64,.93),(-.50,.90),(-.36,.94)]
    points = [(x,y,z) for x in (.377,.423) for y,z in polygon]
    sides = [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
    head = mesh('Axe head', points, [(5,4,3,2,1,0),(6,7,8,9,10,11),*sides],
                '8A96A3',root,.010)
    for obj in (shaft, head):
        bind(obj, rig, 'hand.R')
        obj['wi_action'] = action
        obj.hide_render = True


def action(rig, name, poses, fps, loop=True):
    duration = 24 / fps * (len(poses) if loop else len(poses) - 1)
    if loop:
        poses = [*poses, poses[0]]
    if previous := bpy.data.actions.get(name):
        previous.name = f'{name}.draft'
    draft = bpy.data.actions.new(name)
    draft.use_fake_user = True
    animation = rig.animation_data_create()
    animation.action = draft
    for i, (rotations, translations) in enumerate(poses):
        frame = duration * i / (len(poses) - 1)
        for bone in rig.pose.bones:
            parent_axes = bone.bone.matrix_local.to_quaternion()
            rotation = Euler(rotations.get(bone.name, (0,0,0)), 'XYZ').to_quaternion()
            bone.rotation_mode = 'XYZ'
            bone.rotation_euler = (parent_axes.inverted() @ rotation @ parent_axes).to_euler()
            bone.location = parent_axes.inverted() @ Vector(translations.get(bone.name, (0,0,0)))
            bone.keyframe_insert('rotation_euler', frame=frame)
            bone.keyframe_insert('location', frame=frame)
    animation.action = None
    for bone in rig.pose.bones:
        bone.rotation_euler = (0,0,0)
        bone.location = (0,0,0)


def chopping(rig, name, fps):
    poses = []
    for backswing, twist, dip in [
        (-.20,-.10,0), (-.45,-.24,0), (-.64,-.30,.015),
        (.34,.28,-.045), (.50,.21,-.030), (.08,.03,0),
    ]:
        poses.append(({
            'body': (.06 * (backswing + .2), 0, twist),
            'arm.R': (backswing,-.18,0),
            'hand.R': (.65*max(0,-backswing) + .20*max(0,backswing),0,0),
            'arm.L': (.18-.25*backswing,.13,0),
            'head': (-.13*backswing,0,-twist*.45),
            'shin.L': (-.12*abs(twist),0,0),
        }, {'body': (0,0,dip)}))
    action(rig, name, poses, fps)


def human_extra(root, rig, asset):
    if asset in ('chr_chief', 'chr_lumberjack'):
        name, fps = ('swing', 16.7) if asset == 'chr_chief' else ('chop', 15)
        axe(root, rig, name)
        chopping(rig, name, fps)
    if asset == 'chr_lumberjack':
        action(rig, 'idle', [
            ({'body': (.027*math.sin(i*math.pi/2),0,0),
              'head': (0,0,.07*math.cos(i*math.pi/2))}, {})
            for i in range(4)
        ], 6)
    if asset == 'chr_villager_a':
        action(rig, 'idle', [
            ({'body': (.055,.035*direction,0), 'head': (.06,-.045*direction,0),
              'arm.L': (-.26,.14,0), 'arm.R': (-.28,-.16,0)},
             {'body': (0,0,.012*direction)})
            for direction in (-1,.6,-.3,1)
        ], 6)
        action(rig, 'cheer', [
            ({'arm.L': (arm,.26,0), 'arm.R': (arm,-.26,0),
              'head': (-.09,0,.07*arm)}, {'body': (0,0,height)})
            for arm,height in [(-.15,0),(-1.21,.025),(-1.52,.04),(-.60,.015)]
        ], 10)


def bear_actions(rig):
    action(rig, 'idle', [
        ({'head': (.075*math.sin(i*math.tau/6),0,.045*math.cos(i*math.tau/6))},
         {'trunk': (0,0,.016*(1-math.cos(i*math.tau/6)))})
        for i in range(6)
    ], 8)
    poses = []
    for i in range(8):
        phase = i*math.tau/8
        wave = math.sin(phase)
        rotations = {'trunk': (0,.036*math.cos(phase),0), 'head': (.06*math.cos(phase),0,0)}
        for name, sign in [('front.L',1),('front.R',-1),('rear.L',-1),('rear.R',1)]:
            stride = sign*wave
            rotations[name] = (.41*stride,0,0)
            rotations[f'{name}.paw'] = (-.28*max(0,stride) + .06*sign*math.cos(phase),0,0)
        poses.append((rotations, {'trunk': (0,0,.025*abs(wave))}))
    action(rig, 'walk', poses, 10)
    action(rig, 'attack', [
        ({'trunk': (pitch,0,twist), 'head': (nod,0,0),
          'front.L': (paw,.12,0), 'front.R': (paw*.62,-.09,0)},
         {'trunk': (0,travel,lift)})
        for pitch,twist,nod,paw,travel,lift in [
            (0,0,0,0,0,0), (-.09,-.12,-.12,-.28,.06,.04), (-.19,-.17,-.20,-.60,.09,.13),
            (.12,.12,.14,.33,-.15,.04), (.07,.07,.08,.18,-.075,0), (0,.01,0,.02,0,0),
        ]
    ], 12)
    action(rig, 'die', [
        ({'trunk': (.12*t,roll,.10*t), 'head': (.15*t,0,-.12*t),
          'front.L': (.33*t,0,0), 'front.R': (-.24*t,0,0),
          'rear.L': (.14*t,0,0), 'rear.R': (-.20*t,0,0)},
         {'trunk': (.37*t,0,drop)})
        for t,roll,drop in [(0,0,0),(.12,.18,0),(.40,.64,-.09),(.78,1.20,-.24),
                            (.98,1.49,-.36),(1,1.52,-.38)]
    ], 12, loop=False)


def main():
    builders = {
        'chr_chief': chief,
        'chr_lumberjack': lambda root: worker(root, 'lumberjack'),
        'chr_villager_a': lambda root: worker(root, 'villager'),
        'enm_bear': bear,
    }
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets', nargs='+', choices=builders)
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    for asset in args.assets:
        path = MODELS / f'{asset}.blend'
        if path.exists():
            bpy.ops.wm.open_mainfile(filepath=str(path))
            root = bpy.context.scene.objects['ASSET_ROOT']
        else:
            root = blank()
            builders[asset](root)
        rig = next(obj for obj in root.children if obj.type == 'ARMATURE')
        if asset != 'chr_chief':
            if ink := bpy.data.materials.get('Outline'):
                camera_only_ink(ink)
        if asset == 'enm_bear':
            bear_actions(rig)
        else:
            human_extra(root, rig, asset)
        bpy.context.scene.frame_set(0)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(path), compress=True)


if __name__ == '__main__':
    main()
