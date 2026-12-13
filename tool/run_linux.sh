#!/usr/bin/env bash
# Runs the app from the sources on Linux. Anything given here is passed on
# to "flutter run".
#
#   tool/run_linux.sh
#   tool/run_linux.sh --release
#
# Written on Windows and not yet tried on a Linux machine: see README.md,
# "Linux", for what to check on the first run.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
exec flutter run -d linux "$@"
