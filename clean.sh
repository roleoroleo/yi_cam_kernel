#!/bin/bash
# Remove the build trees ($WORK/build-<variant>) and the outputs (kernel/out/).
# Sources ($KSRC) and toolchain are kept.
# Usage: bash clean.sh

set -eo pipefail
. "$(dirname "$0")/env.sh"

if [ -n "$KPROJ" ]; then
    rm -rf "$KPROJ"/out
fi
if [ -n "$KOUT" ]; then
    rm -rf "$KOUT" "$KOUT"-*
fi
