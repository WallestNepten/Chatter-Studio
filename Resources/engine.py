import json,sys,tempfile,shutil,subprocess,wave,re,imageio_ffmpeg,time,resource,hashlib
from pathlib import Path
import os
if "STUDIO_ROOT" not in os.environ:
    raise SystemExit("STUDIO_ROOT is not set.")  # never fall back to a default data folder
ROOT=Path(os.environ["STUDIO_ROOT"])
VOICES=ROOT/"voices"
CACHE=Path(sys.argv[1])
warnings=[]
MODEL = "mlx-community/chatterbox-5bit"

def write_perf(stage, **values):
    """Write last-known metrics for the optional performance panel."""
    data = {"stage": stage, "model": MODEL, "backend": "MLX"}
    try:
        import mlx.core as mx
        data["device"] = str(mx.default_device())
    except Exception:
        data["device"] = "MLX device unavailable"
    data.update(values)
    data["rssBytes"] = int(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
    try:
        (CACHE / "performance.json").write_text(json.dumps(data), encoding="utf-8")
    except OSError:
        pass

def check_stop():
    if (CACHE/'stop').exists():
        raise SystemExit(20)

def generate_raw(text, voice, speed, expression, cfg, temperature, repetition=1.2, top_p=1.0, min_p=0.05):
    check_stop()
    folder = Path(tempfile.mkdtemp(prefix="work_", dir=CACHE))
    options=dict(text=text,model=MODEL,exaggeration=expression,cfg_weight=cfg,
                 repetition_penalty=repetition,top_p=top_p,min_p=min_p,
                 temperature=temperature,output_path=str(folder),file_prefix="narration",
                 join_audio=True,audio_format="wav",verbose=False)
    if voice != "Default voice":
        reference = VOICES / f"{voice}.wav"
        if not reference.exists():
            raise ValueError("Voice recording not found.")
        options["ref_audio"]=str(reference)
    with subprocess.Popen([sys.executable,str(Path(__file__).with_name('worker.py'))],
                          stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE) as proc:
        data=json.dumps(options).encode()
        while True:
            if (CACHE/'stop').exists():
                proc.terminate()
                try: proc.wait(timeout=2)
                except subprocess.TimeoutExpired: proc.kill();proc.wait()
                raise SystemExit(20)
            try:
                _,errors=proc.communicate(data,timeout=.15)
                break
            except subprocess.TimeoutExpired:
                data=None
    check_stop()
    files=sorted(folder.glob("*.wav"))
    if proc.returncode or not files:
        raise ValueError(errors.decode(errors="replace")[-1200:] or "No audio generated.")
    return str(files[0])

TEST = """Hello, world. My name is Artie.
Wait... did you hear that?
Oh my goodness! It actually worked!
"I can't believe it," Daisy whispered. "Are you absolutely sure?"
For a moment, everything was silent. The rain tapped gently against the window, and the smell of freshly brewed coffee filled the room.
"No, no, no! Don't touch that!"
Well... perhaps we should start again.
At precisely 7:45 in the morning, the temperature was 32 degrees Fahrenheit.
Was this the beginning of something extraordinary, or simply another Tuesday?
Only time would tell."""

def adjust_audio(path, rate):
    if abs(rate - 1.0) < 0.001:
        return path
    dest = Path(path).with_name("adjusted.wav")
    factors = []
    while rate < 0.5:
        factors.append(0.5)
        rate /= 0.5
    factors.append(rate)
    filters = ",".join(
        f"atempo={v}" for v in factors
    )
    subprocess.run([
        imageio_ffmpeg.get_ffmpeg_exe(),
        "-y", "-i", str(path),
        "-af", filters, str(dest)
    ], check=True, capture_output=True)
    return str(dest)

def generate_internal(text, voice, speed, expression,
             cfg, temperature, rate,
             comma, sentence, paragraph,
             progress=None):
    if not text.strip():
        raise ValueError("Enter some text first.")

    audio = generate_raw(text, voice, speed, expression, cfg, temperature)
    audio = adjust_audio(audio, rate)
    if not any((comma, sentence, paragraph)):
        return audio
    return add_pauses(audio, text, comma, sentence, paragraph)


def pause_targets(text, comma, sentence, paragraph):
    # Keep disabled boundaries as anchors so other sliders stay independent.
    text = text.strip()
    total = len(re.sub(r"\s+", "", text))
    count = start = 0
    for gap in re.finditer(r"\s+", text):
        phrase = text[start:gap.start()].rstrip("\"'”’)]}")
        count += gap.start() - start
        start = gap.end()
        if "\n" in gap.group() or "\r" in gap.group():
            delay = paragraph
        elif phrase.endswith(","):
            delay = comma
        elif phrase.endswith((".", "!", "?", "…")):
            delay = sentence
        else:
            continue
        yield count / total, delay


def add_pauses(audio, text, comma, sentence, paragraph):
    import numpy as np

    targets = list(pause_targets(text, comma, sentence, paragraph))
    if not any(delay for _, delay in targets):
        return audio
    with wave.open(str(audio), "rb") as src:
        params = src.getparams()
        data = src.readframes(params.nframes)
    if params.sampwidth != 2:
        raise ValueError("Pause processing requires 16-bit PCM audio.")

    # Chatterbox supplies no word timestamps. Estimate position by text
    # length, then prefer longer quiet runs near each expected boundary.
    hop = max(1, round(params.framerate * .01))
    width = hop * params.nchannels
    samples = np.frombuffer(data, dtype="<i2")
    blocks = samples[:samples.size // width * width].reshape(-1, width)
    events = []
    if len(blocks):
        rms = np.sqrt(np.mean(blocks.astype(float) ** 2, axis=1))
        quiet = rms <= np.percentile(rms, 95) * .02
        edges = np.flatnonzero(np.diff(np.r_[False, quiet, False]))
        runs = [(a, b) for a, b in edges.reshape(-1, 2)
                if a and b < len(rms) and b - a >= 8]
        active = np.flatnonzero(~quiet)
        if active.size:
            first, last = active[0], active[-1]
            expected = [first + f * (last - first) for f, _ in targets]
            for i, (_, delay) in enumerate(targets):
                if not delay:
                    continue
                center = expected[i]
                left = (expected[i-1] + center)/2 if i else first
                right = (expected[i+1] + center)/2 if i+1 < len(expected) else last
                radius = min(120, max(25, (last-first)*.09))
                options = [(min(b-a, 50) - .35*abs((a+b)/2-center), a, b)
                           for a, b in runs if left <= (a+b)/2 < right
                           and abs((a+b)/2-center) <= radius]
                if options:
                    _, a, b = max(options)
                    # Pick a low-amplitude splice away from speech edges.
                    segment = blocks[a+2:b-2].reshape(-1, params.nchannels)
                    level = np.max(np.abs(segment.astype(float)), axis=1)
                    frame = (a+2)*hop + 1 + np.argmin(level[:-1]+level[1:])
                    events.append((frame, round(params.framerate * delay / 1000)))

    if len(events) < sum(bool(delay) for _, delay in targets):
        warnings.append("Some pauses were skipped because no nearby quiet gap was found.")
    if not events:
        return audio
    dest = Path(audio).with_name("paused.wav")
    stride = params.nchannels * params.sampwidth
    with wave.open(str(dest), "wb") as out:
        out.setparams(params)
        offset = 0
        for frame, length in events:
            out.writeframesraw(data[offset:frame*stride])
            out.writeframesraw(bytes(length*stride))
            offset = frame*stride
        out.writeframes(data[offset:])
    return str(dest)



def passages(text):
    words=list(re.finditer(r'\S+',text))
    if not words:
        raise ValueError("Enter some text first.")
    # Minimize cuts inside sentences, while keeping the last passage substantial.
    n=len(words)
    best=[(float("inf"),None)]*n+[(0,None)]
    for i in range(n-1,-1,-1):
        for j in range(i+1,min(n,i+58)+1):
            size=words[j-1].end()-words[i].start()
            if size>380 and j>i+1: break
            if size>380: raise ValueError("Check manuscript for a word longer than 380 characters.")
            end=words[j-1].group().rstrip('”"’\')]}')
            space=text[words[j-1].end():words[j].start()] if j<n else ''
            boundary=0 if j==n or '\n' in space else 1 if end.endswith(('.','?','!','…')) else 7 if end.endswith((',',':',';','—')) else 14
            if end.lower() in ('mr.','mrs.','dr.','ms.','prof.','st.'): boundary+=20
            score=best[j][0]+6+boundary+((j-i-48)/22)**2+max(0,18-(j-i))*2
            if score<best[i][0]: best[i]=(score,j)
    i=0
    while i<n:
        j=best[i][1]
        yield text[words[i].start():words[j-1].end()],text[words[j-1].end():words[j].start()] if j<n else ''
        i=j

def render(text, settings, out, depth=0):
    voice,speed,expr,cfg,temp,rate,comma,sentence,paragraph,*advanced=settings
    raw=generate_raw(text,voice,speed,expr,cfg,temp,*advanced)
    with wave.open(raw) as src:
        duration=src.getnframes()/src.getframerate()
    if duration>=39:
        # Retry likely token-limit hits instead of accepting a cut-off take.
        gaps=list(re.finditer(r'\s+',text))
        if depth>=4 or len(gaps)<3:
            raise ValueError("A passage reached the voice duration limit. Check for unusual text.")
        gap=min(gaps,key=lambda g:abs(g.start()-len(text)/2)+(0 if text[g.start()-1] in '.?!,' else len(text)*.12))
        render(text[:gap.start()],settings,out,depth+1)
        join_gap(out,text[:gap.start()],gap.group(),settings)
        render(text[gap.end():],settings,out,depth+1)
        return
    path=adjust_audio(raw,rate)
    if comma or sentence or paragraph:
        path=add_pauses(path,text,comma,sentence,paragraph)
    with wave.open(path) as src:
        if not out.getnframes(): out.setparams(src.getparams())
        elif src.getparams()[:3]!=out.getparams()[:3]: raise ValueError("Audio formats differ.")
        out.writeframesraw(src.readframes(src.getnframes()))
    shutil.rmtree(Path(raw).parent)

def gap_delay(chunk,space,settings):
    """Milliseconds of silence for the join after `chunk`, from the punctuation and the whitespace that follows."""
    comma,sentence,paragraph=settings[6:9]
    end=chunk.rstrip('”"’\')]}')
    return paragraph if '\n' in space else sentence if end.endswith(('.','!','?','…')) else comma if end.endswith(',') else 0

def write_silence(out,ms):
    out.writeframesraw(bytes(round(out.getframerate()*ms/1000)*out.getsampwidth()*out.getnchannels()))

def join_gap(out,chunk,space,settings):
    write_silence(out,gap_delay(chunk,space,settings))

BREAK=object()   # marks a pause between two clips (chapter or scene break), not text

def pause_break(span):
    kind=span.get("break")
    if kind not in ("scene","chapter","title"):
        raise ValueError("Invalid pause marker.")
    try:
        ms=float(span.get("ms",0))
    except (TypeError,ValueError):
        ms=0.0
    return kind,max(0.0,min(10000.0,ms))

def voice_parts(text, settings):
    if not isinstance(text,list):
        for chunk,space in passages(TEST if text is None else text):
            yield chunk,space,settings
        return
    # Preserve the original text and coalesce adjacent spans using the same voice.
    groups=[]
    for span in text:
        if "break" in span:
            kind,ms=pause_break(span)
            groups.append([BREAK,kind,ms])
            continue
        name=span["voice"]
        if name!="Default voice" and (Path(name).name!=name or not name):
            raise ValueError("Invalid voice.")
        phrase=span["text"]
        if groups and groups[-1][0] is not BREAK and name==groups[-1][0]:
            groups[-1][1]+=phrase
        else:
            groups.append([name,phrase])
    groups=[g for g in groups if g[0] is BREAK or g[1].strip()]
    if not any(g[0] is not BREAK for g in groups): raise ValueError("No text selected.")
    for i,g in enumerate(groups):
        if g[0] is BREAK:
            yield None,g[1],g[2]   # (no text, kind, milliseconds)
            continue
        name,phrase=g
        gap=""
        if i+1<len(groups) and groups[i+1][0] is not BREAK:
            following=groups[i+1][1]
            gap=phrase[len(phrase.rstrip()):]+following[:len(following)-len(following.lstrip())] or " "
        for chunk,space in passages(phrase):
            yield chunk,space or gap,[name,*settings[1:]]


# ---- Stage 5: saved per-passage audio, run records and the plan check -------------------------------------
# With STUDIO_AUDIO_DIR set (full narration only), every spoken passage is kept as its own WAV file named after
# a fingerprint (key) of everything that decides how it sounds. A passage whose file is already there and intact
# is reused, so a stopped or crashed run resumes where it stopped, and unchanged passages are never re-rendered.
ENGINE_REV="5"
STORE_FILE=re.compile(r"^[0-9a-f]{32}\.(wav|json|wav\.part|json\.part)$")

def store_dir():
    d=os.environ.get("STUDIO_AUDIO_DIR")
    if not d: return None
    p=Path(d).resolve()
    if ROOT.resolve() not in p.parents:
        raise SystemExit("The audio folder must be inside the data folder.")
    return p

def utc_now():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime())

def atomic_write(path,text):
    tmp=path.with_name(path.name+".part")
    tmp.write_text(text,encoding="utf-8")
    os.replace(tmp,path)

def read_json(path):
    try: return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError,ValueError): return {}

