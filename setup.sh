#!/bin/bash
# Prepare a clean x86_64 Linux machine: packages, kernel sources and toolchain in $WORK.
# Usage: bash setup.sh [--no-apt]

set -eo pipefail
. "$(dirname "$0")/env.sh"

if [ "$(uname -m)" != x86_64 ]; then
    echo "ERROR: the prebuilt toolchain only runs on x86_64 Linux (this machine: $(uname -m))"; exit 1
fi

if [ "$1" != --no-apt ]; then
    if command -v apt-get >/dev/null; then
        sudo apt-get update
        sudo apt-get install -y git make gcc libc6-dev bc bison flex u-boot-tools device-tree-compiler
    else
        echo "apt-get not found: install git make gcc bc bison flex mkimage (u-boot-tools) dtc manually"
    fi
fi

mkdir -p "$WORK"

if [ ! -d "$KSRC/.git" ]; then
    if [ -f "$DOWNLOAD/$KSRCTGZ" ]; then
        tar zxvf "$DOWNLOAD/$KSRCTGZ" -C "$WORK"
    else
        # kernel sources (Lindenis V833 SDK, lichee/linux-4.9), pinned commit only
        git init -q "$KSRC"
        git -C "$KSRC" remote add origin "$KSRC_URL"
        git -C "$KSRC" fetch --depth 1 origin "$KSRC_REV"
        git -C "$KSRC" checkout -q FETCH_HEAD
    fi
fi
echo "sources:   $KSRC @ $(git -C "$KSRC" rev-parse HEAD)"

# OpenWrt/Linaro GCC 6.4.1 toolchain (the one that built the original kernel), its folder only
# $TOOLCHAIN = <TCBASE>/toolchain-sunxi-musl/toolchain
TCBASE="$(dirname "$(dirname "$TOOLCHAIN")")"
P="$WORK/prebuilt"
if [ ! -d "$TOOLCHAIN" ]; then
    mkdir -p "$TCBASE"
    if [ -f "$DOWNLOAD/$TOOLCHAINTGZ" ]; then
        tar zxvf "$DOWNLOAD/$TOOLCHAINTGZ" -C "$TCBASE"
    else
        git init -q "$P"
        git -C "$P" remote add origin "$PREBUILT_URL"
        git -C "$P" sparse-checkout init --cone
        git -C "$P" sparse-checkout set gcc/linux-x86/arm/toolchain-sunxi-musl
        git -C "$P" fetch --depth 1 --filter=blob:none origin "$PREBUILT_REV"
        git -C "$P" checkout -q FETCH_HEAD
        mv "$P/gcc/linux-x86/arm/toolchain-sunxi-musl" "$TCBASE/"
        rm -rf "$P"
    fi
fi
"${CROSS_COMPILE}gcc" --version | head -1

echo
echo "Ready. Build: bash $PROJ/build.sh <model>   (output in $KPROJ/out/<variant>/)"
