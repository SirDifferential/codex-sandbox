# Codex Sandbox (Semi-Airgapped)

This container setup runs Codex CLI (and optionally Claude Code) with a read-only root filesystem and a mandatory writable work directory at `/work`. LAN access is blocked at the host with nftables while public internet remains open. USB devices are not passed through. The optional CUDA image requests NVIDIA GPU 0.

The container has the necessary tools for basic C and C++ coding, as well as 32-bit wine, winetricks, dotnet40, and reverse engineering tools. 64-bit wine is also available but unconfigured.

## Build

```bash
docker build -t codex-sandbox:latest ~/codex-sandbox
```

## Rustaaja

The image builds `rustaaja-cli` from Rustaaja 1.0.0 at the pinned `RUSTAAJA_REV` in the Dockerfile and installs the matching project guide alongside the [Rustaaja skill](skills/rustaaja/SKILL.md). To update, set the pin to a full commit ID containing `docs/project-AGENTS.md`, update the expected CLI version in the Dockerfile smoke test and rebuild. The sandbox builds independently of any local Rustaaja checkout.

Start a fresh container with a book mounted at `/work`. Run `rustaaja-cli --version` and `rustaaja-cli validate` in the shell, or invoke the skill in Codex with `$rustaaja validate this book and report warnings`. Codex discovers the skill under `/etc/codex/skills/rustaaja/` across workspaces. No per-book copy is required.

For a one-time transfer, mount a workspace containing the source and destination and ask Codex to `$scrivener-to-rustaaja import Draft.scriv into my-book`. The [import skill](skills/scrivener-to-rustaaja/SKILL.md) preserves binder order and visual names, reuses existing markup and leaves export profiles unchanged. Specify “compiled selection only” to limit the transfer to that selection.

The sandbox instructions reserve creative writing for the author. Proofreading and fixes require explicit permission. These are agent instructions. The project mount remains writable.

## Apply LAN Guard (nftables)

The guard installs drop rules into Docker's `DOCKER-USER` chain for both `ip` and `ip6`, and uses a dedicated `codex_sandbox` table to store the discovered Docker bridge interface set.

```bash
sudo ~/codex-sandbox/host-network-guard.sh apply
```

Check status:

```bash
sudo ~/codex-sandbox/host-network-guard.sh status
```

Remove:

```bash
sudo ~/codex-sandbox/host-network-guard.sh remove
```

## API key

Create an OpenAI API key and save it to `~/.codex-key` on the host. `run.sh` reads this file and passes it into the container as `OPENAI_API_KEY`.

Optionally, to use Claude Code, save an Anthropic API key to `~/.claude-key` on the host. `run.sh` passes it into the container as `ANTHROPIC_API_KEY` if the file exists. Without a key, `claude` prompts you to log in inside the container; the login is stored under `/work/.claude`.

## Run

```bash
bash ~/codex-sandbox/run.sh /path/to/workdir
```

Inside container:

```
codex
```

Or, for Claude Code:

```
claude
```

You may have to point Codex to read AGENTS.md in case the file is not read automatically. For Claude Code, the entrypoint copies the same file to `/work/.claude/CLAUDE.md`.

## Security Notes

- Root filesystem is read-only; only `/work` is writable.
- `/work` is mounted from the host workdir you pass to `run.sh`.
- The CUDA launcher requests GPU 0 for compute and monitoring. Neither build uses privileged mode.
- All Linux capabilities dropped and no-new-privileges enforced.
- LAN access blocked for Docker bridge networks using nftables; public internet remains open.
- The container runs as user `ubuntu`, with `HOME`, `CODEX_HOME` and `CLAUDE_CONFIG_DIR` forced under `/work` by the entrypoint.

## Rust and publishing tools

Run `bash build.sh` from this checkout, or pass its absolute path to Bash. The script uses the directory containing the script as the build context. Keep the companion files including .dockerignore together. The build downloads toolchains and release archives. A rebuild requires public internet access.

The Rust builder provides rustc 1.85.0, Cargo, rustfmt and Clippy. It fetches dependencies listed in rust-seed.toml without access to the project. During the image build, an unprivileged user checks the relocated binaries and cache with a tiny offline crate. The entrypoint seeds /work/.cargo/registry only when absent. Existing registries are left alone. If a custom Cargo home is needed, copy /opt/cargo-seed/registry into a fresh writable directory and set CARGO_HOME to that directory.

