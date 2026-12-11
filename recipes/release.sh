#!/usr/bin/env bash
# Copyright The Phorepoc Authors
# SPDX-License-Identifier: EPL-2.0 OR GPL-2.0-or-later

# recipes/release.sh -- the PC release files into $OUT ("phe image release -b pc", run on the host after every component
# is built): the bootable ISO, the VirtualBox appliance and the VMware machine (a zip with the .vmx and the C: disk).
set -eu
: "${OUT:?run it with phe image release -b pc}" "${PHOREPOC_BUILD:?}"
phe image zdata -b pc
# PHOREPOC_NATIVE=1: the image shows the display at its native size (720x1440, no pixel doubling): the board's screen modes come from
# os/board/wsini-native.txt (the merged OS tree links os/board/wsini.txt to it), and the kernel recipe (adaptation-x32) sets the
# framebuffer. Not set (the default): the image is unchanged.
# NGA is the default (2026-12-11, as the arm64 image since 2026-12-01): PHOREPOC_NGA=0 = the classic window server
export PHOREPOC_NGA="${PHOREPOC_NGA:-1}"
if [ "$PHOREPOC_NGA" = 1 ]; then export PHOREPOC_PHECOMP="${PHOREPOC_PHECOMP:-2}"; fi
if [ "${PHOREPOC_NATIVE:-0}" = 1 ]; then
  # the NGA image at the native size needs the S60 clients kept in the 360x640 mode (wsini LEGACY_APPMODE 1: the second mode) and drawn doubled by phecomp
  if [ "${PHOREPOC_NGA:-0}" = 1 ]; then export LEGACY_APPMODE="${LEGACY_APPMODE:-1}"; PHOREPOC_PHECOMP="${PHOREPOC_PHECOMP:-2}"; fi
  # the link is made in the container (recipes/native-wsini.sh): a host path does not resolve there
  NGA="${PHOREPOC_NGA:-0}" phe image recipe native-wsini -b pc   # (NGA: the build container gets NGA, not PHOREPOC_NGA)
fi
phe image skin -b pc                   # the default skin package (the UI needs one)
# PHOREPOC_NGA=1 (the default): the NGA window server (composition through OpenWF-C, on the CPU: Mesa's software renderer, no GPU),
# with core's phecomp compositor; PHOREPOC_NGA=0: the classic one.
# PHOREPOC_PHECOMP=1|2 (with NGA) adds core's phecomp render stage (1 = trace, 2 = compose).
ROM_OPTS=(-O prune=1)       # (prune=1 drops what needs layers this board does not ship)
if [ "${PHOREPOC_NGA:-0}" = 1 ]; then
  ROM_OPTS+=(-O nga=1)
  [ "${PHOREPOC_PHECOMP:-0}" = 0 ] || ROM_OPTS+=(-O "phecomp=${PHOREPOC_PHECOMP}")
fi
phe image rom -b pc "${ROM_OPTS[@]}"
phe image recipe kernel -b pc
phe image recipe vbox -b pc
phe image recipe vmware -b pc
mkdir -p "$OUT"
cp "$PHOREPOC_BUILD/x86/ekern/phorepoc-ekern.iso" "$OUT/phorepoc-pc.iso"
cp "$PHOREPOC_BUILD/x86/Phorepoc.ova" "$OUT/phorepoc-pc.ova"
cp "$PHOREPOC_BUILD/x86/Phorepoc-vmware.zip" "$OUT/phorepoc-pc-vmware.zip"
