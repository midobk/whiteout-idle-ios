"""Draw the camp UI and finish the store icon concepts."""

import math

import numpy as np
from PIL import Image, ImageDraw, PngImagePlugin

from wi_camp_raster import save_raw
from wi_common import CATALOG, INFO, SOURCE, write_json

INK = '#1E2A3A'
SNOW = '#F4F8FC'
ICE = '#8EC5E8'
SHADOW = '#161F2D'


def canvas(width, height):
    image = Image.new('RGBA', (width*6, height*6))
    return image, ImageDraw.Draw(image)


def px(coords):
    return tuple(round(value*6) for value in coords)


def rounded(draw, bounds, radius, fill, outline=None, width=0):
    draw.rounded_rectangle(px(bounds), radius=round(radius*6), fill=fill,
                           outline=outline, width=round(width*6))


def stroke(draw, points, color, width):
    positions = [px(point) for point in points]
    draw.line(positions, fill=color, width=round(width*6), joint='curve')
    radius = width/2
    for x,y in (points[0],points[-1]):
        draw.ellipse(px((x-radius,y-radius,x+radius,y+radius)),fill=color)


def pill(width, height, radius, face, top, inset=False):
    image,draw = canvas(width,height)
    rounded(draw,(1,3,width-1,height-1),radius,SHADOW)
    rounded(draw,(1,1,width-1,height-4),radius,INK)
    rounded(draw,(3,3,width-3,height-7),radius-2,face)
    rounded(draw,(4,4,width-4,height-9),radius-3,None,top,1.4)
    if inset:
        rounded(draw,(8,9,width-8,height-12),radius-5,None,'#28384C',2)
    return image


