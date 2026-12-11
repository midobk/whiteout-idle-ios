"""Synthesize original expedition sounds and two cyclic folk themes."""

import argparse
import math
import os
import subprocess
from pathlib import Path

import numpy as np

from wi_audio import RATE, TAU, air, band_noise, bell, decay, loudness, place, pulse, time, write_wave
from wi_common import ART


def p1_effects():
    fall=time(.92)
    sizzle=time(.65)
    output={
        'sfx_tree_fall':air(.92,624,1)+pulse(.92,94,-23,.30)*np.sin(math.pi*fall/.92),
        'sfx_plank_pickup':pulse(.22,245,-94,.042,.18)+.23*band_noise(.22,200,2900,17)*decay(time(.22),.002,.031),
        'sfx_bear_die':pulse(.71,77,-31,.205,.52)+.29*band_noise(.71,76,940,806)*decay(time(.71),.029,.20),
        'sfx_chief_hurt':pulse(.32,177,53,.11,.42),
        'sfx_cook_sizzle':band_noise(.65,1150,9600,997)*decay(sizzle,.018,.19)*(.61+.31*np.sin(TAU*26*sizzle)**4),
        'sfx_serve':bell([(0,448,1),(.057,701,.56),(.113,891,.44)],.39),
        'sfx_customer_happy':bell([(0,523.25,.97),(.08,659.25,.90),(.134,783.99,.71)],.52),
        'sfx_rush_warning':bell([(0,329.63,1),(.11,246.94,.86),(.21,329.63,1)],.54),
        'sfx_cache_open':bell([(0,392,.85),(.09,587.33,.92),(.145,783.99,.66),(.19,1046.5,.55)],.63),
        'sfx_cache_secured':bell([(0,523.25,.91),(.04,698.46,.88),(.105,880,.69),(.16,1046.5,.51)],.65),
        'sfx_gate_travel':air(.78,83,.70)+bell([(.05,329.63,.58),(.28,493.88,.49),(.47,659.25,.34)],.78),
        'sfx_ui_open':bell([(0,480,1),(.047,643,.71)],.23),
        'sfx_ui_close':bell([(0,643,.85),(.043,461,.69)],.23),
        'sfx_purchase_success':bell([(0,523.25,.84),(.066,659.25,.78),(.107,783.99,.66),(.167,1046.5,.73)],.61),
        'sfx_reward_claim':bell([(0,697,.91),(.033,932,.70),(.069,1244,.55)],.42),
    }
    for name,scale,beats in [
        ('sfx_region_secured',[392,493.88,587.33,783.99],(0,.24,.50,.79)),
        ('sfx_chapter_complete',[440,554.37,659.25,880,1108.73],(0,.22,.44,.67,.94)),
    ]:
        melody=[(t,f,.87-.045*i) for i,(t,f) in enumerate(zip(beats,scale))]
        harmony=[(beats[-1]+.02,f/2,.47) for f in scale[:3]]
        output[name]=bell(melody+harmony,1.55 if len(beats)==4 else 1.85)
    return output


def deliver_effects(folder):
    for name,signal in p1_effects().items():
        fade=round(RATE*.005)
        signal[-fade:]*=np.linspace(1,0,fade)
        signal*=10**(-3/20)/np.abs(signal).max()
        write_wave(folder/f'{name}.wav',signal)


def place_periodic(stereo,mono,offset,gain,pan):
    index=(round(offset*RATE)+np.arange(mono.size))%len(stereo)
    stereo[index,0]+=mono*(gain*math.sqrt(1-pan))
    stereo[index,1]+=mono*(gain*math.sqrt(pan))


def expedition_ambience():
    duration=48
    t=time(duration)
    envelope=.83+.15*np.sin(TAU*t/duration)+.08*np.sin(3*TAU*t/duration+.8)
    centre=(.41*band_noise(duration,38,285,777)+.10*band_noise(duration,210,1410,773))*envelope
    stereo=np.column_stack((centre+.08*band_noise(duration,143,1120,77),
                            centre+.08*band_noise(duration,150,1270,91)))
    rng=np.random.default_rng(566)
    for i in range(30):
        ice=band_noise(.16,140,2350,400+i)*decay(time(.16),.004,.037)
        place_periodic(stereo,ice,float(rng.uniform(0,duration)),.061+float(rng.uniform(0,.058)),
                       float(rng.uniform(.19,.81)))
    return stereo


