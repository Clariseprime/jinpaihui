#!/usr/bin/env python3
"""服务端冒烟测试：临时空库起服务，验证注册/登录/云存档/活动领奖/邮件/兑换/公告/退出。

用法：python tests/smoke_test.py（需已安装 requirements.txt）
"""
import json
import os
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parents[1]


def call(base, method, path, body=None, token=None):
    req = urllib.request.Request(
        base + path,
        data=json.dumps(body).encode() if body is not None else None,
        method=method,
        headers={
            "Content-Type": "application/json",
            **({"Authorization": "Bearer " + token} if token else {}),
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def main():
    with tempfile.TemporaryDirectory(prefix="jph-smoke-") as tmp:
        tmp = Path(tmp)
        (tmp / "config.json").write_text(json.dumps({
            "activities": [{
                "id": "welcome", "title": "欢迎", "description": "",
                "start": "2020-01-01T00:00:00Z", "end": "2099-01-01T00:00:00Z",
                "reward": {"coins": 1000}, "image_url": "",
            }],
            "announcements": [{"title": "公告", "content": "冒烟测试"}],
        }), encoding="utf-8")
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        env = dict(
            os.environ,
            JINPAIHUI_DATA_DIR=str(tmp),
            JINPAIHUI_DB_PATH=str(tmp / "test.db"),
            JINPAIHUI_CONFIG=str(tmp / "config.json"),
            JINPAIHUI_UPDATES_DIR=str(tmp),
            SERVER_CLAIM_ENABLED="1",
            NO_PROXY="127.0.0.1",
        )
        proc = subprocess.Popen(
            [sys.executable, "-m", "uvicorn", "main:app",
             "--host", "127.0.0.1", "--port", str(port), "--log-level", "error"],
            cwd=SERVER_DIR, env=env,
        )
        base = f"http://127.0.0.1:{port}"
        try:
            for _ in range(100):
                try:
                    if call(base, "GET", "/api/health")[0] == 200:
                        break
                except OSError:
                    time.sleep(0.1)
            # 投放邮件与兑换码（运维 CLI，同一临时库）
            for argv in (
                ["mail", "--id", "M1", "--title", "测试邮件", "--coins", "100"],
                ["code", "--id", "FREE2026", "--coins", "50"],
                ["announce", "--id", "n1", "--title", "CLI公告", "--content", "来自CLI"],
            ):
                subprocess.run([sys.executable, "admin_cli.py", *argv],
                               cwd=SERVER_DIR, env=env, check=True, capture_output=True)

            status, reg = call(base, "POST", "/api/register",
                               {"username": "smoke", "password": "smoke-pw"})
            assert status == 200 and reg["token"], reg
            token = reg["token"]
            assert call(base, "POST", "/api/register",
                        {"username": "smoke", "password": "smoke-pw"})[0] == 409
            status, login = call(base, "POST", "/api/login",
                                 {"username": "smoke", "password": "smoke-pw"})
            assert status == 200, login

            status, save = call(base, "GET", "/api/save", token=token)
            assert save == {"data": {}, "updated_at": 0, "version": 0}, save
            status, put = call(base, "PUT", "/api/save",
                               {"data": {"balance": 500, "claimed": []}, "version": 0},
                               token)
            assert status == 200 and put["version"] == 1, put
            assert call(base, "PUT", "/api/save",
                        {"data": {"balance": 1}, "version": 0}, token)[0] == 409

            status, cfg = call(base, "GET", "/api/config")
            assert cfg["capabilities"]["server_claim"] is True, cfg
            assert any(a["id"] == "welcome" for a in cfg["activities"]), cfg
            assert any(a["title"] == "CLI公告" for a in cfg["announcements"]), cfg

            status, claim = call(base, "POST", "/api/claim",
                                 {"activity_id": "welcome", "version": 1}, token)
            assert status == 200 and claim["balance"] == 1500 and claim["version"] == 2, claim
            status, again = call(base, "POST", "/api/claim",
                                 {"activity_id": "welcome", "version": 2}, token)
            assert again["already_claimed"] is True and again["balance"] == 1500, again

            status, mail = call(base, "GET", "/api/mail", token=token)
            assert any(i["id"] == "M1" and not i["claimed"] for i in mail["items"]), mail
            status, got = call(base, "POST", "/api/mail/claim",
                               {"id": "M1", "version": 2}, token)
            assert got["balance"] == 1600 and got["version"] == 3, got

            status, redeem = call(base, "POST", "/api/redeem",
                                  {"id": "free2026", "version": 3}, token)
            assert redeem["balance"] == 1650 and redeem["version"] == 4, redeem
            status, redeem2 = call(base, "POST", "/api/redeem",
                                   {"id": "FREE2026", "version": 4}, token)
            assert redeem2["already_claimed"] is True, redeem2

            status, save = call(base, "GET", "/api/save", token=token)
            assert save["data"]["balance"] == 1650 and save["version"] == 4, save

            assert call(base, "POST", "/api/logout", {}, token)[0] == 200
            assert call(base, "GET", "/api/save", token=token)[0] == 401
            print("SMOKE PASS")
        finally:
            proc.terminate()
            proc.wait(8)


if __name__ == "__main__":
    main()
