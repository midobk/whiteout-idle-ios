"""Synthesize the P0 camp audio without sample libraries."""

import argparse
import json
import math
import os
import re
import subprocess
import wave
from pathlib import Path

import numpy as np

from wi_common import ART, SOURCE

RATE = 44100
TAU = 2 * math.pi


def time(seconds):
    return np.arange(round(seconds*RATE)) / RATE


def band_noise(seconds, low, high, seed):
    signal = np.random.default_rng(seed).standard_normal(round(seconds*RATE))
    frequency = np.fft.rfftfreq(signal.size, d=1/RATE)
    upper = 1/(1+(frequency/high)**6)
    lower = np.ones_like(frequency) if not low else frequency**4/(frequency**4+low**4)
    sound = np.fft.irfft(np.fft.rfft(signal)*lower*upper,n=signal.size)
    return sound / sound.std()


def decay(t, attack, tail):
    return np.minimum(1,t/attack) * np.exp(-t/tail)


def pulse(seconds, hz, fall, tail, harmonic=0):
    t=time(seconds)
    phase=TAU*(hz*t+fall*(1-np.exp(-t/.033))*.033)
    return decay(t,.0025,tail)*(np.sin(phase)+harmonic*np.sin(phase*2.003))


def place(target, signal, offset, gain=1):
    start=round(offset*RATE)
    length=min(signal.size,target.size-start)
    target[start:start+length]+=signal[:length]*gain


def bell(notes, duration):
    output=np.zeros(round(duration*RATE))
    for i,(start,hz,volume) in enumerate(notes):
        t=time(min(.50,duration-start))
        sound=decay(t,.005,.12) * sum(weight*np.sin(TAU*hz*multiple*t)
                                     for multiple,weight in [(1,1),(2.001,.21),(3.02,.17),(5.01,.063)])
        place(output,sound,start,volume)
    return output


def snow(seed):
    t=time(.31)
    scrape=band_noise(.31,320,6800,seed)
    weight=decay(t,.028,.051)+.60*decay(np.maximum(0,t-.071),.025,.061)
    flecks=band_noise(.31,1900,11700,seed+120) * np.power((1+np.sin(TAU*(74+seed)*t))/2,5)
    return .84*scrape*weight+.15*flecks*decay(t,.006,.08)+.37*pulse(.31,107,-37,.045)


def chop(seed):
    t=time(.32)
    attack=band_noise(.32,430,7800,seed)*decay(t,.0015,.016)
    body=pulse(.32,141+4*seed,-53,.041,.27)
    fray=band_noise(.32,90,1900,seed+5)*decay(t,.004,.08)
    return .66*attack+1.28*body+.30*fray


def air(seconds, seed, total):
    t=time(seconds)
    sweep=(t/seconds)**.78
    base=band_noise(seconds,190,1700,seed)
    edge=band_noise(seconds,500,4700,seed+2)
    return (.70*base+.32*edge*(.43+sweep))*np.sin(np.pi*np.clip(sweep,0,1))**1.65*total


def growl():
    t=time(.83)
    phase=TAU*(81*t-30*t*t+3*np.sin(TAU*2.2*t)/TAU)
    voice=sum((.65/i**.74)*np.sin(i*phase+.13*i*i) for i in range(1,11))
    contour=np.sin(np.pi*np.clip(t/.83,0,1))**.63
    tremor=.67+.32*np.sin(TAU*17*t+.8*np.sin(TAU*2.5*t))
    return (voice*tremor+.32*band_noise(.83,105,630,113))*contour


def horn():
    t=time(.74)
    phase=TAU*(184*t+6*t*t+4*(1-np.exp(-t/.024))*.024)
    voice=sum(weight*np.sin(i*phase) for i,weight in [(1,1),(2,.66),(3,.55),(5,.24),(7,.095)])
    contour=np.minimum(1,t/.039)*np.exp(-np.maximum(0,t-.34)/.123)
    return voice*contour*(.93+.07*np.sin(TAU*4.7*t))+.052*band_noise(.74,350,3400,807)*contour


def sfx_assets():
    return {
        'sfx_ui_tap': pulse(.105,365,-150,.022,.46),
        **{f'sfx_step_snow_{i:02}':snow(11+i) for i in range(1,4)},
        'sfx_deliver':bell([(0,523.25,1),(.057,659.25,.82),(.116,783.99,.73)],.44),
        'sfx_fire_whoosh':air(.55,125,1),
        'sfx_pad_complete':bell([(0,392,.68),(.064,523.25,.85),(.123,659.25,.76),
                                 (.18,783.99,.88),(.182,1046.5,.52)],.71),
        **{f'sfx_chop_{i:02}':chop(i) for i in range(1,4)},
        'sfx_swing':air(.23,21,1),
        'sfx_cash_pickup':bell([(0,980,1),(.035,1470,.62),(.082,1175,.39)],.24),
        'sfx_pad_tick':pulse(.067,641,-320,.010,.48),
        'sfx_bear_growl':growl(),
        'sfx_bear_hit':pulse(.28,114,-68,.050,.37)+.49*band_noise(.28,130,1620,561)*decay(time(.28),.003,.025),
        'sfx_horn':horn(),
    }


