"""Generate the six top-down periodic expedition grounds."""

import numpy as np
from PIL import Image

from wi_camp_raster import save_raw


REGIONS={
    'frostwood':((208,225,239),(1.17,1.04,.79),4.3),
    'icefall':((149,196,224),(1.58,1.21,.72),4.7),
    'aurora':((180,203,222),(1.55,1.05,1.40),3.9),
    'ridge':((193,209,223),(1.13,1.05,.82),4.4),
    'crown':((227,236,245),(1.18,.92,.77),3.2),
    'polarnight':((63,88,117),(.83,1.02,1.35),3.5),
}


def texture(index,region):
    n=1024
    base,tones,amount=REGIONS[region]
    rng=np.random.default_rng(406+index)
    fy=np.fft.fftfreq(n)[:,None]
    fx=np.fft.rfftfreq(n)[None,:]
    spectral=np.fft.rfft2(rng.standard_normal((n,n)))
    if region in ('ridge','icefall'):
        rotation=(.32,.65)[region=='icefall']
        parallel=fx*np.cos(rotation)+fy*np.sin(rotation)
        cross=fy*np.cos(rotation)-fx*np.sin(rotation)
        radius=np.hypot(parallel*1.86,cross*.76)
    else:
        radius=np.hypot(fx,fy)

    def noise(scale):
        frequencies=np.exp(-2*(np.pi*radius*scale)**2)
        source=np.fft.irfft2(spectral*frequencies,s=(n,n),axes=(0,1))
        return source/source.std()

    field=amount*(noise(79)+.52*noise(24)+.36*noise(8)+.24*noise(2.1))
    colors=np.array(base)+field[:,:,None]*np.array(tones)
    if region=='aurora':
        veil=noise(106)
        colors+=np.maximum(0,veil)[:,:,None]*np.array([4.0,-1.0,3.5])
        colors+=np.minimum(0,veil)[:,:,None]*np.array([3.1,-3.0,-2.0])
    if region=='icefall':
        strand=np.abs(noise(18)+.35*noise(49))
        colors-=np.maximum(0,.24-strand)[:,:,None]*np.array([21,14,6])
    pixels=np.full((n,n,4),255,dtype=np.uint8)
    # The small palette step keeps grain compressible across six full tiles.
    pixels[:,:,:3]=np.clip(np.round(colors/2)*2,0,255)
    values=pixels[:,:,:3].astype(np.int16)
    for axis in (0,1):
        edge=np.abs(np.take(values,0,axis=axis)-np.take(values,-1,axis=axis)).mean()
        mean=np.abs(np.diff(values,axis=axis)).mean()
        if edge>1.55*mean:
            raise ValueError(f'{region} texture wrap {axis} is stronger than adjacent interior changes')
    return Image.fromarray(pixels)


if __name__=='__main__':
    for index,region in enumerate(REGIONS):
        save_raw(f'gnd_{region}',texture(index,region),'.png')
        print(f'{region}: generated and checked both wrap edges')
