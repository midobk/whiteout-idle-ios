"""Build the eight directional-free Aurora Beacon aura frames."""

import math

import numpy as np
from PIL import Image

from wi_common import SOURCE


def main():
    size=256*3
    folder=SOURCE/'renders'/'fx_beacon'
    folder.mkdir(parents=True,exist_ok=True)
    axis=np.linspace(-1,1,size)
    y,x=np.meshgrid(axis,axis,indexing='ij')
    angle=np.arctan2(y/.72,x)
    radius=np.hypot(x,y/.72)
    for i in range(8):
        t=i*math.tau/8
        ring=.59+.027*math.sin(t)
        veil=np.exp(-((radius-ring)/.095)**2)*(.28+.22*np.sin(3*angle-t)**2)
        core=np.exp(-3.8*(radius/.71)**2)*.42
        rim=np.exp(-((radius-(ring+.13))/.038)**2)*.15*(1+.58*np.cos(angle*4+t))
        alpha=np.clip(veil+core+rim,0,1)*np.clip((.947-radius)/.12,0,1)
        rgb=np.empty((size,size,4),dtype=np.uint8)
        bright=np.clip(np.exp(-((radius-ring)/.077)**2),0,1)
        rgb[:,:,0]=56+76*bright
        rgb[:,:,1]=209+41*bright
        rgb[:,:,2]=181+57*bright
        rgb[:,:,3]=np.round(alpha*180)
        Image.fromarray(rgb).save(folder/f'fx_beacon_glow_{i:02}@3x.png',optimize=True)


if __name__=='__main__':
    main()
