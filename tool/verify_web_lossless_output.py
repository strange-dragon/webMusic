"""Local real-browser regression, without user music or external requests.
dart compile js -O2 tool/verify_web_lossless_output.dart -o /tmp/lossless.js
python tool/verify_web_lossless_output.py /tmp/lossless.js [--chrome /path/to/chrome]
Requires ffmpeg and Python Playwright; installs nothing.
"""
import argparse
import collections
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import tempfile
from threading import Thread
from time import sleep
from urllib.parse import parse_qs, urlsplit
from playwright.sync_api import sync_playwright

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("js", type=Path)
p.add_argument("--chrome")
opt = p.parse_args()
requests = collections.defaultdict(list)
case = ""
html = b"""<html><head><title>RUN</title></head><body><script>
const mode=new URLSearchParams(location.search).get('case');
if(mode==='blocked'){
 const desc=Object.getOwnPropertyDescriptor(BaseAudioContext.prototype,'state');
 const resume=AudioContext.prototype.resume;let unlocked=false;
 window.addEventListener('click',ev=>{if(ev.isTrusted){unlocked=true;document.body.setAttribute('trusted-click','1');}},true);
 Object.defineProperty(AudioContext.prototype,'state',{get(){return unlocked?desc.get.call(this):'suspended';}});
 AudioContext.prototype.resume=function(){return unlocked?resume.call(this):new Promise(()=>{});};
}
if(mode==='pending-play'||mode==='buffering') HTMLMediaElement.prototype.play=function(){return new Promise(()=>{});};
let a;const create=AudioContext.prototype.createAnalyser;
AudioContext.prototype.createAnalyser=function(){return a=create.call(this);};
const fetchImpl=window.fetch;window.fetch=function(url,opts){
 if(opts?.method==='HEAD') document.body.setAttribute('probe-started','1');
 return fetchImpl.call(this,url,opts);
};
setInterval(()=>{if(!a)return;const xs=new Float32Array(a.fftSize);a.getFloatTimeDomainData(xs);
let peak=Number(document.body.getAttribute('output-peak')??0);for(const x of xs)peak=Math.max(peak,Math.abs(x));
document.body.setAttribute('output-peak',String(peak));},8);
</script><script defer src="/app.js"></script></body></html>"""
with tempfile.TemporaryDirectory() as td:
    root = Path(td)
    samples = {}
    for ext, codec in (("wav", "pcm_s16le"), ("aiff", "pcm_s24be"), ("flac", "flac")):
        f = root / ("fixture." + ext)
        subprocess.run(["ffmpeg", "-nostdin","-v", "error", "-f", "lavfi", "-i", "sine=f=830:r=48000:d=2", "-c:a",codec, str(f)],check=True)
        samples[ext]=f.read_bytes()
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass
        def do_HEAD(self):
            self.send(True)
        def do_GET(self):
            self.send(False)
        def send(self,head):
            url=urlsplit(self.path)
            q=parse_qs(url.query)
            if url.path=="/":
                kind,blob='text/html',html
            elif url.path=="/app.js":
                kind,blob='text/javascript',opt.js.read_bytes()
            elif url.path.startswith('/api/stream/'):
                item=url.path.rsplit('/',1)[-1]
                requests[case].append((self.command,item,q))
                if item=='missing':
                    self.send_error(404);return
                if item=='stale' and head: sleep(.35)
                if item=='buffering': sleep(8)
                if q.get('compat')==['lossless'] and item!='invalid-output':
                    if 'flac' in q['profiles'][0].split(','):kind,blob='audio/flac',samples['flac']
                    else:kind,blob='audio/wav',samples['wav']
                elif item in ('direct','blocked','pending-play','buffering'):kind,blob='audio/wav',samples['wav']
                else:kind,blob='audio/aiff',samples['aiff']
            else:self.send_error(404);return
            self.send_response(200)
            self.send_header('Content-Type',kind)
            self.send_header('Content-Length',str(len(blob)))
            self.send_header('Cache-Control','no-store')
            if url.path.startswith('/api/stream/') and item!='no-capability':
                self.send_header('X-WebMusic-Compatibility','lossless')
            self.end_headers()
            if not head:
                try:self.wfile.write(blob)
                except (BrokenPipeError,ConnectionResetError):pass
    srv=ThreadingHTTPServer(('127.0.0.1',0), Handler)
    Thread(target=srv.serve_forever,daemon=True).start()
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=opt.chrome,headless=True,args=['--autoplay-policy=no-user-gesture-required','--disable-background-networking'])
            try:
                for case in ('direct','recover','missing','invalid-output','no-capability','stale','blocked','pending-play','buffering'):
                    page=browser.new_page()
                    page.goto(f'http://127.0.0.1:{srv.server_port}/?case={case}')
                    if case=='blocked':
                        page.wait_for_selector('body[needs-click="1"]',state='attached',timeout=20000)
                        page.mouse.click(8,8)
                    page.wait_for_function("['PASS','FAIL'].includes(document.title)",timeout=32000)
                    assert page.title()=='PASS', (case,page.locator('body').inner_text(),requests[case])
                    calls=requests[case]
                    compat=[c for c in calls if 'compat' in c[2]]
                    heads=[c for c in calls if c[0]=='HEAD']
                    if case in ('direct','recover'):
                        peak=float(page.locator('body').get_attribute('output-peak'))
                        assert .01<peak<.14,(case,'unexpected ReplayGain or silent',peak)
                    assert len(heads)==(0 if case in ('direct','blocked','pending-play','buffering') else 1),(case,calls)
                    assert len(compat)==(1 if case in ('recover','invalid-output') else 0),(case,calls)
                    if compat:
                        q=compat[0][2]
                        assert q['q']==['lossless'] and q['compat']==['lossless'],q
                        assert 'flac' in q['profiles'][0].split(','),q
                    print('PASS',case,calls,flush=True)
                    page.close()
            finally:browser.close()
    finally:srv.shutdown()
