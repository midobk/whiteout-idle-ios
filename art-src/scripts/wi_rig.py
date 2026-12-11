"""Build the shared Blender render rig; run this with Blender's Python."""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_common import SOURCE

PALETTE = """
F4F8FC C9D9EA 8EC5E8 3E7CB1 1E2A3A 2F5D50 1F3F38 C68A4E 7A4A2A
B5483B FF8A2B FFC94A 8A96A3 4DBA5C 5CF2C8 9A7CFF EDE6D6 B9B2A6
B8C7D6 C8382F 5A3B2A 2E8C8C 6B7F3A 3E6FA8 E9D8B5 F2B33D 6F6A8F
8A5A3B F28C28
""".split()
RIG = ('CAMERA_RIG', 'LIGHT_RIG', 'SHADOW_CATCHER')
TEMPLATE = SOURCE / 'blender' / 'wi_template.blend'


def rgb(hex_color):
    def linear(value):
        value /= 255
        return value / 12.92 if value <= .04045 else ((value + .055) / 1.055) ** 2.4

    return tuple(linear(int(hex_color[index:index + 2], 16)) for index in (0, 2, 4))


def material(hex_color):
    name = f'Palette #{hex_color}'
    if found := bpy.data.materials.get(name):
        return found
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    result.diffuse_color = (*rgb(hex_color), 1)
    surface = result.node_tree.nodes.get('Principled BSDF')
    surface.inputs['Base Color'].default_value = result.diffuse_color
    surface.inputs['Roughness'].default_value = .85
    surface.inputs['Specular IOR Level'].default_value = .15
    result.use_fake_user = True
    return result


def outline():
    if found := bpy.data.materials.get('Outline'):
        return found
    result = bpy.data.materials.new('Outline')
    result.use_nodes = True
    result.use_fake_user = True
    nodes = result.node_tree.nodes
    nodes.clear()
    mix = nodes.new('ShaderNodeMixShader')
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (*rgb('1E2A3A'), 1)
    links = result.node_tree.links
    links.new(nodes.new('ShaderNodeNewGeometry').outputs['Backfacing'], mix.inputs[0])
    links.new(nodes.new('ShaderNodeBsdfTransparent').outputs[0], mix.inputs[1])
    links.new(emission.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], nodes.new('ShaderNodeOutputMaterial').inputs['Surface'])
    camera_only_ink(result)
    return result


def camera_only_ink(ink):
    # A camera-visible ink hull must let lighting rays reach the enclosed model.
    nodes, links = ink.node_tree.nodes, ink.node_tree.links
    if nodes.get('WI Ink Camera Mask'):
        return
    mix = next(node for node in nodes if node.type == 'MIX_SHADER')
    backface = mix.inputs[0].links[0].from_socket
    mask = nodes.new('ShaderNodeMath')
    mask.name = 'WI Ink Camera Mask'
    mask.operation = 'MULTIPLY'
    links.new(backface, mask.inputs[0])
    links.new(nodes.new('ShaderNodeLightPath').outputs['Is Camera Ray'], mask.inputs[1])
    links.new(mask.outputs[0], mix.inputs[0])


def outlined(obj, thickness=.016):
    ink = outline()
    obj.data.materials.append(ink)
    modifier = obj.modifiers.new('Inverted hull', 'SOLIDIFY')
    modifier.thickness = thickness
    modifier.offset = 1
    modifier.use_flip_normals = True
    modifier.material_offset = len(obj.data.materials) - 1
    modifier.material_offset_rim = modifier.material_offset
    # Orient both evaluated surfaces for lighting and the backface-only shader.
    group = bpy.data.node_groups.get('WI Surface Orientation')
    if group is None:
        group = bpy.data.node_groups.new('WI Surface Orientation', 'GeometryNodeTree')
        group.interface.new_socket(name='Geometry', in_out='INPUT', socket_type='NodeSocketGeometry')
        group.interface.new_socket(name='Geometry', in_out='OUTPUT', socket_type='NodeSocketGeometry')
        nodes, links = group.nodes, group.links
        flip = nodes.new('GeometryNodeFlipFaces')
        links.new(nodes.new('NodeGroupInput').outputs['Geometry'], flip.inputs['Mesh'])
        links.new(flip.outputs['Mesh'], nodes.new('NodeGroupOutput').inputs['Geometry'])
    obj.modifiers.new('Orient surfaces for lighting and ink', 'NODES').node_group = group
    return obj


