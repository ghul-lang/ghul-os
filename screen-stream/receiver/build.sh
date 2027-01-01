#!/usr/bin/env bash
# Builds the program that saves recordings of the screen, as a Linux program: out/screen-receiver/ghul-os-screen-receiver.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/../../tools.sh"

build_linux "${OUT:-$here/../../out/screen-receiver}/ghul-os-screen-receiver" "$here"
