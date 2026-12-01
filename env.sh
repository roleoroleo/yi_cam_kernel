#!/bin/bash
# Build environment for the 4.9.118 kernel of the Yi cameras (Allwinner V831 / sun8iw19p1)
# Default paths are relative to this folder; WORK, DOWNLOAD and TOOLCHAIN can be overridden
# (WORK=/path bash build.sh). All paths are made absolute: make -C changes directory.

export PROJ="${PROJ:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"   # this folder
export KPROJ="$PROJ/kernel"
abspath() { case "$1" in /*) echo "$1" ;; *) echo "$PWD/$1" ;; esac; }

export WORK="$(abspath "${WORK:-$PROJ/src}")"                    # sources and build tree
export KSRC="$WORK/linux-4.9"
export KOUT="$WORK/build"
export DOWNLOAD="$(abspath "${DOWNLOAD:-$PROJ/download}")"       # optional local archives
export KSRCTGZ="linux-4.9.tgz"                                   # contains linux-4.9/
export TOOLCHAINTGZ="toolchain-sunxi-musl.tgz"                   # contains toolchain-sunxi-musl/
export TOOLCHAIN="$(abspath "${TOOLCHAIN:-$PROJ/toolchain-sunxi-musl/toolchain}")"
export PATH="$TOOLCHAIN/bin:$PATH"
export STAGING_DIR="$TOOLCHAIN"          # the OpenWrt toolchain warns without it
export ARCH=arm
export CROSS_COMPILE=arm-openwrt-linux-muslgnueabi-
# version string: "Linux version 4.9.118 (roleo@debian) ... #20 PREEMPT Tue Dec 1 09:16:35 UTC 2026"
export KBUILD_BUILD_USER=roleo
export KBUILD_BUILD_HOST=debian
export KBUILD_BUILD_VERSION=20
export KBUILD_BUILD_TIMESTAMP="Tue Dec 1 09:16:35 UTC 2026"
export LOCALVERSION=                     # avoids the "+" added by setlocalversion (git source tree)

export KSRC_URL=https://github.com/lindenis-org/lindenis-v833-lichee-linux-4.9
export KSRC_REV=98f645bfcbade3925b6dbac30a4d25f140d18c5c
export PREBUILT_URL=https://github.com/lindenis-org/lindenis-v833-prebuilt
export PREBUILT_REV=d53e536f48f5ba78b036dfc2375c174c51d56d82
