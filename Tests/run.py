import socket, subprocess, sys, tempfile, time, threading, http.server,os
class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write((self.server.label + self.path).encode())
http=http.server.HTTPServer(('127.0.0.1',0),Handler)
http.label = 'shop'
uc=type(http)(('127.0.0.1',0),Handler)
uc.label='uc'
threading.Thread(target=uc.serve_forever,daemon=True).start()
threading.Thread(target=http.serve_forever,daemon=True).start()
def free():
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        return s.getsockname()[1]
a,b,c=free(),free(),free()
with tempfile.NamedTemporaryFile() as f:
    f.write(f'[common]\nbind_addr = 127.0.0.1\nproxy_bind_addr = 127.0.0.1\nbind_port = {a}\nvhost_http_port = {c}\nallow_ports = {b}\n'.encode())
    f.flush()
    p=subprocess.Popen([sys.argv[1],'-c',f.name])
    try:
        time.sleep(1)
        assert p.poll() is None
        subprocess.run(['.build/test/Smoke',str(a),str(http.server_port),str(b),str(c),str(uc.server_port)],check=True,timeout=25)
    finally:
        p.terminate()
        p.wait()
