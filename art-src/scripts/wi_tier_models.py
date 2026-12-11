"""Build the P1 camp tiers and beacon models."""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_camp_models import cylinder, warm_window
from wi_models import MODELS, blank, block, enamel, facet, mesh, strut
from wi_rig import camera_only_ink, material, rgb

TIMBER='7A4A2A'
CEDAR='C68A4E'
WHITE='F4F8FC'
ICE='8EC5E8'
METAL='8A96A3'
NAVY='1E2A3A'

EXISTING={
    'townhall': (3.55,2.56,'B5483B'),
    'lumbermill': (4.00,2.65,'2F5D50'),
    'hunterlodge': (3.54,2.62,'B5483B'),
    'cookhouse': (3.87,2.48,'3E7CB1'),
}

NEW={
    'supplydepot': (4.18,2.77,2.63,3.23,'6B7F3A'),
    'crewbunk': (4.33,2.41,2.65,3.25,'6F6A8F'),
    'armory': (3.81,2.73,2.68,3.38,'8A96A3'),
    'icefishery': (4.07,2.70,2.63,3.21,'3E7CB1'),
}


def barrel(root,x,y,z):
    cylinder('Storage barrel',root,(x,y,z+.20),.19,.40,CEDAR,12)
    for i in (.077,.32):
        cylinder('Barrel hoop',root,(x,y,z+i),.197,.037,METAL,12)


def roof(root,width,depth,eave,peak,tint):
    edge=width/2+.09
    for direction in (-1,1):
        strut('Eave edge',(direction*edge,-.035,eave),(0,-.035,peak),
              .105,.117,TIMBER,root,.020,.016)
        for i in range(9):
            y=(i+.5)*depth/9
            strut('Bent seam',(direction*edge,y,eave),(0,y,peak),
                  depth/9-.009,.115,tint,root,.016)
        for i in range(6):
            y=(i+.5)*depth/6
            run=.61+.10*((i+direction)%3)
            strut('Accumulated snow',(direction*run,y,peak+.075-(peak-eave)*run/edge),
                  (0,y,peak+.092),depth/6+.025,.104,WHITE,root,.030)
    block('Ridge cap',(0,depth*.50,peak+.078),(.13,depth+.08,.105),tint,root,.022)


def door(root,x,width,tint,height):
    block('Door frame',(x,.174,.18+height/2),(width+.17,.159,height+.16),TIMBER,root,.043,.016)
    block('Door face',(x,.077,.18+height/2),(width,.065,height),tint,root,.027)
    for side in (-1,1):
        for z in (.68,1.53):
            block('Door brace',(x+side*width*.206,.037,z),(width*.45,.032,.062),TIMBER,root,.014)
    block('Latch',(x+width*.36,.022,1.11),(.082,.038,.075),'FFC94A',root,.014)


def annex(root,name):
    width,depth,eave,peak,tint=NEW[name]
    block('Granite foundation',(0,depth/2,.103),(width,depth,.206),METAL,root,.047,.016)
    for i in range(10):
        h=(eave-.20)/10
        tone=NAVY if name=='armory' and i%3==0 else TIMBER if i%3==1 else CEDAR
        block('Wall course',(0,depth/2,.20+h*(i+.5)),(width-.18,depth-.40,h+.010),tone,root,.025)
    for y in (.22,depth-.22):
        mesh('Gable', [(-width/2+.09,y,eave),(width/2-.09,y,eave),(0,y,peak)],
             [(0,1,2)],CEDAR,root)
    for x in (-width/2+.14,width/2-.14):
        block('Corner frame',(x,.207,eave/2),(.174,.18,eave),TIMBER,root,.029)
    roof(root,width,depth,eave,peak,tint)
    block('Header',(0,.166,eave-.075),(width-.06,.150,.18),TIMBER,root,.033)
    if name=='supplydepot':
        door(root,-.21,1.46,'6B7F3A',2.42)
        for x,y in [(1.16,.35),(1.60,.49),(1.30,.82)]:
            barrel(root,x,y,.206)
        block('Supply shutter',(1.34,.145,1.60),(.79,.17,.66),'6B7F3A',root,.045,.016)
        for x in (1.05,1.64):
            block('Shutter upright',(x,.044,1.60),(.092,.070,.61),TIMBER,root,.012)
    elif name=='crewbunk':
        door(root,0,.79,'6F6A8F',2.42)
        for sign in (-1,1):
            warm_window(root,sign*1.30,1.48,.64)
            block('Sleeping quarters shutter',(sign*1.81,.13,1.48),(.23,.115,.68),'6F6A8F',root,.035)
    elif name=='armory':
        door(root,0,1.12,NAVY,2.43)
        for x in (-1.13,1.13):
            block('Forge vent',(x,.167,1.49),(.56,.148,.83),NAVY,root,.05,.016)
            for dz in (-.22,0,.22):
                block('Vent slat',(x,.076,1.49+dz),(.43,.09,.071),METAL,root,.01)
        cylinder('Armory flue',root,(.97,1.72,3.10),.21,1.13,NAVY,12)
        cylinder('Armory flue cap',root,(.97,1.72,3.685),.252,.092,METAL,12)
    else:
        door(root,-.66,.91,'3E7CB1',2.42)
        warm_window(root,.97,1.47,.69)
        block('Fish drying rail',(1.10,.036,.94),(1.22,.127,.094),TIMBER,root,.016)
        for i in range(4):
            x=.62+i*.26
            facet('Hanging fish',(x,.008,.801),(.086,.052,.126),ICE,root,detail=1)
            mesh('Tail fin',[(x-.060,.009,.696),(x+.060,.009,.696),(x,.016,.746)],
                 [(0,1,2)],'3E7CB1',root)
        cylinder('Smokehouse vent',root,(1.00,1.61,2.95),.145,.95,METAL,10)
        cylinder('Smokehouse vent cap',root,(1.00,1.61,3.43),.205,.080,NAVY,10)