def voice_stamp(name):
    if name=="Default voice": return "default"
    try:
        st=(VOICES/f"{name}.wav").stat()
        return f"{st.st_size}:{int(st.st_mtime)}"
    except OSError:
        return "missing"

def clip_key(chunk,settings):
    voice,speed,expr,cfg,temp,rate,comma,sentence,paragraph,*advanced=settings
    blob=json.dumps([ENGINE_REV,MODEL,voice,voice_stamp(voice),speed,expr,cfg,temp,rate,comma,sentence,paragraph,advanced,chunk],
                    ensure_ascii=False,separators=(",",":"))
    return hashlib.sha256(blob.encode("utf-8")).hexdigest()[:32]

def clip_ok(store,key):
    """The saved details of a passage whose audio is present and complete, otherwise None."""
    wav=store/"passages"/f"{key}.wav"
    meta=read_json(store/"passages"/f"{key}.json")
    try:
        if meta.get("key")!=key or wav.stat().st_size!=meta.get("bytes"): return None
        with wave.open(str(wav)) as w:
            if w.getparams()[:3]!=(1,2,24000) or w.getnframes()!=meta.get("frames") or w.getnframes()<=0: return None
    except (OSError,EOFError,wave.Error):
        return None
    return meta

def make_clip(store,chunk,settings,key):
    folder=store/"passages"
    folder.mkdir(parents=True,exist_ok=True)
    final=folder/f"{key}.wav"; part=folder/f"{key}.wav.part"
    started=time.perf_counter()
    try:
        with wave.open(str(part),"wb") as o:
            o.setparams((1,2,24000,0,"NONE","not compressed"))
            render(chunk,settings,o)
        with wave.open(str(part)) as w:
            frames=w.getnframes()
        if frames<=0: raise ValueError("No audio generated.")
        size=part.stat().st_size
        os.replace(part,final)
    except BaseException:
        try: part.unlink()
        except OSError: pass
        raise
    names=["voice","speed","exaggeration","cfg","temperature","pitchPreservingSpeed","comma","sentence","paragraph"]
    meta={"key":key,"engineRev":ENGINE_REV,"createdAt":utc_now(),"chars":len(chunk),
          "sha256":hashlib.sha256(chunk.encode("utf-8")).hexdigest(),"preview":chunk[:80],
          "settings":dict(zip(names,settings[:9])),"advanced":list(settings[9:]),"voiceStamp":voice_stamp(settings[0]),
          "frames":frames,"bytes":size,"durationSec":round(frames/24000,3),"renderSeconds":round(time.perf_counter()-started,2)}
    atomic_write(folder/f"{key}.json",json.dumps(meta))
    return meta

