"""Rebuild the five original Iron Winter loops. Requires NumPy, SciPy and FFmpeg.
Run from anywhere: python tools/render_winter_score.py --out path/to/masters
Masters and the listening reel stay outside the game. Only Vorbis loops ship.
"""
import argparse
import json
import subprocess
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 32000
TAU = 2*np.pi
DEST = Path(__file__).resolve().parents[1]/'art'/'70_audio'/'winter_score'
BOW = [1,.72,.48,.34,.28,.30,.23,.18,.15,.13,.12,.14,.095,.091,.08,.078,.06,.058,.05,.05,.04]
BRASS = [1,.95,.63,.52,.31,.22,.19,.16,.1,.08,.063,.03]
VOICE = [.92,.66,.54,.50,.42,.24,.2,.13,.12,.061,.035,.02,.015,.012]
WOOD = [1,.24,.49,.13,.17,.07,.074,.03,.015]
SOFT = [1,.55,.34,.18,.09,.076,.04,.029,.023,.02]
TIMBRE = {
    'cello': (BOW, [.18,.68,1.15,.55,.29,.23,.11], .166, .36, 9),
    'strings': (BOW,[.24,.67,.89,.83,.74,.52,.26], .24, .57, 14),
    'horn': (BRASS,[.52,.72,1.05,1.03,.75,.36,.06], .136, .46, 8),
    'choir': (VOICE,[.17,.5,1.38,1.7,.27,.15,.02], .45, .88, 18),
    'bass': (SOFT,[.96,.83,.59,.36,.08,.04,.02], .17, .32, 9),
    'reed': (WOOD,[.14,.45,.9,1,.72,.43,.11], .14, .33, 4),
    'short': (BOW,[.37,.6,.84,.80,.54,.34,.16], .03, .155, 10),
    'muted': (SOFT,[.6,.85,.95,.67,.36,.25,.04], .014, .28, 3),
    'felt': (SOFT,[.58,.85,.91,.84,.48,.34,.1], .011, .5, 3),
}
BANDS = [50,135,310,640,1200,2700,5200]
# Concert D group; the same D–Eb–A–F family appears in five different lights.
HARMONY = {
    'd':(38,45,50,53,57,62,65,69,74),
    'd9':(38,45,50,53,57,64,65,69,76),
    'e':(39,46,51,55,58,63,67,70,75),
    'b':(34,41,46,50,53,58,62,65,70),
    'b9':(34,41,46,50,53,60,62,65,72),
    'g':(31,38,43,46,50,55,58,62,67),
    'g6':(31,38,43,46,50,55,58,64,67),
    'a':(33,40,45,49,52,57,61,64,69),
    'as':(33,40,45,50,52,57,62,64,69),
    'f':(29,36,41,45,48,53,57,60,65),
    'c':(36,43,48,52,55,60,64,67,72),
    'fd':(33,41,45,48,53,57,60,65,69),
    'ed':(38,46,51,55,58,63,67,70,75),
}

def filter_at(x, cutoff, btype='lowpass'):
    return signal.sosfilt(signal.butter(2, cutoff, btype=btype, fs=SR, output='sos'), x, axis=0).astype('f')

def norm(x):
    return (x / max(float(np.mean(x*x))**.5, .000001)).astype('f')

