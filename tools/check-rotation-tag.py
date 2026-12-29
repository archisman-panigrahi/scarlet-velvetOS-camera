#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Check that a browser turns the camera picture when the tablet is turned.

usage: check-rotation-tag.py firefox|chromium
Writes test values to the rotation file while one camera streams, and compares
small grey pictures of each step with the first one. Saves no picture.
"""
import http.server, json, os, queue, shutil, signal, subprocess, sys, tempfile, threading, time

PAGE = """<!doctype html><video id=v autoplay muted playsinline></video><script>
const post = o => fetch('/r', {method:'POST', body:JSON.stringify(o)}).then(r => r.text());
const wait = ms => new Promise(r => setTimeout(r, ms));
(async () => { try {
  (await navigator.mediaDevices.getUserMedia({video:true})).getTracks().forEach(t => t.stop());
  const devs = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind == 'videoinput');
  for (const d of devs) {
    await wait(1000);
    const s = await navigator.mediaDevices.getUserMedia({video:{deviceId:{exact:d.deviceId}, width:{ideal:1280}, height:{ideal:720}}});
    v.srcObject = s; await v.play(); await wait(2500);
    for (const turn of [0, 90, 180, 270, 0]) {
      await post({set: turn}); await wait(1500);
      const w = v.videoWidth, h = v.videoHeight, k = document.createElement('canvas');
      k.width = w > h ? 64 : 36; k.height = w > h ? 36 : 64;
      const g = k.getContext('2d'); g.drawImage(v, 0, 0, k.width, k.height);
      const p = g.getImageData(0, 0, k.width, k.height).data, a = [];
      for (let i = 0; i < p.length; i += 4) a.push(p[i] + p[i+1] + p[i+2]);
      await post({cam: d.label, turn, w, h, kw: k.width, a});
    }
    s.getTracks().forEach(t => t.stop());
  }
  await post({done: 1});
} catch (e) { await post({done: 1, error: e.name + ': ' + e.message}); } })();
</script>"""
target = os.environ['XDG_RUNTIME_DIR'] + '/camera-device-rotation'
got = queue.Queue()
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        self.send_response(200); self.send_header('Content-Type', 'text/html'); self.end_headers(); self.wfile.write(PAGE.encode())
    def do_POST(self):
        o = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if 'set' in o: open(target, 'w').write(str(o['set']))
        else: got.put(o)
        self.send_response(200); self.end_headers()

def grid(o): return [o['a'][i:i + o['kw']] for i in range(0, len(o['a']), o['kw'])]
def cw(g, n):
    for _ in range(n % 4): g = [list(r) for r in zip(*g[::-1])]
    return g
def corr(a, b):
    a = [x for r in a for x in r]; b = [x for r in b for x in r]
    if len(a) != len(b): return float('nan')
    ma, mb = sum(a) / len(a), sum(b) / len(b)
    va = sum((x - ma) ** 2 for x in a); vb = sum((x - mb) ** 2 for x in b)
    return sum((x - ma) * (y - mb) for x, y in zip(a, b)) / ((va * vb) ** .5 or 1)

srv = http.server.HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
url = f'http://localhost:{srv.server_port}/'; prof = tempfile.mkdtemp(prefix='camtest-')
if sys.argv[1] == 'firefox':
    open(prof + '/user.js', 'w').write('user_pref("media.navigator.permission.disabled", true);\nuser_pref("media.autoplay.default", 0);\n')
    cmd = ['firefox-esr', '--no-remote', '--headless', '--profile', prof, url]
else:
    cmd = ['chromium', f'--user-data-dir={prof}', '--no-first-run', '--use-fake-ui-for-media-stream', '--password-store=basic', '--headless=new', url]
before = open(target).read() if os.path.exists(target) else None
p = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
base = {}
try:
    while True:
        o = got.get(timeout=60)
        if 'done' in o: print(o.get('error', 'finished')); break
        g = grid(o); first = base.setdefault(o['cam'], g)
        best = {n * 90: round(corr(g, cw(first, n)), 3) for n in range(4)}
        print(f"{o['cam']}: device turned {o['turn']:3} -> picture {o['w']}x{o['h']}, match with first picture turned clockwise by: {best}", flush=True)
except queue.Empty: print('no answer for 60 s')
finally:
    os.killpg(p.pid, signal.SIGTERM); time.sleep(2)
    if before is None:
        if os.path.exists(target): os.remove(target)
    else: open(target, 'w').write(before)
    shutil.rmtree(prof, ignore_errors=True)
