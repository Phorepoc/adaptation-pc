#!/usr/bin/env bash
# Copyright The Phorepoc Authors
# SPDX-License-Identifier: EPL-2.0 OR GPL-2.0-or-later

# recipes/release-x64.sh -- the 64-bit PC release files into $OUT ("phe image release -b pc-x64", run after every x64
# component is built): the released 32-bit PC ISO that board-x64.conf pins (RELEASE32, checked against
# RELEASE32_SHA256) gives the ROM file list, recipes/image-x64.sh makes the ISO from it and this build's x64 images.
# P64_RELEASE = a local 32-bit ISO instead of the download. Release files: the ISO, a VirtualBox .ova and a VMware zip.
set -eu
: "${OUT:?run it with phe image release -b pc-x64}" "${PHOREPOC_BUILD:?}"
# phe image release runs this on the host (CI: the bare runner); the build tools (compilers, xorriso, the ROM tools)
# are in the toolchain image, so off a container the recipe runs itself there, with the workspace (the folder holding
# the checkouts and the build tree) at the same path so every path here stays valid
if [ ! -f /.dockerenv ] && [ -n "${PHOREPOC_IMAGE:-}" ] && command -v docker >/dev/null; then
  W="$(cd "${PHOREPOC_PDK:?}/.." && pwd)"
  ENVS=(); while IFS= read -r v; do ENVS+=(-e "$v"); done < <(env | sed -n 's/^\(\(PHOREPOC\|P64\|X64\|A64\)_[A-Za-z0-9_]*\|OUT\|NGA\|BUILD_ENV\)=.*/\1/p')
  exec docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$W:$W" -w "$PWD" "${ENVS[@]}" "$PHOREPOC_IMAGE" bash "$(cd "$(dirname "$0")" && pwd)/$(basename "$0")" "$@"
fi
HERE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$HERE/board-x64.conf"
conf() { sed -n "s/^$1=\([^ #]*\).*/\1/p" "$CONF"; }
ASSET="$(conf ASSET)"; TAG="$(conf RELEASE32)"; SUM="$(conf RELEASE32_SHA256)"
# a release (release.yml builds this after the 32-bit image of the same version is published): the ROM file list is
# that release's own 32-bit ISO, checked against the release's SHA256SUMS -- both images of a version list the same
# files. A variant build (no version) uses the pinned RELEASE32.
if [ -z "${P64_RELEASE:-}" ] && [ -n "${PHOREPOC_IMAGE_VERSION:-}" ]; then
  url="https://github.com/Phorepoc/adaptation-pc/releases/download/$PHOREPOC_IMAGE_VERSION"
  sums="$(curl -fsSL --retry 5 --retry-delay 5 "$url/SHA256SUMS")" || { echo "release-x64: no 32-bit release $PHOREPOC_IMAGE_VERSION (release.yml publishes it first)" >&2; exit 1; }
  TAG="$PHOREPOC_IMAGE_VERSION"; SUM="$(echo "$sums" | awk '$2 == "phorepoc-pc.iso" { print $1 }')"
  [ -n "$SUM" ] || { echo "release-x64: $TAG's SHA256SUMS lists no phorepoc-pc.iso" >&2; exit 1; }
fi
if [ -z "${P64_RELEASE:-}" ]; then
  [ -n "$TAG" ] && [ -n "$SUM" ] || { echo "release-x64: RELEASE32 / RELEASE32_SHA256 missing in $CONF" >&2; exit 1; }
  export P64_RELEASE="$PHOREPOC_BUILD/rom/release32-$TAG.iso"; mkdir -p "$(dirname "$P64_RELEASE")"
  if ! echo "$SUM  $P64_RELEASE" | sha256sum -c --status 2>/dev/null; then
    echo "release-x64: the 32-bit release $TAG"
    curl -fsSL --retry 5 --retry-delay 5 -o "$P64_RELEASE" "https://github.com/Phorepoc/adaptation-pc/releases/download/$TAG/phorepoc-pc.iso"
    echo "$SUM  $P64_RELEASE" | sha256sum -c --status || { echo "release-x64: $TAG's ISO does not match RELEASE32_SHA256" >&2; exit 1; }
  fi
fi
# a PC ISO: the ROM is in the kernel image it boots (/boot/phorepoc.elf), which romls.py reads
case "$P64_RELEASE" in *.iso)
  elf="${P64_RELEASE%.iso}.elf"; rm -f "$elf"
  xorriso -indev "$P64_RELEASE" -osirrox on -extract /boot/phorepoc.elf "$elf" >/dev/null 2>&1 || true
  [ -s "$elf" ] || { echo "release-x64: no /boot/phorepoc.elf in $P64_RELEASE" >&2; exit 1; }
  chmod u+w "$elf"; export P64_RELEASE="$elf";;
esac
export P64_IMAGES="${P64_IMAGES:-$PHOREPOC_BUILD/x64img}"
bash "$HERE/recipes/image-x64.sh"
# the same appliances as the 32-bit release (recipes/release.sh): a VirtualBox .ova with the ISO inside, and a VMware
# machine whose DVD drive reads $ASSET.iso from its own folder
ISO="$PHOREPOC_BUILD/pc-x64/$ASSET.iso"
python3 "$HERE/tools/make_ova.py" -n Phorepoc-x64 -i "$ISO" -o "$PHOREPOC_BUILD/pc-x64/$ASSET.ova"
python3 "$HERE/tools/make_vmware.py" -n Phorepoc-x64 -i "$ASSET.iso" -o "$PHOREPOC_BUILD/pc-x64/$ASSET-vmware.zip"
mkdir -p "$OUT"
cp "$ISO" "$OUT/$ASSET.iso"
cp "$PHOREPOC_BUILD/pc-x64/$ASSET.ova" "$OUT/$ASSET.ova"
cp "$PHOREPOC_BUILD/pc-x64/$ASSET-vmware.zip" "$OUT/$ASSET-vmware.zip"
