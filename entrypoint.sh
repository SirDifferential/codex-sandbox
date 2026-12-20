#!/usr/bin/env bash
set -euo pipefail

umask 077

if [[ ! -d /work ]]; then
  echo "error: /work is missing; bind-mount a writable work directory." >&2
  exit 1
fi

if [[ ! -w /work ]]; then
  echo "error: /work is not writable; bind-mount a writable work directory." >&2
  exit 1
fi

# Cargo needs a writable registry even when using --offline. Leave existing
# registries and custom Cargo homes alone. Never execute build scripts here.
export CARGO_HOME="${CARGO_HOME:-/work/.cargo}"
if [[ "$CARGO_HOME" == /work/.cargo && ! -e "$CARGO_HOME/registry" && ! -L "$CARGO_HOME/registry" ]]; then
  mkdir -p "$CARGO_HOME"
  cp -R /opt/cargo-seed/registry "$CARGO_HOME/"
fi

# Force codex and claude state under /work
export HOME=/work
export CODEX_HOME=/work/.codex
export CLAUDE_CONFIG_DIR=/work/.claude

mkdir -p "${CODEX_HOME}" "${CLAUDE_CONFIG_DIR}"
cp /home/ubuntu/AGENTS.md "${CODEX_HOME}/AGENTS.md"
# Claude Code reads user-level instructions from CLAUDE.md, not AGENTS.md.
cp /home/ubuntu/AGENTS.md "${CLAUDE_CONFIG_DIR}/CLAUDE.md"
if [[ "$#" -eq 0 ]]; then
  # HOME intentionally points at /work, so Bash would otherwise look for its
  # startup files there. Load the image-provided interactive configuration
  # explicitly instead of relying on ~/.bashrc resolution.
  exec /bin/bash --rcfile /home/ubuntu/.bashrc -i
fi

exec /bin/bash "$@"