def store(id, image):
    size = tuple(dimension//2 for dimension in image.size)
    save_raw(id,image.resize(size,Image.Resampling.LANCZOS))


def draw_interface():
    for id,width,height,radius,face,top, inset in [
        ('ui_panel_9',96,96,24,'#364B62','#687F99',True),
        ('ui_pill_9',64,40,17,'#435F78','#7394AD',True),
        ('ui_btn_primary_9',96,64,20,'#F28C28','#FFCA7C',False),
        ('ui_btn_secondary_9',96,64,20,'#3E7CB1','#8EC5E8',False),
        ('ui_btn_ad_9',96,64,20,'#4DBA5C','#A7D887',False),
    ]:
        store(id,pill(width,height,radius,face,top,inset))

    image,d = canvas(56,56)
    rounded(d,(5,7,51,52),15,SHADOW)
    rounded(d,(5,4,51,48),15,INK)
    rounded(d,(8,7,48,44),12,'#B5483B','#ED9284',1.6)
    stroke(d,[(20,17),(36,34)],SNOW,4.3)
    stroke(d,[(36,17),(20,34)],SNOW,4.3)
    store('ui_btn_close',image)

    image,d = canvas(160,160)
    d.ellipse(px((8,11,152,154)),fill='#1E2A3AD0')
    d.ellipse(px((9,8,151,151)),fill='#7295AECB',outline='#B6D0E2D4',width=12)
    d.ellipse(px((19,18,141,141)),fill='#2A425993',outline='#1E2A3AC8',width=21)
    d.ellipse(px((66,66,94,94)),fill='#8EC5E84D')
    store('ui_joystick_base',image)

    image,d = canvas(72,72)
    d.ellipse(px((4,6,68,69)),fill='#1E2A3ADB')
    d.ellipse(px((4,3,68,64)),fill=INK)
    d.ellipse(px((7,6,65,60)),fill='#709EBF',outline=ICE,width=12)
    d.ellipse(px((15,12,57,49)),fill='#A5CBDF')
    store('ui_joystick_knob',image)

    image,d = canvas(64,64)
    arrow=[(22,7),(42,7),(42,26),(58,26),(32,58),(6,26),(22,26)]
    d.polygon([px(point) for point in arrow],fill='#F2B33D')
    stroke(d,[*arrow,arrow[0]],INK,3.4)
    stroke(d,[(25,11),(39,11),(39,28),(49,28)],'#FFEAB0',1.8)
    store('ui_arrow_objective',image)

    image,d = canvas(96,96)
    hand=[(42,84),(33,76),(20,55),(22,48),(28,46),(38,55),(44,47),
          (44,22),(45,14),(51,10),(56,12),(59,18),(60,42),(65,38),
          (71,40),(74,45),(80,47),(84,54),(83,66),(75,85)]
    d.polygon([px(point) for point in hand],fill=SNOW)
    stroke(d,[*hand,hand[0]],INK,3)
    stroke(d,[(59,44),(59,56)],'#A8C2DB',2.6)
    stroke(d,[(72,49),(73,57)],'#A8C2DB',2.6)
    rounded(d,(43,76,76,88),5,'#F2B33D',INK,2.1)
    for a in (-.21,-.65,-1.12,-1.77):
        x,y=52+14*math.cos(a),25+14*math.sin(a)
        xx,yy=52+21*math.cos(a),25+21*math.sin(a)
        stroke(d,[(x,y),(xx,yy)],'#F2B33D',1.8)
    store('ui_hand_hint',image)


def gradient(dark=False):
    n=1024
    y,x=np.mgrid[0:n,0:n]
    t=np.clip(.68*(1-y/n)+.28*x/n,0,1)
    top=np.array([30,42,58])
    bottom=np.array([46,140,140]) if not dark else np.array([25,90,100])
    color=top+t[:,:,None]*(bottom-top)
    ribbon=np.exp(-((y-(254+58*np.sin(x/145)-.085*x))/47)**2)
    glow=np.exp(-((x-570)/560)**2) * ribbon
    color+=glow[:,:,None]*np.array([19,55,41])
    return Image.fromarray(np.uint8(np.clip(color,0,255)))


def complete_app_icon():
    drafts=SOURCE/'store'/'icon_concepts'
    drafts.mkdir(parents=True,exist_ok=True)
    catalog=CATALOG/'AppIcon.appiconset'
    catalog.mkdir(parents=True,exist_ok=True)
    poses = {}
    for name in ('chief','bear'):
        with Image.open(SOURCE/'renders'/'app_icon'/f'{name}.png') as source:
            pose=source.convert('RGBA')
        poses[name]=pose
        slate=gradient()
        slate.paste(pose,mask=pose.getchannel('A'))
        slate.save(drafts/f'{name}.png',optimize=True)
        slate.resize((60,60),Image.Resampling.LANCZOS).save(drafts/f'{name}-60px.png',optimize=True)
    pose=poses['chief']
    light=Image.open(drafts/'chief.png').convert('RGB')
    dark=gradient(True)
    dark.paste(pose,mask=pose.getchannel('A'))
    tinted=Image.new('L',pose.size)
    values=pose.convert('L').point(lambda value: round(28+.89*value))
    tinted.paste(values,mask=pose.getchannel('A'))
    entries=[]
    srgb=PngImagePlugin.PngInfo()
    srgb.add(b'sRGB',b'\x00')
    for suffix,image,appearance in (
        ('',light,None),('-dark',dark,'dark'),('-tinted',tinted.convert('RGB'),'tinted')
    ):
        name=f'AppIcon-1024{suffix}.png'
        image.save(catalog/name,optimize=True,pnginfo=srgb)
        entry={'filename':name,'idiom':'universal','platform':'ios','size':'1024x1024'}
        if appearance:
            entry['appearances']=[{'appearance':'luminosity','value':appearance}]
        entries.append(entry)
    write_json(catalog/'Contents.json',{'images':entries,**INFO})


if __name__ == '__main__':
    import sys
    if '--icon' in sys.argv:
        complete_app_icon()
    else:
        draw_interface()
