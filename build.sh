#!/bin/bash
# Usage: build.sh <model> [config|kernel|all] [debug] [ipv6]      (default step: all)
#   model -> variant (stock kernel family whose ABI the build follows):
#     v2  : h30ga h51ga h52ga h60ga r30gb r40ga y21ga y211ba y211ga y213ga y28ga y29ga y291ga y623   (8 MB flash)
#     v2m : r35gb r37gb                 (8 MB flash; v2 + mac80211 built in)
#     v1a : y20ga y25ga y30qa           (16 MB flash)
#     v1b : y501gc                      (32 MB flash)
#   the variant name itself (v2, v2m, v1a, v1b) is accepted too.
#   debug: adds config/debug.fragment; ipv6: adds config/ipv6.fragment (IPv6 as ipv6.ko). The kernel
#   and all its modules come from the same build: do not mix them with those of builds without ipv6.
# Config: sun8iw19p1smp_defconfig + config/camera.fragment + config/<variant>.fragment (v2m: v2.fragment,
# then v2m.fragment) (+ debug.fragment, ipv6.fragment), saved to config/<variant>.config (base builds only).
# Stock modules: config/<variant>.modules (v2m: v2.modules).
# Build tree $WORK/build-<variant>[-debug][-ipv6],
# results shared by the models of the variant in out/<variant>[-debug][-ipv6]/ (uImage, zImage, Image,
# System.map and all the .ko built, with their build names), the model ones in <model>/ (kernel_<model>;
# <model> is "generic" when only the variant is given); <model>/modules/: the stock modules listed in
# config/<variant>.modules, named as on the camera, plus the Wi-Fi modules built by wifi.sh from public
# sources (WIFI=no build.sh ... skips them). Each build replaces only the folder of its model.
set -eo pipefail
. "$(dirname "$0")/env.sh"

usage() { sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

MODEL=${1:-}
case "$MODEL" in
    h30ga|h51ga|h52ga|h60ga|r30gb|r40ga|y21ga|y211ba|y211ga|y213ga|y28ga|y29ga|y291ga|y623|v2) VAR=v2 ;;
    r35gb|r37gb|v2m)              VAR=v2m ;;
    y20ga|y25ga|y30qa|v1a)        VAR=v1a ;;
    y501gc|v1b)                   VAR=v1b ;;
    *) usage ;;
esac
case "$MODEL" in
    v*) MODEL= ;;
esac

STEP=${2:-all}
case "$STEP" in
    config|kernel|all) ;;
    *) usage ;;
esac

DEBUG=
IPV6=
for opt in "${@:3}"; do
    case "$opt" in
        debug) DEBUG=debug ;;
        ipv6)  IPV6=ipv6 ;;
        *) usage ;;
    esac
done

NAME=$VAR${DEBUG:+-$DEBUG}${IPV6:+-$IPV6}
KOUT="$WORK/build-$NAME"
OUT="$KPROJ/out/$NAME/${MODEL:-generic}"
# v2m = v2 + v2m.fragment, with the module list of v2
case "$VAR" in v2m) BASE=v2 ;; *) BASE=$VAR ;; esac
FRAGS="$KPROJ/config/camera.fragment $KPROJ/config/$BASE.fragment"
[ "$BASE" = "$VAR" ] || FRAGS="$FRAGS $KPROJ/config/$VAR.fragment"
[ -z "$DEBUG" ] || FRAGS="$FRAGS $KPROJ/config/debug.fragment"
[ -z "$IPV6" ] || FRAGS="$FRAGS $KPROJ/config/ipv6.fragment"
echo "model ${MODEL:-any} -> variant $NAME, build tree $KOUT, output $OUT"
J=$(nproc)
# host GCC >= 10: the 4.9 host tools (dtc, kconfig) need -fcommon
HOSTCF="-O2 -fomit-frame-pointer -std=gnu89 -fcommon"
mkdir -p "$KOUT"

