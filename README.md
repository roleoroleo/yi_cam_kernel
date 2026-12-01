# Kernel build for the Yi cameras (Allwinner V831)

Linux 4.9.118 kernel compatible with the stock kernel of the Yi cameras based on the V831 SoC (sun8iw19p1).

## Requirements

- **x86_64** Linux (Debian/Ubuntu; tested on Debian 13). The prebuilt toolchain does not run on ARM.
- About 1.5 GB of free space (sources, toolchain and build tree).

## Usage

```
bash setup.sh            # packages (sudo apt), sources in src/, toolchain in toolchain-sunxi-musl/
bash build.sh <model>    # config + build -> kernel/out/<variant>/
```

The model selects the variant:

| Variant | Models | Flash |
|---|---|---|
| `v2` | h52ga, y21ga, y211ga, y291ga | 8 MB flash |
| `v1a` | y20ga, y25ga, y30qa | 16 MB flash |
| `v1b` | y501gc | 32 MB flash |

The variant name is accepted instead of the model (`bash build.sh v1a`).

The scripts can be run from any directory. `setup.sh --no-apt` skips the package installation.

Folders (all relative to this one, absolute paths also accepted):

| Variable | Default | Content |
|---|---|---|
| `WORK` | `src/` | `linux-4.9/` (kernel sources) and `build-<variant>/` (build trees) |
| `TOOLCHAIN` | `toolchain-sunxi-musl/toolchain` | cross compiler |
| `DOWNLOAD` | `download/` | optional local archives, used instead of git |

To use other folders set the variables for both scripts, e.g. `WORK=/data/aw bash setup.sh` and `WORK=/data/aw bash build.sh y21ga`.

Offline setup: put in `download/` the archives `linux-4.9.tgz` (with `linux-4.9/` at the top, including `.git`, since the patches are applied with `git apply`) and `toolchain-sunxi-musl.tgz` (with `toolchain-sunxi-musl/` at the top). From an existing setup:

```
tar czf download/linux-4.9.tgz -C src linux-4.9
tar czf download/toolchain-sunxi-musl.tgz toolchain-sunxi-musl
```

Other build modes:

```
bash build.sh y20ga config        # .config only (saved to kernel/config/v1a.config)
bash build.sh y20ga kernel        # build only
bash build.sh y21ga all debug     # early console on UART0 -> kernel/out/v2-debug/
```

The `.config` is `sun8iw19p1smp_defconfig` + `kernel/config/camera.fragment` + `kernel/config/<variant>.fragment` (+ `debug.fragment`); each variant has its own build tree (`src/build-<variant>`).

## Output

In `kernel/out/<variant>/`: `uImage` (goes to mtd1 `boot`), `kernel_<model>` (the same uImage, named for the SD update), `zImage`, `Image`, `System.map` and the built `.ko` modules. With `v1a`/`v1b` the cameras keep loading their own audio, video and Wi-Fi modules from `/home`: the built `.ko` files are not needed.

The warning `WARNING: still enabled -> CONFIG_CRYPTO_MANAGER` is expected (another crypto option selects it) and does not affect the result. The `Image` contains the absolute paths of the sources (BUG/WARN messages): with a different `WORK` some bytes change, the behaviour does not.

The version string is `Linux version 4.9.118 (roleo@debian) ... #20 PREEMPT Tue Dec 1 09:16:35 UTC 2026`; change it in `env.sh` (`KBUILD_BUILD_*`).

## Installing on the camera from the SD card

At every boot U-Boot looks for `/kernel_<model>` in the root of the SD card: if the image is valid and differs from the installed one, it writes it to mtd1 and reboots. The file is the `uImage` itself:

Example:
```
cp kernel/out/v2/kernel_y21ga /path/to/sd/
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
| `kernel/config/camera.fragment` | differences from the defconfig common to all the variants (= `v2`) |
| `kernel/config/v2.fragment`, `v1a.fragment`, `v1b.fragment` | per-variant changes, applied after `camera.fragment` |
| `kernel/config/debug.fragment` | additions for `debug` builds |
| `kernel/patches/0001-...` | MMC request watchdog |
| `kernel/patches/0002-...` | SPI-NOR chip IDs used in the Yi cameras (`MTD_SPI_NOR_XM25QH256B_4K`) |
| `kernel/patches/0003-...` | sunxi GPT location on sun8iw19 (0x5c000 on 8 MB flashes, 0x7c000 on 16/32 MB) |
| `kernel/patches/0004-...` | audio codec changes of the stock kernels: ADC settle delay ("wait adc hw ready"), `DACDRC`/`ADCDRC`/`DACHPF`/`ADCHPF` controls |
| `kernel/patches/0005-...` | RTC `settime` sequence |
| `kernel/config/<variant>.config` | resulting `.config` (regenerated by `build.sh <model> config`/`all`) |

Sources: [lindenis-v833-lichee-linux-4.9](https://github.com/lindenis-org/lindenis-v833-lichee-linux-4.9). Toolchain: OpenWrt/Linaro GCC 6.4.1 from [lindenis-v833-prebuilt](https://github.com/lindenis-org/lindenis-v833-prebuilt).

## Compatibility

Tested on the following models (variant `v2`):
- y21ga
- y211ga
- y291ga

Variant `v1a` tested on the y20ga. `v1b` is built from the analysis of the stock firmware (exported symbols, modules) and has not been tested on a camera yet.
