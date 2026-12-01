#!/bin/bash
# Usage: build.sh <model> [config|kernel|all] [debug]      (default step: all)
#   model -> variant (stock kernel family whose ABI the build follows):
#     v2  : h52ga y21ga y211ga y291ga   (8 MB flash)
#     v1a : y20ga y25ga y30qa           (16 MB flash)
#     v1b : y501gc                      (32 MB flash)
#   the variant name itself (v2, v1a, v1b) is accepted too.
#   debug: adds config/debug.fragment.
# Config: sun8iw19p1smp_defconfig + config/camera.fragment + config/<variant>.fragment
# (+ debug.fragment), saved to config/<variant>.config. Build tree $WORK/build-<variant>[-debug],
# results in out/<variant>[-debug]/ (uImage, zImage, Image, System.map, .ko, kernel_<model>).
set -eo pipefail
. "$(dirname "$0")/env.sh"

usage() { sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
MODEL=${1:-}
case "$MODEL" in
    h52ga|y21ga|y211ga|y291ga|v2) VAR=v2 ;;
    y20ga|y25ga|y30qa|v1a)        VAR=v1a ;;
    y501gc|v1b)                   VAR=v1b ;;
    *) usage ;;
esac
case "$MODEL" in v*) MODEL= ;; esac
STEP=${2:-all}
case "$STEP" in config|kernel|all) ;; *) usage ;; esac
DEBUG=${3:-}
case "$DEBUG" in ""|debug) ;; *) usage ;; esac

NAME=$VAR${DEBUG:+-$DEBUG}
KOUT="$WORK/build-$NAME"
OUT="$KPROJ/out/$NAME"
FRAGS="$KPROJ/config/camera.fragment $KPROJ/config/$VAR.fragment"
[ -z "$DEBUG" ] || FRAGS="$FRAGS $KPROJ/config/debug.fragment"
echo "model ${MODEL:-any} -> variant $NAME, build tree $KOUT"
J=$(nproc)
# host GCC >= 10: the 4.9 host tools (dtc, kconfig) need -fcommon
HOSTCF="-O2 -fomit-frame-pointer -std=gnu89 -fcommon"
mkdir -p "$KOUT"

# project patches (kernel/patches/*.patch), applied to the sources only once
for p in "$KPROJ"/patches/*.patch; do
    [ -e "$p" ] || continue
    if git -C "$KSRC" apply --reverse --check "$p" 2>/dev/null; then
        echo "patch already applied: $(basename "$p")"
    else
        git -C "$KSRC" apply "$p"
        echo "patch applied: $(basename "$p")"
    fi
done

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
    [ -n "$DEBUG" ] || cp "$KOUT/.config" "$KPROJ/config/$VAR.config"
fi

if [ "$STEP" = kernel ] || [ "$STEP" = all ]; then
    make -C "$KSRC" O="$KOUT" HOSTCFLAGS="$HOSTCF" LOCALVERSION= -j"$J" zImage modules 2>&1 | tee "$KOUT/build.log" | { grep -E "error|Error|^  (LD|OBJCOPY|Kernel)" || true; }
    test -f "$KOUT/arch/arm/boot/zImage"
    mkimage -A arm -O linux -T kernel -C none -a 0x40008000 -e 0x40008000 \
        -n "ARM OpenWrt Linux-4.9.118" -d "$KOUT/arch/arm/boot/zImage" "$KOUT/uImage"
    rm -rf "$OUT"; mkdir -p "$OUT"
    cp "$KOUT/uImage" "$KOUT/arch/arm/boot/zImage" "$KOUT/arch/arm/boot/Image" "$KOUT/System.map" "$OUT/"
    find "$KOUT" -name '*.ko' -exec cp {} "$OUT/" \;
    # SD update file: U-Boot writes /kernel_<model> from the SD root to mtd1
    [ -z "$MODEL" ] || cp "$OUT/uImage" "$OUT/kernel_$MODEL"
    ls -la "$OUT" | grep -e uImage -e System -e kernel_
fi