# project patches (kernel/patches/*.patch), applied to the sources only once. Later patches can
# change the same files as earlier ones, so a patch cannot be checked on its
# own: on a copy of the files they touch, the applied patches are removed newest first and the
# whole series is applied in order; only the files whose content changes are written to $KSRC
# (the others keep their timestamps and are not rebuilt).
PATCHES=$(ls "$KPROJ"/patches/*.patch 2>/dev/null || true)
if [ -n "$PATCHES" ]; then
    PT=$(mktemp -d)
    FILES=$(sed -n 's#^+++ b/##p; s#^--- a/##p' $PATCHES | sort -u)
    for f in $FILES; do
        [ ! -e "$KSRC/$f" ] || { mkdir -p "$PT/$(dirname "$f")"; cp -p "$KSRC/$f" "$PT/$f"; }
    done
    APPLIED=
    for p in $(ls -r $PATCHES); do
        if (cd "$PT" && git apply --reverse --check "$p" 2>/dev/null); then
            (cd "$PT" && git apply --reverse "$p")
            APPLIED="$APPLIED $(basename "$p")"
        fi
    done
    for p in $PATCHES; do
        (cd "$PT" && git apply "$p") || { echo "ERROR: patch does not apply: $(basename "$p")"; rm -rf "$PT"; exit 1; }
        case " $APPLIED " in
            *" $(basename "$p") "*) echo "patch already applied: $(basename "$p")" ;;
            *) echo "patch applied: $(basename "$p")" ;;
        esac
    done
    for f in $FILES; do
        if [ -e "$PT/$f" ]; then
            cmp -s "$PT/$f" "$KSRC/$f" 2>/dev/null || { mkdir -p "$KSRC/$(dirname "$f")"; cp "$PT/$f" "$KSRC/$f"; }
        else
            rm -f "$KSRC/$f"
        fi
    done
    rm -rf "$PT"
fi

if [ "$STEP" = config ] || [ "$STEP" = all ]; then
    cp "$KSRC/arch/arm/configs/sun8iw19p1smp_defconfig" "$KOUT/.config"
    "$KSRC/scripts/kconfig/merge_config.sh" -m -O "$KOUT" "$KOUT/.config" $FRAGS
    make -C "$KSRC" O="$KOUT" HOSTCFLAGS="$HOSTCF" LOCALVERSION= olddefconfig
    # check that the requested options were accepted (the last fragment wins)
    cat $FRAGS | grep -E '^CONFIG_|^# CONFIG_.* is not set' | while IFS= read -r l; do
        s=${l#\# }; s=${s%%[= ]*}; echo "$s $l"
    done | awk '{k=$1; $1=""; v[k]=substr($0,2)} END{for (k in v) print v[k]}' | while IFS= read -r l; do
        case "$l" in
            "# "*) s=${l#\# }; s=${s%% *}; grep -q "^$s=" "$KOUT/.config" && echo "WARNING: still enabled -> $s" || true ;;
            *) grep -qx "$l" "$KOUT/.config" || echo "WARNING: not applied -> $l" ;;
        esac
    done
    [ "$NAME" != "$VAR" ] || cp "$KOUT/.config" "$KPROJ/config/$VAR.config"
fi

if [ "$STEP" = kernel ] || [ "$STEP" = all ]; then
    make -C "$KSRC" O="$KOUT" HOSTCFLAGS="$HOSTCF" LOCALVERSION= -j"$J" zImage modules 2>&1 | tee "$KOUT/build.log" | { grep -E "error|Error|^  (LD|OBJCOPY|Kernel)" || true; }
    test -f "$KOUT/arch/arm/boot/zImage"
    mkimage -A arm -O linux -T kernel -C none -a 0x40008000 -e 0x40008000 \
        -n "ARM OpenWrt Linux-4.9.118" -d "$KOUT/arch/arm/boot/zImage" "$KOUT/uImage"
    # U-Boot installs kernel_<model> only if it fits in the boot partition (mtd1)
    case "$VAR" in v2) MAX=$((0x1d0000)) ;; v2m) MAX=$((0x1f0000)) ;; v1a) MAX=$((0x240000)) ;; v1b) MAX=$((0x2a0000)) ;; esac
    SIZE=$(stat -c %s "$KOUT/uImage")
    [ "$SIZE" -le "$MAX" ] || echo "WARNING: uImage is $SIZE bytes, larger than the boot partition ($MAX): it cannot be installed"
    rm -rf "$OUT"; mkdir -p "$OUT"
    # kernel and all the modules built (with their build names) one level up: the same for every
    # model of the variant
    VDIR=$(dirname "$OUT")
    cp "$KOUT/uImage" "$KOUT/arch/arm/boot/zImage" "$KOUT/arch/arm/boot/Image" "$KOUT/System.map" "$VDIR/"
    rm -f "$VDIR"/*.ko
    find "$KOUT" -name '*.ko' -exec cp {} "$VDIR/" \;
    # SD update file: U-Boot writes /kernel_<model> from the SD root to mtd1
    [ -z "$MODEL" ] || cp "$KOUT/uImage" "$OUT/kernel_$MODEL"
    # stock modules with the names used on the camera (config/<variant>.modules: name [built .ko
    # [models]]; a line with models applies only to those models, the first matching line wins)
    mkdir -p "$OUT/modules"
    grep -v '^#' "$KPROJ/config/$BASE.modules" | while read -r name src models; do
        [ -n "$name" ] || continue
        [ ! -e "$OUT/modules/$name" ] || continue
        [ -z "$models" ] || case " $models " in *" ${MODEL:--} "*) ;; *) continue ;; esac
        f=$(find "$KOUT" -name "${src:-$name}" -print -quit)
        if [ -n "$f" ]; then cp "$f" "$OUT/modules/$name"; else echo "WARNING: module not built -> ${src:-$name}"; fi
    done
    # Wi-Fi modules from public sources (8189fs, atbm603x_wifi_usb): WIFI=no skips them
    [ "${WIFI:-}" = no ] || bash "$(dirname "$0")/wifi.sh" "$NAME" "$OUT/modules"
    ls -la "$VDIR" "$OUT" | grep -e uImage -e System -e kernel_
    echo "stock modules: $(find "$OUT/modules" -maxdepth 1 -name "*.ko" | wc -l) in $OUT/modules/"
    [ ! -d "$OUT/modules/experimental" ] || echo "experimental, not tried on a camera: $(ls "$OUT/modules/experimental" | tr "\n" " ")"
fi
