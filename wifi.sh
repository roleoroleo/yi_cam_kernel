#!/bin/bash
# Wi-Fi modules of the Yi cameras from public sources (the lindenis tree has an older rtl8189fs
# and no AltoBeam driver). Called by build.sh after the kernel step; can be run on its own.
# Usage: wifi.sh fetch                      unpack download/<name>.tgz, else clone the pinned
#                                           sources, into $WORK/wifi
#        wifi.sh <variant> [<dir>]          build into <dir> (default out/<variant>/generic/modules;
#                                           build.sh passes out/<variant>/<model>/modules), fetches if needed
#   8189fs.ko            (v1a, v2)  jwrdegoede/rtl8189ES_linux v5.7.9 (stock: v5.7.8)
#   atbm603x_wifi_usb.ko (v2)       openipc/atbm_60xx with firmware_usb.h of this folder: the
#       firmware of the stock module of the y291ga (Mar 12 2021, the newest: also for the
#       y211ga, whose stock driver and firmware are older)
#   8188fu.ko (v1b) is in the kernel tree (patch 0003): nothing to do here.
#   experimental/ssv6155.ko + ssv6x5x-sw.bin (v2m, not tried on a camera): fack188/ssv6x5x, the
#       public iComm ssv6x5x driver SMAC 1807 (2018; the stock r35gb module is SMAC 19Q3 of 2021 with
#       the firmware built in): Allwinner glue, the module parameters of the stock module, firmware
#       from /home/base/firmware/ssv6155_jixian/ (cfgfirmwarepath= to change it).
set -eo pipefail
. "$(dirname "$0")/env.sh"

R8189_URL=https://github.com/jwrdegoede/rtl8189ES_linux
R8189_REV=13bbdbc750bfaa37ff47dff063edcc857fad0584      # branch rtl8189fs, v5.7.9_35795.20191128
ATBM_URL=https://github.com/openipc/atbm_60xx
ATBM_REV=960ef312b5253b2e51902698e50a604a0e170011       # DRIVER_VER 20811
SSV_URL=https://github.com/fack188/ssv6x5x
SSV_REV=a3e896fe70bb9425280af46a4d1aa9ef12644168        # iComm SMAC.0000.1807.12, adapted for Linux 4.4
WSRC="$WORK/wifi"
R8189="rtl8189fs-jwrdegoede"
ATBM="atbm_60xx-openipc"
SSV="ssv6x5x-fack188"
R8189_SRC="$WSRC/$R8189"
ATBM_SRC="$WSRC/$ATBM"
SSV_SRC="$WSRC/$SSV"

fetch_one() {   # <url> <rev> <dir> <archive name>: download/<archive name>.tgz if present, else git
    if [ -f "$DOWNLOAD/$4.tgz" ]; then
        tar zxvf "$DOWNLOAD/$4.tgz" -C "$WSRC"
    else
        if [ -d "$3/.git" ] && [ "$(git -C "$3" rev-parse HEAD)" = "$2" ]; then return; fi
        rm -rf "$3"; git init -q "$3"
        git -C "$3" remote add origin "$1"
        git -C "$3" fetch -q --depth 1 origin "$2"
        git -C "$3" checkout -q FETCH_HEAD
        echo "wifi sources: $3 @ $2"
    fi
}
fetch() {
    mkdir -p "$WSRC"
    fetch_one "$R8189_URL" "$R8189_REV" "$R8189_SRC" "$R8189"
    fetch_one "$ATBM_URL" "$ATBM_REV" "$ATBM_SRC" "$ATBM"
    fetch_one "$SSV_URL" "$SSV_REV" "$SSV_SRC" "$SSV"
}

VAR=${1:-}
case "$VAR" in
    fetch) fetch; exit 0 ;;
    v2|v2m|v1a|v1b|v2-debug|v2m-debug|v1a-debug|v1b-debug|v2-ipv6|v2m-ipv6|v1a-ipv6|v1b-ipv6|v2-debug-ipv6|v2m-debug-ipv6|v1a-debug-ipv6|v1b-debug-ipv6) ;;
    *) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
KOUT="$WORK/build-$VAR"
OUT="${2:-$KPROJ/out/$VAR/generic/modules}"
B="$WORK/build-$VAR-wifi"
test -f "$KOUT/Module.symvers" || { echo "ERROR: build the kernel first ($KOUT)"; exit 1; }
case "$VAR" in v1b*) exit 0 ;; esac
fetch
mkdir -p "$OUT" "$B"

kmake() {   # <module dir> <log name> [make args]: external module against the variant build tree
    local d=$1 log=$2; shift 2
    if ! make -C "$KSRC" O="$KOUT" M="$d" "$@" modules >"$B/$log.log" 2>&1; then
        grep -E "error|Error" "$B/$log.log" | head -20; echo "ERROR: $log failed, see $B/$log.log"; exit 1
    fi
}