def trim_upgrade(root,tier,width,tint):
    rail=width/2-.23
    for sign in (-1,1):
        x=sign*rail
        block('Upgrade base band',(x,.135,.23),(.223,.228,.125),METAL,root,.016)
        block('Upgrade banner',(x,.063,1.31),(.245,.071,.915),tint,root,.027,.013)
        for z in (.94,1.665):
            block('Banner embroidery',(x,.020,z),(.174,.026,.070),'FFC94A',root,.012)
        for j in range(tier-1):
            z=1.17+j*.229
            panel=block('Rank lozenge',(x,.017,z),(.092,.027,.090),'FFC94A',root,.008)
            panel.rotation_euler.y=math.radians(45)
        block('Banner snow cap',(x,.047,1.81),(.277,.109,.074),WHITE,root,.026)
    if tier==3:
        for x,y in [(-rail+.34,.57),(rail-.29,.61)]:
            block('Reinforced delivery bin',(x,y,.36),(.57,.64,.72),TIMBER,root,.059,.016)
            block('Snow-covered bin',(x-.031,y,.74),(.54,.62,.13),WHITE,root,.050)
            for dz in (.16,.57):
                block('Steel band',(x,y-.328,dz),(.58,.071,.079),METAL,root,.015)
        for x in (-rail+.38,rail-.38):
            block('Lamp standard',(x,.136,2.20),(.238,.196,.38),NAVY,root,.041)
            block('Warm lamp pane',(x,.027,2.204),(.128,.044,.246),enamel(),root,.028)
            block('Lamp snow cap',(x,.108,2.419),(.255,.235,.095),WHITE,root,.035)


def beacon(root,lit):
    violet='9A7CFF'
    cylinder('Octagonal stone footing',root,(0,.70,.16),.77,.32,METAL,8)
    cylinder('Prism setting',root,(0,.70,.365),.59,.185,NAVY,10)
    cylinder('Inset ring',root,(0,.70,.481),.49,.064,'3E7CB1',12)
    mint='5CF2C8' if lit else ICE
    if lit:
        surface=material(mint).node_tree.nodes.get('Principled BSDF')
        surface.inputs['Emission Color'].default_value=(*rgb(mint),1)
        surface.inputs['Emission Strength'].default_value=1.5
    for j,(x,y,z,r,h,tint) in enumerate([(0,.70,.35,.27,1.99,mint),(-.36,.75,.40,.19,1.12,ICE),
                                         (.31,.61,.42,.163,.96,violet),(.26,.91,.35,.116,.78,mint)]):
        ring=[(x+r*math.cos(i*math.tau/6),y+r*math.sin(i*math.tau/6),z+h*.68) for i in range(6)]
        low=[(x+(.68*r)*math.cos(i*math.tau/6),y+(.68*r)*math.sin(i*math.tau/6),z) for i in range(6)]
        vertices=low+ring+[(x+.08*(j%2),y+.08,z+h)]
        walls=[(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
        top=[(i+6,(i+1)%6+6,12) for i in range(6)]
        mesh('Aurora crystal',vertices,[tuple(reversed(range(6))),*walls,*top],tint,root,.010)
    for x,y in [(-.50,.39),(.49,.98),(.40,.36)]:
        facet('Banked snow',(x,y,.265),(.20,.14,.101),WHITE,root,detail=1)


def check_building_envelope(root, asset):
    bpy.context.view_layer.update()
    graph=bpy.context.evaluated_depsgraph_get()
    points=[]
    for obj in root.children_recursive:
        if obj.type=='MESH':
            current=obj.evaluated_get(graph)
            points.extend(current.matrix_world @ Vector(point) for point in current.bound_box)
    x=[point.x for point in points]
    y=[point.y for point in points]
    width,depth,height=max(x)-min(x),max(y)-min(y),max(point.z for point in points)
    if width>5.0 or depth>3.5 or height>3.8:
        raise ValueError(f'{asset}: {width:.3f} W × {depth:.3f} D × {height:.3f} H m exceeds the building envelope')
    print(f'{asset} envelope: {width:.3f} W × {depth:.3f} D × {height:.3f} H m')


def build(asset):
    if asset.startswith('bld_beacon_'):
        root=blank()
        beacon(root,asset.endswith('_on'))
    else:
        family,tier_text=asset.removeprefix('bld_').rsplit('_t',1)
        tier=int(tier_text)
        if family in EXISTING:
            bpy.ops.wm.open_mainfile(filepath=str(MODELS/f'bld_{family}_t1.blend'))
            root=bpy.context.scene.objects['ASSET_ROOT']
            width,_,tint=EXISTING[family]
        else:
            root=blank()
            annex(root,family)
            width,*_,tint=NEW[family]
        if tier>1:
            trim_upgrade(root,tier,width,tint)
    if ink:=bpy.data.materials.get('Outline'):
        camera_only_ink(ink)
    check_building_envelope(root,asset)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/f'{asset}.blend'),compress=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets',nargs='*')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    keys=[f'bld_{family}_t{tier}' for family in EXISTING for tier in (2,3)]
    keys += [f'bld_{family}_t{tier}' for family in NEW for tier in (1,2,3)]
    keys += ['bld_beacon_off','bld_beacon_on']
    for name in args.assets or keys:
        build(name)


if __name__=='__main__':
    main()
