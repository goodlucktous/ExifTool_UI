#!/usr/bin/env bash
# Builds the app for Linux and puts it into dist/exiftool_ui, ready to be
# copied to another Linux machine.
#
#   tool/build_linux.sh
#
# ExifTool itself is not in that folder: on Linux it is usually installed
# with the package manager ("sudo apt install libimage-exiftool-perl") and
# the app finds it on the PATH. To ship it with the app instead, copy the
# ExifTool source tree next to the program as "exiftool-src/"; the app then
# runs it with perl, which has to be installed.
#
# Written on Windows and not yet tried on a Linux machine: see README.md,
# "Linux", for what to check on the first run.
set -euo pipefail
cd "$(dirname "$0")"

# flutter build linux needs GTK 3 and pkg-config; it says so when they are
# missing. The version of Flutter is checked by flutter itself.
flutter build linux --release

out=dist/exiftool_ui
rm -rf "$out"
mkdir -p "$out"
cp -r build/linux/*/release/bundle/. "$out/"
echo
echo "Done. The program is in $out: run $out/exiftool_ui there."
