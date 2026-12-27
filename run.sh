#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 /host/workdir [extra docker args...]" >&2
  exit 2
fi

KEY=`cat ~/.codex-key`

HOST_WORKDIR="$1"
shift

# Optional: only passed into the container if ~/.claude-key exists.
CLAUDE_ARGS=()
if [[ -r ~/.claude-key ]]; then
  CLAUDE_ARGS=(--env "ANTHROPIC_API_KEY=$(cat ~/.claude-key)")
fi

if [[ ! -d "${HOST_WORKDIR}" ]]; then
  echo "error: host workdir does not exist: ${HOST_WORKDIR}" >&2
  exit 1
fi

IMAGE_NAME="${IMAGE_NAME:-codex-sandbox:latest}"
GPU_ARGS=()
backend=$(docker image inspect --format '{{ index .Config.Labels "codex-sandbox.llama-backend" }}' "$IMAGE_NAME")
if [[ "$backend" == cuda ]]; then
  GPU_ARGS=(--gpus device=0 --env NVIDIA_DRIVER_CAPABILITIES=compute,utility)
fi

sudo bash host-network-guard.sh apply
echo "host network guard up"

RUN_UID="${RUN_UID:-$(id -u)}"
RUN_GID="${RUN_GID:-$(id -g)}"
docker run --rm -it \
  --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,nodev \
  --tmpfs /var/tmp:rw,noexec,nosuid,nodev \
  --cap-drop=ALL \
  --security-opt no-new-privileges \
  --env HOME=/work \
  --env CODEX_HOME=/work/.codex \
  --env CLAUDE_CONFIG_DIR=/work/.claude \
  "${CLAUDE_ARGS[@]}" \
  --env OPENAI_API_KEY=$KEY \
  --pids-limit=256 \
  --memory=30g \
  --cpus=8 \
  "${GPU_ARGS[@]}" \
  --user="${RUN_UID}:${RUN_GID}" \
  --mount type=bind,src="${HOST_WORKDIR}",dst=/work,readonly=false \
  "${IMAGE_NAME}" \
  "$@"