def bank(kind, note, channel):
    # A small, deterministic instrumental sample bank: continuous bands of
    # detuned players around each harmonic, shaped by body resonances.
    key = kind, note, channel
    if key not in BANK:
        harmonics, gains, _, _, width = TIMBRE[kind]
        rng = np.random.default_rng(345 + list(TIMBRE).index(kind)*979+note*2+channel)
        n = 1<<17
        f0 = 440*2**((note-69)/12)
        spectrum = np.zeros(n//2+1,complex)
        for k,amp in enumerate(harmonics,1):
            hz = f0*k*(1+(.000051 if kind=='felt' else .000006)*k*k)
            if hz > 8000: break
            mu = n * hz/SR
            sigma = max(1,mu*width/1700 + .75)
            bins = np.arange(max(1,int(mu-3*sigma)),int(mu+3*sigma+1))
            bell = np.exp(-.5*((bins-mu)/sigma)**2)
            power = amp * np.interp(hz,BANDS,gains) / np.sqrt(sigma)
            phases = rng.uniform(0,TAU,len(bins))
            spectrum[bins] += power*bell*np.exp(1j*phases)
        BANK[key] = norm(np.fft.irfft(spectrum))
    return BANK[key]

BANK = {}
class Session:
    def __init__(self,index,bpm,meter,progression):
        self.rng = np.random.default_rng(index*324267)
        self.sec = 60/bpm
        self.meter = meter
        self.chords = [HARMONY[k] for k in progression.split()]
        self.n = round(self.sec*meter*len(self.chords)*SR)
        self.mix = np.zeros((self.n,2),'f')
        self.events = 0

    def lay(self,pos,wave,pan,gain):
        i = round(pos*self.sec*SR + SR*self.rng.uniform(-.018,.018))%self.n
        stereo = np.asarray(wave,dtype='f')
        if stereo.ndim==1: stereo=stereo[:,None]
        stereo=stereo*(np.sqrt([1-pan,1+pan])*gain).astype('f')
        nn=min(self.n-i,len(wave))
        self.mix[i:i+nn]+=stereo[:nn]
        self.mix[:len(wave)-nn]+=stereo[nn:]
        self.events += 1

    def play(self,instrument,pitch,on,length,amplitude,pan=0):
        dur = length*self.sec
        _,_,attack,release,_ = TIMBRE[instrument]
        attack = min(dur*.38,attack)*self.rng.uniform(.8,1.2)
        n = round((dur+release)*SR)
        t = np.arange(n,dtype='f')/SR
        env = np.sin(1.57*np.clip(t/attack,0,1))**1.45 * np.cos(1.57*np.clip((t-dur)/release,0,1))**2
        amount = self.rng.uniform(.91,1.06)
        phase = self.rng.uniform(0,TAU)
        if instrument in ('muted','felt','short'):
            env *= np.exp(-t*{'felt':1.48,'muted':4.1,'short':3.0}[instrument])
        else:
            env *= .76+.23*np.sin(np.minimum(1,t/dur)*np.pi)+.05*np.sin(6.2*t+phase)
            if instrument=='horn':
                env *= 1+.26*np.sin(np.minimum(1,t/dur)*np.pi)
        if instrument in ('felt','muted','bass'):
            # Lower and plucked notes are tighter in the stereo field.
            x = bank(instrument,pitch,0)
            shift = self.rng.integers(0,len(x))
            raw = np.take(x,np.arange(n)+shift,mode='wrap')[:,None]
        else:
            raw = np.empty((n,2),'f')
            for c in range(2):
                x = bank(instrument,pitch,c)
                # Slight section vibrato and breath; the cycle seldom repeats inside a note.
                vib = (1.1 if instrument in ('strings','reed') else .48) * np.sin(phase+t*(31+c*.7)) * np.minimum(1,t/.55)
                idx = self.rng.integers(0,len(x))+np.arange(n,dtype='f')+vib+1.9*np.sin(phase+t*3)
                lo=idx.astype('i')
                frac=idx-lo
                raw[:,c] = x[lo%len(x)]*(1-frac)+x[(lo+1)%len(x)]*frac
        if instrument in ('strings','short','cello','reed'):
            bow = filter_at(self.rng.normal(size=n).astype('f'),[760,3300],'bandpass')
            raw = raw+bow[:,None]*(.026+.11*np.exp(-26*t[:,None]))
        if instrument=='felt':
            raw += (.26*np.sin(TAU*440*2**((pitch-69)/12)*t)*np.exp(-t*2.8))[:,None]
        self.lay(on,raw*env[:,None],pan,amount*amplitude)

    def melody(self,kind,score,vol,pan=0,offset=0,octave=0):
        # Each list is written as (beat in phrase, MIDI note, written duration).
        for pos,n,d in score:
            self.play(kind,n+octave,offset+pos,d,vol*(.92 if d<1 else 1),pan)

    def drum(self,on,level,pitch=57):
        t=np.arange(round(1.7*SR),dtype='f')/SR
        hit=(1-np.exp(-125*t))*np.exp(-3.9*t)
        skin=np.sin(TAU*(pitch*t+1.86*(1-np.exp(-15*t))))+.66*np.sin(TAU*(1.52*pitch*t+.2))
        grain=filter_at(self.rng.normal(size=len(t)).astype('f'),[70,650],'bandpass')
        skin+=np.exp(-11*t)*grain*2+.35*np.sin(TAU*2.35*pitch*t)*np.exp(-2.5*t)
        self.lay(on,skin*hit,0,level*2)
    def roll(self,on,length,level):
        n=round(self.sec*length*SR)
        t=np.linspace(0,1,n,dtype='f')
        wave=filter_at(self.rng.normal(size=(n,2)).astype('f'),[155,1100],'bandpass')
        body = t**2 * np.sin((t**8)*1.57+1.57)**2
        self.lay(on,norm(wave)*body[:,None],-.12,level)

    def render(self,key):
        # Circular send, not a cut-off reverb tail. The end of every phrase
        # carries on behind the opening notes of the next pass.
        mix=self.mix
        t=np.arange(SR*3,dtype='f')/SR
        for i in range(2):
            impulse = filter_at(self.rng.normal(size=len(t)).astype('f'),[120,4300],'bandpass')
            impulse *= np.exp(-2.5*t)*np.minimum(1,np.maximum(0,t-.031)*35)
            impulse /= np.linalg.norm(impulse)
            inp = self.mix[:,i]*.58 + self.mix[:,1-i]*.42
            wet=signal.fftconvolve(inp,impulse)
            wet[:len(t)-1]+=wet[self.n:]
            mix[:,i]+=wet[:self.n]*.65 + np.roll(inp,round((.088+i*.024)*SR))*.17
        mix = filter_at(filter_at(np.concatenate((mix[-SR:],mix)),34,'highpass'),8050)[SR:]
        mix=norm(mix)*.122
        mix=np.tanh(mix*1.18)
        edge = int(.006*SR)
        fade = np.sin(np.linspace(0,np.pi/2,edge))**2
        mix[:edge]*=fade[:,None]; mix[-edge:]*=fade[::-1,None]
        wav = OUT/(key+'.wav')
        wavfile.write(wav,SR,(mix*32765).astype('<i2'))
        dest = DEST/(key+'.ogg')
        ff('-i',wav,'-c:a','libvorbis','-q:a','4','-metadata','title='+key.replace('_',' '),dest)
        return measure(dest,self.events)

def ff(*args):
    return subprocess.run(['ffmpeg','-hide_banner','-nostdin','-y',*map(str,args)],stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True)

def measure(path,events):
    data=np.frombuffer(ff('-i',path,'-ar',SR,'-ac',2,'-f','f32le','pipe:1').stdout,'<f4').reshape(-1,2)
    report=ff('-i',path,'-af','loudnorm=print_format=json','-f','null','-').stderr.decode('utf8','ignore')
    levels=json.loads(report[report.rindex('{'):report.rindex('}')+1])
    stats={'seconds':round(len(data)/SR,3),'bytes':path.stat().st_size,'events':events,
           'peak_dBTP':float(levels['input_tp']),'LUFS':float(levels['input_i']),
           'edge_delta':round(float(np.max(abs(data[0]-data[-1]))),6)}
    print(path.name,stats,flush=True)
    return stats

def rail():
    # Processional in four, two distinct eight-bar statements and a countermarch.
    s=Session(1,74,4,'d ed b g d f c as d b f c g e as a b c d g b g6 as a')
    first=[(0,50,2.45),(2.5,51,.55),(3.2,57,1.7),(5.15,55,1.6),(7,53,2),
           (9.1,50,1.8),(11,46,.7),(12,50,1.6),(13.7,55,1.45),(15.35,53,.56),
           (16,57,2.45),(18.5,62,2.4),(21,60,1.33),(22.5,57,1.31),(24,55,2.5),
           (26.6,52,1.26),(28,50,1.83),(30,52,1.5)]
    second=[(0,57,1.8),(2,62,2.4),(4.7,65,1.1),(6,62,1.5),(7.55,60,2.8),
            (10.45,57,1.3),(12,55,2.8),(15,52,.85),(16,50,1.6),(17.8,55,2.43),
            (20.4,58,1.1),(21.65,63,1.95),(23.82,62,2.8),(27,57,.8),(28,61,1.5),(30,57,1.4)]
    last=[(0,53,1.65),(1.85,58,2),(4,60,1.95),(6,64,1.35),(7.4,65,3.3),(11,62,3),
          (14.25,58,1.25),(16,57,2.73),(19,53,.82),(20,55,1.3),(21.4,58,2.55),
          (24,57,3.18),(27.4,52,2.15),(30,49,1.7)]
    s.melody('cello',first,.92,.14)
    s.melody('horn',second,.96,-.12,32)
    s.melody('strings',second,.53,-.44,32,12)
    s.melody('horn',last,1.1,-.08,64)
    s.melody('strings',last,.57,-.2,64,12)
    for i,c in enumerate(s.chords):
        t=i*4
        lift=[.65,.66,.53,.62,.8,.75,.75,.9,1,.8,.85,1,1,.95,1,1,1.17,1.07,1.15,1.12,1,.93,.8,.7][i]
        s.play('bass',c[0],t,3.87,.83*lift)
        s.play('strings',c[3],t+.04,3.89,.49*lift,.35)
        s.play('strings',c[4],t+.28,3.67,.41*lift,-.46)
        if i%2==0 or 7<=i<22:
            s.drum(t,1.13*lift,49+3*(i%3))
        if 7<=i<22:
            for j,n in enumerate([2,1,4,2,3,1,4,1]):
                if j==6 and i%4==3:continue
                s.play('short',c[n],t+j/2,.41,(.39 if j in [0,3,6] else .21)*lift,.25)
            s.drum(t+2.5,.58*lift,72)
        if 14<=i<22:
            s.play('choir',c[6],t,3.6,.45*lift,.13)
        if i%4==3:
            s.roll(t+.5,3.66,.31*lift)
        if i<7:
            s.play('felt',c[5],t+2,.95,.32,-.56)
    return s

def room():
    # 602, a hand-wound instrument. The signal theme narrows to a lullaby.
    s=Session(2,63,3,'d b f c g d b a d fd b f g b as a b9 g d c b g as a')
    a=[(0,62,1.4),(1.55,69,1.3),(3,65,1.23),(4.42,62,1.36),(6,60,1.7),
       (8,57,1.1),(9.25,55,2.1),(11.7,58,1.3),(13.3,55,1.6),(15.25,57,1.43),
       (17.25,53,.7),(18,50,2.66),(21.3,52,1.7)]
    b=[(0,50,2.4),(2.6,53,1.42),(4.3,57,1.43),(6,58,1.38),(7.49,62,1.6),
       (9.1,60,2.4),(12,58,1.78),(14,55,.94),(15,53,2.64),(18,50,2.88),(21,49,2.5)]
    s.melody('felt',a,1.18,-.24)
    s.melody('cello',b,.65,.25,24)
    s.melody('felt',b,.89,-.22,24,12)
    s.melody('reed',[(0,65,2.82),(3,62,2.16),(5.5,57,2.5),(8.8,55,2.5),
                     (12,53,1.4),(13.6,50,1.4),(15.15,55,2.36),(18,52,2.65),(21,49,1.96)],.62,.1,48)
    for i,c in enumerate(s.chords):
        t=3*i
        s.play('strings',c[2],t-.08,2.9,.29,.4)
        if i%8<6:s.play('strings',c[3],t+.18,2.88,.21,-.46)
        s.play('muted',c[1],t,1.55,.79,.03)
        if i%4!=3:
            s.play('felt',c[4],t+1,.95,.44,-.24)
            s.play('felt',c[5],t+2,.8,.34,-.25)
        if i>=8 and i<20:s.play('bass',c[0],t,2.8,.32)
        if 16<=i<22:s.play('felt',c[7],t+1.5,1.7,.35,-.1)
    return s

def wires():
    # Long, asymmetric absences: leave foreground transients to the environment.
    s=Session(3,55,4,'d ed d d9 g e g6 a d b g ed d e as a')
    s.melody('cello',[(.2,50,3.5),(4.5,51,2.1),(7.1,45,3.63),(14,52,1.55),(16,50,4.8),
                      (22.6,51,2.1),(25.2,46,1.9),(28,49,3.6),(33.2,53,2.4),(36,50,2.91),
                      (40,46,2),(42.5,43,3.5),(47.1,46,1.7),(49.32,45,2.7),(55,46,1.1),(60.2,49,2.6)],.54,.08)
    for i,c in enumerate(s.chords):
        t=i*4
        s.play('bass',c[0],t,3.96,.68)
        s.play('strings',c[1],t+.13,3.5,.49,-.37)
        if i%4 in [0,1,3]:s.play('strings',c[4],t+.4,3.36,.25,.35)
        if i in [0,3,7,10,13]:
            s.play('felt',c[6]+12,t+1.35,2.7,.14,.12)
        if 6<=i<13:s.play('choir',c[5],t+.16,3.3,.14,-.38)
        if i in [3,7,12]:s.roll(t,3.8,.11)
    return s

def crossing():
    # Five-beat bar (3+2), entirely distinct from the game's positional heart rhythm.
    s=Session(4,112,5,'d ed d b g e as a d b c e d b g6 a')
    s.melody('horn',[(0,50,4.5),(5,51,2.59),(8,57,3.6),(12,53,2.52),(15,50,4.65),
                     (20,46,4.58),(25,51,4.57),(30,50,3.63),(34,49,4.7),
                     (40,45,2.73),(43,50,2.66),(46,53,3.7),(50,52,3.68),(54,55,1.55),
                     (56,58,3.47),(60,57,3.9),(65,53,4.2),(70,50,2.78),(73,52,3.55),(77,49,2.44)],.86,-.08)
    for i,c in enumerate(s.chords):
        t=i*5
        s.play('bass',c[0],t,4.83,.72)
        s.play('strings',c[3],t,4.76,.49,.4)
        s.play('strings',c[5],t,4.74,.32,-.36)
        for j,n in enumerate([1,2,1,3,1,4,2,1,3,1]):
            s.play('short',c[n],t+j*.5,.4,.59 if j in [0,3,6] else .31,.22)
        if i%2==0:s.drum(t,.78,55)
        if i>=7:
            s.play('strings',c[7],t+.5,4.3,.24,-.28)
            if i%2==1:s.drum(t+3,.53,69)
        if i%4==3:s.roll(t+1,4,.23)
    return s

def home():
    # The original interval turned toward relative major; not a triumphal fanfare.
    s=Session(5,70,4,'f c b d f g b as b c d f b g6 as a')
    tune=[(0,53,1.78),(2,57,1.55),(3.8,60,2.92),(7,64,1.27),(8.4,62,2.56),(11,58,1.48),
          (12.6,57,2.64),(16,53,1.5),(17.6,57,1.8),(19.7,58,2.18),(22,55,1.82),(24,53,2.8),
          (27,50,2.65),(30,52,1.58)]
    reply=[(0,58,3.37),(3.76,60,1.67),(5.8,64,1.92),(8,65,3.73),(12,60,3.43),
           (15.8,58,1.9),(18,53,1.62),(20,55,2.65),(23,58,1.45),(24.7,57,2.91),
           (28,52,1.55),(30,49,1.82)]
    s.melody('cello',tune,.85,.17)
    s.melody('strings',reply,.72,-.32,32,12)
    s.melody('horn',reply,.85,.08,32)
    for i,c in enumerate(s.chords):
        t=i*4
        s.play('bass',c[0],t,3.88,.54)
        s.play('strings',c[2],t,3.91,.42,-.32)
        s.play('strings',c[3],t+.22,3.66,.32,.36)
        if i>=4:s.play('choir',c[4],t+.14,3.46,.44,.24)
        for j,n in enumerate([2,4,5,6]):
            s.play('felt',c[n],t+j*.92,.96,.48 if i<8 or i>13 else .21,-.31)
        if i in [7,11]:s.roll(t+1,3.1,.24)
        if i in [8,10,12]:s.drum(t,.77)
    return s

TAKES=[('northbound',rail,33.1,13),('room_602',room,1.0,9),('black_wires',wires,2.0,8),('crossing',crossing,17.8,11),('return',home,27.2,12)]
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,required=True)
    OUT=parser.parse_args().out
    OUT.mkdir(parents=True,exist_ok=True)
    DEST.mkdir(parents=True,exist_ok=True)
    levels={}
    reel=[]
    for key,part,start,secs in TAKES:
        levels[key]=part().render(key)
        BANK.clear()
        x=wavfile.read(OUT/(key+'.wav'))[1][round(start*SR):round((start+secs)*SR)].astype('f')
        a=int(SR*.75)
        x[:a]*=np.linspace(0,1,a)[:,None]
        x[-a:]*=np.linspace(1,0,a)[:,None]
        if reel:reel[-1][-a:]+=x[:a]
        reel.append(x[a:] if len(reel) else x)
    master=np.concatenate(reel)
    master*=27700/np.max(abs(master))
    wavfile.write(OUT/'suite.wav',SR,master.astype('<i2'))
    mp3=OUT/'Iron-Winter-Northbound.mp3'
    ff('-i',OUT/'suite.wav','-c:a','libmp3lame','-b:a','160k','-metadata','title=Northbound | Iron Winter',mp3)
    levels['suite']=measure(mp3,sum(v['events'] for v in levels.values()))
    (OUT/'report.json').write_text(json.dumps(levels,indent=2))
