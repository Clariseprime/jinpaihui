#!/usr/bin/env python3
"""金牌会服务端入口：账号/云存档/活动领奖（app.py）+ 邮件/兑换/公告运营扩展（ops.py）。

启动：uvicorn main:app --host 127.0.0.1 --port 18080
环境变量见 .env.example。
"""
import app as api
import ops

ops.install(api)

# /api/config 合并运营扩展写入的活动与公告（ops_items），文件配置为底。
# 移除 app.py 注册的原路由，换上合并版处理函数。
api.app.router.routes = [
    r for r in api.app.router.routes if getattr(r, "path", None) != "/api/config"
]


@api.app.get("/api/config")
def get_config():
    from fastapi.responses import JSONResponse

    cfg = ops.merged(api.CONFIG_PATH, api.db)
    cfg.setdefault("activities", [])
    cfg.setdefault("announcements", [])
    cfg.setdefault("capabilities", {})["server_claim"] = api.SERVER_CLAIM_ENABLED
    return JSONResponse(cfg)

app = api.app

if __name__ == "__main__":
    import os

    import uvicorn

    uvicorn.run(
        app,
        host=os.environ.get("JINPAIHUI_HOST", "127.0.0.1"),
        port=int(os.environ.get("JINPAIHUI_PORT", "18080")),
    )
