#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL.}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an evidence directory outside the project.}"
CAPTURE_DIR="$(/usr/bin/time -p bash -c 'mkdir -p "$1" && cd "$1" && pwd' _ "$CAPTURE_DIR")"
case "$CAPTURE_DIR/" in
  "$PROJECT_DIR/"*) echo "CAPTURE_DIR must be outside the project directory." >&2; exit 1 ;;
esac
RUNTIME_DIR="${RUNTIME_DIR:-$PROJECT_DIR/.omgithub}"
export RUNTIME_DIR CAPTURE_DIR CAPTURE_URL

/usr/bin/time -p node "$RUNTIME_DIR/scripts/default-capture.mjs"
