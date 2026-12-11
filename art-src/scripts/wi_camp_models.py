"""Author the P0 camp set as fixed-scale Blender models."""

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_models import MODELS, blank, block, enamel, facet, mesh, strut
from wi_rig import material

SNOW, SHADE, WOOD, DARK = 'F4F8FC', 'C9D9EA', 'C68A4E', '7A4A2A'
STEEL, INK, PINE = '8A96A3', '1E2A3A', '2F5D50'


def cylinder(name, root, center, radius, depth, tint, vertices=12, axis='Z'):
    angle = math.pi/2
    rotation = {'X': (0,angle,0), 'Y': (angle,0,0), 'Z': (0,0,0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=depth,location=center,rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.parent = root
    obj.data.materials.append(material(tint))
    bevel = obj.modifiers.new('Cut edge', 'BEVEL')
    bevel.width = min(.025, depth*.17)
    bevel.segments = 1
    return obj


def warm_window(root, x, z, width=.56):
    block('Timber window casing', (x,.23,z), (width+.14,.14,.65), DARK, root, .048)
    block('Warm glass', (x,.152,z), (width,.046,.49), enamel(), root, .031)
    block('Wood mullion', (x,.119,z), (.065,.054,.54), DARK, root, .010)
    block('Window sill', (x,.139,z-.29), (width+.15,.24,.088), SNOW, root, .02)


def lodge(root, variant):
    width, depth, eave, peak, roof_color = {
        'lumbermill': (4.00,2.65,2.76,3.47,PINE),
        'hunterlodge': (3.54,2.62,2.73,3.58,'B5483B'),
        'cookhouse': (3.87,2.48,2.73,3.42,'3E7CB1'),
    }[variant]
    half = width/2
    block('Stone footing', (0,depth/2,.11), (width-.08,depth,.22), STEEL, root, .046,.016)
    for i in range(8):
        tile_height = (eave-.20)/8
        block('Clad log wall', (0,depth/2,.20+tile_height*(i+.5)),
              (width-.23,depth-.43,tile_height+.012), WOOD if i%3 else DARK, root, .027)
    for x in (-half+.18,half-.18):
        block('Front corner post', (x,.22,eave/2), (.17,.20,eave), DARK, root, .026)
    for y in (.22,depth-.22):
        mesh('Timber gable end', [(-half+.10,y,eave),(half-.10,y,eave),(0,y,peak)],
             [(0,1,2)], WOOD, root)
    for side in (-1,1):
        for panel in range(8):
            y=(panel+.5)*depth/8
            strut('Roof standing seam', (side*(half+.08),y,eave),
                  (0,y,peak), .34, .12, roof_color, root,.025)
        for i in range(6):
            y=(i+.5)*depth/6
            reach=(.53,.64,.73)[(i+side)%3]
            strut('Snow drift on roof', (side*reach,y,peak+.074-reach*(peak-eave)/(half+.08)),
                  (0,y,peak+.09), .51,.11,SNOW,root,.035)
        strut('Front rake', (side*(half+.13),.018,eave-.018),
              (0,.018,peak+.02), .13,.15,DARK,root,.022,.016)
    block('Roof ridge', (0,depth/2,peak+.055), (.13,depth+.13,.105), roof_color,root,.03)
    block('Front cross beam', (0,.173,eave-.035), (width-.12,.14,.14), DARK,root)
    if variant == 'lumbermill':
        block('Open saw bay', (-.49,.124,1.44), (1.52,.13,2.48), INK,root,.046)
        for x in (-1.20,.23):
            block('Bay timber post', (x,.066,1.43), (.14,.18,2.52), DARK,root,.019)
        cylinder('Mill wheel',root,(.94,.22,1.37),.68,.16,DARK,16,'Y')
        cylinder('Wheel hub',root,(.94,.108,1.37),.18,.19,STEEL,10,'Y')
        for i in range(8):
            angle=i*math.tau/8
            strut('Wheel spoke', (.94,.08,1.37),(.94+.56*math.cos(angle),.08,1.37+.56*math.sin(angle)),
                  .088,.061,WOOD,root)
        for j in range(4):
            cylinder('Stacked cedar log',root,(-1.58+j*.21,.73,.24),.106,1.1,WOOD,10,'Y')
    elif variant == 'hunterlodge':
        block('Hunter door frame', (-.42,.17,1.42), (1.08,.19,2.62),DARK,root,.037)
        block('Evergreen door', (-.42,.052,1.42), (.91,.09,2.47),PINE,root,.024)
        warm_window(root,.98,1.40)
        for side in (-1,1):
            strut('Antler sign',(-.25,.087,2.79),(-.25+side*.35,.067,3.11),.072,.065,'EDE6D6',root)
            strut('Antler branch',(-.25+side*.22,.066,2.98),(-.25+side*.16,.063,3.22),.055,.052,'EDE6D6',root)
    else:
        warm_window(root,-1.02,1.47,.70)
        warm_window(root,.98,1.47,.75)
        block('Kitchen door', (0,.125,1.44), (.95,.14,2.61), DARK,root,.047)
        block('Kitchen door face', (0,.036,1.44), (.76,.077,2.49), 'B5483B',root,.03)
        for i in range(5):
            block('Awning stripe',(-1.45+.23*i,.136,2.08),(.216,.28,.117),
                  'B5483B' if i%2 else SNOW,root,.017)
        for x,y,z in ((.90,1.68,3.19),(1.23,1.93,3.08)):
            cylinder('Stove flue',root,(x,y,z),.172,1.02,STEEL,10)
            cylinder('Flue cap',root,(x,y,z+.515),.22,.09,INK,10)


def flicker(root, name, count, fps, height):
    control = bpy.data.objects.new('Flame motion', None)
    bpy.context.scene.collection.objects.link(control)
    control.parent = root
    control.location = (0,.56,height)
    root['wi_action_target'] = control.name
    for x,y,z,scale,tint in [
        (-.13,-.02,.22,(.18,.16,.35),'FF8A2B'), (.11,.06,.28,(.17,.16,.43),'FF8A2B'),
        (.035,-.11,.12,(.11,.116,.24),enamel()),(-.07,.11,.18,(.16,.118,.29),'FFC94A'),
    ]:
        flame = facet('Faceted flame', (x,y,z), scale, tint, control, detail=1)
        flame.rotation_euler.y = x*.46
    animation = control.animation_data_create()
    motion = bpy.data.actions.new(name)
    motion.use_fake_user = True
    animation.action = motion
    for i in range(count+1):
        t = (i%count)*math.tau/count
        control.scale = (1+.135*math.sin(t),1-.081*math.cos(t),1+.16*math.cos(t)+.05*math.sin(2*t))
        control.rotation_euler.y = .15*math.sin(t)
        control.keyframe_insert('scale',frame=i*24/fps)
        control.keyframe_insert('rotation_euler',frame=i*24/fps)
    animation.action = None
    control.scale = (1,1,1)
    control.rotation_euler.y = 0


def furnace(root, lit):
    for i in range(11):
        t=i*math.tau/11
        facet('Furnace stone', (.53*math.cos(t),.59+.46*math.sin(t),.17),
              (.24,.204,.235),STEEL if i%3 else SHADE,root,detail=1,ink=.016)
    cylinder('Firebed',root,(0,.59,.074),.49,.13,INK)
    for i in range(4):
        strut('Split fuel', (-.33,.33+.113*i,.17), (.33,.68+.045*i,.30),
              .124,.123,DARK,root,.028)
    if lit:
        flicker(root,'lit',8,10,.32)


def cooking(root, lit):
    block('Cast iron stove base', (0,.61,.37), (1.40,1.18,.70),INK,root,.084,.016)
    block('Stove door flange', (0,.018,.36), (.75,.105,.42),STEEL,root,.06)
    block('Firebox glass', (0,-.037,.36), (.53,.043,.25),enamel() if lit else DARK,root,.04)
    block('Soapstone top', (0,.61,.765), (1.48,1.25,.14),STEEL,root,.048)
    cylinder('Stockpot',root,(.02,.61,1.01),.29,.37,INK,14)
    cylinder('Stockpot lid',root,(.02,.61,1.21),.32,.08,STEEL,14)
    for x in (-.31,.35):
        block('Pan grip',(x,.61,1.052),(.14,.21,.082),DARK,root,.035)
    if lit:
        flicker(root,'cook',4,8,.58)
        control = bpy.data.objects[root['wi_action_target']]
        control.location = (.33,.36,.73)
        for child in control.children:
            child.scale *= .48


def counter(root, tier):
    width = 1.46 if tier == 1 else 1.72
    for x in (-width/2+.11,width/2-.11):
        for y in (.13,.74):
            block('Table leg',(x,y,.40),(.16,.16,.80),DARK,root,.024)
    block('Serving counter',(0,.44,.81),(width,.83,.16),WOOD,root,.048,.016)
    block('Painted fascia',(0,.041,.68),(width-.16,.092,.22),PINE,root,.020)
    if tier == 2:
        block('Second shelf',(0,.61,1.39),(width,.44,.12),WOOD,root,.045)
        for x in (-width/2+.13,width/2-.13):
            block('Shelf bracket',(x,.70,1.12),(.13,.13,.60),DARK,root,.020)
        cylinder('Stack of bowls',root,(-.40,.62,1.49),.20,.19,SHADE,12)


def sellpad(root):
    counter(root,1)
    block('Signpost',(0,.78,1.22),(.12,.12,.92),DARK,root,.025)
    block('Green sale sign',(0,.714,1.64),(.69,.11,.42),'4DBA5C',root,.046,.016)
    for i in range(3):
        block('Log mark',(-.13+.065*i,.642,1.57+.062*i),(.29,.04,.054),DARK,root,.012)
    for i in range(3):
        cylinder('Timber bundle',root,(-.36+i*.13,.49,1.04),.083,.43,WOOD,8,'Y')


def buypad(root, locked):
    tint = STEEL if locked else PINE
    block('Pad foundation',(0,0,.055),(1.59,1.21,.11),INK,root,.092,.016)
    block('Pad top',(0,0,.109),(1.48,1.11,.085),tint,root,.094)
    for x in (-.60,.60):
        for y in (-.43,.43):
            cylinder('Corner rivet',root,(x,y,.156),.057,.034,SHADE if locked else 'FFC94A',8)
    if locked:
        block('Lock body',(0,-.09,.19),(.43,.29,.102),SHADE,root,.052)
        for x in (-.14,.14):
            block('Shackle side',(x,.083,.19),(.066,.18,.070),SNOW,root,.021)
        block('Shackle top',(0,.17,.19),(.34,.068,.07),SNOW,root,.024)
        cylinder('Keyhole',root,(0,-.096,.251),.046,.016,INK,10)
    else:
        for axis in (0,1):
            dimensions = (.52,.154,.080) if axis else (.154,.52,.080)
            block('Purchase mark',(0,0,.174),dimensions,'FFC94A',root,.034)


def fir(root, variant):
    cylinder('Pine trunk',root,(0,0,1.08),.09,2.16,DARK,8)
    radius_scale=(1,.83,.94)[variant]
    for n,(bottom, radius, top) in enumerate(((.63,.63,1.52),(1.02,.52,1.96),(1.41,.39,2.23),(1.80,.27,2.60))):
        radius *= radius_scale
        side_count = (9,8,10)[variant]
        for snowed in (False, True):
            ring = radius * (.95 if snowed else 1)
            phase = .31*n + .60*variant
            verts=[(math.cos(j*math.tau/side_count+phase)*ring,
                    math.sin(j*math.tau/side_count+phase)*ring,
                    bottom+(.113 if snowed else 0)+.066*(j%2)) for j in range(side_count)]
            verts.append((.011*variant,0,top+(.008 if snowed and n!=3 else 0)))
            faces=[tuple(reversed(range(side_count))),
                   *((j,(j+1)%side_count,side_count) for j in range(side_count))]
            mesh('Snow cap' if snowed else 'Fir needles',verts,faces,
                 SNOW if snowed else (PINE if n%2 else '1F3F38'),root,0 if snowed else .016)


def stump(root):
    cylinder('Stump bark',root,(0,.085,.155),.235,.31,DARK,10)
    for radius, height, tint in [(.205,.314,WOOD),(.152,.320,'E9D8B5'),(.096,.326,WOOD)]:
        cylinder('End grain',root,(0,.085,height),radius,.012,tint,12)
    for x in (-.18,.18):
        strut('Stump root',(0,.08,.13),(x,.03,.038),.088,.092,DARK,root,.023)


def rock(root, variant):
    scale = (1,.86,1.75)[variant]
    core=facet('Granite', (0,.12*scale,.19*scale), (.29*scale,.26*scale,.22*scale),
              STEEL if variant!=1 else '3E7CB1',root,detail=1,ink=.016)
    core.rotation_euler.z=.50*variant
    facet('Snow shelf',(-.035*scale,.15*scale,.34*scale),(.242*scale,.212*scale,.089*scale),
          SNOW,root,detail=1)


def resource(root, kind):
    if kind == 'plank':
        for i,(x,y,z) in enumerate(((-.09,0,0),(.09,.01,0),(-.02,-.02,.085))):
            block('Cut cedar plank',(x,y,z),(.15,.47,.106),WOOD if i!=1 else DARK,root,.02,.012)
            for notch in (-.15,.10):
                block('Woodgrain',(x,y+notch,z+.055),(.072,.010,.006),DARK,root,.001)
    elif kind == 'cash_bill':
        for z in (-.026,0,.026):
            block('Bank note',(0,0,z),(.51,.285,.029),'4DBA5C',root,.022,.010)
        block('Note inset',(0,0,.046),(.42,.203,.012),'2F5D50',root,.024)
        cylinder('Note seal',root,(0,0,.061),.061,.015,'E9D8B5',10)
    elif kind.startswith('fish'):
        tint='8EC5E8' if kind.endswith('raw') else 'C68A4E'
        facet('Fish body',(0,.016,.023),(.144,.258,.121),tint,root,ink=.012)
        mesh('Forked tail',[(-.15,.28,.016),(0,.19,.011),(.15,.28,.016),(0,.25,.04)],
             [(0,1,3),(1,2,3)],'3E7CB1' if kind.endswith('raw') else DARK,root)
        facet('Fish eye',(.06,-.173,.106),(.023,.022,.018),INK,root,detail=1)
    else:
        tint = 'B5483B' if kind.endswith('raw') else DARK
        facet('Cut of meat',(0,0,.006),(.217,.265,.16),tint,root,ink=.012)
        facet('Cut bone',(.045,-.192,.054),(.109,.113,.078),'EDE6D6',root,detail=1)
        for x in (-.09,.06,.14):
            strut('Surface score',(x-.035,-.053,.136),(x+.020,.08,.145),.021,.022,
                  'C8382F' if kind.endswith('raw') else WOOD,root,.004)


BUILDERS = {
    **{f'bld_{name}_t1': (lodge,name) for name in ('lumbermill','hunterlodge','cookhouse')},
    'bld_furnace_cold': (furnace,False), 'bld_furnace': (furnace,True),
    'prp_cookstation_idle': (cooking,False), 'prp_cookstation': (cooking,True),
    'prp_counter_t1': (counter,1), 'prp_counter_t2': (counter,2),
    'prp_sellpad': (sellpad,), 'prp_buypad_active': (buypad,False), 'prp_buypad_locked': (buypad,True),
    **{f'prp_pine_{name}': (fir,i) for i,name in enumerate('abc')},
    'prp_pine_stump': (stump,),
    **{f'prp_rock_{name}': (rock,i) for i,name in enumerate(('s_a','s_b','l_a'))},
    **{f'res_{name}': (resource,name) for name in
       ('plank','meat_raw','meat_cooked','fish_raw','fish_smoked','cash_bill')},
}


def main():
    args = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    for asset in args or BUILDERS:
        root=blank()
        builder,*parameters=BUILDERS[asset]
        builder(root,*parameters)
        path=MODELS / f'{asset}.blend'
        bpy.context.preferences.filepaths.save_version=0
        bpy.ops.wm.save_as_mainfile(filepath=str(path),compress=True)


if __name__ == '__main__':
    main()