def append_clip(out,path):
    with wave.open(str(path)) as src:
        if src.getparams()[:3]!=out.getparams()[:3]: raise ValueError("Audio formats differ.")
        out.writeframesraw(src.readframes(src.getnframes()))

def layout(parts):
    """The order of everything in the finished audio: ("clip",number,text,settings) and ("silence",ms).
    Silence between clips is the longest of the pauses that meet at that boundary (pauses never add up),
    and none is written at the start or the end."""
    pending=0.0; wrote=False; k=0
    for chunk,space,settings in parts:
        if chunk is None:
            pending=max(pending,settings); continue
        k+=1
        if pending and wrote: yield ("silence",pending)
        pending=0.0
        yield ("clip",k,chunk,settings)
        wrote=True
        if space: pending=gap_delay(chunk,space,settings)

def assembly_hash(steps,keys,cfg=None):
    """Identifies the exact finished audio: which passages, in what order, with which silences between,
    and (only when finishing options are on) which options. With none on, the value is what it always was."""
    parts=[["c",keys[s[1]]] if s[0]=="clip" else ["s",round(s[1])] for s in steps]
    if cfg: parts.append(["q",sorted(cfg.items())])
    blob=json.dumps(parts,separators=(",",":"))
    return hashlib.sha256(blob.encode()).hexdigest()[:16]

