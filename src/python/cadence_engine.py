import json
import sys
from cadence_core import run_tree, scan_media

def emit(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload) + "\n")
    sys.stdout.flush()

def main() -> None:
    if len(sys.argv) < 3:
        emit({"event": "error", "message": "Invalid arguments"})
        sys.exit(1)
    mode = sys.argv[1]
    target = sys.argv[2]
    if mode == "scan":
        photos, videos = scan_media(target)
        emit({"event": "scan", "photos": photos, "videos": videos})
    elif mode == "run":
        sort_order = sys.argv[3] if len(sys.argv) > 3 else "photos_first"
        prefix = sys.argv[4] if len(sys.argv) > 4 else ""
        run_tree(target, sort_order, prefix, emit)
    else:
        emit({"event": "error", "message": "Invalid mode"})
        sys.exit(1)

if __name__ == "__main__":
    main()
