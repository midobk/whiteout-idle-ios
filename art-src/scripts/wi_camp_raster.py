"""Create procedural snow and soft P0 effects at their authored cell sizes."""

import numpy as np
from PIL import Image

from wi_common import SOURCE


def save_raw(asset, image, suffix='@3x.png'):
    directory = SOURCE / 'renders' / asset
    directory.mkdir(parents=True, exist_ok=True)
    image.save(directory / f'{asset}{suffix}', optimize=True)


def snow_tile():
    size = 1024
    generator = np.random.default_rng(1106)
    spatial = np.fft.rfftfreq(size)
    axis = np.fft.fftfreq(size)
    distance = np.sqrt(axis[:,None] ** 2 + spatial[None,:] ** 2)
    frequency = np.fft.rfft2(generator.standard_normal((size,size)))

    def band(scale):
        kernel = np.exp(-2*(np.pi*scale*distance)**2)
        layer = np.fft.irfft2(frequency*kernel,s=(size,size),axes=(0,1))
        return layer / layer.std()

    field = 4.2*band(77) + 2.7*band(31) + 1.8*band(11) + .95*band(4) + .44*band(.75)
    powder = np.maximum(0,band(1.2)-1.35)**2
    shade = np.array([222,235,247]) + field[:,:,None]*np.array([1.14,.95,.70])
    shade += powder[:,:,None]*.72
    rgba = np.full((size,size,4),255,dtype=np.uint8)
    rgba[:,:,:3] = np.clip(np.round(shade),0,255)
    image = Image.fromarray(rgba)
    save_raw('gnd_camp',image,'.png')

    # A periodic texture should cross each wrap boundary like an interior step.
    values = rgba[:,:,:3].astype(np.int16)
    for axis in (0,1):
        edge = np.abs(np.take(values,0,axis=axis)-np.take(values,-1,axis=axis)).mean()
        mean = np.abs(np.diff(values,axis=axis)).mean()
        if edge > 1.35*mean:
            raise ValueError(f'snow tile edge {axis} is stronger than interior detail')
        print(f'Snow tile axis {axis}: mean wrap step {edge:.3f}, mean interior step {mean:.3f}')

    repeated = Image.new('RGB',(768,768))
    tile = image.resize((256,256),Image.Resampling.LANCZOS)
    for x in range(3):
        for y in range(3):
            repeated.paste(tile,(256*x,256*y))
    folder = SOURCE / 'reference' / 'previews'
    folder.mkdir(parents=True, exist_ok=True)
    repeated.save(folder/'gnd_camp_3x3.png',optimize=True)


def soft_effects():
    for asset, width, height, tint in [
        ('fx_shadow_blob',192,96,(30,42,58)),
        ('fx_smoke_puff',192,192,(227,235,246)),
    ]:
        ys,xs = np.mgrid[-1:1:complex(height+1),-1:1:complex(width+1)]
        xs,ys = xs[:-1,:-1],ys[:-1,:-1]
        if asset == 'fx_shadow_blob':
            opacity = 110*np.maximum(0,1-(xs/.94)**2-(ys/.85)**2)**2.15
        else:
            opacity = np.zeros((height,width))
            for x,y,rx,ry,weight in [
                (-.27,.09,.42,.40,.62),(.23,.09,.46,.42,.61),
                (-.09,-.33,.49,.46,.73),(.05,.28,.48,.37,.47),
            ]:
                lobe = np.maximum(0,1-((xs-x)/rx)**2-((ys-y)/ry)**2)**2
                opacity = 1-(1-opacity)*(1-lobe*weight)
            opacity *= 236
        rgba = np.empty((height,width,4),dtype=np.uint8)
        rgba[:,:,:3] = tint
        rgba[:,:,3] = np.round(opacity)
        save_raw(asset,Image.fromarray(rgba))


if __name__ == '__main__':
    snow_tile()
    soft_effects()
