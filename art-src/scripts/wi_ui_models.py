"""Author the eight P0 Blender icons and the two app icon busts."""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_camp_models import cylinder, resource
from wi_common import SOURCE
from wi_geometry import Profile
from wi_models import MODELS, blank, block, facet, mesh, strut
from wi_render import configure_camera, export_frame, install_rig
from wi_rig import camera_only_ink, material


def sign_mesh(root, name, path, front, back, tint):
    n=len(path)
    points=[(x,y,z) for y in (front,back) for x,z in path]
    faces=[tuple(range(n)),tuple(reversed(range(n,n*2)))]
    faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
    return mesh(name,points,faces,tint,root,.016)


def plate(root):
    cylinder('Enameled bowl',root,(0,0,-.08),.34,.15,'1E2A3A',16)
    cylinder('Snow-white rim',root,(0,0,.013),.345,.077,'F4F8FC',16)
    cylinder('Golden stew',root,(0,0,.062),.282,.041,'FF8A2B',14)
    for i,(x,y) in enumerate([(-.13,-.075),(.11,.085),(.09,-.106),(-.12,.13)]):
        facet('Stew garnish',(x,y,.093),(.057,.046,.029),
              'FFC94A' if i%2 else '6B7F3A',root,detail=1)


def ad(root):
    block('Projector case',(0,0,0),(.69,.14,.51),'1E2A3A',root,.059,.016)
    block('Projector screen',(0,-.080,0),(.56,.035,.36),'4DBA5C',root,.035)
    sign_mesh(root,'Play mark',[(-.103,-.13),(.152,0),(-.103,.13)],-.105,-.09,'F4F8FC')


def lock(root):
    block('Lock body',(0,0,-.105),(.47,.202,.32),'F2B33D',root,.064,.016)
    bpy.ops.mesh.primitive_torus_add(major_segments=16,minor_segments=8,location=(0,0,.126),
                                    rotation=(math.pi/2,0,0),major_radius=.146,minor_radius=.044)
    shackle=bpy.context.object
    shackle.name='Steel shackle'
    shackle.parent=root
    shackle.data.materials.append(material('8A96A3'))
    facet('Keyhole',(0,-.110,-.08),(.045,.019,.042),'1E2A3A',root,detail=1)
    block('Key slot',(0,-.109,-.131),(.046,.028,.066),'1E2A3A',root,.009)


def gear(root):
    path=[]
    for i in range(32):
        theta=math.tau*i/32
        radius=.36 if i%4 in (1,2) else .269
        path.append((radius*math.cos(theta),radius*math.sin(theta)))
    sign_mesh(root,'Notched gear',path,-.082,.082,'3E7CB1')
    cylinder('Hub rim',root,(0,-.11,0),.166,.065,'8EC5E8',16,'Y')
    cylinder('Recessed hub',root,(0,-.147,0),.112,.042,'1E2A3A',14,'Y')


def shop(root):
    block('Shop counter',(0,.032,-.146),(.59,.34,.242),'C68A4E',root,.043,.016)
    for x in (-.235,.235):
        block('Awning stand',(x,.112,.042),(.070,.075,.46),'7A4A2A',root,.012)
    for i in range(5):
        strip=block('Awning stripe',((i-2)*.128,-.015,.233),(.127,.48,.087),
                    'F4F8FC' if i%2 else 'B5483B',root,.018)
        strip.rotation_euler.x=.18
    block('Counter fascia',(0,-.161,-.125),(.44,.046,.098),'2F5D50',root,.013)
    cylinder('Brass sale badge',root,(0,-.193,-.126),.050,.019,'FFC94A',10,'Y')


def cash(root):
    resource(root,'cash_bill')
    cylinder('Brass coin',root,(.17,-.118,.079),.087,.044,'FFC94A',12)
    cylinder('Coin inset',root,(.17,-.118,.103),.061,.012,'F28C28',10)


BUILDERS={
    'ico_cash':cash,
    'ico_plank':lambda root: resource(root,'plank'),
    'ico_meat':lambda root: resource(root,'meat_raw'),
    'ico_meal':plate, 'ico_ad':ad, 'ico_lock':lock, 'ico_gear':gear, 'ico_shop':shop,
}

ICON_SCALE={
    'ico_cash':1.42, 'ico_plank':1.60, 'ico_meat':1.60, 'ico_meal':1.08,
    'ico_ad':1.05, 'ico_lock':1.47, 'ico_gear':1.05, 'ico_shop':1.14,
}


def build_icons(ids):
    for name in ids:
        root=blank()
        BUILDERS[name](root)
        scale=ICON_SCALE[name]
        root.scale=(scale,)*3
        for obj in root.children:
            if ink:=obj.modifiers.get('Inverted hull'):
                ink.thickness=4/(192*scale)
        bpy.context.preferences.filepaths.save_version=0
        bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/f'{name}.blend'),compress=True)


def bust(name):
    model='chr_chief' if name=='chief' else 'enm_bear'
    bpy.ops.wm.open_mainfile(filepath=str(MODELS/f'{model}.blend'))
    root=bpy.context.scene.objects['ASSET_ROOT']
    root.rotation_euler.z=math.radians(29 if name=='chief' else -23)
    if ink:=bpy.data.materials.get('Outline'):
        camera_only_ink(ink)
    if name=='chief':
        strut('Shoulder axe handle',(-.54,.18,1.06),(.54,.18,1.81),.065,.072,'C68A4E',root,.013)
        sign_mesh(root,'Shoulder axe blade',[(.35,1.69),(.54,1.94),(.73,1.87),(.70,1.66),(.50,1.61)],
                  .117,.243,'8A96A3')
    scene=bpy.context.scene
    rig=install_rig(scene)
    configure_camera(scene,rig,'ui',Profile(1024,1024,.5,single=True))
    aim=Vector((.013,0,1.45) if name=='chief' else (0,-.76,.97))
    rig[0].location += aim
    rig[0].data.ortho_scale=1.67 if name=='chief' else 1.76
    export_frame(scene,SOURCE/'renders'/'app_icon'/f'{name}.png')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('icons',nargs='*')
    parser.add_argument('--busts',action='store_true')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    if args.busts:
        for name in ('chief','bear'):
            bust(name)
    else:
        build_icons(args.icons or BUILDERS)


if __name__=='__main__':
    main()
