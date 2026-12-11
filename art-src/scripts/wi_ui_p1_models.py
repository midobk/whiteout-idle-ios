"""Author P1 Blender UI symbols, shop cards, and story portraits."""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_camp_models import cylinder
from wi_models import MODELS, blank, block, facet, mesh, strut
from wi_ui_models import sign_mesh

NAVY, SNOW, ICE, BLUE = '1E2A3A','F4F8FC','8EC5E8','3E7CB1'
AMBER, LEATHER, BRASS = 'F2B33D','7A4A2A','FFC94A'


def plaque(root,shape,tint,depth=.06):
    return sign_mesh(root,'Cut symbol',shape,-depth,depth,tint)


def symbol(root, kind):
    if kind=='fish':
        facet('Fish body',(-.063,.011,.012),(.253,.111,.136),ICE,root,ink=.014)
        plaque(root,[(.132,.014),(.328,.136),(.295,.005),(.328,-.106),(.132,-.023)],BLUE,.026)
        plaque(root,[(-.104,.097),(-.013,.179),(.114,.092)],BLUE,.021)
        facet('Fish eye',(-.211,-.077,.051),(.028,.022,.025),NAVY,root,1)
    elif kind=='bear':
        facet('Polar bear head',(0,0,.018),(.273,.174,.232),'EDE6D6',root,ink=.018)
        for x in (-.187,.187):
            facet('Round ear',(x,.009,.178),(.084,.072,.080),'EDE6D6',root,1,.016)
            facet('Bear eye',(x*.64,-.145,.040),(.041,.021,.032),NAVY,root,1)
        facet('Polar bear muzzle',(0,-.166,-.076),(.153,.127,.101),'B9B2A6',root,ink=.015)
        facet('Polar bear nose',(0,-.262,-.055),(.080,.049,.04),NAVY,root,1)
    elif kind=='check':
        plaque(root,[(-.29,.016),(-.201,.114),(-.056,-.036),(.208,.242),(.302,.143),
                     (-.056,-.238)],'4DBA5C')
    elif kind=='calendar':
        block('Calendar body',(0,0,0),(.56,.105,.54),SNOW,root,.048,.016)
        block('Calendar heading',(0,-.063,.177),(.53,.034,.153),BLUE,root,.018)
        for x in (-.143,.143):
            block('Calendar ring',(x,-.064,.25),(.058,.062,.117),NAVY,root,.020)
        for x in (-.11,.11):
            for z in (-.102,.032):
                block('Day cell',(x,-.066,z),(.088,.031,.079),ICE,root,.012)
    elif kind=='boost':
        plaque(root,[(-.22,-.17),(-.043,.01),(-.156,.01),(.09,.28),(.065,.08),(.222,.08),(-.078,-.28)],AMBER)
    elif kind=='timewarp':
        cylinder('Time dial',root,(0,.015,.012),.30,.103,BLUE,18,'Y')
        cylinder('Time dial inset',root,(0,-.049,.012),.247,.036,ICE,16,'Y')
        strut('Hour hand',(0,-.078,.01),(0,-.078,.168),.046,.029,NAVY,root,.016)
        strut('Minute hand',(0,-.078,.01),(.116,-.078,-.072),.042,.029,NAVY,root,.015)
        for x in (-.175,.175):
            cylinder('Dial marker',root,(x,-.079,.012),.024,.016,SNOW,8,'Y')
    elif kind=='vip':
        plaque(root,[(-.27,-.121),(-.32,.194),(-.133,.069),(0,.279),(.133,.069),(.32,.194),
                     (.27,-.121)],BRASS)
        block('Crown base',(0,-.012,-.162),(.53,.137,.084),AMBER,root,.026,.017)
        facet('Crown ice gem',(0,-.072,.007),(.082,.025,.061),ICE,root,1)
    elif kind=='noads':
        cylinder('No ads shield',root,(0,.052,0),.294,.119,NAVY,18,'Y')
        cylinder('Red border',root,(0,-.026,0),.267,.037,'B5483B',18,'Y')
        cylinder('Centre enamel',root,(0,-.052,0),.219,.039,SNOW,18,'Y')
        strut('Slash',(-.16,-.082,-.167),(.16,-.082,.167),.065,.044,'B5483B',root,.013,.008)
    elif kind=='horn':
        a=[(-.251,.033,-.145),(-.175,.019,-.092),(-.084,0,-.093),(.011,0,-.022),
           (.083,0,.071),(.172,0,.184),(.268,0,.235)]
        for i,(start,end) in enumerate(zip(a,a[1:])):
            diameter=.081+.014*i
            strut('Brass horn curve',start,end,diameter,diameter,BRASS,root,.020)
        cylinder('Horn bell',root,(.252,0,.232),.096,.055,AMBER,12,'X')
    elif kind=='backpack':
        facet('Pack canvas',(0,.02,0),(.235,.136,.275),LEATHER,root,ink=.016)
        block('Front pouch',(0,-.110,-.107),(.337,.072,.172),'C68A4E',root,.034)
        block('Pack buckle',(0,-.156,-.068),(.081,.037,.058),BRASS,root,.012)
    elif kind=='axe':
        strut('Tool handle',(-.215,.02,-.225),(.139,.02,.194),.058,.064,LEATHER,root,.012,.016)
        plaque(root,[(.034,.116),(.159,.274),(.292,.201),(.237,.019),(.115,.051)],'8A96A3')
    elif kind=='cache':
        block('Cache case',(0,0,-.073),(.54,.379,.28),LEATHER,root,.037,.016)
        block('Cache lid',(0,.013,.095),(.56,.40,.111),'C68A4E',root,.041)
        for x in (-.173,.173):
            block('Cache hoop',(x,.018,.147),(.072,.369,.037),'8A96A3',root,.012)
        block('Cache latch',(0,-.205,.002),(.095,.042,.111),BRASS,root,.018)
    elif kind=='pin':
        plaque(root,[(-.20,.092),(-.167,.214),(-.073,.274),(.073,.274),(.167,.214),
                     (.20,.092),(.161,-.026),(0,-.27),(-.161,-.026)],'B5483B')
        cylinder('Pin inset',root,(0,-.074,.115),.072,.024,SNOW,12,'Y')


