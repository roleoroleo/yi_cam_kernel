# Kernel build for the Yi cameras (Allwinner V831)

Linux 4.9.118 kernel compatible with the stock kernel of the Yi cameras based on the V831 SoC (sun8iw19p1).

## Requirements

- **x86_64** Linux (Debian/Ubuntu; tested on Debian 13). The prebuilt toolchain does not run on ARM.
- About 1.5 GB of free space (sources, toolchain and build tree).
- Internet access to GitHub for `setup.sh` (kernel and Wi-Fi sources, toolchain), unless the archives are in `download/`.

## Usage

```
bash setup.sh            # packages (sudo apt), sources in src/, toolchain in toolchain-sunxi-musl/
bash build.sh <model>    # config + build -> kernel/out/<variant>/<model>/
```

The model selects the variant:

| Variant | Models | Flash |
|---|---|---|
| `v2` | h30ga, h51ga, h52ga, h60ga, r30gb, r40ga, y21ga, y211ba, y211ga, y213ga, y28ga, y29ga, y291ga, y623 | 8 MB flash |
| `v2m` | r35gb r37gb | 8 MB flash; `v2` with mac80211 built in and the SPI NOR ids |
| `v1a` | y20ga, y25ga, y30qa | 16 MB flash |
| `v1b` | y501gc | 32 MB flash |

The variant name is accepted instead of the model (`bash build.sh v1a`).

The scripts can be run from any directory. `setup.sh --no-apt` skips the package installation.

Folders (all relative to this one, absolute paths also accepted):

| Variable | Default | Content |
|---|---|---|
| `WORK` | `src/` | `linux-4.9/` (kernel sources), `wifi/` (Wi-Fi driver sources) and `build-<variant>/` (build trees) |
| `TOOLCHAIN` | `toolchain-sunxi-musl/toolchain` | cross compiler |
| `DOWNLOAD` | `download/` | optional local archives, used instead of git |

To use other folders set the variables for both scripts, e.g. `WORK=/data/aw bash setup.sh` and `WORK=/data/aw bash build.sh y21ga`.

Offline setup: put in `download/` the archives `linux-4.9.tgz` (with `linux-4.9/` at the top, including `.git`, since the patches are applied with `git apply`), `toolchain-sunxi-musl.tgz` (with `toolchain-sunxi-musl/` at the top) and the Wi-Fi sources `rtl8189fs-jwrdegoede.tgz` and `atbm_60xx-openipc.tgz` (with `rtl8189fs-jwrdegoede/` and `atbm_60xx-openipc/` at the top). From an existing setup:

```
tar czf download/linux-4.9.tgz -C src linux-4.9
tar czf download/toolchain-sunxi-musl.tgz toolchain-sunxi-musl
tar czf download/rtl8189fs-jwrdegoede.tgz -C src/wifi rtl8189fs-jwrdegoede
tar czf download/atbm_60xx-openipc.tgz -C src/wifi atbm_60xx-openipc
```

Other build modes:

```
bash build.sh y20ga config        # .config only (saved to kernel/config/v1a.config)
bash build.sh y20ga kernel        # build only
bash build.sh y21ga all debug     # early console on UART0 -> kernel/out/v2-debug/y21ga/
bash build.sh y291ga all ipv6     # IPv6 (ipv6.ko) -> kernel/out/v2-ipv6/y291ga/
```

`debug` and `ipv6` can be used together (`kernel/out/v2-debug-ipv6/<model>/`).

The `.config` is `sun8iw19p1smp_defconfig` + `kernel/config/camera.fragment` + `kernel/config/<variant>.fragment` (`v2m`: `v2.fragment`, then `v2m.fragment`) (+ `debug.fragment`, `ipv6.fragment`); each build has its own build tree (`src/build-<variant>[-debug][-ipv6]`). Only the base build saves its `.config` to `kernel/config/<variant>.config`.

With `ipv6`, IPv6 is built as a module, `ipv6.ko`, to load on the camera with `insmod` before the network is configured; the kernel itself grows too (the `v2` boot partition has about 20 KB left: `build.sh` warns if the `uImage` does not fit). IPv6 changes kernel structures (`struct net`, `struct sock`) while vermagic stays the same: on an `ipv6` kernel use only the modules of the same build (`kernel/out/<variant>-ipv6/<model>/modules/`, Wi-Fi included), never those of a build without `ipv6` or the stock ones, and vice versa.

## Output

Models of the same variant share the kernel and the built modules: they go in `kernel/out/<variant>/`, replaced at each build. What changes between models goes in `kernel/out/<variant>/<model>/` (`generic` when `build.sh` is given only the variant, e.g. `bash build.sh v2`); a build replaces only the folder of its model, so the folders of several models of the same variant stay side by side.

In `kernel/out/<variant>/`: `uImage` (goes to mtd1 `boot`), `zImage`, `Image`, `System.map` and all the `.ko` modules built, with their build names (e.g. `cpld_periph_y623.ko`, `gc3003_mipi_r37gb.ko`). The modules are not to be copied to a camera as they are: the ones for a camera are in its `modules/`.

