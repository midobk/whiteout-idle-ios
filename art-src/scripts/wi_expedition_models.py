"""Model common expedition fixtures and the six region obstacle kits."""

import argparse
import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_camp_models import cylinder, fir
from wi_models import MODELS, blank, block, enamel, facet, mesh, strut
from wi_rig import material, rgb

SNOW='F4F8FC'
WHITE='FFFFFF'
SHADE='C9D9EA'
ICE='8EC5E8'
DEEP='3E7CB1'
WOOD='C68A4E'
DARK='7A4A2A'
NAVY='1E2A3A'
TEAL='5CF2C8'


def lantern(root,x,y,z,cool=False):
    frame='1E2A3A'
    glow=TEAL if cool else enamel()
    if cool:
        surface=material(glow).node_tree.nodes.get('Principled BSDF')
        surface.inputs['Emission Color'].default_value=(*rgb(glow),1)
        surface.inputs['Emission Strength'].default_value=2
    block('Lantern glass',(x,y,z),(.174,.178,.222),glow,root,.023)
    for dx in (-.084,.084):
        for dy in (-.084,.084):
            block('Lamp cage upright',(x+dx,y+dy,z),(.026,.026,.246),frame,root,.006)
    for dz in (-.121,.122):
        block('Lantern hood',(x,y,z+dz),(.219,.214,.048),frame,root,.018)


def crystals(root,palette,positions):
    for k,(x,y,z,w,h) in enumerate(positions):
        angles=[j*math.tau/5+.16*k for j in range(5)]
        stem=[(x+w*.64*math.cos(t),y+w*.64*math.sin(t),z) for t in angles]
        shoulder=[(x+w*math.cos(t),y+w*math.sin(t),z+h*.69) for t in angles]
        point=(x+(k%2-.5)*.10,y+.078,z+h)
        verts=[*stem,*shoulder,point]
        faces=[(4,3,2,1,0),*((j,(j+1)%5,(j+1)%5+5,j+5) for j in range(5)),
               *((j+5,(j+1)%5+5,10) for j in range(5))]
        mesh('Faceted spire',verts,faces,palette[k%len(palette)],root,.012)


def drift(root,palette,shapes):
    for i,(x,y,z,w,d,h) in enumerate(shapes):
        body=facet('Banked surface',(x,y,z),(w,d,h),palette[i%len(palette)],root,1,.014)
        body.rotation_euler.z=.27*i


def camp_gate(root,returning):
    tint=DEEP if returning else DARK
    glow=TEAL if returning else 'FFC94A'
    for x in (-.97,.97):
        block('Stone gate footing',(x,.30,.18),(.61,.73,.36),SHADE,root,.055,.016)
        block('Gate post',(x,.30,1.16),(.35,.44,2.31),tint,root,.049,.016)
        block('Snow on gatepost',(x,.31,2.355),(.43,.50,.122),SNOW,root,.033)
        lantern(root,x,.015,1.18,returning)
        strut('Gate knee brace',(x,.22,1.66),(x*.585,.22,2.20),.111,.13,tint,root,.018)
    block('Gate lintel',(0,.315,2.272),(2.34,.43,.298),tint,root,.037,.016)
    block('Route placard',(0,.055,2.229),(.86,.118,.42),NAVY,root,.052)
    mesh('Route insignia',[(-.28,-.010,2.19),(-.19,-.010,2.35),(0,-.010,2.28),
                           (.19,-.010,2.35),(.28,-.010,2.19),(0,-.010,2.09)],
         [(0,1,2,3,4,5)],glow,root)
    if returning:
        crystals(root,(ICE,TEAL),[(-1.24,.48,.15,.15,.71),(1.27,.54,.14,.18,.60)])
    else:
        block('Snow on trail header',(0,.35,2.425),(2.29,.39,.121),SNOW,root,.038)


def cache(root,state):
    face=DEEP if state=='secured' else WOOD
    block('Cache footing',(0,.40,.097),(1.03,.81,.19),SHADE,root,.049,.016)
    block('Treasure chest',(0,.39,.340),(.95,.71,.43),face,root,.041,.016)
    block('Cache interior',(0,.39,.559),(.82,.61,.041),NAVY,root,.027)
    pivot=bpy.data.objects.new('Chest lid hinge',None)
    bpy.context.scene.collection.objects.link(pivot)
    pivot.parent=root
    pivot.location=(0,.73,.59)
    block('Hinged lid',(0,-.352,.033),(.98,.744,.13),face,pivot,.053,.016)
    for x in (-.34,.34):
        block('Steel lid straps',(x,-.353,.099),(.111,.705,.053),'8A96A3',pivot,.017)
        block('Steel chest straps',(x,.017,.342),(.103,.061,.341),'8A96A3',root,.013)
    if state=='open':
        root['wi_action_target']=pivot.name
        animation=pivot.animation_data_create()
        opening=bpy.data.actions.new('open')
        opening.use_fake_user=True
        animation.action=opening
        for i,pitch in enumerate((0,-.14,-.45,-.79,-1.02,-1.19)):
            pivot.rotation_euler.x=pitch
            pivot.keyframe_insert('rotation_euler',frame=2*i)
        animation.action=None
        for x,y in [(-.21,.35),(.07,.43),(.23,.34)]:
            cylinder('Coin stores',root,(x,y,.57),.115,.051,'FFC94A',10)
    else:
        block('Latch plaque',(0,.006,.46),(.21,.067,.178),'FFC94A' if state=='locked' else TEAL,
              root,.038,.013)
        facet('Latch stud',(0,-.028,.46),(.036,.022,.041),NAVY,root,1)


