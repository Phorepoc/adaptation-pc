#!/usr/bin/env bash
# Copyright The Phorepoc Authors
# SPDX-License-Identifier: EPL-2.0 OR GPL-2.0-or-later

# recipes/image-x64.sh -- the PC 64-bit image: the GRUB ISO with the x86-64 LP64 kernel and its ROM, as
# recipes/release.sh makes the 32-bit one. Runs on Linux inside the toolchain container.
#   0. with P64_RELEASE + P64_IMAGES: the 64-bit ROM file list from a released 32-bit image's file list (pdk
#      tools/p64romfiles.sh; NGA by default, as the 32-bit release it reads; NGA=0 = classic) -> ROMFILES
#      (default <build>/rom/romfiles64.bin)
#   1. adaptation-x64 recipes/kernel.sh: the kernel and the GRUB ISO carrying that file list -> <build>/x64
#   2. the release file -> <build>/pc-x64/<ASSET>.iso (+ .sha256)
# P64_PLUGINS = the build's ECOM registrations (default: beside P64_IMAGES). PHOREPOC_ADAPTATION_X64 /
# PHOREPOC_KERNEL_LP64 = those checkouts (default: beside this repository).
set -eu
PDK="${PHOREPOC_PDK:?run it with phe image recipe image-x64 -b pc-x64}"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
export PHOREPOC_CORE="${PHOREPOC_CORE:-$PDK/../core}"
export PHOREPOC_BUILD="${PHOREPOC_BUILD:-$PHOREPOC_CORE/build}"
X64="${PHOREPOC_ADAPTATION_X64:-$HERE/../adaptation-x64}"
export PHOREPOC_KERNEL_LP64="${PHOREPOC_KERNEL_LP64:-$HERE/../kernel-lp64}"
CONF="$HERE/board-x64.conf"
ASSET="$(sed -n 's/^ASSET=\([^ #]*\).*/\1/p' "$CONF")"
[ -n "$ASSET" ] || { echo "image-x64: ASSET missing in $CONF" >&2; exit 1; }
[ -f "$X64/recipes/kernel.sh" ] || { echo "image-x64: no adaptation-x64 at $X64" >&2; exit 1; }
export KOUT="${KOUT:-$PHOREPOC_BUILD/x64}"
OUT="$PHOREPOC_BUILD/pc-x64"; mkdir -p "$OUT"

if [ -n "${P64_RELEASE:-}" ] && [ -z "${ROMFILES:-}" ]; then
  echo "[0/2] ROM file list (from $(basename "$P64_RELEASE"))"
  export ROMFILES="$PHOREPOC_BUILD/rom/romfiles64.bin"; mkdir -p "$(dirname "$ROMFILES")"
  P64_ARCH=x64 P64_BOARD=pc P64_NGA="${NGA:-${PHOREPOC_NGA:-1}}" P64_PLUGINS="${P64_PLUGINS:-$(dirname "${P64_IMAGES:-.}")/plugins}" \
    P64_IMAGES="${P64_IMAGES:?P64_IMAGES = the x64 images}" \
    P64_CHECKOUTS="$PDK:$PHOREPOC_CORE:$HERE:$X64:$PHOREPOC_KERNEL_LP64" \
    bash "$PDK/tools/p64romfiles.sh" "$ROMFILES"
fi

echo "[1/2] kernel + ISO"
# the board's 2010 camera driver source (the built-in ecamerasc.ldd / camerasc.pdd), as the 32-bit kernel view has it
export X64_CAMERASC="${X64_CAMERASC:-$HERE/os/third_party/symbian2010-camerasc}"
# USB keyboards, mice, gamepads and network adapters on an xHCI controller: the USB host stack of the pheusb repository
export PHEUSB="${PHEUSB:-$HERE/../pheusb}" USB_HOST="${USB_HOST:-1}"
bash "$X64/recipes/kernel.sh"

echo "[2/2] release file"
ISO="$KOUT/phorepoc-ekern-x64.iso"
[ -f "$ISO" ] || { echo "image-x64: kernel.sh made no $ISO" >&2; exit 1; }
cp "$ISO" "$OUT/$ASSET.iso"
sha256sum "$OUT/$ASSET.iso" | sed "s|$OUT/||" > "$OUT/$ASSET.iso.sha256"
echo "image ok: $OUT/$ASSET.iso ($(stat -c %s "$OUT/$ASSET.iso") bytes)"
