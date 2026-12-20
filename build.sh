#!/usr/bin/env bash
set -euo pipefail

# Use the Dockerfile and companion files beside this script.
docker build -t codex-sandbox:latest "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
