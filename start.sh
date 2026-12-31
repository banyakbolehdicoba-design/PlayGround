#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-3000}"
export PORT

run_timed() {
  /usr/bin/time -p "$@"
}

run_timed bash -c 'cd "$1" && pwd' _ "$PROJECT_DIR"
cd "$PROJECT_DIR"

# This static project has no package dependencies today, but install any declared
# npm dependencies before serving so the startup remains correct if they are added.
run_timed npm install --ignore-scripts --no-audit --no-fund --package-lock=false

# public/ is the built static deployment directory; no compilation step is needed.
DEPLOYMENT_OUTPUT="/home/runner/work/_temp/omgithub-web/deployment-output.json"
run_timed mkdir -p "$(dirname "$DEPLOYMENT_OUTPUT")"
run_timed node -e 'const fs=require("node:fs"); const p=process.argv[1]; const d=process.argv[2]; fs.writeFileSync(p, JSON.stringify({project:d, directory: d + "/public"}));' "$DEPLOYMENT_OUTPUT" "$PROJECT_DIR"
if [[ -n "${OPENCODE_WEB_DIR:-}" && "$OPENCODE_WEB_DIR/deployment-output.json" != "$DEPLOYMENT_OUTPUT" ]]; then
  run_timed mkdir -p "$OPENCODE_WEB_DIR"
  run_timed cp "$DEPLOYMENT_OUTPUT" "$OPENCODE_WEB_DIR/deployment-output.json"
fi

# Keep the server in the foreground for the controller-owned app-server session.
run_timed node server.js