def write_wave(destination, waveforms):
    channels=1 if waveforms.ndim==1 else waveforms.shape[1]
    data=np.round(np.clip(waveforms,-1,1)*32767).astype('<i2')
    with wave.open(str(destination),'wb') as output:
        output.setparams((channels,2,RATE,0,'NONE','not compressed'))
        output.writeframes(data.tobytes())


def write_sfx(folder):
    for name,signal in sfx_assets().items():
        fade=round(RATE*.005)
        signal[-fade:]*=np.linspace(1,0,fade)
        signal*=10**(-3/20)/np.abs(signal).max()
        write_wave(folder/f'{name}.wav',signal)


def periodic_ambience(seconds):
    t=time(seconds)
    mid=.43*band_noise(seconds,50,320,187)+.065*band_noise(seconds,180,1800,73)
    air=mid*(.75+.23*np.sin(TAU*t/seconds)+.095*np.cos(3*TAU*t/seconds+.6))
    stereo=np.column_stack((air+.070*band_noise(seconds,150,2100,33),
                            air+.070*band_noise(seconds,150,2100,39)))
    rng=np.random.default_rng(312)
    for i in range(285):
        dt=float(rng.uniform(.008,.026))
        crackle=band_noise(dt,416,6400,10000+i)*decay(time(dt),.001,.0035)
        index=(rng.integers(0,t.size)+np.arange(crackle.size)) % t.size
        pan=float(rng.uniform(.25,.75))
        volume=float(rng.uniform(.035,.22))**.71
        stereo[index,0]+=volume*math.sqrt(1-pan)*crackle
        stereo[index,1]+=volume*math.sqrt(pan)*crackle
    return stereo*.70/np.abs(stereo).max()


def loudness(ffmpeg, path):
    result=subprocess.run([ffmpeg,'-hide_banner','-nostdin','-i',str(path),'-af',
                           'loudnorm=I=-22:TP=-2:LRA=7:print_format=json','-f','null','-'],
                          capture_output=True,text=True,check=True)
    measurements=re.findall(r'[{][^{}]*"input_i"[^{}]*[}]',result.stderr,re.S)
    if not measurements:
        raise ValueError('ffmpeg did not return a loudness measurement')
    metrics=json.loads(measurements[-1])
    return float(metrics['input_i'])


def write_ambience(ffmpeg, folder, workspace):
    frames=48*RATE
    working=workspace/'wi-camp-cyclic-source.wav'
    destination=folder/'amb_camp_loop.m4a'
    write_wave(working,periodic_ambience(48))
    gain=-22-loudness(ffmpeg,working)
    subprocess.run([ffmpeg,'-y','-v','error','-nostdin','-i',str(working),
                    '-af',f'volume={gain:.5f}dB','-c:a','aac','-b:a','160k',
                    '-ar',str(RATE),'-ac','2','-movflags','+faststart',str(destination)],check=True)
    decoded=subprocess.run([ffmpeg,'-v','error','-nostdin','-i',str(destination),
                            '-af',f'atrim=end_sample={frames}','-f','s16le','-'],
                           capture_output=True,check=True).stdout
    samples=np.frombuffer(decoded,dtype='<i2').reshape(-1,2)
    if len(samples)!=frames:
        raise ValueError(f'unexpected decoded loop length {len(samples)}')
    seam=np.abs(samples[0].astype(float)-samples[-1]).max()
    edge=np.concatenate((samples[-2048:],samples[:2048])).astype(float)
    if seam>np.percentile(np.abs(np.diff(edge,axis=0)),99):
        raise ValueError(f'loop jump exceeds neighboring waveform variation: {seam}')
    preview=SOURCE/'reference'/'previews'/'amb_camp_loop_3x.flac'
    preview.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run([ffmpeg,'-y','-v','error','-f','s16le','-ar',str(RATE),'-ac','2','-i','-',
                    '-c:a','flac','-compression_level','8',str(preview)],
                   input=samples.tobytes()*3,check=True)
    measured=loudness(ffmpeg,destination)
    if abs(measured+22)>.30:
        raise ValueError(f'encoded ambience measured {measured:.2f} LUFS')
    print(f'Ambience: {frames:,} frames, {measured:.2f} LUFS, loop step {seam:g} PCM counts.')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ffmpeg',default='ffmpeg')
    args=parser.parse_args()
    path=ART/'Audio'
    write_sfx(path)
    write_ambience(args.ffmpeg,path,Path(os.environ['TEMP']))


if __name__=='__main__':
    main()
