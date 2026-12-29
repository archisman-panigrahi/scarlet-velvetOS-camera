#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Check whether a browser can use the cameras. No picture is saved.

usage: browser-camera-test.py firefox|chromium [on|off|default] [--show]
Starts the browser with a throwaway profile, opens a local page that asks for
each camera, and prints label, size, frame rate and brightness.
on/off: set the PipeWire camera setting; default: use what the system provides.
"""
import http.server, json, os, shutil, signal, subprocess, sys, tempfile, threading

PAGE = b"""<!doctype html><meta charset=utf-8><body><video id=v autoplay muted playsinline></video><script>
const post = o => fetch('/result', {method:'POST', body:JSON.stringify(o)});
(async () => {
  const out = {agent: navigator.userAgent, cams: []};
  try {
    const first = await navigator.mediaDevices.getUserMedia({video:true});
    first.getTracks().forEach(t => t.stop());
    const devs = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind == 'videoinput');
    out.devices = devs.map(d => d.label);
    for (const d of devs) {
      await new Promise(r => setTimeout(r, 1500));
      const c = {label: d.label};
      try {
        const s = await navigator.mediaDevices.getUserMedia({video:{deviceId:{exact:d.deviceId}, width:{ideal:1280}, height:{ideal:720}}});
        const v = document.getElementById('v'); v.srcObject = s; await v.play();
        let n = 0, run = true;
        const tick = () => { n++; if (run) v.requestVideoFrameCallback(tick); };
        v.requestVideoFrameCallback(tick);
        await new Promise(r => setTimeout(r, 2000)); n = 0;
        await new Promise(r => setTimeout(r, 5000)); run = false;
        c.size = v.videoWidth + 'x' + v.videoHeight; c.fps = n / 5;
        const k = document.createElement('canvas'); k.width = 64; k.height = 48;
        const g = k.getContext('2d'); g.drawImage(v, 0, 0, 64, 48);
        const p = g.getImageData(0, 0, 64, 48).data; const m = [0,0,0]; let lo = 255, hi = 0;
        for (let i = 0; i < p.length; i += 4) for (let j = 0; j < 3; j++) { m[j] += p[i+j]; lo = Math.min(lo,p[i+j]); hi = Math.max(hi,p[i+j]); }
        c.meanRGB = m.map(x => Math.round(x / (p.length / 4))); c.range = [lo, hi];
        s.getTracks().forEach(t => t.stop());
      } catch (e) { c.error = e.name + ': ' + e.message; }
      out.cams.push(c);
    }
  } catch (e) { out.error = e.name + ': ' + e.message; }
  await post(out);
})();
</script>"""

done = threading.Event(); result = {}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        self.send_response(200); self.send_header('Content-Type', 'text/html'); self.end_headers(); self.wfile.write(PAGE)
    def do_POST(self):
        result.update(json.loads(self.rfile.read(int(self.headers['Content-Length'])))); self.send_response(200); self.end_headers(); done.set()

browser = sys.argv[1]; mode = sys.argv[2] if len(sys.argv) > 2 else 'default'; show = '--show' in sys.argv
srv = http.server.HTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
url = f'http://localhost:{srv.server_port}/'; prof = tempfile.mkdtemp(prefix='camtest-')
if browser == 'firefox':
    prefs = {'media.navigator.permission.disabled': True, 'media.autoplay.default': 0, 'browser.shell.checkDefaultBrowser': False,
             'datareporting.policy.dataSubmissionEnabled': False, 'browser.aboutwelcome.enabled': False}
    if mode != 'default': prefs['media.webrtc.camera.allow-pipewire'] = mode == 'on'
    open(prof + '/user.js', 'w').write(''.join(f'user_pref({json.dumps(k)}, {json.dumps(v)});\n' for k, v in prefs.items()))
    cmd = ['firefox-esr', '--no-remote', '--profile', prof] + ([] if show else ['--headless']) + [url]
else:
    cmd = ['chromium', f'--user-data-dir={prof}', '--no-first-run', '--use-fake-ui-for-media-stream', '--password-store=basic', '--enable-logging=stderr', '--v=0']
    if mode != 'default': cmd.append(('--enable' if mode == 'on' else '--disable') + '-features=WebRtcPipeWireCamera')
    cmd += ([] if show else ['--headless=new']) + [url]
log = open(prof + '.log', 'w'); p = subprocess.Popen(cmd, stdout=log, stderr=log, start_new_session=True)
ok = done.wait(100)
os.killpg(p.pid, signal.SIGTERM)
try: p.wait(15)
except subprocess.TimeoutExpired: os.killpg(p.pid, signal.SIGKILL)
shutil.rmtree(prof, ignore_errors=True)
print(json.dumps(result, indent=1) if ok else 'no answer within 100 s', '\nlog:', log.name)
