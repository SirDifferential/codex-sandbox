# Select cpu (default) or cuda with --build-arg LLAMA_BACKEND=cuda.
ARG LLAMA_BACKEND=cpu

# Keep rustup and its writable state in the builder. Ship the actual tools.
FROM rust:1.85.0-slim-bookworm@sha256:1829c432be4a592f3021501334d3fcca24f238432b13306a4e62669dec538e52 AS rust-tools
RUN rustup component add rustfmt clippy
WORKDIR /seed
COPY rust-seed.toml Cargo.toml
RUN set -eu; \
    mkdir src; \
    echo 'fn main() {}' > src/main.rs; \
    cargo fetch; \
    cargo check --offline --locked; \
    mkdir -p /seed/registry; \
    cp -R "$CARGO_HOME/registry/index" "$CARGO_HOME/registry/cache" /seed/registry/; \
    cp -a "$(rustc --print sysroot)" /opt/rust

# Build against the runtime's libunistring.so.5. Keep Cargo downloads and
# the checkout out of the final image. The guide comes from the same commit.
FROM ubuntu:24.04 AS rustaaja-build
COPY --from=rust-tools /opt/rust /opt/rust
ENV PATH="/opt/rust/bin:${PATH}"
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates git libunistring5 \
  && rm -rf /var/lib/apt/lists/*
WORKDIR /src
ARG RUSTAAJA_REV=0ec39095cd36a6577cf799c20652d1ba47bd34db
RUN git init -q \
  && git fetch --depth=1 https://github.com/SirDifferential/rustaaja.git "$RUSTAAJA_REV" \
  && git checkout --detach FETCH_HEAD \
  && test "$(git rev-parse HEAD)" = "$RUSTAAJA_REV" \
  && cargo build --locked --release --bin rustaaja-cli

# BuildKit skips the CUDA toolkit entirely for a CPU build. Both stages
# target the sandbox's Ubuntu 24.04 userspace.
FROM ubuntu:24.04 AS llama-cpu
FROM nvidia/cuda:12.8.1-devel-ubuntu24.04@sha256:520292dbb4f755fd360766059e62956e9379485d9e073bbd2f6e3c20c270ed66 AS llama-cuda
FROM llama-${LLAMA_BACKEND} AS llama-build
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential ca-certificates cmake git ninja-build \
  && rm -rf /var/lib/apt/lists/*
WORKDIR /src
ARG LLAMA_REV=7b923e60af99239b876f33c192b736623ab573cf
RUN git init -q \
  && git fetch --depth=1 https://github.com/ggml-org/llama.cpp.git "$LLAMA_REV" \
  && git checkout --detach FETCH_HEAD \
  && test "$(git rev-parse HEAD)" = "$LLAMA_REV"
ARG LLAMA_BACKEND
ARG LLAMA_CUDA_ARCH=86
# Without VMM the binaries load without libcuda.so.1 at image build time.
# Docker supplies the actual NVIDIA driver when launched with --gpus.
# The launcher exposes one GPU. Avoid linking the builder's multi-GPU NCCL library.
RUN set -eu; \
    mkdir -p /out/lib; \
    set -- -DGGML_CUDA=OFF; \
    if [ "$LLAMA_BACKEND" = cuda ]; then \
        set -- -DGGML_CUDA=ON -DGGML_CUDA_NO_VMM=ON -DGGML_CUDA_NCCL=OFF \
            "-DCMAKE_CUDA_ARCHITECTURES=$LLAMA_CUDA_ARCH"; \
        for lib in libcudart.so.12 libcublas.so.12 libcublasLt.so.12; do \
            install -m 0644 "/usr/local/cuda/lib64/$lib" "/out/lib/$lib"; \
        done; \
    fi; \
    cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release "$@" \
    -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_OPENMP=ON \
    -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_APP=OFF \
    -DLLAMA_BUILD_UI=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_OPENSSL=OFF \
  && cmake --build build --parallel 2 --target llama-server llama-cli \
  && strip build/bin/llama-server build/bin/llama-cli

FROM ubuntu:24.04

ARG CODEX_NPM_PKG=@openai/codex
ARG CLAUDE_NPM_PKG=@anthropic-ai/claude-code
ARG TARGETARCH=amd64

ARG GHIDRA_VERSION=12.1.3
ARG GHIDRA_BUILD_DATE=20260817
ARG GHIDRA_SHA256=93a5d11a9ad510622acaaf908c556a7b9b764d338e78a7567f3689bf5081fd54
ARG RADARE2_VERSION=6.2.0
ARG RADARE2_SHA256=eb82324e83315887fbee6f5d8632c982c593e056a87180f1bec5ccb06c463aeb
ARG DIE_VERSION=3.21
ARG DIE_SHA256=96e8e82e822e3ca8a829536312b92e8b241147fe38c8ab29c9dbfc1ab21aa25d
ARG CUTTER_VERSION=2.5.0
ARG CUTTER_SHA256=b8ad215d7a9e2af9e1f463511229f16e1f4745a0fb541413e5f4787f949ac0cf
ARG CAPA_VERSION=9.4.0
ARG CAPA_RULES_SHA256=79e37bb648dd7a912ff49e8d89bff022ea156d2567f8fe5080f9d6d03067ee02

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
  && mkdir -p /etc/apt/keyrings \
  && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key \
    | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
  && printf '%s\n' \
    'deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_20.x nodistro main' \
    > /etc/apt/sources.list.d/nodesource.list \
  && apt-get update \
  && apt-get install -y --no-install-recommends \
    build-essential \
    git \
    nodejs \
    tmux \
    vim \
    curl \
	xxd \
    jq \
    python3-pil \
    python3-pefile \
    ffmpeg \
    imagemagick \
    file \
    bubblewrap \
    ripgrep \
    binutils \
    cabextract \
    wine \
    winetricks \
    xvfb \
    wget \
    unzip \
    python3-venv \
    llvm \
    openjdk-21-jdk \
    libgl1 \
    libopengl0 \
    libxcb-cursor0 \
    libxcb-xinerama0 \
    libxcb-xkb1 \
    libxkbcommon-x11-0 \
	poppler-utils \
	python3-pip \
	python3-venv \
	tesseract-ocr \
	tesseract-ocr-fin \
    golang

ENV PIP_BREAK_SYSTEM_PACKAGES=1

RUN python3 -m pip install pdfplumber pypdf pytest
RUN python3 -m pip install pytesseract

# The upstream Linux packages for DIE, Cutter, and BinDiff are amd64-only.
RUN test "$TARGETARCH" = amd64

RUN set -eux; \
  ghidra_zip="ghidra_${GHIDRA_VERSION}_PUBLIC_${GHIDRA_BUILD_DATE}.zip"; \
  curl -fL --retry 3 \
    "https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_${GHIDRA_VERSION}_build/${ghidra_zip}" \
    -o "/tmp/${ghidra_zip}"; \
  echo "${GHIDRA_SHA256}  /tmp/${ghidra_zip}" | sha256sum -c -; \
  unzip -q "/tmp/${ghidra_zip}" -d /opt; \
  mv "/opt/ghidra_${GHIDRA_VERSION}_PUBLIC" /opt/ghidra; \
  rm "/tmp/${ghidra_zip}"

RUN set -eux; \
  radare2_deb="radare2_${RADARE2_VERSION}_amd64.deb"; \
  curl -fL --retry 3 \
    "https://github.com/radareorg/radare2/releases/download/${RADARE2_VERSION}/${radare2_deb}" \
    -o "/tmp/${radare2_deb}"; \
  echo "${RADARE2_SHA256}  /tmp/${radare2_deb}" | sha256sum -c -; \
  apt-get install -y --no-install-recommends "/tmp/${radare2_deb}"; \
  rm "/tmp/${radare2_deb}"

RUN set -eux; \
  die_deb="die_${DIE_VERSION}_Ubuntu_24.04_amd64.deb"; \
  curl -fL --retry 3 \
    "https://github.com/horsicq/DIE-engine/releases/download/${DIE_VERSION}/${die_deb}" \
    -o "/tmp/${die_deb}"; \
  echo "${DIE_SHA256}  /tmp/${die_deb}" | sha256sum -c -; \
  apt-get install -y --no-install-recommends "/tmp/${die_deb}"; \
  rm "/tmp/${die_deb}"

# Extracting the AppImage makes Cutter usable in containers without FUSE.
RUN set -eux; \
  cutter_appimage="Cutter-v${CUTTER_VERSION}-Linux-x86_64.AppImage"; \
  curl -fL --retry 3 \
    "https://github.com/rizinorg/cutter/releases/download/v${CUTTER_VERSION}/${cutter_appimage}" \
    -o "/tmp/${cutter_appimage}"; \
  echo "${CUTTER_SHA256}  /tmp/${cutter_appimage}" | sha256sum -c -; \
  chmod +x "/tmp/${cutter_appimage}"; \
  cd /opt; \
  "/tmp/${cutter_appimage}" --appimage-extract; \
  mv squashfs-root cutter; \
  ln -s /opt/cutter/AppRun /usr/local/bin/cutter; \
  rm "/tmp/${cutter_appimage}"

RUN set -eux; \
  curl -fL --retry 3 \
    "https://github.com/google/bindiff/releases/download/v8/bindiff_8_amd64.deb" \
    -o /tmp/bindiff_8_amd64.deb; \
  curl -fL --retry 3 \
    "https://github.com/google/bindiff/releases/download/v8/bindiff_8_amd64.deb.asc" \
    -o /tmp/bindiff_8_amd64.deb.asc; \
  gpg --batch --keyserver hkps://keyserver.ubuntu.com \
    --recv-keys 7721F63BD38B4796; \
  gpg --batch --verify /tmp/bindiff_8_amd64.deb.asc /tmp/bindiff_8_amd64.deb; \
  apt-get install -y --no-install-recommends /tmp/bindiff_8_amd64.deb; \
  rm /tmp/bindiff_8_amd64.deb /tmp/bindiff_8_amd64.deb.asc; \
  rm -rf /root/.gnupg

# Avoid the standalone PyInstaller binary, which extracts shared libraries to
# a temporary filesystem and fails when that filesystem disallows mmap/exec.
RUN set -eux; \
  python3 -m venv /opt/capa-venv; \
  /opt/capa-venv/bin/pip install --no-cache-dir "flare-capa==${CAPA_VERSION}"; \
  capa_rules_zip="capa-rules-v${CAPA_VERSION}.zip"; \
  curl -fL --retry 3 \
    "https://github.com/mandiant/capa-rules/archive/refs/tags/v${CAPA_VERSION}.zip" \
    -o "/tmp/${capa_rules_zip}"; \
  echo "${CAPA_RULES_SHA256}  /tmp/${capa_rules_zip}" | sha256sum -c -; \
  capa_root="$(/opt/capa-venv/bin/python -c 'import capa.main; print(capa.main.get_default_root())')"; \
  unzip -q "/tmp/${capa_rules_zip}" -d /tmp; \
  mv "/tmp/capa-rules-${CAPA_VERSION}" "${capa_root}/rules"; \
  rm "/tmp/${capa_rules_zip}"; \
  ln -s /opt/capa-venv/bin/capa /usr/local/bin/capa

RUN dpkg --add-architecture i386 && apt-get update && apt-get install -y --no-install-recommends wine32:i386 && rm -rf /var/lib/apt/lists/*
RUN npm install -g "$CODEX_NPM_PKG"
RUN npm install -g "$CLAUDE_NPM_PKG"

# The root filesystem is read-only, so the self-updater could never succeed.
ENV DISABLE_AUTOUPDATER=1

ENV HOME=/home/ubuntu
WORKDIR /work

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
COPY ghidra-wrapper.sh /usr/local/bin/ghidra
RUN chmod 0755 /usr/local/bin/ghidra \
  && ln -s /usr/local/bin/ghidra /usr/local/bin/analyzeHeadless
COPY .bashrc /home/ubuntu/.bashrc
COPY .vimrc /home/ubuntu/.vimrc
COPY .tmux.conf /home/ubuntu/.tmux.conf
COPY AGENTS.md /home/ubuntu/AGENTS.md
RUN chmod 0755 /usr/local/bin/entrypoint.sh

USER ubuntu

ENV WINEPREFIX=/home/ubuntu/.wine64
ENV WINEARCH=win64

RUN xvfb-run --auto-servernum wineboot --init && xvfb-run --auto-servernum winetricks -q dotnet40

ENV WINEPREFIX=/home/ubuntu/.wine32
ENV WINEARCH=win32

RUN xvfb-run --auto-servernum wineboot --init && xvfb-run --auto-servernum winetricks -q dotnet40

# Append to preserve the expensive Wine and analysis-tool layers on rebuilds.
USER root
COPY --from=rust-tools /opt/rust /opt/rust
COPY --from=rust-tools /seed/registry /opt/cargo-seed/registry
COPY --from=rust-tools /seed/Cargo.toml /opt/cargo-seed/Cargo.toml
ENV PATH="/opt/rust/bin:${PATH}" ODF_SCHEMA_DIR=/opt/odf-1.3
COPY install-publishing-tools.sh /usr/local/libexec/install-publishing-tools.sh
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    xz-utils pkg-config libssl-dev fontconfig libharfbuzz-bin \
    libxml2-utils libreoffice-writer-nogui python3-uno qpdf zip \
  && rm -rf /var/lib/apt/lists/* \
  && bash /usr/local/libexec/install-publishing-tools.sh

# The build context may have been created under umask 077. Keep the public
# dependency seed root-owned, readable and traversable by any sandbox UID.
RUN chmod -R a+rX,go-w /opt/cargo-seed

USER ubuntu
# Test the relocated Rust binaries and the offline cache as an ordinary user.
RUN set -eu; \
    check="$(mktemp -d)"; \
    cd "$check"; \
    export CARGO_HOME="$check/cargo"; \
    mkdir src "$CARGO_HOME"; \
    cp -R /opt/cargo-seed/registry "$CARGO_HOME/"; \
    cp /opt/cargo-seed/Cargo.toml .; \
    echo 'fn main() {}' > src/main.rs; \
    cargo generate-lockfile --offline; \
    cargo fmt --all -- --check; \
    cargo clippy --locked --offline --all-targets -- -D warnings; \
    cargo test --locked --offline; \
    cd /work; \
    rm -rf -- "$check"
RUN rustc --version && cargo --version && cargo fmt --version && cargo clippy --version \
  && typst --version && epubcheck --version && libreoffice --version \
  && xmllint --version && qpdf --version && python3 -c 'import uno'

# GUI toolchain. Keep this after Wine, Rust and the publishing tools.
USER root
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    cmake ninja-build clang-format pkg-config libgomp1 \
    qt6-base-dev qt6-base-dev-tools qt6-tools-dev-tools qmake6 \
    qt6-svg-dev qt6-image-formats-plugins qt6-qpa-plugins qt6-wayland \
    libgl1-mesa-dev libxkbcommon-dev libtomlplusplus-dev libunistring-dev libhunspell-dev hunspell-en-us \
    weston wayland-utils xauth dbus-daemon fonts-dejavu-core \
  && rm -rf /var/lib/apt/lists/*

COPY with-headless-wayland check-qt-toolchain /usr/local/bin/
COPY gui-tools.md /usr/local/share/codex-sandbox/gui-tools.md
RUN chmod 0755 /usr/local/bin/with-headless-wayland /usr/local/bin/check-qt-toolchain \
  && cat /usr/local/share/codex-sandbox/gui-tools.md >> /home/ubuntu/AGENTS.md \
  && chmod 0644 /home/ubuntu/AGENTS.md

USER ubuntu
# /tmp is executable during docker build. At runtime use the writable work mount.
RUN cd /tmp && QT_QPA_PLATFORM=offscreen check-qt-toolchain

COPY --from=rustaaja-build --chmod=0755 /src/target/release/rustaaja-cli /usr/local/bin/rustaaja-cli
USER root
COPY --from=rustaaja-build /src/docs/project-AGENTS.md /etc/codex/skills/rustaaja/references/project.md
COPY skills/scrivener-to-rustaaja/SKILL.md /etc/codex/skills/scrivener-to-rustaaja/SKILL.md
COPY skills/rustaaja/SKILL.md /etc/codex/skills/rustaaja/SKILL.md
# Codex must be able to enumerate and traverse the directories under any runtime UID.
RUN chmod 0755 /etc/codex /etc/codex/skills /etc/codex/skills/scrivener-to-rustaaja \
      /etc/codex/skills/rustaaja /etc/codex/skills/rustaaja/references \
  && chmod 0644 /etc/codex/skills/scrivener-to-rustaaja/SKILL.md \
      /etc/codex/skills/rustaaja/SKILL.md /etc/codex/skills/rustaaja/references/project.md

USER ubuntu
RUN set -eu; \
    cat /etc/codex/skills/scrivener-to-rustaaja/SKILL.md \
        /etc/codex/skills/rustaaja/SKILL.md \
        /etc/codex/skills/rustaaja/references/project.md >/dev/null; \
    test "$(rustaaja-cli --version)" = "rustaaja-cli 1.3.0"; \
    check="$(mktemp -d)"; \
    rustaaja-cli init "$check/book"; \
    rustaaja-cli --project "$check/book" validate; \
    rustaaja-cli --project "$check/book" stats --by-scene; \
    rm -rf -- "$check"

# Keep nvcc, headers and driver stubs out of the sandbox.
USER root
COPY --from=llama-build /out/lib/ /usr/local/lib/
RUN ldconfig
USER ubuntu
COPY --from=llama-build --chmod=0755 /src/build/bin/llama-server /src/build/bin/llama-cli /usr/local/bin/
COPY --from=llama-build --chmod=0644 /src/LICENSE /usr/local/share/doc/llama.cpp/LICENSE
ARG LLAMA_BACKEND
LABEL codex-sandbox.llama-backend="${LLAMA_BACKEND}"
RUN set -eu; \
    for tool in llama-server llama-cli; do \
        if [ "$LLAMA_BACKEND" = cuda ]; then \
            libs="$(ldd "$(command -v "$tool")")"; \
            printf '%s\n' "$libs"; \
            case "$libs" in *'not found'*|*libnccl.so*) exit 1 ;; esac; \
            printf '%s\n' "$libs" | grep -F 'libcublas.so.12 => /usr/local/lib/'; \
        fi; \
        "$tool" --version; \
    done

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