# --- iComm ssv6x5x (v2m only), named and configured as the stock ssv6155.ko of the r35gb
if [ "${VAR%%-*}" = v2m ]; then
    d="$B/ssv"; rm -rf "$d"; mkdir -p "$d"
    (cd "$SSV_SRC" && tar cf - --exclude=.git .) | (cd "$d" && tar xf -)
    # module name ssv6155 (the Makefile takes <name>.cfg and <name>-generic-wlan.c)
    mv "$d/ssv6x5x.cfg" "$d/ssv6155.cfg"; mv "$d/ssv6x5x-wifi.cfg" "$d/ssv6155-wifi.cfg"
    # Linux build, one module (no Android wakelocks)
    sed -i 's/^ccflags-y += -DCONFIG_SSV_SUPPORT_ANDROID$/# &/' "$d/ssv6155.cfg"
    echo 'ccflags-y += -DCONFIG_SSV_BUILD_AS_ONE_KO' >> "$d/ssv6155.cfg"
    grep -q '^# ccflags-y += -DCONFIG_SSV_SUPPORT_ANDROID$' "$d/ssv6155.cfg" || { echo "ERROR: ssv6x5x Android option not found"; exit 1; }
    # task_struct has on_cpu only with SMP
    sed -i 's/this_task->on_cpu, this_task->pid/task_cpu(this_task), this_task->pid/' "$d/smac/dev.c"
    # module parameters named as those of the stock module (the r35gb init script passes stacfgpath=)
    grep -rlE 'tu_stacfgpath|tu_cfgfirmwarepath|tu_ssv_initmac|ssv_rx_nr_recvbuff' "$d" --include=*.c --include=*.h | \
        xargs sed -i -E 's/\btu_(stacfgpath|cfgfirmwarepath|ssv_initmac)\b/\1/g; s/\bssv_rx_nr_recvbuff\b/ssv_usb_rx_nr_recvbuff/g'
    # firmware: not built in as in the stock module, read from the folder of the stock configuration
    sed -i 's@^char \*cfgfirmwarepath = NULL;@char *cfgfirmwarepath = "/home/base/firmware/ssv6155_jixian/";@' "$d/ssvdevice/ssvdevice.c"
    grep -q 'ssv6155_jixian' "$d/ssvdevice/ssvdevice.c" || { echo "ERROR: ssv6x5x cfgfirmwarepath not found"; exit 1; }
    # the stock ssv6155-wifi.cfg has keys this driver does not know: keep the message, drop the
    # WARN_ON (a stack dump for each of them)
    sed -i '/printk("ERROR Unsupported command: %s", cfg_cmd);/{n;/^ *WARN_ON(1);$/d}' "$d/ssvdevice/ssvdevice.c"
    grep -A1 'ERROR Unsupported command' "$d/ssvdevice/ssvdevice.c" | grep -q WARN_ON && { echo "ERROR: ssv6x5x WARN_ON not removed"; exit 1; }
    # Allwinner glue in place of the Rockchip one: as in the stock module, no power control (the
    # Wi-Fi enable GPIO belongs to cpld_periph), only the device init/exit
    cat > "$d/ssv6155-generic-wlan.c" <<'GLUE'
/* Allwinner (Yi r35gb) glue for the iComm ssv6x5x driver, in place of ssv6x5x-generic-wlan.c */
#include <linux/module.h>
#include <linux/kernel.h>

extern int tu_ssvdevice_init(void);
extern void tu_ssvdevice_exit(void);

int initWlan(void)
{
    printk(KERN_INFO "ssv6155: init\n");
    return tu_ssvdevice_init();
}

void exitWlan(void)
{
    tu_ssvdevice_exit();
}

static int __init generic_wifi_init_module(void)
{
    return initWlan();
}

static void __exit generic_wifi_exit_module(void)
{
    exitWlan();
}

module_init(generic_wifi_init_module);
module_exit(generic_wifi_exit_module);
MODULE_LICENSE("Dual BSD/GPL");
GLUE
    kmake "$d" ssv6155 KMODULE_NAME=ssv6155 KBUILD_TOP="$d"
    # in experimental/, so that copying modules/ to the camera keeps the stock ssv6155.ko
    mkdir -p "$OUT/experimental"
    cp "$d/ssv6155.ko" "$d/image/ssv6x5x-sw.bin" "$OUT/experimental/"
    echo "wifi: experimental/ssv6155.ko (iComm ssv6x5x SMAC 1807, EXPERIMENTAL) + ssv6x5x-sw.bin"
    exit 0
fi

