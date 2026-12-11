"""Render or assemble the Whiteout Idle style board."""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_common import SOURCE

RAW = SOURCE / 'renders' / 'style_board' / 'camp.png'
BOARD = SOURCE / 'reference' / 'style_board.png'
SWATCHES = [
    ('Snow', 'F4F8FC'), ('Snow shade', 'C9D9EA'), ('Ice', '8EC5E8'),
    ('Navy', '1E2A3A'), ('Pine', '2F5D50'), ('Cedar', 'C68A4E'),
    ('Roof red', 'B5483B'), ('Chief red', 'C8382F'), ('Firelight', 'FFC94A'),
]


def render():
    import bpy
    from wi_models import MODELS, blank, block
    from wi_render import export_frame, install_rig
    from wi_rig import rgb

    root = blank()
    scene = bpy.context.scene
    camera, _, _ = install_rig(scene)
    scene.render.resolution_x = 2434
    scene.render.resolution_y = 892
    camera.data.ortho_scale = 2434 / 192
    camera.data.shift_y = (.5 - .162) * 892 / 2434

    def place(name, location, turn=0):
        with bpy.data.libraries.load(str(MODELS / f'{name}.blend')) as (source, target):
            target.objects = source.objects
        for obj in target.objects:
            scene.collection.objects.link(obj)
        pivot = next(obj for obj in target.objects if obj.parent is None)
        pivot.location = location
        pivot.rotation_euler.z = math.radians(turn)

    place('chr_chief', (-2.54,-.36,0), 45)
    place('bld_townhall_t1', (-.17,-.40,0))
    place('prp_pine_a', (2.74,.66,0), 19)

    ground = block('gnd_camp draft', (0,0,-.05), (28,28,.1), 'C9D9EA', root, 0)
    snow = ground.active_material.copy()
    ground.active_material = snow
    nodes, links = snow.node_tree.nodes, snow.node_tree.links
    coords = nodes.new('ShaderNodeTexCoord')
    broad = nodes.new('ShaderNodeTexNoise')
    broad.inputs['Scale'].default_value = .8
    broad.inputs['Detail'].default_value = 2.4
    links.new(coords.outputs['Object'], broad.inputs['Vector'])
    colors = nodes.new('ShaderNodeValToRGB')
    colors.color_ramp.elements[0].position = .17
    colors.color_ramp.elements[0].color = (*rgb('98B0CA'), 1)
    colors.color_ramp.elements[1].position = .85
    colors.color_ramp.elements[1].color = (*rgb('C9D9EA'), 1)
    links.new(broad.outputs['Fac'], colors.inputs[0])
    links.new(colors.outputs[0], nodes.get('Principled BSDF').inputs['Base Color'])
    powder = nodes.new('ShaderNodeTexNoise')
    powder.inputs['Scale'].default_value = 36
    links.new(coords.outputs['Object'], powder.inputs['Vector'])
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Distance'].default_value = .014
    bump.inputs['Strength'].default_value = .18
    links.new(powder.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs[0], nodes.get('Principled BSDF').inputs['Normal'])
    export_frame(scene, RAW)


def assemble():
    from PIL import Image, ImageDraw, ImageFont, PngImagePlugin

    def font(name, size):
        return ImageFont.truetype(name, size)

    image = Image.new('RGB', (2048, 1024), '#1E2A3A')
    draw = ImageDraw.Draw(image)
    draw.text((72, 35), 'Whiteout Idle', font=font('segoeuib.ttf', 54), fill='#F4F8FC')
    draw.text((74, 100), 'CAMP STYLE BOARD', font=font('segoeui.ttf', 20), fill='#C9D9EA')
    draw.text((1976, 100), 'CHIEF   /   GRAND CABIN   /   PINE', font=font('segoeui.ttf', 20),
              fill='#C9D9EA', anchor='ra')
    with Image.open(RAW) as source:
        preview = source.convert('RGB').resize((1904, 698), Image.Resampling.LANCZOS)
    image.paste(preview, (72, 142))
    for index, (label, color) in enumerate(SWATCHES):
        x = 72 + index * 212
        draw.rounded_rectangle((x, 867, x + 198, 933), radius=7, fill=f'#{color}')
        if color == '1E2A3A':
            draw.rounded_rectangle((x, 867, x + 198, 933), radius=7, outline='#64778D')
        draw.text((x, 946), label, font=font('segoeuib.ttf', 19), fill='#F4F8FC')
        draw.text((x, 975), f'#{color}', font=font('segoeui.ttf', 17), fill='#C9D9EA')
    srgb = PngImagePlugin.PngInfo()
    srgb.add(b'sRGB', b'\0')
    image.save(BOARD, optimize=True, pnginfo=srgb)


if __name__ == '__main__':
    assemble() if '--assemble' in sys.argv else render()