def pluck(freq,tail):
    t=time(1.72)
    phase=TAU*freq*t
    notes=sum(
        gain*np.sin(phase*harmonic+harmonic*.047)*np.exp(-t/(tail/(.75+harmonic*.19)))
        for harmonic,gain in enumerate((1,.24,.16,.079,.032,.019),start=1)
    )
    return notes*np.minimum(1,t/.008)


def folk(expedition=False):
    beat=2/3 if expedition else .625
    measures=18 if expedition else 20
    duration=beat*measures*4
    t=time(duration)
    stereo=np.zeros((t.size,2))
    chords=(
        [(50,57,62),(48,55,60),(53,60,65),(45,52,57)] if expedition
        else [(50,57,62),(55,62,67),(52,59,64),(57,64,69)]
    )
    themes=(
        [[62,65,67,69],[60,64,65,67],[65,69,72,69],[64,62,60,57]] if expedition
        else [[62,66,69,74],[67,71,69,67],[64,67,71,76],[69,73,71,66]]
    )
    bell_cache={}
    rng=np.random.default_rng(428 if expedition else 222)

    def note(key,tail):
        cache_key=(key,tail)
        if cache_key not in bell_cache:
            bell_cache[cache_key]=pluck(440*2**((key-69)/12),tail)
        return bell_cache[cache_key]

    for i in range(measures):
        offset=beat*4*i
        harmony=chords[i%4]
        for j,tone in enumerate((harmony[0],harmony[2],harmony[1],harmony[2])):
            place_periodic(stereo,note(tone,.37),offset+j*beat,.25 if j==0 else .135,.34 if j%2 else .60)
        phrase=themes[i%4]
        if (i+1)%5!=0:
            for j,midi in enumerate(phrase):
                if j==3 and expedition and i%3==1:
                    continue
                if i%8==6 and j in (1,3):
                    midi+=12
                place_periodic(stereo,note(midi,.28),
                               offset+beat*(j+(.27 if j==2 else .03)),
                               .22-.035*j+float(rng.uniform(-.019,.019)),.62 if j%2 else .40)
        for j in (1,3):
            brush=band_noise(.115,300,3900,163+i*2+j)*decay(time(.115),.008,.023)
            place_periodic(stereo,brush,offset+beat*(j+.02),.032 if expedition else .050,.48)
    return stereo


def deliver_loop(ffmpeg, name, signal, level, folder, workspace):
    frames=len(signal)
    raw=workspace/f'wi-generated-{name}.wav'
    destination=folder/f'{name}.m4a'
    write_wave(raw,signal*.70/np.abs(signal).max())
    gain=level-loudness(ffmpeg,raw)
    subprocess.run([ffmpeg,'-y','-v','error','-nostdin','-i',str(raw),'-af',f'volume={gain:.5f}dB',
                    '-c:a','aac','-b:a','160k','-ar',str(RATE),'-ac','2','-movflags','+faststart',
                    str(destination)],check=True)
    decoded=subprocess.check_output([ffmpeg,'-v','error','-nostdin','-i',str(destination),
                                     '-af',f'atrim=end_sample={frames}','-f','s16le','-'])
    samples=np.frombuffer(decoded,dtype='<i2').reshape(-1,2)
    if len(samples)!=frames:
        raise ValueError(f'{name}: unexpected decoded loop sample count')
    measured=loudness(ffmpeg,destination)
    if abs(measured-level)>.35:
        raise ValueError(f'{name}: encoded level {measured:.2f} LUFS')
    edge=np.concatenate((samples[-2048:],samples[:2048])).astype(float)
    join=abs(edge[2048]-edge[2047]).max()
    if join>np.percentile(abs(np.diff(edge,axis=0)),99):
        raise ValueError(f'{name}: decoded join exceeds neighboring variation')
    print(f'{name}: {frames:,} samples per channel, {measured:.2f} LUFS, join {join:g} PCM counts.')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ffmpeg',default='ffmpeg')
    args=parser.parse_args()
    folder=ART/'Audio'
    workspace=Path(os.environ['TEMP'])
    deliver_effects(folder)
    for name,mix,level in [('amb_expedition_loop',expedition_ambience(),-22),
                           ('mus_camp_loop',folk(),-18),('mus_expedition_loop',folk(expedition=True),-18)]:
        deliver_loop(args.ffmpeg,name,mix,level,folder,workspace)


if __name__=='__main__':
    main()