In `kernel/out/<variant>/<model>/`: `kernel_<model>` (the `uImage`, named for the SD update of that model).

In `kernel/out/<variant>/<model>/modules/`: the stock modules of the cameras that can be rebuilt from the sources, with the names they have on the camera (list in `kernel/config/<variant>.modules`)

Wi-Fi modules, also in `kernel/out/<variant>/<model>/modules/`:

| Module | Variant | Source |
|---|---|---|
| `8188fu.ko` | v1b, v2 (r30gb and r40ga only) | kernel tree (patch 0003) |
| `8189fs.ko` | v1a, v2 | [jwrdegoede/rtl8189ES_linux](https://github.com/jwrdegoede/rtl8189ES_linux) v5.7.9 |
| `atbm603x_wifi_usb.ko` | v2 | [openipc/atbm_60xx](https://github.com/openipc/atbm_60xx) |
| `experimental/ssv6155.ko` + `ssv6x5x-sw.bin` | v2m | [fack188/ssv6x5x](https://github.com/fack188/ssv6x5x), experimental (see below) |

`8189fs` and `atbm603x_wifi_usb` are built by `wifi.sh`, called by `build.sh`.

`v2m` (r35gb, r37gb): the Wi-Fi of the r35gb and r37gb is `ssv6155.ko` (iComm SSV6155, USB). The driver needs mac80211 in the kernel, which `v2m` has, and it is the one to use. `modules/experimental/ssv6155.ko` is built from the only public source of the driver, iComm ssv6x5x SMAC 1807 (2018). It loads its firmware from a file, `ssv6x5x-sw.bin`, by default from `/home/base/firmware/ssv6155_jixian/`. Not tried on a camera: test it by hand, with a way back that does not need the Wi-Fi. The `v2m` boot partition is 0x1f0000 bytes (the `uImage` leaves about 12 KB).

The warning `WARNING: still enabled -> CONFIG_CRYPTO_MANAGER` is expected (another crypto option selects it) and does not affect the result. The `Image` contains the absolute paths of the sources (BUG/WARN messages): with a different `WORK` some bytes change, the behaviour does not.

The version string is `Linux version 4.9.118 (roleo@debian) ... #20 PREEMPT Tue Dec 1 09:16:35 UTC 2026`; change it in `env.sh` (`KBUILD_BUILD_*`).

## Installing on the camera from the SD card

At every boot U-Boot looks for `/kernel_<model>` in the root of the SD card: if the image is valid and differs from the installed one, it writes it to mtd1 and reboots. The file is the `uImage` itself:

Example:
```
cp kernel/out/v2/y21ga/kernel_y21ga /path/to/sd/
```

U-Boot silently ignores the file unless:
- the image name contains `Linux` (`build.sh` sets `ARM OpenWrt Linux-4.9.118`);
- the file fits in the `boot` partition (0x1d0000 = 1,900,544 bytes on the 8 MB cameras, 0x240000 on the 16 MB ones, 0x2a0000 on the y501gc);
- its data CRC differs from `kernel_ver` in the U-Boot environment (otherwise it prints "version same"). The CRC depends only on the zImage, so re-wrapping the same zImage does not trigger an update.

**Before installing**, save the original kernel (`/dev/mtd1`, or `/dev/mtdblock1`) and create the restore file. The dump is as long as the partition, while U-Boot wants the exact image length, so cut it using the size in the header:

```
size=$(( $(od -An -tu4 --endian=big -j12 -N4 mtd1.bin) + 64 ))
head -c $size mtd1.bin > kernel_<model>
mkimage -l kernel_<model>
```

## Contents

| File | Purpose |
|---|---|
| `env.sh` | paths, toolchain, version string, pinned revisions of sources and toolchain |
| `setup.sh` | prepares the machine |
| `clean.sh` | removes the build trees (`src/build*`) and the outputs (`kernel/out`); sources and toolchain are kept |
| `build.sh` | maps the model to the variant, applies the patches, creates the `.config`, builds, creates the `uImage` |
| `wifi.sh` | unpacks (`download/`) or clones (pinned commits) the Wi-Fi sources and builds the modules `8189fs` and `atbm603x_wifi_usb` (v2, v1a), `experimental/ssv6155` (v2m) |
| `firmware_usb.h` | AltoBeam firmware for `atbm603x_wifi_usb` |
| `kernel/config/camera.fragment` | differences from the defconfig common to all the variants (= `v2`) |
| `kernel/config/v2.fragment`, `v1a.fragment`, `v1b.fragment` | per-variant changes, applied after `camera.fragment` |
| `kernel/config/v2m.fragment` | r35gb, r37gb: mac80211 and the ciphers it selects built in, the SPI NOR ids of patch 0002; applied after `v2.fragment` |
| `kernel/config/<variant>.modules` (`v2m`: `v2.modules`) | modules to put in `out/<variant>/<model>/modules/`: name on the camera, built `.ko` and, optionally, the models the line applies to (the first matching line wins) |
| `kernel/config/debug.fragment` | additions for `debug` builds |
| `kernel/config/ipv6.fragment` | additions for `ipv6` builds (`CONFIG_IPV6=m`) |
| `kernel/patches/0001-...` | kernel fixes: MMC request watchdog; sunxi GPT location on sun8iw19 (0x5c000 on 8 MB flashes, 0x7c000 on 16/32 MB); audio codec: ADC settle delay ("wait adc hw ready"), `DACDRC`/`ADCDRC`/`DACHPF`/`ADCHPF` controls; RTC `settime` sequence; `sunxi_gpadc` without the periodic scan; `sunxi_gmac` MAC address without the chip id |
| `kernel/patches/0002-...` | SPI-NOR chip IDs used in the Yi cameras (`MTD_SPI_NOR_XM25QH256B_4K`); those of the r35gb/r37gb (nm25q64, xm25qh64c_fy, XT25F64F, JY25VQ64) behind `CONFIG_MTD_SPI_NOR_YI_V2M_IDS` (set by `v2m.fragment` only) |
| `kernel/patches/0003-...` | build rules for `sp2305_mipi`, `sensor_power` and `rtl8188fu` (sources present but not built) |
| `kernel/patches/0004-...` | sensor drivers, one module per camera (`<driver>_<model>.ko`, also where two cameras have the same code): `sc2232_mipi`/`sp2305_mipi` changes; `gc2053_mipi` y291ga (1936x1096 window, wdr 2, mirror/flip) and h30ga (no frame length update, 1125 lines, no WDR) versions, also used by h51ga, h52ga, r35gb; `sp2305_mipi` y211ga version (frame length extended with the exposure, black level tables, 1971x2029 timing, gain up to 23x), also used by y211ba, y213ga, y29ga; new drivers `sc3335_mipi` (h60ga, 2304x1296 at 20 fps), `sc2231_mipi` (r30gb, 1920x1080 at 20 fps), `gc3003_mipi` (r37gb, y623), `f37_mipi` (r40ga) |
| `kernel/patches/0005-...` | `ssp_ms41909` (`/dev/ssp`: pan/tilt stepper motors), one module per camera: the y21ga/y211ga/y291ga version (also y211ba, y213ga, y29ga, r35gb, r37gb; r40ga with a 1250-step tilt range and the 2:1 ratio by default), h30ga (pan always on the AB motor, ranges 4100 x 1250 steps), h52ga/h51ga (older version: run time in ms, speeds from the step ratio), h60ga (h52ga with the end of the run checked before each step), r30gb/y28ga (h52ga with the hw[8] motor choice and the y21ga ranges). The y623 has none |
| `kernel/patches/0006-...` | `cpld_periph` (`/dev/cpld_periph`: LEDs, IR-cut filter, IR LED, speaker, Wi-Fi power, reset button), one module per camera: y291ga version; y21ga version (white LED on another GPIO, also y211ga, y211ba, y213ga, y29ga); h52ga/h51ga older versions; y28ga (h52ga with ioctl 48 and the y21ga IR-cut direction); h60ga (ioctl 48 reads GPIO 166); r30gb (h51ga with active-high LEDs, Wi-Fi enable on GPIO 197); r35gb (y21ga with the r30gb GPIOs); r37gb (r35gb with ioctl 48); r40ga (active-high LEDs on GPIO 255, Wi-Fi enable on GPIO 195, white LED on GPIO 237); y623 (y21ga with ioctl 48) |
| `kernel/patches/0007-...` | `pid_list.ko` (`/dev/pid_list`: tells whether a process with a given name is running) |
| `kernel/patches/0008-...` | with `ipv6` (`CONFIG_IPV6=m`): `exthdrs_core`, `ip6_checksum` and `ip6_icmp` built into the kernel as in mainline (the vendor tree puts them in `ipv6.ko` and the kernel does not link); no change without IPv6 |
| `kernel/patches/0009-...` | `sun8i_npu_bsp.ko` (`/dev/npu`): driver of the V831 NPU (NNA, NVDLA nv_small), a port to the 4.9 kernel of the mainline driver of k0tletki/y623-mainline. Used by `avd` of the firmware for the person/animal/vehicle detection: it loads it from `yi-hack/lib/modules/npu`. Listed in `v2.modules` and `v1a.modules` |
| `kernel/config/<variant>.config` | resulting `.config` (regenerated by `build.sh <model> config`/`all`) |

Sources: [lindenis-v833-lichee-linux-4.9](https://github.com/lindenis-org/lindenis-v833-lichee-linux-4.9). Toolchain: OpenWrt/Linaro GCC 6.4.1 from [lindenis-v833-prebuilt](https://github.com/lindenis-org/lindenis-v833-prebuilt).

## Compatibility

Tested on the following models (variant `v2`):
- y20ga
- y21ga
- y211ga
- y291ga