def configure_scene(scene):
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = 'OPENIMAGEDENOISE'
    scene.cycles.max_bounces = 4
    scene.cycles.pixel_filter_type = 'BLACKMAN_HARRIS'
    scene.cycles.filter_width = 1.5
    scene.render.film_transparent = True
    scene.render.fps = 24
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.image_settings.color_depth = '8'
    scene.display_settings.display_device = 'sRGB'
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'None'
    scene.view_settings.exposure = 0
    scene.view_settings.gamma = 1


def build_template():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    configure_scene(scene)
    scene.render.resolution_x = scene.render.resolution_y = 384
    collections = {}
    for name in (*RIG, 'ASSET', 'REF'):
        collections[name] = bpy.data.collections.new(name)
        scene.collection.children.link(collections[name])

    def add(group, name, data, location=(0, 0, 0), rotation=(0, 0, 0)):
        obj = bpy.data.objects.new(name, data)
        collections[group].objects.link(obj)
        obj.location = location
        obj.rotation_euler = tuple(map(math.radians, rotation))
        return obj

    data = bpy.data.cameras.new('Isometric')
    data.type = 'ORTHO'
    data.clip_start = .1
    data.clip_end = 200
    data.ortho_scale = 2
    data.shift_y = .34
    scene.camera = add('CAMERA_RIG', 'WI Camera', data, (0, -32.14, 38.30), (40, 0, 0))
    for name, rotation, strength, color, shadow in [
        ('Key', (45, 0, -40), 4, 'FFF1DC', True),
        ('Rim', (60, 0, 150), 1.5, 'CFE6FF', False),
    ]:
        sun = bpy.data.lights.new(name, 'SUN')
        sun.energy = strength
        sun.angle = math.radians(3)
        sun.color = rgb(color)
        sun.use_shadow = shadow
        add('LIGHT_RIG', name, sun, rotation=rotation)

    world = bpy.data.worlds.new('WI Sky')
    world.use_nodes = True
    background = world.node_tree.nodes.get('Background')
    background.inputs['Color'].default_value = (*rgb('A9C4E4'), 1)
    background.inputs['Strength'].default_value = .9
    scene.world = world

    mesh = bpy.data.meshes.new('Catcher plane')
    mesh.from_pydata([(-10,-10,0), (10,-10,0), (10,10,0), (-10,10,0)], [], [(0,1,2,3)])
    catcher = add('SHADOW_CATCHER', 'WI Catcher', mesh)
    catcher.is_shadow_catcher = True
    catcher.hide_render = True
    add('ASSET', 'ASSET_ROOT', None)
    collections['REF'].hide_render = True
    coords = range(-5, 6)
    vertices = [point for i in coords for point in ((i,-5,0), (i,5,0), (-5,i,0), (5,i,0))]
    grid = bpy.data.meshes.new('1 m grid')
    grid.from_pydata(vertices, [(i,i+1) for i in range(0, len(vertices), 2)], [])
    add('REF', '1 m grid', grid)
    silhouette = bpy.data.meshes.new('Chief height reference')
    profile = [(-.27,0),(-.27,.65),(-.40,.75),(-.43,1.2),(-.24,1.45),
               (-.24,1.72),(-.13,1.90),(.13,1.90),(.24,1.72),(.24,1.45),
               (.43,1.2),(.40,.75),(.27,.65),(.27,0),(.05,0),(0,.58),(-.05,0)]
    silhouette.from_pydata([(x, 0, z) for x, z in profile], [], [tuple(range(len(profile)))])
    add('REF', 'Chief • 1.9 m', silhouette)
    for color in PALETTE:
        material(color)
    material('FFC24A').node_tree.nodes.get('Principled BSDF').inputs['Emission Color'].default_value = (*rgb('FFC24A'), 1)
    material('FFC24A').node_tree.nodes.get('Principled BSDF').inputs['Emission Strength'].default_value = 2
    outline()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(TEMPLATE), compress=True)


if __name__ == '__main__':
    build_template()
