#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && /usr/bin/time -p pwd)"
cd "$PROJECT_DIR"

PORT="${PORT:-${APP_PORT:-3000}}"
DIST_DIR="$PROJECT_DIR/dist"
WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

/usr/bin/time -p mkdir -p "$DIST_DIR" "$WEB_DIR"
/usr/bin/time -p rm -rf "$DIST_DIR"
/usr/bin/time -p mkdir -p "$DIST_DIR"
/usr/bin/time -p cp -a public/. "$DIST_DIR/"

/usr/bin/time -p test -f "$DIST_DIR/index.html"
/usr/bin/time -p python3 - "$WEB_DIR/deployment-output.json" "$PROJECT_DIR" "$DIST_DIR" <<'PY'
import json, sys
out, project, directory = sys.argv[1:]
with open(out, 'w', encoding='utf-8') as f:
    json.dump({"project": project, "directory": directory}, f)
PY

cd "$DIST_DIR"
exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0