For a new project with the cached dependencies use `cargo generate-lockfile --offline` once. Keep the resulting project lockfile. Then run

```bash
cargo fmt --all -- --check
cargo clippy --locked --offline --all-targets -- -D warnings
cargo test --locked --offline
```

The cache is a bootstrap aid. Refresh rust-seed.toml and rebuild if new dependencies are needed. It does not replace a project lockfile.

The image also installs checksum-verified Typst 0.15.1, EB Garamond, EPUBCheck 5.2.1 and ODF 1.3 schemas. Ubuntu supplies headless Writer, UNO, xmllint, qpdf, HarfBuzz and Poppler. Record actual package versions before testing artifacts. Use a separate profile for each Writer smoke test, for example

```bash
profile=$(mktemp -d)
libreoffice "-env:UserInstallation=file://$profile" --headless --version
epubcheck --version
typst --version
pdfinfo -v
xmllint --nonet --noout "$ODF_SCHEMA_DIR/document.rng" "$ODF_SCHEMA_DIR/manifest.rng"
```

## Qt desktop development

Rebuild with `bash build.sh`. Keep `gui-tools.md`, `check-qt-toolchain` and `with-headless-wayland` beside the Dockerfile. Ubuntu 24.04 provides Qt 6 Widgets, Test, SVG and image plugins, Qt tools, CMake, CTest, Ninja, clang-format, toml++, GNU libunistring and Hunspell headers, and the US English Hunspell dictionary. The final unprivileged build step compiles a temporary C++20 program and runs it offscreen. It checks moc, Qt Test keyboard input, PNG and JPEG support, SVG rendering support, TOML parsing and English spelling lookup.

Run these commands from a writable directory on the work mount after starting the new container. The runtime mounts /tmp with execution disabled.

```bash
check-qt-toolchain
with-headless-wayland check-qt-toolchain
QT_QPA_PLATFORM=xcb xvfb-run -a check-qt-toolchain
```

For native Wayland tests, prefix your command with `with-headless-wayland`. It starts Weston with a software renderer and a private socket, waits for a successful Wayland connection, runs the command and stops Weston. It needs no host display socket or additional container privileges. This tests the Wayland client backend. Verify real keyboard layouts, IME, accessibility, window management and mixed monitor scaling separately on a desktop.

## Local llama.cpp tools

Run `bash build.sh` for CPU only, or use the following commands from the sandbox checkout for an RTX 3070 with the NVIDIA Container Toolkit configured on the host.

```bash
bash build.sh --cuda
bash run.sh /path/to/workdir
```

Both builds replace `codex-sandbox:latest`. Recreate the container after switching builds. The launcher checks the local image label and requests GPU 0 with compute and utility access only for CUDA builds. Inside the new sandbox, verify that both commands list the NVIDIA GPU.

```bash
nvidia-smi -L
llama-server --list-devices
```

For a local smoke test with a supplied model, set `GGUF` to its absolute path. Check the startup log for CUDA buffers and a nonzero number of layers offloaded.

```bash
llama-cli --offline --no-mmproj --model "$GGUF" --gpu-layers 4 --ctx-size 2048 --single-turn -n 8 -p "Return the digit 1."
```

The Dockerfile pins [llama.cpp v1.2.0](https://github.com/ggml-org/llama.cpp/releases/tag/v1.2.0) and limits compilation to two jobs. Both builds support OpenMP. The CUDA build uses the Ubuntu 24.04 CUDA 12.8.1 development image and targets compute capability 8.6. For another architecture use `docker build --build-arg LLAMA_BACKEND=cuda --build-arg LLAMA_CUDA_ARCH=86 -t codex-sandbox:latest .` with the appropriate architecture number. Only the CUDA runtime and cuBLAS libraries accompany the executables. The NVIDIA driver comes from the host. CUDA virtual memory management is disabled so build checks can run without the host driver. The web UI and HTTPS support remain disabled.

The image checks `llama-server --version` and `llama-cli --version` as the sandbox user. It ships no models and starts no inference service. For authorized local trials, supply a GGUF file under the work mount and bind any server to loopback. Keep models out of the repository. Installing these tools leaves Rustaaja’s optional inference feature disabled.
