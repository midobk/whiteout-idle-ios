"""Build the P1 panels and the small camp effect sequences."""

import math

from PIL import Image

from wi_common import SOURCE
from wi_ui_raster import ICE, INK, canvas, pill, px, rounded, store


def panels():
    for asset,w,h,rad,face,light in [
        ('ui_toast_9',64,32,14,'#364B62','#7B9AB4'),
        ('ui_progress_bg_9',64,32,14,'#253C55','#617E96'),
        ('ui_progress_fill_9',64,32,14,'#4DBA5C','#A7D887'),
        ('ui_daily_tile_9',96,112,22,'#3C5570','#8EC5E8'),
    ]:
        store(asset,pill(w,h,rad,face,light))
    image,draw=canvas(512,128)
    outline=[(8,13),(504,13),(481,64),(504,115),(8,115),(31,64)]
    draw.polygon([px(p) for p in outline],fill=INK)
    panel=[(40,19),(472,19),(460,64),(472,109),(40,109),(52,64)]
    draw.polygon([px(p) for p in panel],fill='#32566F')
    rounded(draw,(71,24,441,101),24,'#446D87',ICE,1.5)
    for x in (61,451):
        draw.polygon([px((x,56)),px((x+8,64)),px((x,72)),px((x-8,64))],fill='#5CF2C8')
    store('ui_banner_region',image)


def shape(draw,cx,cy,radii,turn,color):
    n=len(radii)
    points=[(cx+r*math.cos(turn+i*math.tau/n),cy+r*math.sin(turn+i*math.tau/n))
            for i,r in enumerate(radii)]
    draw.polygon([px(point) for point in points],fill=color)


def save_frame(id,index,image):
    folder=SOURCE/'renders'/id
    folder.mkdir(parents=True,exist_ok=True)
    image.resize(tuple(d//2 for d in image.size),Image.Resampling.LANCZOS).save(
        folder/f'{id}_{index:02}@3x.png',optimize=True)


def effects():
    for i in range(6):
        image,draw=canvas(96,96)
        scale=(.48,.82,1,.91,.69,.47)[i]
        radii=[scale*(40 if j%2==0 else 13+3*(j%3)) for j in range(12)]
        shape(draw,48,48,radii,-.5+i*.063,(226,87,52,246-i*20))
        shape(draw,48,48,[.58*r for r in radii],-.5+i*.063,(255,228,143,244-i*19))
        save_frame('fx_hit',i,image)
    for i in range(8):
        image,draw=canvas(192,192)
        radius=29+7*i
        for j in range(8):
            theta=(j*math.tau/8)+.064*i
            x=96+radius*math.sin(theta)*.72
            y=96+radius*math.cos(theta)*.76
            scale=(10.5-i*.55)*(1-.16*(j%3))
            shape(draw,x,y,[scale,scale*.47,scale,scale*.47],theta,(255,194,74,248-17*i))
        radii=[(23 if j%2==0 else 10)*(1+.14*math.sin(i*math.tau/8)) for j in range(8)]
        shape(draw,96,96,radii,-.18+i*.162,(255,237,170,208-22*i))
        save_frame('fx_levelup',i,image)
    for i,label in enumerate('abcd'):
        image,d=canvas(16,16)
        shape(d,8,8,[6,4,6,2.7,5.4],.8*i,'#7A4A2A')
        shape(d,7.9,7.4,[4.9,3,4.5,2,4.2],.8*i,'#C68A4E')
        store(f'fx_woodchip_{label}',image)
    image,d=canvas(48,48)
    for x,y,r,alpha in [(18,25,11,202),(26,18,12,218),(31,27,9,215),(12,22,6,182),(24,32,8,205)]:
        d.ellipse(px((x-r,y-r,x+r,y+r)),fill=(228,241,252,alpha))
    store('fx_snowpuff',image)


if __name__=='__main__':
    panels()
    effects()
