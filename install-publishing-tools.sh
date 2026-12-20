#!/usr/bin/env bash
# Called as root during the image build only.
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"

download() {
    curl -fsSL --retry 3 "$1" -o "$2"
    printf '%s  %s\n' "$3" "$2" | sha256sum --check -
}

download https://github.com/typst/typst/releases/download/v0.15.1/typst-x86_64-unknown-linux-musl.tar.xz \
    typst.tar.xz a6d077d0a95eed5a2eba715b2dae06be954f624ccbf85758a03f389ded33118c
tar -xJf typst.tar.xz -C /opt
ln -s /opt/typst-x86_64-unknown-linux-musl/typst /usr/local/bin/typst

download https://github.com/w3c/epubcheck/releases/download/v5.2.1/epubcheck-5.2.1.zip \
    epubcheck.zip 0532f6291faa2bb729dd253f958868a2a57dbd2c32f881a97c7c980c5940309e
unzip -q epubcheck.zip -d /opt
cat > /usr/local/bin/epubcheck <<'WRAPPER'
#!/bin/sh
exec java -jar /opt/epubcheck-5.2.1/epubcheck.jar "$@"
WRAPPER
chmod 0755 /usr/local/bin/epubcheck

schemas=https://docs.oasis-open.org/office/OpenDocument/v1.3/os/schemas
mkdir -p "$ODF_SCHEMA_DIR"
download "$schemas/OpenDocument-v1.3-schema.rng" "$ODF_SCHEMA_DIR/document.rng" \
    40bad03efdbb02825230d357da0aa6ac679934c5bf56c6281752c0c24d58e4e6
download "$schemas/OpenDocument-v1.3-manifest-schema.rng" "$ODF_SCHEMA_DIR/manifest.rng" \
    8aee71f03484be112af972d622cc9031280c007b0a454ae8815e8e333c9bdd17
xmllint --nonet --noout "$ODF_SCHEMA_DIR"/*.rng

fonts=/usr/local/share/fonts/eb-garamond
source_url=https://raw.githubusercontent.com/google/fonts/f8c1d3d6cc75e30d77130bdcbfbff27e3b6233fe/ofl/ebgaramond
mkdir -p "$fonts"
download "$source_url/EBGaramond%5Bwght%5D.ttf" "$fonts/EBGaramond.ttf" \
    ef9512f92f6d579e5dc75af59a5a4b1b8b47d2eda89e00b954d44520e5369027
download "$source_url/EBGaramond-Italic%5Bwght%5D.ttf" "$fonts/EBGaramond-Italic.ttf" \
    bba2c4499c93c9612b90b9825d32b07da52fce2fe57562a1eb6b833553f93c4e
download "$source_url/OFL.txt" "$fonts/OFL.txt" \
    0985066662eb755ed3683ae5482a81a9195b49ce3f7e165cc2388b3dbece7dd7
fc-cache -f "$fonts"
typst fonts | grep -Fx 'EB Garamond'
