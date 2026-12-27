#!/usr/bin/env python3
"""金牌会自建服务运维 CLI：账号管理、邮件/兑换码/活动/公告投放、备份与恢复。

仅在本机对数据库文件操作，不开放任何网络管理接口。
用法示例：
  python admin_cli.py users
  python admin_cli.py ban <user_id> / unban <user_id>
  python admin_cli.py mail --id WELCOME --title 欢迎 --content 你好 --coins 1000
  python admin_cli.py code --id FREE2026 --coins 500 --limit 100
  python admin_cli.py activity --id spring --title 春季活动 --coins 2000
  python admin_cli.py announce --title 公告 --content 维护通知
  python admin_cli.py backup ./backups
  python admin_cli.py restore ./backups/xxx.db
"""
import argparse
import datetime as dt
import json
import shutil
import sqlite3
import time
from contextlib import closing
from pathlib import Path

import app as api
import ops

START = "2020-01-01T00:00:00Z"
END = "2099-01-01T00:00:00Z"


def _conn():
    conn = api.db()
    ops.migrate(conn)
    return conn


def _put_item(kind, item_id, payload):
    with closing(_conn()) as c:
        c.execute(
            "INSERT INTO ops_items(kind,id,payload,enabled,created) VALUES(?,?,?,1,?) "
            "ON CONFLICT(kind,id) DO UPDATE SET payload=excluded.payload, enabled=1",
            (kind, item_id, json.dumps(payload, ensure_ascii=False), int(time.time())),
        )
        ops.audit(c, "cli", "投放 " + kind, item_id)
        c.commit()
    print(f"{kind} {item_id} 已投放")


def cmd_users(_args):
    with closing(_conn()) as c:
        rows = c.execute(
            """SELECT u.id,u.username,u.created_at,COALESCE(o.banned,0),s.version
               FROM users u LEFT JOIN ops_users o ON o.uid=u.id
               LEFT JOIN saves s ON s.user_id=u.id ORDER BY u.id"""
        ).fetchall()
    for r in rows:
        print(r[0], r[1], "banned" if r[3] else "active", "save_version", r[4])


def cmd_ban(args, banned):
    with closing(_conn()) as c:
        c.execute(
            "INSERT INTO ops_users(uid,banned) VALUES(?,?) "
            "ON CONFLICT(uid) DO UPDATE SET banned=excluded.banned",
            (args.user_id, 1 if banned else 0),
        )
        ops.audit(c, "cli", "停用账号" if banned else "恢复账号", args.user_id)
        c.commit()
    print("已停用" if banned else "已恢复", args.user_id)


def cmd_mail(args):
    _put_item("mail", args.id, {
        "id": args.id, "uid": args.uid, "title": args.title, "content": args.content,
        "start": args.start, "end": args.end, "coins": args.coins, "limit": args.limit,
    })


def cmd_code(args):
    _put_item("code", args.id.upper(), {
        "id": args.id.upper(), "uid": 0, "title": "兑换码", "content": "",
        "start": args.start, "end": args.end, "coins": args.coins, "limit": args.limit,
    })


def cmd_activity(args):
    _put_item("activities", args.id, {
        "id": args.id, "title": args.title, "description": args.description,
        "start": args.start, "end": args.end, "reward": {"coins": args.coins},
        "image_url": args.image_url,
    })


def cmd_announce(args):
    item_id = args.id or dt.datetime.now(dt.timezone.utc).strftime("notice-%Y%m%d%H%M%S")
    _put_item("announcements", item_id, {
        "id": item_id, "title": args.title, "content": args.content,
        "start": args.start, "end": args.end,
    })


def cmd_backup(args):
    name = ops.backup(api, args.folder)
    print("备份完成", Path(args.folder) / name)


def cmd_restore(args):
    src = Path(args.file)
    with closing(sqlite3.connect(src)) as check:
        ok = check.execute("PRAGMA integrity_check").fetchone()[0]
    if ok != "ok":
        raise SystemExit("备份文件完整性校验失败，未恢复")
    api.DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    if api.DB_PATH.exists():
        shutil.copy2(api.DB_PATH, api.DB_PATH.with_suffix(f".pre-restore-{stamp}.db"))
    shutil.copy2(src, api.DB_PATH)
    print("已恢复到", api.DB_PATH, "（恢复前数据库已另存 .pre-restore 副本）")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("users").set_defaults(fn=cmd_users)
    for name, banned in (("ban", True), ("unban", False)):
        sp = sub.add_parser(name)
        sp.add_argument("user_id", type=int)
        sp.set_defaults(fn=lambda a, b=banned: cmd_ban(a, b))
    sp = sub.add_parser("mail")
    sp.add_argument("--id", required=True)
    sp.add_argument("--title", required=True)
    sp.add_argument("--content", default="")
    sp.add_argument("--coins", type=int, default=0)
    sp.add_argument("--uid", type=int, default=0, help="0=全体玩家")
    sp.add_argument("--limit", type=int, default=0, help="0=不限名额")
    sp.add_argument("--start", default=START)
    sp.add_argument("--end", default=END)
    sp.set_defaults(fn=cmd_mail)
    sp = sub.add_parser("code")
    sp.add_argument("--id", required=True)
    sp.add_argument("--coins", type=int, required=True)
    sp.add_argument("--limit", type=int, default=0)
    sp.add_argument("--start", default=START)
    sp.add_argument("--end", default=END)
    sp.set_defaults(fn=cmd_code)
    sp = sub.add_parser("activity")
    sp.add_argument("--id", required=True)
    sp.add_argument("--title", required=True)
    sp.add_argument("--description", default="")
    sp.add_argument("--coins", type=int, required=True)
    sp.add_argument("--image-url", default="")
    sp.add_argument("--start", default=START)
    sp.add_argument("--end", default=END)
    sp.set_defaults(fn=cmd_activity)
    sp = sub.add_parser("announce")
    sp.add_argument("--id", default="")
    sp.add_argument("--title", required=True)
    sp.add_argument("--content", default="")
    sp.add_argument("--start", default=START)
    sp.add_argument("--end", default=END)
    sp.set_defaults(fn=cmd_announce)
    sp = sub.add_parser("backup")
    sp.add_argument("folder")
    sp.set_defaults(fn=cmd_backup)
    sp = sub.add_parser("restore")
    sp.add_argument("file")
    sp.set_defaults(fn=cmd_restore)
    args = p.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
