"""After build.sh and Tests/Performance/run.sh, pass the local frps and Bench paths."""
import http.server, os, socket, subprocess, sys, tempfile, threading, time, shutil
from pathlib import Path

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(self.path.encode())

def port():
    with socket.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]

frps, bench = sys.argv[1:]
for name in ('frpc', 'PathRelay'):
    shutil.copy2(Path('dist/FrpDesk.app/Contents/MacOS') / name, Path(bench).parent / name)
with http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler) as server, tempfile.NamedTemporaryFile() as cfg:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    control, web = port(), port()
    cfg.write(f'[common]\nbind_addr = 127.0.0.1\nproxy_bind_addr = 127.0.0.1\nbind_port = {control}\nvhost_http_port = {web}\n'.encode())
    cfg.flush()
    proc = subprocess.Popen([frps, '-c', cfg.name], stdout=subprocess.DEVNULL)
    try:
        time.sleep(1)
        assert proc.poll() is None
        env = dict(os.environ, BENCH_FRPS=str(control), BENCH_HTTP=str(server.server_port), BENCH_VHOST=str(web))
        args = [bench] + '-silent YES -askClose NO -background YES -connect NO -notify NO'.split()
        with subprocess.Popen(args, env=env, stdout=subprocess.PIPE, text=True) as app:
            for line in app.stdout:
                print(line.strip(), flush=True)
                if line.startswith(('background ', 'closed ')):
                    ids = subprocess.check_output(['pgrep', '-P', str(app.pid)], text=True).split()
                    flags = [arg for pid in ids for arg in ('-pid', pid)]
                    sample = subprocess.check_output(['top', '-l', '1', *flags, '-stats', 'pid,command,mem'], text=True)
                    for row in sample.splitlines():
                        if row.split()[:1] and row.split()[0] in ids:
                            print(row)
            assert app.wait() == 0
    finally:
        proc.terminate()
        proc.wait()