# ---- Stage 6: optional audio finishing --------------------------------------------------------------------
# Off unless STUDIO_QUALITY is set (full narration with a project audio folder only). Saved passage files are
# never changed: loudness levelling, the peak limiter and the trailing-silence trim only shape the assembled take.
# Everything uses the standard library only (16-bit, 24 kHz, mono, the format of every passage file).
import math, array
from operator import mul
RATE=24000
SILENCE_DB=-50.0                    # 10 ms blocks quieter than this count as silence
SILENCE_LEVEL=10**(SILENCE_DB/20)
TAIL_KEEP_MS=200                    # natural tail kept after the last spoken sound
GAIN_MIN_DB=-24.0; GAIN_MAX_DB=18.0

def to_db(x):
    return -200.0 if x<=1e-10 else 20.0*math.log10(x)

def quality_config():
    """The finishing options asked for, or None. Needs a project audio folder."""
    raw=os.environ.get("STUDIO_QUALITY")
    if not raw or store_dir() is None: return None
    try: c=json.loads(raw)
    except ValueError: return None
    if not isinstance(c,dict): return None
    def num(key,lo,hi):
        v=c.get(key)
        if isinstance(v,bool) or not isinstance(v,(int,float)) or v!=v or abs(v)==float("inf"): return None
        return max(lo,min(hi,float(v)))
    cfg={}
    target=num("loudness",-30.0,-10.0)
    if target is not None:
        cfg["loudness"]=target
        ceiling=num("ceiling",-12.0,-0.5)
        cfg["ceiling"]=-3.0 if ceiling is None else ceiling
    if c.get("trim") is True: cfg["trim"]=True
    if c.get("detect") is True: cfg["detect"]=True
    return cfg or None

