"""本地真 Godot + 运营扩展验收。传入扩展目录及隔离 app.py。"""
from pathlib import Path
import json, os, secrets, sqlite3, subprocess, sys, tempfile, time, socket, urllib.request, urllib.error
project=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(Path(sys.argv[1]).resolve()))
from stage import build
with tempfile.TemporaryDirectory(prefix="jph-inbox-") as name:
    d=Path(name)
    build(Path(sys.argv[2]),d/'api')
    db=d/'game.db'
    (d/'fixture.ok').touch()
    cfg={'activities':[],'announcements':[{'title':'公告','content':'当前'},{'title':'结束','end':'2000-01-01T00:00:00Z'}]}
    (d/'config.json').write_text(json.dumps(cfg))
    with socket.socket() as s:
        s.bind(('127.0.0.1',0))
        port=str(s.getsockname()[1])
    env=dict(os.environ,XDG_DATA_HOME=name,HOME=name,APPDATA=name,LOCALAPPDATA=name,JINPAIHUI_DB_PATH=str(db),JINPAIHUI_CONFIG=str(d/'config.json'),JINPAIHUI_DATA_DIR=name,JINPAIHUI_UPDATES_DIR=name,SERVER_CLAIM_ENABLED='1',JPH_INBOX_PORT=port,JPH_INBOX_TEST=name,NO_PROXY='127.0.0.1')
    proc=subprocess.Popen([sys.executable,'-m','uvicorn','game_ops:app','--host','127.0.0.1','--port',port,'--log-level','error'],cwd=d/'api',env=env)
    try:
        base='http://127.0.0.1:'+port
        for _ in range(100):
            try:
                urllib.request.urlopen(base+'/api/health',timeout=1).close()
                break
            except OSError:time.sleep(.1)
        req=urllib.request.Request(base+'/api/register',json.dumps({'username':'suspended','password':'test-only-pw'}).encode(),{'Content-Type':'application/json'})
        uid=json.load(urllib.request.urlopen(req,timeout=4))['user_id']
        c=sqlite3.connect(db)
        c.execute('UPDATE ops_users SET banned=1 WHERE uid=?',(uid,))
        for kind,i,n,order in [('mail','M1',100,3),('mail','M2',0,2),('code','FREE2026',50,1)]:
            row=dict(id=i,uid=0,title='测试邮件',content='联调',start='2020-01-01T00:00:00Z',end='2099-01-01T00:00:00Z',coins=n,limit=0)
            c.execute('insert into ops_items values(?,?,?,1,?)',(kind,i,json.dumps(row),order))
        c.commit()
        c.close()
        log=d/'engine.log'
        result=subprocess.run([os.getenv('GODOT','godot'),'--headless','--audio-driver','Dummy','--path',project,'--log-file',log,'--script','res://tests/cloud_inbox.gd'],env=env,timeout=48)
        out=log.read_text('utf8')
        print(out[-1400:])
        assert result.returncode==0 and 'INBOX PASS' in out and 'ERROR:' not in out
        c=sqlite3.connect(db)
        assert c.execute('select count(*),sum(amount) from ops_receipts').fetchone()==(3,150)
        c.close()
        print('SQLITE PASS')
        log=d/'cloud_only.log'
        result=subprocess.run([os.getenv('GODOT','godot'),'--headless','--audio-driver','Dummy','--path',project,'--log-file',log,'--script','res://tests/cloud_only.gd'],env=env,timeout=48)
        out=log.read_text('utf8')
        print(out[-1800:])
        assert result.returncode==0 and 'CLOUD ONLY PASS' in out and 'ERROR:' not in out
        from contextlib import closing
        with closing(sqlite3.connect(db)) as check:
            row=check.execute("select saves.data from saves join users on users.id=saves.user_id where users.username=?",('only_test',)).fetchone()
            assert json.loads(row[0])['balance']==16790
        assert not list(d.rglob('casino_save_v1.json*')) and not list(d.rglob('casino_manual_slot.json*'))
        print('EXIT FLUSH PASS')
    finally:
        proc.terminate()
        proc.wait(8)