# --- rtl8189fs: build options of the lindenis rtl8189fs Makefile (the Allwinner settings of the
# stock 8189fs.ko), minus the features the stock module does not have
d="$B/8189fs"; rm -rf "$d"; cp -r "$R8189_SRC" "$d"; rm -rf "$d/.git"
set_opt() {
    sed -i -E "s/^($1) *= *[a-z0-9x]+/\1 = $2/" "$d/Makefile"
    grep -qE "^$1 = $2" "$d/Makefile" || { echo "ERROR: 8189fs option $1 not found"; exit 1; }
}
set_opt CONFIG_PLATFORM_I386_PC n
set_opt CONFIG_PLATFORM_ARM_SUNxI y
set_opt CONFIG_RTW_DEBUG n
set_opt CONFIG_PROC_DEBUG n
set_opt CONFIG_RTW_GRO y
set_opt CONFIG_RTW_NAPI y
set_opt CONFIG_RTW_WIFI_HAL n
set_opt CONFIG_WOWLAN n
set_opt CONFIG_GPIO_WAKEUP n
sed -i 's/^ccflags-y += -DCONFIG_CONCURRENT_MODE$/# &/' "$d/Makefile"                 # no virtual interfaces
sed -i -E 's@^#define CONFIG_P2P$@/* #define CONFIG_P2P */@' "$d/include/autoconf.h"  # no P2P
# EXTRA_CFLAGS += $(ccflags-y) loops with the ccflags-y += $(EXTRA_CFLAGS) of the 4.9 Makefile.lib
sed -i 's/^EXTRA_CFLAGS += \$(ccflags-y)$/# &/' "$d/Makefile"
# the platform file of the sources does nothing without CONFIG_MMC_SUNXI_POWER_CONTROL (old Allwinner
# kernels): power and SDIO rescan through sunxi-wlan, in the same order as the stock 8189fs.ko
cat > "$d/platform/platform_ARM_SUNxI_sdio.c" <<'GLUE'
/* Allwinner (sunxi-wlan) power control for rtl8189fs, as in the stock module of the Yi cameras */
#include <drv_types.h>

extern void sunxi_mmc_rescan_card(unsigned ids);
extern void sunxi_wlan_set_power(bool on_off);
extern int sunxi_wlan_get_bus_index(void);

static void wifi_power(bool on)
{
	int bus = sunxi_wlan_get_bus_index();

	/* no wlan node or bus number in the device tree: nothing to control */
	if (bus < 0)
		return;

	sunxi_wlan_set_power(on);
	mdelay(100);
	sunxi_mmc_rescan_card(bus);
}

int platform_wifi_power_on(void)
{
	wifi_power(1);
	return 0;
}

void platform_wifi_power_off(void)
{
	wifi_power(0);
}
GLUE
kmake "$d" 8189fs CONFIG_RTL8189FS=m
cp "$d/8189fs.ko" "$OUT/8189fs.ko"
echo "wifi: 8189fs.ko (rtl8189fs v5.7.9)"

# --- AltoBeam ATBM603x USB, module named as the stock one of the y211ga/y291ga
case "$VAR" in v2*) ;; *) exit 0 ;; esac
d="$B/atbm"; rm -rf "$d"; mkdir -p "$d"
(cd "$ATBM_SRC" && tar cf - --exclude=.git --exclude=atbm606x --exclude=atbm603x_comb .) | (cd "$d" && tar xf -)
unset_c() { sed -i "/^$1=/d" "$d/.config"; echo "# $1 is not set" >> "$d/.config"; }
set_c() { sed -i "/^${1%%=*}=/d; /^# ${1%%=*} is not set/d" "$d/.config"; echo "$1" >> "$d/.config"; }
unset_c CONFIG_ATBM_SDIO_BUS
set_c CONFIG_ATBM_USB_BUS=y
unset_c CONFIG_ATBM_SDIO_MMCx
set_c 'CONFIG_ATBM_MODULE_NAME="atbm603x_wifi_usb"'
set_c CONFIG_ATBM_USB_VID=0x007a
set_c CONFIG_ATBM_USB_PID=0x8888
for o in CONFIG_ATBM_FUNC_MODULE_FS CONFIG_ATBM_FUNC_DEV_CTRL_API CONFIG_ATBM_FUNC_SW_ENC \
         CONFIG_ATBM_SUPPORT_BRIDGE CONFIG_ATBM_FUNC_PRIVE_IE CONFIG_ATBM_FUNC_P2P_ENABLE \
         CONFIG_ATBM_APOLLO_WAPI_SUPPORT; do unset_c $o; done
cp -f "$(dirname "$0")/firmware_usb.h" "$d/hal_apollo/firmware_usb.h"
kmake "$d" atbm
cp "$(find "$d" -name atbm603x_wifi_usb.ko -print -quit)" "$OUT/atbm603x_wifi_usb.ko"
echo "wifi: atbm603x_wifi_usb.ko (firmware_usb.h)"
