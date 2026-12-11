"""Render fixed-cell @3x art using a Blender source model and the shared rig."""

import argparse
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_common import ASSET_ID, SOURCE
from wi_geometry import PROFILES, cell_arg, profile
from wi_rig import RIG, TEMPLATE, configure_scene

ANGLES = {'': 0, 'fr': 45, 'bk': 135}


def install_rig(scene):
    configure_scene(scene)
    with bpy.data.libraries.load(str(TEMPLATE)) as (library, target):
        target.collections = list(RIG)
        target.worlds = ['WI Sky']
    for collection in target.collections:
        scene.collection.children.link(collection)
    camera = target.collections[0].objects[0]
    scene.camera = camera
    scene.world = target.worlds[0]
    return camera, target.collections[1], target.collections[2].objects[0]


def configure_camera(scene, rig, category, geometry):
    camera, lights, catcher = rig
    width, height = geometry.width, geometry.height
    scene.render.resolution_x = width * geometry.scale
    scene.render.resolution_y = height * geometry.scale
    camera.data.ortho_scale = max(width, height) / (192 if geometry.single else 64)
    camera.data.shift_x = 0
    camera.data.shift_y = (.5 - geometry.anchor) * height / max(width, height)
    camera.rotation_euler.x = 0 if category == 'ground' else math.radians(40)
    camera.location.y = 0 if category == 'ground' else -32.14
    catcher.hide_render = not geometry.shadow
    lights.hide_render = category == 'ground'


def assign_action(root, name):
    action = bpy.data.actions.get(name)
    if action is None:
        raise ValueError(f'no Blender action named {name!r}')
    if target_name := root.get('wi_action_target'):
        target = bpy.data.objects[target_name]
    else:
        target = next((obj for obj in root.children_recursive if obj.type == 'ARMATURE'), root)
    track = target.animation_data_create()
    track.action = action
    if action.slots:
        track.action_slot = action.slots[0]
    track.use_nla = False
    for obj in root.children_recursive:
        if obj.get('wi_action'):
            obj.hide_render = obj['wi_action'] != name
    return action.frame_range


def export_frame(scene, destination):
    destination.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(destination)
    bpy.ops.render.render(write_still=True)


def set_model_render_border(scene, root, key=None):
    """Skip empty film while retaining the full fixed-cell output."""
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    world = []
    for obj in root.children_recursive:
        if obj.type == 'MESH' and not obj.hide_render:
            evaluated = obj.evaluated_get(depsgraph)
            world.extend(evaluated.matrix_world @ Vector(corner) for corner in evaluated.bound_box)
    if not world:
        return
    padding = 14
    if key:
        direction = key.matrix_world.to_quaternion() @ Vector((0,0,-1))
        padding += 28 * max(0, max(point.z for point in world))
        world.extend([point - direction * (point.z / direction.z) for point in world if point.z > 0])
    corners = [world_to_camera_view(scene, scene.camera, point) for point in world]
    render = scene.render
    margin_x, margin_y = padding / render.resolution_x, padding / render.resolution_y
    render.border_min_x = max(0, min(point.x for point in corners) - margin_x)
    render.border_max_x = min(1, max(point.x for point in corners) + margin_x)
    render.border_min_y = max(0, min(point.y for point in corners) - margin_y)
    render.border_max_y = min(1, max(point.y for point in corners) + margin_y)
    render.use_crop_to_border = False
    render.use_border = True


def render(args):
    if not ASSET_ID.fullmatch(args.id):
        raise ValueError(f'invalid asset id {args.id!r}')
    scene = bpy.context.scene
    root = scene.objects.get('ASSET_ROOT')
    if root is None:
        raise ValueError('model requires ASSET_ROOT')
    geometry = profile(args.category, args.cell)
    rig = install_rig(scene)
    configure_camera(scene, rig, args.category, geometry)
    key = next((obj for obj in rig[1].objects if obj.type == 'LIGHT' and obj.data.use_shadow), None) if geometry.shadow else None
    directions = args.dirs.split(',')
    if any(direction not in ANGLES for direction in directions) or len(directions) != len(set(directions)):
        raise ValueError('directions must be fr,bk, fr, bk or omitted')
    output = SOURCE / 'renders' / args.id
    if not args.anims:
        if len(directions) != 1:
            raise ValueError('a static render accepts at most one direction')
        root.rotation_euler.z = math.radians(ANGLES[directions[0]])
        if args.category != 'ground':
            set_model_render_border(scene, root, key)
        suffix = '.png' if geometry.single else '@3x.png'
        export_frame(scene, output / f'{args.id}{suffix}')
        return

    for entry in args.anims.split(','):
        name, count = entry.split(':')
        count = int(count)
        if not 1 <= count <= 100:
            raise ValueError('animation frame counts must be 1–100')
        first, last = assign_action(root, name)
        loop = name not in args.one_shot.split(',')
        step = (last - first) / max(1, count if loop else count - 1)
        for direction in directions:
            if name == 'die' and args.category == 'enemy' and direction != 'fr':
                continue
            for index in range(count):
                sample = first + index * step
                scene.frame_set(math.floor(sample), subframe=sample % 1)
                root.rotation_euler.z = math.radians(ANGLES[direction])
                if args.category != 'ground':
                    set_model_render_border(scene, root, key)
                stem = '_'.join(part for part in (args.id, name, direction, f'{index:02}') if part)
                export_frame(scene, output / f'{stem}@3x.png')


def anchor_tests():
    destination = SOURCE / 'reference' / 'anchor_tests'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    rig = install_rig(scene)
    bpy.ops.mesh.primitive_cube_add(size=.2, location=(.26, 0, .1))
    cube = bpy.context.object
    red = bpy.data.materials.new('Anchor red')
    red.use_nodes = True
    red.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value = (.65,.005,.005,1)
    cube.data.materials.append(red)
    bpy.ops.mesh.primitive_plane_add(size=1)
    marker = bpy.context.object
    material = bpy.data.materials.new('One pixel anchor')
    material.use_nodes = True
    nodes = material.node_tree.nodes
    emissive = nodes.new('ShaderNodeEmission')
    emissive.inputs['Color'].default_value = (0, 1, 0, 1)
    emissive.inputs['Strength'].default_value = 8
    material.node_tree.links.new(emissive.outputs[0], nodes.get('Material Output').inputs['Surface'])
    marker.data.materials.append(material)
    for category, geometry in PROFILES.items():
        configure_camera(scene, rig, category, geometry)
        marker.rotation_euler = rig[0].rotation_euler
        marker.scale = (rig[0].data.ortho_scale / max(scene.render.resolution_x, scene.render.resolution_y),) * 3
        export_frame(scene, destination / f'{category}.png')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--id')
    parser.add_argument('--category', choices=PROFILES)
    parser.add_argument('--cell', type=cell_arg)
    parser.add_argument('--dirs', default='')
    parser.add_argument('--anims')
    parser.add_argument('--one-shot', default='die')
    parser.add_argument('--anchor-tests', action='store_true')
    args = parser.parse_args(sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else [])
    if args.anchor_tests:
        anchor_tests()
    elif args.id and args.category:
        render(args)
    else:
        parser.error('--id and --category are required when rendering a model')


if __name__ == '__main__':
    main()