def pinecluster(root):
    for x,y,scale,variant in [(-.37,.19,.68,0),(.29,.56,.86,2),(-.009,.95,.57,1)]:
        trunk=bpy.data.objects.new('Cluster tree',None)
        bpy.context.scene.collection.objects.link(trunk)
        trunk.parent=root
        trunk.location=(x,y,0)
        trunk.scale=(scale,)*3
        fir(trunk,variant)


def deadwood(root):
    for x,y,height,lean in [(-.38,.24,1.77,-.19),(.30,.52,1.50,.15)]:
        strut('Weathered trunk',(x,y,0),(x+lean,y,height),.10,.103,DARK,root,.018,.016)
        for step in range(4):
            z=.42+step*.256
            sign=1 if step%2 else -1
            strut('Bare branch',(x+lean*z/height,y,z),(x+sign*(.43-step*.059),y-.09,z+.29),
                  .046,.047,WOOD,root,.013)


def arch(root):
    for i in range(9):
        a=math.pi*i/8
        x=.78*math.cos(a)
        z=.32+1.54*math.sin(a)
        stone=facet('Arch block',(x,.59,z),(.295,.38,.343),
                    (ICE,DEEP,SHADE)[i%3],root,1,.013)
        stone.rotation_euler.y=math.pi/2-a
    for x in (-.77,.77):
        facet('Arch abutment',(x,.55,.24),(.33,.35,.36),SHADE,root,1,.013)


def flag(root):
    drift(root,(WHITE,SHADE),[(0,.63,.11,.57,.41,.18)])
    strut('Survey pole',(-.06,.64,.07),(-.06,.64,1.66),.068,.071,NAVY,root,.012)
    mesh('Survey flag',[(-.055,.629,1.58),(.65,.675,1.54),(.55,.709,1.12),
                       (.12,.614,1.19),(-.055,.629,1.12)],
         [(0,1,2,3,4)],'9A7CFF',root,.011)


def obstacle(root,name):
    if name=='frostwood_pinecluster':
        pinecluster(root)
    elif name=='frostwood_rangerlantern':
        drift(root,(SNOW,SHADE),[(0,.41,.11,.59,.39,.20),(-.31,.61,.16,.39,.29,.21)])
        strut('Ranger post',(0,.47,.13),(0,.47,1.51),.14,.148,DARK,root,.018)
        lantern(root,.16,.42,1.45)
    elif name=='aurora_surveyflag':
        flag(root)
    elif name=='ridge_deadpines':
        deadwood(root)
    elif name=='crown_icearch':
        arch(root)
    elif name in ('icefall_iceshard','aurora_crystal','crown_frozenpillar','polarnight_starcrystal'):
        colors={'icefall_iceshard':(ICE,DEEP,SHADE),'aurora_crystal':('9A7CFF',TEAL,ICE),
                'crown_frozenpillar':(WHITE,SHADE,ICE),'polarnight_starcrystal':(NAVY,DEEP,TEAL)}[name]
        crystals(root,colors,[(-.28,.45,0,.26,1.18),(.22,.53,0,.30,1.51),
                             (.04,.80,.03,.23,1.90),(.48,.39,0,.19,.66)])
    elif name=='polarnight_lanternpool':
        drift(root,(NAVY,'405777'),[(0,.50,.13,.83,.66,.19),(-.22,.66,.13,.43,.37,.16)])
        cylinder('Lantern snow shelf',root,(0,.53,.304),.48,.032,'FFC94A',16)
        lantern(root,0,.54,.47)
    else:
        colors={
            'frostwood_drift':(SNOW,SHADE),'icefall_iceshelf':(ICE,DEEP),
            'icefall_streamrock':(DEEP,SHADE),'aurora_crescentwall':('9A7CFF',TEAL,ICE),
            'ridge_snowwall':(SNOW,SHADE),'ridge_windrock':('8A96A3',SHADE),
            'crown_palerock':(SHADE,WHITE),'polarnight_darkrock':(NAVY,'405777'),
        }[name]
        h=.22 if name.endswith('drift') else .45 if name.endswith(('rock','shelf')) else .58
        shapes=[(-.34,.46,h*.62,.52,.49,h),(.32,.59,h*.78,.59,.42,1.08*h),
                (.05,.85,h*.80,.40,.43,h*.87)]
        drift(root,colors,shapes)
        if name=='ridge_snowwall':
            drift(root,(WHITE,),[(.11,.72,1.02,.65,.41,.25)])


REGIONS={
    'frostwood':('pinecluster','drift','rangerlantern'),
    'icefall':('iceshelf','iceshard','streamrock'),
    'aurora':('crystal','surveyflag','crescentwall'),
    'ridge':('deadpines','snowwall','windrock'),
    'crown':('icearch','palerock','frozenpillar'),
    'polarnight':('darkrock','lanternpool','starcrystal'),
}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('assets',nargs='*')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    standard=('exp_trailhead','exp_returngate','exp_cache_locked','exp_cache','exp_cache_secured')
    regions=[f'exp_{region}_{name}' for region,names in REGIONS.items() for name in names]
    for asset in args.assets or [*standard,*regions]:
        root=blank()
        if asset in ('exp_trailhead','exp_returngate'):
            camp_gate(root,asset=='exp_returngate')
        elif asset.startswith('exp_cache'):
            cache(root,('open' if asset=='exp_cache' else asset.rsplit('_',1)[1]))
        else:
            obstacle(root,asset.removeprefix('exp_'))
        bpy.context.preferences.filepaths.save_version=0
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/f'{asset}.blend'),compress=True)


if __name__=='__main__':
    main()
