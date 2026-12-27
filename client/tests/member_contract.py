"""仅绑定回环地址，两个模拟账号、一次丢包和一次版本竞争。"""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import json, tempfile, os, subprocess, threading, shutil

root = Path(__file__).resolve().parents[1]
db = {}
claimed = set()
tokens = {}
revoked = []
class Api(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def reply(self, status=200, **data):
        raw = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Length",str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)
    def do_GET(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length",0))) or b"{}")
        if self.path == "/api/config":
            return self.reply(capabilities={"server_claim":True},activities=[
                dict(id=k,start="2020-01-01T00:00:00Z",end="2099-12-31T00:00:00Z",reward={"coins":5000})
                for k in ["good","lost","race","disabled","invalid","broken","missing","expired"]])
        if self.path == "/api/version":
            return self.reply(latest_version="0.3.0")
        if self.path in ["/api/register","/api/login"]:
            key = body["username"].strip()
            db.setdefault(key,dict(version=0,data={}))
            token = f"mock-{len(tokens)+len(revoked)}"
            tokens[token] = key
            return self.reply(token=token,username=key,user_id=1 if key=="alice" else 2)
        token = self.headers.get("Authorization","").removeprefix("Bearer ")
        key = tokens.get(token)
        if key not in db: return self.reply(401)
        if self.path == "/api/logout":
            assert self.command == "POST"
            revoked.append(tokens.pop(token))
            return self.reply(ok=True)
        record = db[key]
        if self.path == "/api/save":
            if self.command == "PUT":
                if body["version"] != record["version"]: return self.reply(409,version=record["version"])
                record.update(data=body["data"],version=body["version"]+1)
            return self.reply(**record)
        assert self.path == "/api/claim"
        aid = body["activity_id"]
        code = dict(disabled=403,invalid=422,broken=500,missing=404,expired=401).get(aid)
        if code: return self.reply(code,code="activity_ended" if code == 422 else "test_error",detail="fixture")
        d = record["data"]
        if aid == "good": assert d["balance"] == 12007
        if aid == "good" and not getattr(self.server,"cleared",False):
            self.server.cleared = True
            record.update(data={},version=0)
            return self.reply(409,code="save_not_initialized",version=0)
        assert "player_profile" in d and "version" in d
        if aid == "race" and not getattr(self.server,"raced",False):
            self.server.raced = True
            record["version"] += 1
            return self.reply(409,version=record["version"],code="version_conflict")
        duplicate = (key,aid) in claimed
        if not duplicate:
            assert body["version"] == record["version"]
            claimed.add((key,aid))
            record["version"] += 1
            d["balance"] += 5000
            d["claimed"].append(aid)
            if aid == "lost":
                self.close_connection = True
                return
        self.reply(ok=True,activity_id=aid,already_claimed=duplicate,balance=d["balance"],version=record["version"],reward={"coins":5000})
    do_PUT = do_POST = do_GET

with tempfile.TemporaryDirectory(prefix="jph-member-") as tmp, HTTPServer(("127.0.0.1",0),Api) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    run = subprocess.run([os.getenv("GODOT","godot"),"--headless","--audio-driver","Dummy","--path",str(root),
        "--script","res://tests/member_contract.gd","--",str(server.server_port)],env=dict(os.environ,
        XDG_DATA_HOME=tmp,HOME=tmp,APPDATA=tmp,LOCALAPPDATA=tmp,ProgramData=tmp),capture_output=True,timeout=60)
    server.shutdown()
    print((run.stdout+run.stderr).decode("utf8","replace"))
    assert run.returncode == 0 and b"MEMBER PASS" in run.stdout and b"ERROR:" not in run.stderr
    assert len(claimed)==3 and db["alice"]["data"]["balance"]==27007 and db["bob"]["data"]["balance"]==12000
    assert revoked == ["alice","bob"]
