"""仅监听本机回环，临时目录隔离 Godot 用户数据。"""
import json, os, subprocess, tempfile, threading
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer

root = Path(__file__).resolve().parents[1]
class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def reply(self, code, **data):
        raw = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)
    def do_GET(self):
        if self.path == "/api/mail":
            return self.reply(404,detail="Not Found")
        if self.path == "/api/config":
            return self.reply(200, activities=[dict(id="festival",title="测试",start="2020-01-01T00:00:00Z",end="2099-01-01T00:00:00Z",reward=33)],announcements=[])
        if self.path == "/api/version":
            return self.reply(200,latest_version="0.10.0",download_url="https://example.invalid/update",sha256="test",notes="test")
        if self.path != "/api/save" or self.headers.get("Authorization") != "Bearer mock":
            return self.reply(401)
        if self.server.fail:
            self.server.fail = False
            return self.reply(503)
        self.reply(200,data=self.server.data,version=self.server.rev,updated_at="")
    def do_POST(self):
        user = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path == "/api/register" and user["username"] == "taken":
            return self.reply(409)
        if self.path not in ["/api/register","/api/login"] or user["password"] != "abcdef":
            return self.reply(400)
        self.reply(200,token="mock")
    def do_PUT(self):
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.headers.get("Authorization") != "Bearer mock" or self.path != "/api/save":
            return self.reply(401)
        if self.server.rev != data["version"]:
            return self.reply(409,version=self.server.rev)
        self.server.rev += 1
        self.server.data = data["data"]
        if self.server.rev == 2:
            self.server.data.update(balance=15000,claimed=["other"])
            return self.reply(409,version=2)
        if self.server.rev == 3:
            self.server.fail = True
        self.reply(200,version=self.server.rev)

with tempfile.TemporaryDirectory() as tmp, HTTPServer(("127.0.0.1",0),Handler) as server:
    server.data,server.rev,server.fail = {},0,False
    threading.Thread(target=server.serve_forever,daemon=True).start()
    run = subprocess.run([os.getenv("GODOT","godot"),"--headless","--audio-driver","Dummy","--path",str(root),"--script","res://tests/cloud_http.gd","--",str(server.server_port)],env=dict(os.environ,XDG_DATA_HOME=tmp,HOME=tmp,APPDATA=tmp,LOCALAPPDATA=tmp),capture_output=True,timeout=35)
    server.shutdown()
    print((run.stdout+run.stderr).decode("utf8","replace"))
    assert run.returncode == 0 and b"CLOUD PASS" in run.stdout and b"ERROR:" not in run.stderr
    assert server.rev == 4 and server.data["balance"] == 15001 and set(server.data["claimed"]) == {"festival","other"}
