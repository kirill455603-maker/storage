"""Render four original seamless eight-bar cues and the dock ambience."""
from pathlib import Path
import numpy as np
import subprocess

rate=24000
out=Path(__file__).resolve().parents[1]/'game'
rng=np.random.default_rng(8149)

def encode(name, samples):
    x=np.tanh(samples)
    x=x*(.65/np.max(np.abs(x)))
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','f32le','-ar',str(rate),'-ac','1','-i','-','-c:a','libvorbis','-q:a','3',str(out/(name+'.ogg'))],input=x.astype('<f4').tobytes(),check=True)

def note(when,key,length,level,tone):
    t=np.arange(round(length*beat*rate))/rate
    phase=t*2*np.pi*440*(2**((key-69)/12))
    env=np.minimum(t/.014,1)*np.exp(-tone*t)*np.minimum(1,(t[-1]-t)*20)
    sound=level*env*(np.sin(phase)+.28*np.sin(phase*2)+.09*np.sin(phase*3.01))
    np.add.at(mix,(round(when*beat*rate)+np.arange(len(t)))%len(mix),sound)

pieces=[
 ('loft',78,[48,45,41,43,48,40,41,43],[0,4,7,9,7,4,2,7, 9,7,4,12,11,7,9,4],[0,.75,1.5,3]),
 ('rush',118,[38,41,43,45,38,48,43,45],[2,5,9,12,14,9,7,12, 9,5,12,9,5,7,9,2],[0,.5,1.75,2.5]),
 ('dusk',68,[45,41,48,43,38,41,40,40],[9,12,16,14,12,7,4,2, 5,9,11,7,4,2,7,9],[0,1.5,2,3.5]),
 ('parade',106,[41,43,40,45,38,43,48,48],[5,9,12,16,14,11,7,2, 4,7,12,11,9,7,5,12],[0,1,1.5,2.75])]
for name,bpm,bass,melody,rhythm in pieces:
    beat=60/bpm
    mix=np.zeros(round(32*beat*rate))
    for bar,root in enumerate(bass):
        start=bar*4
        for offset in [0,2.5]:
            note(start+offset,root,1.45,.32,3.1)
        for k,interval in enumerate([12,19,15 if root in [38,40,45] else 16,26]):
            note(start+k*.065,root+interval,3.7,.095,1.6)
        for i,offset in enumerate(rhythm):
            idx=(bar*4+i)%16
            key=60+melody[idx]
            if bar>=4 and i==2:
                key=60+melody[(idx+4)%16]
            note(start+offset,key,1.5,.20,3.3 if bpm<100 else 6)
        for j in range(8):
            t=np.arange(1728)/rate
            sound=rng.normal(size=len(t))*np.exp(-t*79)*(.032 if j%2 else .013)
            if j in [0,4]:
                sound+=.20*np.sin(2*np.pi*(104*t-395*t*t))*np.exp(-t*41)
            i=round((start+j*.5)*beat*rate)
            mix[i:i+len(t)]+=sound
    encode(name,mix)
t=np.arange(rate*6)/rate
air=np.convolve(rng.normal(size=len(t)),np.ones(180)/180,mode='same')
belt=.05*np.sin(t*2*np.pi*95)*(1+.35*np.sin(t*2*np.pi*2))
encode('conveyor',(air+belt)*np.minimum(1,30*np.minimum(t,6-t)))
