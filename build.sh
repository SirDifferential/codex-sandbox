#!/usr/bin/env bash
set -euo pipefail

# Use the Dockerfile and companion files beside this script.
case "${1-}" in
  "") backend=cpu ;;
  --cuda) backend=cuda ;;
  *) echo "usage: bash build.sh [--cuda]" >&2; exit 2 ;;
esac
docker build --build-arg "LLAMA_BACKEND=$backend" -t codex-sandbox:latest \
  "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
