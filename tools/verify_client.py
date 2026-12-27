"""校验交接时的客户端快照。仅使用标准库，不访问网络。"""
from pathlib import Path
import hashlib, sys
root = Path(__file__).resolve().parents[1]
def main():
    manifest = root / "CLIENT_SHA256SUMS"
    errors = []
    expected = set()
    for row in manifest.read_text("utf8").splitlines():
        digest, name = row.split("  ", 1)
        target = root / name
        if not target.resolve().is_relative_to(root) or target.is_symlink() or name in expected:
            raise ValueError("invalid path: " + name)
        expected.add(name)
        if not target.is_file() or hashlib.sha256(target.read_bytes()).hexdigest() != digest:
            errors.append(name)
    for target in (root / "client").rglob("*"):
        if not target.is_file() or ".godot" in target.parts or "__pycache__" in target.parts:
            continue
        name = target.relative_to(root).as_posix()
        if name not in expected:
            errors.append("unexpected: " + name)
    if errors:
        print("\n".join(errors))
        return 1
    print("SHA-256 PASS", len(expected))
    return 0

if __name__ == "__main__":
    sys.exit(main())