def pcm_from_bytes(raw):
    a=array.array("h"); a.frombytes(raw)
    if sys.byteorder=="big": a.byteswap()
    return a

def pcm_bytes(a):
    if sys.byteorder=="big":
        a=array.array("h",a); a.byteswap()
    return a.tobytes()

def read_pcm(path):
    with wave.open(str(path)) as w:
        if w.getparams()[:3]!=(1,2,RATE): raise ValueError("Audio formats differ.")
        raw=w.readframes(w.getnframes())
    return pcm_from_bytes(raw)

def block_levels(a,size):
    """Root-mean-square level (0 to 1) of each block of `size` samples."""
    out=[]
    for i in range(0,len(a),size):
        seg=a[i:i+size]
        out.append(math.sqrt(sum(map(mul,seg,seg))/len(seg))/32768.0)
    return out

def trimmed_length(a):
    """Samples to keep: everything up to the last spoken sound plus a natural tail. Never trims a silent clip."""
    n=len(a)
    if n==0: return 0
    block=RATE//100
    i=((n-1)//block)*block
    while i>=0:
        seg=a[i:i+block]
        if math.sqrt(sum(map(mul,seg,seg))/len(seg))/32768.0>SILENCE_LEVEL:
            return min(n,min(n,i+block)+RATE*TAIL_KEEP_MS//1000)
        i-=block
    return n

def analyse_clip(a,chars):
    """Possible stray sounds in one passage: heuristics that flag a passage for a listen, never edit it."""
    n=len(a)
    if n==0: return ["empty"]
    flags=[]
    peak=max(max(a),-min(a))
    if peak>=32700 and sum(1 for x in a if x>=32700 or x<=-32700)>=3: flags.append("clipping")
    levels=block_levels(a,RATE//100)
    active=[i for i,v in enumerate(levels) if v>SILENCE_LEVEL]
    if not active: return flags+["silent"]
    first,last=active[0],active[-1]
    mean_sq=sum(levels[i]*levels[i] for i in active)/len(active)
    if to_db(math.sqrt(mean_sq))<-45.0: flags.append("very-quiet")
    longest=run=0
    for v in levels[first:last+1]:
        run=run+1 if v<=SILENCE_LEVEL else 0
        longest=max(longest,run)
    if longest>=250: flags.append("long-silence")
    if len(active)>=10:
        ordered=sorted(levels[i] for i in active)
        if max(ordered)>8.0*ordered[len(ordered)//2]: flags.append("spike")
    spoken=(last-first+1)/100.0
    if chars>=20 and spoken>0:
        cps=chars/spoken
        if cps<4.0 or cps>30.0: flags.append("pace")
    return flags

class Finisher:
    """Puts passages into the take, applying the trailing-silence trim and the stray-sound check when asked."""
    def __init__(self,cfg):
        self.cfg=cfg; self.checked=0; self.trimmed=0; self.flagged=[]
    def add(self,out,k,chunk,path):
        a=read_pcm(path)
        seconds=round(len(a)/RATE,2)
        if self.cfg.get("detect"):
            self.checked+=1
            flags=analyse_clip(a,len(chunk))
            if flags: self.flagged.append({"index":k,"seconds":seconds,"flags":flags})
        if self.cfg.get("trim"):
            keep=trimmed_length(a)
            self.trimmed+=len(a)-keep
            a=a[:keep]
        out.writeframesraw(pcm_bytes(a))

LEVEL_CHUNK=60000      # samples per read: a multiple of both block sizes below
GATE_BLOCK=1200        # 50 ms blocks for the speech level
PEAK_BLOCK=120         # 5 ms blocks for the limiter

def level_pass(source):
    """First pass over the take: speech level (average over blocks that are not silent) and block peaks."""
    peaks=array.array("f"); active_sq=0.0; active_n=0; total=0
    with wave.open(str(source)) as w:
        while True:
            raw=w.readframes(LEVEL_CHUNK)
            if not raw: break
            a=pcm_from_bytes(raw); total+=len(a)
            for i in range(0,len(a),GATE_BLOCK):
                seg=a[i:i+GATE_BLOCK]; sq=sum(map(mul,seg,seg))
                if math.sqrt(sq/len(seg))/32768.0>SILENCE_LEVEL: active_sq+=sq; active_n+=len(seg)
            for i in range(0,len(a),PEAK_BLOCK):
                seg=a[i:i+PEAK_BLOCK]; peaks.append(max(max(seg),-min(seg)))
    level=to_db(math.sqrt(active_sq/active_n)/32768.0) if active_n else None
    return level,peaks,total

def limiter_envelope(peaks,gain,ceiling):
    """Gain (at most 1) for each 5 ms block so that no peak passes the ceiling. It looks two blocks ahead and
    behind, drops at once and recovers gradually, so it never overshoots between blocks."""
    need=[1.0 if p*gain<=ceiling else ceiling/(p*gain) for p in peaks]
    n=len(need); env=[1.0]*n; prev=1.0
    for b in range(n):
        m=min(need[max(0,b-2):b+3])
        g=min(m,prev+(1.0-prev)*0.1)
        env[b]=g; prev=g
    return env

def apply_loudness(source,target,cfg):
    """Second pass: one steady gain for the whole take that brings the speech level to the target, with the
    limiter holding every peak under the ceiling. Writes `target`; returns the measurements."""
    ceiling=int(round(10**(cfg["ceiling"]/20.0)*32767))
    level,peaks,total=level_pass(source)
    before_peak=to_db(max(peaks)/32768.0) if peaks else None
    result={"measuredDb":None if level is None else round(level,2),"peakBeforeDb":None if before_peak is None else round(before_peak,2),
            "gainDb":0.0,"gainLimited":False,"limitedBlocks":0,"clamped":0}
    gain_db=0.0
    if level is not None:
        wanted=cfg["loudness"]-level
        gain_db=max(GAIN_MIN_DB,min(GAIN_MAX_DB,wanted))
        result["gainLimited"]=abs(gain_db-wanted)>1e-9
    gain=10**(gain_db/20.0)
    result["gainDb"]=round(gain_db,2)
    env=limiter_envelope(list(peaks),gain,ceiling)
    result["limitedBlocks"]=sum(1 for g in env if g<0.999)
    after_sq=0.0; after_n=0; after_peak=0; block=0; clamped=0
    with wave.open(str(source)) as r, wave.open(str(target),"wb") as w:
        w.setparams((1,2,RATE,0,"NONE","not compressed"))
        while True:
            raw=r.readframes(LEVEL_CHUNK)
            if not raw: break
            a=pcm_from_bytes(raw); out=array.array("h")
            for i in range(0,len(a),PEAK_BLOCK):
                seg=a[i:i+PEAK_BLOCK]
                g1=env[block]; g0=env[block-1] if block>0 else 1.0; block+=1
                if gain==1.0 and g0==1.0 and g1==1.0:
                    out.extend(seg); continue
                start=gain*g0; slope=gain*(g1-g0)/PEAK_BLOCK
                vals=[round(x*(start+slope*j)) for j,x in enumerate(seg,1)]
                top=max(max(vals),-min(vals))
                if top>ceiling:
                    clamped+=sum(1 for v in vals if v>ceiling or v<-ceiling)
                    vals=[max(-ceiling,min(ceiling,v)) for v in vals]
                out.extend(vals)
            for i in range(0,len(out),GATE_BLOCK):
                seg=out[i:i+GATE_BLOCK]; sq=sum(map(mul,seg,seg))
                if math.sqrt(sq/len(seg))/32768.0>SILENCE_LEVEL: after_sq+=sq; after_n+=len(seg)
            if out: after_peak=max(after_peak,max(out),-min(out))
            w.writeframes(pcm_bytes(out))
    result["clamped"]=clamped
    result["finalDb"]=round(to_db(math.sqrt(after_sq/after_n)/32768.0),2) if after_n else None
    result["peakAfterDb"]=round(to_db(after_peak/32768.0),2) if total else None
    return result

def quality_report(cfg,finisher,loudness):
    rep={"version":1,"engineRev":ENGINE_REV,"finishedAt":utc_now(),
         "loudnessApplied":"loudness" in cfg,"trimApplied":bool(cfg.get("trim")),"detectApplied":bool(cfg.get("detect")),
         "targetDb":cfg.get("loudness"),"ceilingDb":cfg.get("ceiling"),
         "trimmedMs":int(round(finisher.trimmed*1000.0/RATE)) if finisher else 0,
         "checked":finisher.checked if finisher else 0,"flagged":finisher.flagged if finisher else []}
    if loudness: rep.update(loudness)
    return rep

class StoreRun:
    def __init__(self,store,steps,keys,total,cfg=None,finisher=None):
        self.store=store; self.keys=keys; self.total=total; self.finisher=finisher
        self.done=self.reused=self.rendered=0
        self.started=utc_now(); self.last_manifest=0.0
        folder=store/"passages"; folder.mkdir(parents=True,exist_ok=True)
        for leftover in folder.glob("*.part"):
            try: leftover.unlink()
            except OSError: pass
        self.hash=assembly_hash(steps,keys,cfg)
        self.entries=[{"index":s[1],"key":keys[s[1]],"voice":s[3][0],"chars":len(s[2]),
                       "state":"ready" if clip_ok(store,keys[s[1]]) else "pending"} for s in steps if s[0]=="clip"]
        self.write("running",force=True)
    def clip(self,out,k,chunk,settings):
        key=self.keys[k]
        if clip_ok(self.store,key): self.reused+=1
        else:
            make_clip(self.store,chunk,settings,key); self.rendered+=1
        path=self.store/"passages"/f"{key}.wav"
        if self.finisher: self.finisher.add(out,k,chunk,path)
        else: append_clip(out,path)
        self.entries[k-1]["state"]="ready"
        self.done=k
        self.write("running")
    def write(self,state,force=False):
        run={"state":state,"total":self.total,"done":self.done,"reused":self.reused,"rendered":self.rendered,
             "startedAt":self.started,"finishedAt":None if state=="running" else utc_now(),
             "assemblyHash":self.hash,"engineRev":ENGINE_REV}
        atomic_write(self.store/"run.json",json.dumps(run))
        now=time.monotonic()
        if force or state!="running" or self.done%10==0 or now-self.last_manifest>5:
            atomic_write(self.store/"manifest.json",json.dumps({"version":1,"engineRev":ENGINE_REV,"run":run,"passages":self.entries}))
            self.last_manifest=now
    def finish(self,state):
        self.write(state,force=True)

def plan(args,prune=False):
    """Compares the saved audio with what a full narration of this text and these settings needs. Renders nothing.
    Writes plan.json. With prune=True, also deletes saved passage files that the current text no longer uses."""
    text,*settings=args
    store=store_dir()
    if store is None: raise SystemExit("STUDIO_AUDIO_DIR is not set.")
    parts=list(voice_parts(text,settings))
    steps=list(layout(parts))
    cfg=quality_config()
    keys={s[1]:clip_key(s[2],s[3]) for s in steps if s[0]=="clip"}
    previous={e.get("index"):e.get("key") for e in read_json(store/"manifest.json").get("passages",[])}
    entries=[];ready=outdated=missing=0
    for k in sorted(keys):
        key=keys[k]
        if clip_ok(store,key): state="ready";ready+=1
        elif previous.get(k) not in (None,key): state="outdated";outdated+=1
        else: state="missing";missing+=1
        entries.append({"index":k,"key":key,"state":state})
    wanted=set(keys.values())
    unused_files=unused_bytes=store_bytes=removed_files=removed_bytes=0
    folder=store/"passages"
    if folder.is_dir():
        for f in folder.iterdir():
            if not f.is_file() or not STORE_FILE.match(f.name): continue
            size=f.stat().st_size; store_bytes+=size
            if f.name.split(".")[0] in wanted: continue
            unused_bytes+=size
            if f.suffix==".wav": unused_files+=1
            if prune:
                try: f.unlink(); removed_bytes+=size; removed_files+=(f.suffix==".wav")
                except OSError: pass
    if prune: store_bytes-=removed_bytes; unused_bytes-=removed_bytes; unused_files-=removed_files
    result={"engineRev":ENGINE_REV,"total":len(keys),"ready":ready,"outdated":outdated,"missing":missing,
            "unusedFiles":unused_files,"unusedBytes":unused_bytes,"storeBytes":store_bytes,
            "removedFiles":removed_files,"removedBytes":removed_bytes,
            "assemblyHash":assembly_hash(steps,keys,cfg),"lastRun":read_json(store/"run.json"),"passages":entries}
    atomic_write(CACHE/"plan.json",json.dumps(result))
    print(f"Plan · {ready} of {len(keys)} passages have saved audio",flush=True)
    return result

def finish_notes(cfg,finisher,measured):
    notes=[]
    if measured and measured.get("measuredDb") is not None: notes.append(f"loudness {measured['gainDb']:+.1f} dB")
    elif measured: notes.append("no speech found to level")
    if cfg.get("trim") and finisher: notes.append(f"trimmed {finisher.trimmed/RATE:.1f} s of silence")
    if cfg.get("detect") and finisher: notes.append(f"{len(finisher.flagged)} of {finisher.checked} passages flagged")
    return notes

def chapter(args):
    text,*settings=args
    parts=list(voice_parts(text,settings))
    spoken=[p for p in parts if p[0] is not None]
    steps=list(layout(parts))
    store=store_dir()
    run=None
    cfg=quality_config() if store else None
    finisher=Finisher(cfg) if cfg and (cfg.get("trim") or cfg.get("detect")) else None
    levelled=bool(cfg and "loudness" in cfg)
    if store:
        keys={s[1]:clip_key(s[2],s[3]) for s in steps if s[0]=="clip"}
        run=StoreRun(store,steps,keys,len(spoken),cfg,finisher)
    started=time.perf_counter()
    write_perf("starting", segment=0, totalSegments=len(spoken), elapsed=0.0, audioDuration=0.0, speed=0.0)
    try:
        assembled=CACHE/('take.pre.wav' if levelled else 'take.wav')
        with wave.open(str(assembled),'wb') as out:
            out.setparams((1,2,24000,0,"NONE","not compressed"))
            for step in steps:
                if step[0]=="silence":
                    write_silence(out,step[1])
                    continue
                _,k,chunk,clip_settings=step
                print(f"Passage {k} of {len(spoken)}",flush=True)
                segment_started=time.perf_counter()
                before_frames=out.tell()
                if run: run.clip(out,k,chunk,clip_settings)
                else: render(chunk,clip_settings,out)
                elapsed=time.perf_counter()-segment_started
                duration=(out.tell()-before_frames)/out.getframerate()
                write_perf("segment", segment=k, totalSegments=len(spoken), elapsed=time.perf_counter()-started,
                           segmentElapsed=elapsed, audioDuration=duration,
                           speed=(duration/elapsed if elapsed else 0.0))
        measured=None
        if levelled:
            measured=apply_loudness(assembled,CACHE/'take.wav',cfg)
            try: assembled.unlink()
            except OSError: pass
        if cfg: atomic_write(store/"quality.json",json.dumps(quality_report(cfg,finisher,measured)))
    except BaseException as error:
        if run: run.finish("stopped" if isinstance(error,SystemExit) and error.code==20 else "failed")
        raise
    if run: run.finish("complete")
    total_elapsed=time.perf_counter()-started
    total_duration=out.tell()/out.getframerate()
    write_perf("ready", segment=len(spoken), totalSegments=len(spoken), elapsed=total_elapsed,
               audioDuration=total_duration,
               speed=(total_duration/total_elapsed if spoken and total_elapsed else 0.0))
    print(f"Ready · {len(spoken)} passage"+("s" if len(spoken)!=1 else "")+(f" · {run.reused} reused" if run and run.reused else "")+(" · Some pauses skipped" if warnings else "")+(f" · Finished: {', '.join(finish_notes(cfg,finisher,measured))}" if cfg else ""),flush=True)

if __name__=='__main__':
    request=json.load(sys.stdin)
    if os.environ.get("STUDIO_PRUNE")=="1": plan(request,prune=True)
    elif os.environ.get("STUDIO_PLAN")=="1": plan(request)
    else: chapter(request)
