#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
[[ "$PORT" =~ ^[0-9]+$ ]] && (( PORT > 0 && PORT < 65536 )) || { echo "PORT must be between 1 and 65535." >&2; exit 1; }

run() {
  /usr/bin/time -p "$@"
}

static_dir=""
if [[ -f package.json ]]; then
  if [[ -f package-lock.json || -f npm-shrinkwrap.json ]]; then
    run npm ci --no-audit --no-fund
  else
    run npm install --no-audit --no-fund
  fi
  if run node -e "process.exit(require('./package.json').scripts?.build ? 0 : 1)"; then
    run npm run build
  fi
  for candidate in dist build out; do
    if [[ -f "$PROJECT_DIR/$candidate/index.html" ]]; then
      static_dir="$PROJECT_DIR/$candidate"
      break
    fi
  done
fi

if [[ -z "$static_dir" ]]; then
  for candidate in dist build out .; do
    if [[ -f "$PROJECT_DIR/$candidate/index.html" ]]; then
      static_dir="$PROJECT_DIR/$candidate"
      break
    fi
  done
fi

# Keep the deployment contract valid even when a checkout has no generated app.
# This diagnostic page is only used when the project contains no static entrypoint.
if [[ -z "$static_dir" ]]; then
  static_dir="$PROJECT_DIR/dist"
  run mkdir -p "$static_dir"
  run node -e 'const fs=require("node:fs"); fs.writeFileSync(process.argv[1], `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Project build required</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#10131b;color:#f2f4fa;font:16px/1.6 system-ui,sans-serif}.card{max-width:620px;margin:24px;padding:36px;border:1px solid #343a49;border-radius:20px;background:#191e2a}h1{margin-top:0;color:#ffca69}</style><main class="card"><h1>Project build required</h1><p>No application entrypoint was present in this checkout. Add an <code>index.html</code> or a supported package build, then restart the preview.</p></main></html>\n`)' "$static_dir/index.html"
fi

deployment_metadata_dir="/home/runner/work/_temp/omgithub-web"
run mkdir -p "$deployment_metadata_dir"
run node -e 'const fs=require("node:fs"); const path=require("node:path"); fs.writeFileSync(process.argv[1], JSON.stringify({project:path.resolve(process.argv[2]),directory:path.resolve(process.argv[3])})+"\n")' \
  "$deployment_metadata_dir/deployment-output.json" "$PROJECT_DIR" "$static_dir"

export PROJECT_STATIC_DIR="$static_dir"
run node --input-type=module -e '
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { resolve, extname, join } from "node:path";
const root = resolve(process.env.PROJECT_STATIC_DIR);
const mime = {".html":"text/html; charset=utf-8", ".js":"text/javascript; charset=utf-8", ".mjs":"text/javascript; charset=utf-8", ".css":"text/css; charset=utf-8", ".json":"application/json", ".svg":"image/svg+xml", ".png":"image/png", ".jpg":"image/jpeg", ".jpeg":"image/jpeg", ".webp":"image/webp", ".woff2":"font/woff2", ".wasm":"application/wasm"};
const server = createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, "http://localhost").pathname);
    const file = resolve(root, "." + pathname);
    if (file !== root && !file.startsWith(root + "/")) { res.writeHead(403).end("Forbidden"); return; }
    const info = await stat(file);
    const target = info.isDirectory() ? join(file, "index.html") : file;
    const body = await readFile(target);
    res.writeHead(200, {"Content-Type": mime[extname(target)] || "application/octet-stream", "Cache-Control":"no-cache"});
    res.end(body);
  } catch { res.writeHead(404, {"Content-Type":"text/plain; charset=utf-8"}).end("Not found"); }
});
server.listen(Number(process.env.PORT), "0.0.0.0", () => console.log(`Serving ${root} on port ${process.env.PORT}`));
'
