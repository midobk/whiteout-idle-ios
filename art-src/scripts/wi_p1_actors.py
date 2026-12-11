"""Build expedition and camp role variants on the B4 rigs."""

import argparse
import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from wi_models import MODELS, block, facet, mesh, strut
from wi_p0_models import action, bind
from wi_rig import material, rgb


ROLES = {
    'chr_hunter': ('chr_lumberjack','6B7F3A','7A4A2A','C68A4E',1.80),
    'chr_server': ('chr_lumberjack','3E6FA8','3E7CB1','E9D8B5',1.80),
    'chr_runner': ('chr_lumberjack','3E6FA8','2F5D50','F2B33D',1.80),
    'chr_villager_b': ('chr_villager_a','8A5A3B','7A4A2A','E9D8B5',1.70),
}


def recolor(root, replacements):
    inks={f'Palette #{old}':material(new) for old,new in replacements.items()}
    for obj in root.children_recursive:
        for slot in obj.material_slots:
            if slot.material and slot.material.name in inks:
                slot.material=inks[slot.material.name]


def hunter(root, rig):
    goggles=block('Frost goggles',(0,-.290,1.665),(.23,.054,.071),'1E2A3A',root,.022)
    bind(goggles,rig,'head')
    for x in (-.062,.062):
        lens=block('Blue goggle lens',(x,-.322,1.665),(.085,.024,.052),'8EC5E8',root,.016)
        bind(lens,rig,'head')
    pole=strut('Hunter silhouette prop',(.40,.30,.92),(.40,-.54,.96),.046,.045,'7A4A2A',root,.009)
    tip=mesh('Ice-blue spearhead',[(.34,-.48,.956),(.46,-.48,.956),(.40,-.69,.951),(.40,-.48,.985)],
             [(0,2,3),(2,1,3),(0,1,2),(0,3,1)],'8EC5E8',root,.012)
    for obj in (pole,tip):
        bind(obj,rig,'hand.R')
        obj['wi_action']='attack'
        obj.hide_render=True
    action(rig,'attack',[
        ({'arm.R': (pitch,-.09,.02), 'hand.R': (-.32*pitch,0,0),
          'arm.L': (-.15,.15,0), 'body': (.06,0,twist)},
         {'body': (0,-reach,0)})
        for pitch,twist,reach in [(-.49,-.15,0),(-.64,-.25,-.025),(-.77,-.28,-.053),
                                  (.02,.12,.09),(-.17,.07,.048),(-.36,-.05,.012)]
    ],15)


def server(root, rig):
    apron=block('Shearling apron',(0,-.225,.986),(.378,.078,.420),'E9D8B5',root,.042)
    bind(apron,rig,'body')
    for x in (-.177,.177):
        bind(strut('Apron strap',(x,-.221,1.12),(x,-.125,1.38),
                  .05,.041,'E9D8B5',root),rig,'body')
    action(rig,'serve',[
        ({'arm.L': (pitch,.09,0),'arm.R': (pitch,-.09,0),
          'hand.L': (-.28*pitch,0,0),'hand.R': (-.28*pitch,0,0),'head': (.14*pitch,0,0)}, {})
        for pitch in (-.09,-.68,-1.04,-.46)
    ],10)


def runner(root, rig):
    tray=block('Service tray',(0,-.421,1.068),(.427,.33,.061),'C68A4E',root,.031,.016)
    bind(tray,rig,'body')
    bind(block('Tray centre',(0,-.421,1.103),(.367,.275,.020),'E9D8B5',root,.024),rig,'body')
    for name, total, fps in [('idle',4,6),('walk',8,12)]:
        poses=[]
        for i in range(total):
            phase=i*math.tau/total
            wave=math.sin(phase)
            rotations={
                'arm.L': (-.65,.10,0), 'arm.R': (-.65,-.10,0),
                'head': (.04*wave,0,.035*math.cos(phase)),
            }
            if name=='walk':
                for suffix, sign in [('L',-1),('R',1)]:
                    swing=sign*wave
                    rotations[f'hip.{suffix}']=(.56*swing,0,0)
                    rotations[f'shin.{suffix}']=(-.64*max(0,swing),0,0)
            poses.append((rotations,{'body':(0,0,.045*abs(wave) if name=='walk' else .015*(1+wave))}))
        action(rig,name,poses,fps)


def storm_bear(root, rig):
    recolor(root,{'EDE6D6':'B8C7D6','B9B2A6':'8EC5E8'})
    teal=material('5CF2C8')
    shader=teal.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Emission Color'].default_value=(*rgb('5CF2C8'),1)
    shader.inputs['Emission Strength'].default_value=2
    for part in rig.children:
        if part.name.startswith('Eye'):
            part.data.materials[0]=teal
    for i,(x,y,z) in enumerate([(-.23,-.41,1.25),(.17,-.32,1.29),(-.22,.02,1.23),
                                 (.20,.16,1.22),(0,.40,1.24),(.12,.70,1.17)]):
        h=.13+.11*(i%3)/2
        crystal=mesh('Frozen shoulder crest',[(x-.082,y-.052,z-.04),(x+.079,y-.042,z-.04),
                     (x+.073,y+.078,z-.04),(x-.075,y+.068,z-.04),(x+.027,y+.060,z+h)],
                     [(3,2,1,0),(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'8EC5E8',root,.011)
        bind(crystal,rig,'trunk')


def build(asset):
    if asset=='enm_bear_storm':
        source='enm_bear'
    else:
        source,coat,patch,scarf,height=ROLES[asset]
    bpy.ops.wm.open_mainfile(filepath=str(MODELS/f'{source}.blend'))
    root=bpy.context.scene.objects['ASSET_ROOT']
    rig=next(obj for obj in root.children if obj.type=='ARMATURE')
    if asset=='enm_bear_storm':
        storm_bear(root,rig)
    else:
        base=('6F6A8F','3E6FA8') if source=='chr_villager_a' else ('2E8C8C','2F5D50')
        # Keep cedar and leather intact when only the scarf changes.
        recolor(root,{base[0]:coat,base[1]:patch})
        for obj in rig.children:
            if 'scarf' in obj.name.lower():
                obj.data.materials[0]=material(scarf)
        variant={'chr_hunter':hunter, 'chr_server':server, 'chr_runner':runner}.get(asset)
        if variant:
            variant(root,rig)
        root.scale=(height/1.9,)*3
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/f'{asset}.blend'),compress=True)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    candidates=(*ROLES,'enm_bear_storm')
    parser.add_argument('assets',nargs='+',choices=candidates)
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else list(candidates))
    for asset in args.assets:
        build(asset)


if __name__=='__main__':
    main()