def portrait(root, name, happy):
    root.rotation_euler.x=-math.radians(25)
    styles={
        'maren':('6F6A8F','E9D8B5','B9B2A6',.245),
        'tuk':('6B7F3A','C68A4E','5A3B2A',.274),
        'sela':('3E6FA8','E9D8B5','7A4A2A',.241),
    }
    coat,skin,trim,width=styles[name]
    facet('Parka collar and shoulders',(0,.031,-.214),(.426,.205,.226),coat,root,ink=.016)
    facet('Outer hood',(0,.049,.124),(width+.073,.184,.271),coat,root,ink=.016)
    facet('Hood trim',(0,-.075,.141),(width+.022,.134,.242),trim,root)
    facet('Face',(0,-.143,.123),(width*.792,.111,.191),skin,root)
    for sign in (-1,1):
        x=sign*.073
        facet('Eye',(x,-.238,.173),(.028,.016,.019 if happy else .025),NAVY,root,1)
        if name=='maren':
            strut('Silver brow',(x-.022,-.236,.209),(x+.023,-.241,.216),.016,.012,SNOW,root,.004)
        if name=='sela':
            block('Navigator goggle',(x,-.252,.182),(.108,.046,.073),NAVY,root,.019)
            block('Goggle glass',(x,-.280,.182),(.085,.012,.051),ICE,root,.014)
    facet('Nose',(0,-.248,.123),(.041,.033,.041),'C68A4E',root,1)
    for s in (-1,1):
        tip=(s*(.097 if happy else .064),-.243,.078 if happy else .052)
        strut('Mouth',(0,-.269,.039 if happy else .048),tip,.021,.026,LEATHER,root,.007)
    if name=='maren':
        facet('Warm headscarf',(0,-.164,-.074),(.267,.120,.082),'E9D8B5',root)
    if name=='tuk':
        strut('Cheek scar',(.125,-.221,.166),(.089,-.237,.097),.014,.014,'B5483B',root,.004)
        block('Leather shoulder strap',(.23,-.139,-.239),(.072,.051,.218),LEATHER,root,.018)
    if name=='sela':
        block('Brass map case',(.225,-.12,-.258),(.226,.156,.290),AMBER,root,.043,.016)
        strut('Map case strap',(-.155,-.108,-.10),(.24,-.204,-.23),.059,.058,LEATHER,root,.011)


def card(root, kind):
    key={'noads':'noads','starterkit':'cache','vippass':'vip','timewarp4h':'timewarp','timewarp24h':'timewarp'}[kind]
    symbol(root,key)
    tone={'noads':'B5483B','starterkit':'C68A4E','vippass':BRASS,'timewarp4h':BLUE,'timewarp24h':'9A7CFF'}[kind]
    plaque(root,[(-.385,-.389),(.385,-.389),(.407,-.315),(.348,-.268),(-.348,-.268),(-.407,-.315)],tone,.047)
    if kind.startswith('timewarp'):
        count=1 if kind=='timewarp4h' else 3
        for i in range(count):
            x=(i-(count-1)/2)*.149
            facet('Hour rank dot',(x,-.071,-.321),(.042,.022,.042),SNOW,root,1)


def frame(root, span, turn, circle=False):
    root.rotation_euler.z=turn
    bpy.context.view_layer.update()
    points=[obj.matrix_world @ Vector(corner) for obj in root.children_recursive if obj.type=='MESH'
            for corner in obj.bound_box]
    screen=[(p.x,math.cos(math.radians(40))*p.y+math.sin(math.radians(40))*p.z) for p in points]
    limits=[(min(p[i] for p in screen),max(p[i] for p in screen)) for i in (0,1)]
    centre=[(lo+hi)/2 for lo,hi in limits]
    if circle:
        diameter=2*max(math.hypot(x-centre[0],y-centre[1]) for x,y in screen)
    else:
        diameter=max(hi-lo for lo,hi in limits)
    scale=span/diameter
    center=[scale*value for value in centre]
    root.scale=(scale,)*3
    root.location.x=-center[0]
    root.location.z=-center[1]/math.sin(math.radians(40))
    for obj in root.children_recursive:
        if ink:=obj.modifiers.get('Inverted hull'):
            ink.thickness=4/(192*scale)


def main():
    icons=('fish','bear','check','calendar','boost','timewarp','vip','noads','horn','backpack','axe','cache','pin')
    people=('maren','tuk','sela')
    items=('noads','starterkit','vippass','timewarp4h','timewarp24h')
    assets=[f'ico_{name}' for name in icons]
    assets += [f'por_{person}_{expression}' for person in people for expression in ('neutral','happy')]
    assets += [f'iap_{item}' for item in items]
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    for asset in args or assets:
        root=blank()
        if asset.startswith('ico_'):
            symbol(root,asset.removeprefix('ico_'))
            frame(root,.753,0)
        elif asset.startswith('por_'):
            _,person,expression=asset.split('_')
            portrait(root,person,expression=='happy')
            frame(root,3.38,math.pi/4,circle=True)
        else:
            card(root,asset.removeprefix('iap_'))
            frame(root,3.11,0)
        bpy.context.preferences.filepaths.save_version=0
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/f'{asset}.blend'),compress=True)


if __name__=='__main__':
    main()
