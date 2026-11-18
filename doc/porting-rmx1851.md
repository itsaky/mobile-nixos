# Mobile NixOS -- Device Porting & Usage Guide (RMX1851)

## 1. Adding a New Device (RMX1851 -- Realme 3 Pro)

The RMX1851 uses the Qualcomm SDM710 SoC with an Android boot image flow. No
existing device family matches, so it needs a standalone device definition.

### 1.1 Register the SoC

The SDM710 is not in the codebase. Add it to `modules/hardware-qualcomm.nix`.

```nix
# In the options block, alongside the other SoC enable options:
hardware.socs.qualcomm-sdm710.enable = mkOption {
  type = types.bool;
  default = false;
  description = "enable when SOC is SDM710";
};
```

```nix
# In the config mkMerge list:
{
  mobile = mkIf cfg.qualcomm-sdm710.enable {
    system.system = "aarch64-linux";
  };
}
```

Also add `cfg.qualcomm-sdm710.enable` to the `anyQualcomm` list so the shared
Qualcomm kernel config (`ARCH_QCOM`) is set automatically.

### 1.2 Create the Device Directory

```
devices/realme-RMX1851/
  default.nix          # device definition
  kernel/
    default.nix        # kernel derivation
    config.aarch64     # kernel .config (defconfig passed through oldconfig)
  firmware/
    default.nix        # firmware package (optional, if needed)
  README.adoc          # device-specific notes
```

The naming convention is `manufacturer-codename`, lowercased. The directory
name must match `mobile.device.name`.

### 1.3 Write the Device Definition (`default.nix`)

Use `devices/motorola-potter/default.nix` as a template since it is a
standalone Qualcomm device (not part of a family). Key fields:

```nix
{ config, lib, pkgs, ... }:

{
  mobile.device.name = "realme-RMX1851";
  mobile.device.identity = {
    name = "Realme 3 Pro";
    manufacturer = "Realme";
  };
  mobile.device.supportLevel = "unsupported";  # start here, promote later

  mobile.hardware = {
    soc = "qualcomm-sdm710";
    ram = 1024 * 4;  # or 6, depending on variant
    screen = {
      width = 1080; height = 2340;
    };
  };

  mobile.boot.stage-1.kernel = {
    package = pkgs.callPackage ./kernel {};
    # Set modular = true if your kernel uses modules; false if monolithic.
    # List modules to load in stage-1 if modular.
  };

  # Firmware -- see section 1.5
  mobile.device.firmware = pkgs.callPackage ./firmware {};

  mobile.system.type = "android";
  mobile.system.android = {
    device_name = "RMX1851";  # must match ro.product.device

    # These values come from the stock boot.img header or your
    # working boot setup. Use `unpackbootimg` on a stock boot.img
    # to extract them.
    bootimg.flash = {
      offset_base   = "0x00000000";
      offset_kernel  = "0x00008000";
      offset_ramdisk = "0x01000000";
      offset_second  = "0x00000000";
      offset_tags    = "0x00000100";
      pagesize       = "4096";  # or "2048", check your device
    };

    # Path to the DTB within the kernel build output.
    # This appends the device tree blob to the kernel Image.
    appendDTB = [
      "dtbs/qcom/sdm710-realme-RMX1851.dtb"  # match your DTS filename
    ];
  };

  # Compression -- xz is smaller (useful for tight boot partitions),
  # gz is the default.
  mobile.boot.stage-1.compression = lib.mkDefault "xz";

  mobile.usb = {
    mode = "gadgetfs";
    idVendor  = "18D1";  # Google (safe default for development)
    idProduct = "D001";
    gadgetfs.functions = {
      rndis = "rndis.usb0";
      adb   = "ffs.adb";
    };
  };
}
```

#### Determining boot image offsets

If you have a stock or working boot.img, unpack it:

```
$ nix-shell -p mkbootimg
$ unpackbootimg -i boot.img
```

This prints the offsets, page size, and cmdline. Copy them into
`bootimg.flash`.

#### The `appendDTB` path

This is relative to the kernel package output. It is the path produced by
`make dtbs_install INSTALL_DTBS_PATH=$out/dtbs`. Check your kernel's device
tree source to find the correct filename (usually
`arch/arm64/boot/dts/qcom/<soc>-<device>.dts`).

### 1.4 Write the Kernel Derivation (`kernel/default.nix`)

The kernel builder is at `mobile-nixos.kernel-builder` (from the overlay).
Since you have a working 7.x tree, it will look like:

```nix
{ mobile-nixos
, fetchFromGitHub  # or fetchFromGitLab, fetchgit, etc.
, ...
}:

mobile-nixos.kernel-builder {
  version = "7.x.y";           # exact version string from the kernel Makefile
  configfile = ./config.aarch64;

  src = fetchFromGitHub {
    owner = "your-org-or-user";
    repo = "linux";
    rev = "your-branch-or-tag";
    hash = "";  # nix-build will tell you the correct hash on first failure
  };

  # Patches, if any:
  # patches = [ ];

  # Set to false for a monolithic kernel (all drivers built-in).
  # Set to true if your kernel config uses =m for modules.
  isModular = false;

  # Compression: "gz" (default), "lz4", or false (uncompressed Image).
  isCompressed = "gz";

  # Quirk flags -- enable as needed:
  # enableRemovingWerror = true;      # strips -Werror from makefiles
  # enableCompilerGcc6Quirk = false;  # only for very old kernels (< 4.x)
}
```

#### Generating `config.aarch64`

1. Start from your working defconfig or `.config`.
2. Place it at `devices/realme-RMX1851/kernel/config.aarch64`.
3. Normalize it:
   ```
   $ bin/kernel-normalize-config realme-RMX1851
   ```
   This runs `make oldconfig` through the Nix build sandbox and writes
   back the normalized config. It also validates against the structured
   config requirements (systemd deps, Nix namespace support, netfilter,
   etc.).
4. If it fails validation, run menuconfig:
   ```
   $ bin/menuconfig realme-RMX1851
   ```
   Enable the missing options, save, and normalize again.

**Required kernel options** (enforced by `modules/kernel-config.nix`):

- Nix: `USER_NS`, `PID_NS`, `NAMESPACES`, `MULTIUSER`
- systemd: `DEVTMPFS`, `CGROUPS`, `INOTIFY_USER`, `SIGNALFD`, `TIMERFD`,
  `EPOLL`, `NET`, `UNIX`, `SYSFS`, `PROC_FS`, `FHANDLE`, `BLK_DEV_INITRD`,
  `CRYPTO_USER_API_HASH`, `CRYPTO_HMAC`, `CRYPTO_SHA256`
- Display: `LOGO`, `FRAMEBUFFER_CONSOLE`
- Must be off: `ANDROID_PARANOID_NETWORK`
- Filesystem: `EXT4_FS`, `TMPFS`, `TMPFS_POSIX_ACL`

The full structured config is in `modules/kernel-config.nix` and covers
netfilter/nftables, IIO sensors, and Waydroid support as well.

### 1.5 Firmware

If your device needs proprietary firmware blobs (modem, WiFi, GPU, etc.),
create `firmware/default.nix`:

```nix
{ lib, fetchurl, runCommand }:

# Example: extracting firmware from a known source
runCommand "realme-RMX1851-firmware" {
  meta.license = lib.licenses.unfree;
} ''
  mkdir -p $out/lib/firmware
  # Copy firmware files here
''
```

If the firmware is unredistributable or requires manual extraction, set
`mobile.device.enableFirmware = false` in the device `default.nix` and
document the extraction steps in `README.adoc`.

For redistributable firmware from `linux-firmware`, you can reference
`pkgs.linux-firmware` directly:

```nix
mobile.boot.stage-1.firmware = [
  (pkgs.runCommand "initrd-firmware" {} ''
    mkdir -p $out/lib/firmware/qcom
    cp ${pkgs.linux-firmware}/lib/firmware/qcom/a630_sqe.fw $out/lib/firmware/qcom/
    # ... other firmware files needed in stage-1
  '')
];
```

### 1.6 Verification Checklist

After creating all files:

1. **Instantiate** (checks Nix evaluation without building):
   ```
   $ nix-instantiate --argstr device realme-RMX1851 -A outputs.default
   ```

2. **Build the boot image**:
   ```
   $ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg
   ```

3. **Build the full output** (boot + rootfs + flash script):
   ```
   $ nix-build --argstr device realme-RMX1851 -A outputs.default
   ```

4. **Build an example system** (hello world GUI):
   ```
   $ nix-build examples/hello --argstr device realme-RMX1851 -A outputs.default
   ```

---

## 2. Flashing the Device

The RMX1851 is an Android-type device using fastboot. The build system
produces several flashable outputs.

### 2.1 Prerequisites

- Unlocked bootloader on the device
- `fastboot` installed on the host
- Device booted into fastboot/bootloader mode

### 2.2 Build Outputs

| Command | Produces |
|---|---|
| `nix-build --argstr device realme-RMX1851 -A outputs.default` | `result/` directory with `boot.img`, `system.img`, and `flash-critical.sh` |
| `nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg` | `result` is the raw `boot.img` |
| `nix-build --argstr device realme-RMX1851 -A outputs.rootfs` | `result/` contains the rootfs ext4 image |
| `nix-build --argstr device realme-RMX1851 -A outputs.android-flashable-zip` | Flashable zip (boot + system) for TWRP/recovery |
| `nix-build --argstr device realme-RMX1851 -A outputs.android-flashable-bootimg` | Flashable zip (boot only) |
| `nix-build --argstr device realme-RMX1851 -A outputs.android-flashable-system` | Flashable zip (system only) |

### 2.3 Flashing via Fastboot

**Full initial flash:**

```
$ nix-build --argstr device realme-RMX1851 -A outputs.default
$ result/flash-critical.sh
```

The `flash-critical.sh` script flashes `boot.img` to the boot partition.
If your device uses A/B partitions, it flashes both slots (`--slot=all`).

The script does *not* flash the system image automatically. Flash it
manually:

```
# Flash to the system partition (if it fits):
$ fastboot flash system result/system.img

# Or to userdata (if system.img is too large for the system partition):
$ fastboot flash userdata result/system.img
```

If you use userdata as the target, set this in your device config:

```nix
mobile.system.android.system_partition_destination = "userdata";
```

**Boot without flashing** (test first):

```
$ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg
$ fastboot boot result
```

This temporarily boots from the image without writing to flash. Useful for
testing before committing to a flash.

### 2.4 Flashing via Recovery (Flashable Zip)

If you have TWRP or another compatible recovery:

```
$ nix-build --argstr device realme-RMX1851 -A outputs.android-flashable-zip
$ adb sideload result
```

Or copy the zip to the device and flash from recovery.

### 2.5 A/B Partition Notes

If the RMX1851 uses A/B partitions, set:

```nix
mobile.system.android.ab_partitions = true;
```

This makes the flashing scripts target both slots. It also implies
`boot_as_recovery = true` (no separate recovery partition), which is the
common case for newer Android devices.

---

## 3. Updating the Kernel After Initial Flash

### 3.1 Overview

Mobile NixOS does **not** have a built-in `nixos-rebuild switch`-style
boot partition updater for Android devices. The `bootloader.nix` module
explicitly notes this is unimplemented. However, there are two ways to
update the kernel without reaching for `fastboot` on a host machine:

| Method | How it works | Needs reflash? | Kernel config |
|---|---|---|---|
| **kexec / stage-0** (preferred) | Boot partition holds a fixed "stage-0" kernel that kexec's into the generation's kernel from the rootfs | Only once, for initial flash | `CONFIG_KEXEC=y` |
| **dd-based updater** (fallback) | A script on the device writes a new `boot.img` directly to the boot partition block device | Never after initial flash | None extra |
| **fastboot from host** | Traditional: reboot to bootloader, flash from a connected computer | Every kernel change | None extra |

### 3.2 Boot Image vs. System Image

The Mobile NixOS build produces two independent images:

- **`boot.img`** -- contains the kernel and the stage-1 initrd. This is
  what the bootloader loads. A kernel change rebuilds this.
- **`system.img`** -- contains the NixOS rootfs (stage-2). Kernel changes
  do *not* affect this unless you also change system configuration.

### 3.3 Preferred: kexec / Stage-0

The stage-0 mechanism (`modules/stage-0.nix`) lets you flash the boot
partition once with a "bootstrap" kernel+initrd. On every subsequent boot,
that stage-0 initrd uses `kexec` to load the *real* kernel from whichever
NixOS generation is selected -- no reflash needed.

#### How it works

1. The bootloader loads the stage-0 `boot.img` (flashed once).
2. Stage-0's initrd finds the rootfs and reads the target generation's
   kernel + initrd from the Nix store.
3. `kexec` replaces the running kernel with the generation's kernel.
4. The new kernel boots stage-1 as normal.

This means kernel updates are delivered through `system.img` (the rootfs)
just like any other NixOS package. Rebuild, reflash system.img (or update
it in place), and reboot.

#### Enabling stage-0

In your device `default.nix`:

```nix
mobile.quirks.supportsStage-0 = true;
```

In your kernel config, enable kexec:

```
CONFIG_KEXEC=y
```

Run `bin/menuconfig realme-RMX1851`, enable `CONFIG_KEXEC`, save, then
normalize:

```
$ bin/kernel-normalize-config realme-RMX1851
```

If your device has hardware state that the kexec'd kernel needs to
inherit (e.g. WiFi MAC address from the device tree), forward it:

```nix
mobile.quirks.fdt-forward = {
  # FDT nodes to copy into the kexec'd kernel's device tree
  nodes = [ ];
  # Individual properties: [ [node-path property-name] ... ]
  props = [ ];
};
```

The stage-0 module automatically forwards `/memory` and
`/ serial-number`.

#### Initial flash (one time only)

```
$ nix-build --argstr device realme-RMX1851 -A outputs.default
$ result/flash-critical.sh

# Flash system.img:
$ fastboot flash system result/system.img
# Or to userdata if system partition is too small:
$ fastboot flash userdata result/system.img
```

#### Subsequent kernel updates

No `fastboot` needed. Rebuild and update the rootfs:

```
$ nix-build --argstr device realme-RMX1851 -A outputs.default

# Copy system.img to the device and flash it, or update in place.
# The new kernel lives in the Nix store on the rootfs; stage-0 will
# kexec into it on next boot.
```

#### Trade-offs

- Boot is slightly slower (two kernel loads: stage-0 then kexec).
- The stage-0 kernel must support kexec and be stable enough to reach
  the kexec handoff. If it crashes, you are back to fastboot.
- Generation switching (the recovery menu) works naturally -- each
  generation carries its own kernel.

### 3.4 Fallback: dd-Based Boot Partition Updater

If kexec is not viable (kernel too old, driver issues with kexec, or you
want a single-kernel boot for speed), you can write `boot.img` to the
boot partition directly from the running system using `dd`.

**This is inherently dangerous** -- an interrupted write or a bad image
can soft-brick the device. Always keep fastboot access as a recovery
path.

#### Finding the boot partition

On Android devices the boot partition is typically a block device under
`/dev/block/by-name/` or a numbered partition. Find it:

```
# From a running Mobile NixOS shell:
$ ls -la /dev/block/by-name/boot*
# Or:
$ cat /proc/partitions | grep boot

# For A/B devices, there will be boot_a and boot_b.
# Find the current slot:
$ cat /proc/cmdline | grep -o 'androidboot.slot_suffix=[^ ]*'
```

#### Manual update

```
# Build the boot image on the host (or on-device if Nix is available):
$ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg

# Copy to device:
$ adb push result /tmp/boot.img

# On the device (as root):
$ dd if=/tmp/boot.img of=/dev/block/by-name/boot bs=4096
$ sync

# For A/B devices, write to both slots:
$ dd if=/tmp/boot.img of=/dev/block/by-name/boot_a bs=4096
$ dd if=/tmp/boot.img of=/dev/block/by-name/boot_b bs=4096
$ sync
```

#### Script: `flash-boot-local.sh`

Place this on the device (e.g. in your NixOS configuration as a system
package or in `/usr/local/bin`):

```bash
#!/usr/bin/env bash
set -euo pipefail

BOOT_IMG="${1:?Usage: flash-boot-local.sh <path-to-boot.img>}"

if [ "$(id -u)" -ne 0 ]; then
  echo "error: must run as root" >&2
  exit 1
fi

if [ ! -f "$BOOT_IMG" ]; then
  echo "error: $BOOT_IMG not found" >&2
  exit 1
fi

# -- Detect boot partition(s) --

AB_SUFFIX=""
if grep -qo 'androidboot.slot_suffix=[^ ]*' /proc/cmdline 2>/dev/null; then
  AB_SUFFIX=$(grep -o 'androidboot.slot_suffix=[^ ]*' /proc/cmdline | cut -d= -f2)
fi

find_part() {
  local name="$1"
  for candidate in \
    "/dev/block/by-name/$name" \
    "/dev/disk/by-partlabel/$name" \
  ; do
    if [ -b "$candidate" ]; then
      echo "$candidate"
      return
    fi
  done
  echo ""
}

if [ -n "$AB_SUFFIX" ]; then
  # A/B: write both slots
  TARGETS=()
  for slot in _a _b; do
    part=$(find_part "boot${slot}")
    if [ -z "$part" ]; then
      echo "error: could not find boot${slot} partition" >&2
      exit 1
    fi
    TARGETS+=("$part")
  done
else
  part=$(find_part "boot")
  if [ -z "$part" ]; then
    echo "error: could not find boot partition" >&2
    exit 1
  fi
  TARGETS=("$part")
fi

# -- Safety checks --

img_size=$(stat -c%s "$BOOT_IMG")
for target in "${TARGETS[@]}"; do
  part_size=$(blockdev --getsize64 "$target")
  if [ "$img_size" -gt "$part_size" ]; then
    echo "error: $BOOT_IMG ($img_size bytes) is larger than $target ($part_size bytes)" >&2
    exit 1
  fi
done

# -- Flash --

for target in "${TARGETS[@]}"; do
  echo "Writing $BOOT_IMG -> $target ($img_size bytes)..."
  dd if="$BOOT_IMG" of="$target" bs=4096 conv=fsync status=progress
done

sync
echo "Done. Reboot to use the new kernel."
```

#### Wiring it into NixOS configuration

To make the script available system-wide and add an activation hook that
flashes a new boot.img on `nixos-rebuild switch`:

```nix
# In your configuration.nix or local.nix:
{ config, pkgs, lib, ... }:

let
  # Build the boot image for this configuration.
  bootimg = config.mobile.outputs.android.android-bootimg;

  flash-boot-local = pkgs.writeShellScriptBin "flash-boot-local" (
    builtins.readFile ./flash-boot-local.sh
  );
in
{
  environment.systemPackages = [ flash-boot-local ];

  # Optional: auto-flash boot partition on system activation.
  # Remove this block if you prefer to flash manually.
  system.activationScripts.flashBoot = lib.stringAfter [ "nix" ] ''
    echo "Flashing boot partition with new boot.img..."
    ${flash-boot-local}/bin/flash-boot-local ${bootimg}
  '';
}
```

**Warning**: The activation script runs on every `nixos-rebuild switch`,
even if the kernel has not changed. The write is idempotent but adds
wear. To avoid unnecessary writes, wrap it in a stamp check:

```nix
system.activationScripts.flashBoot = lib.stringAfter [ "nix" ] ''
  stamp="/var/lib/boot-flash-stamp"
  current="${bootimg}"
  if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$current" ]; then
    echo "Boot partition already matches $current, skipping."
  else
    echo "Flashing boot partition with new boot.img..."
    ${flash-boot-local}/bin/flash-boot-local ${bootimg}
    echo "$current" > "$stamp"
  fi
'';
```

### 3.5 Fastboot from Host (traditional)

If neither kexec nor on-device dd is suitable:

```
# Rebuild just the boot image after kernel changes:
$ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg

# Flash it:
$ fastboot flash boot result
```

Or use the `flash-critical.sh` from a full build, which only flashes boot
(and recovery if applicable):

```
$ nix-build --argstr device realme-RMX1851 -A outputs.default
$ result/flash-critical.sh
```

The script explicitly states it flashes boot only. It never touches the
system partition.

### 3.6 When You Need to Update system.img

Regardless of kernel update method, the rootfs needs reflashing when:

- NixOS configuration changes (packages, services, users, etc.)
- Module changes that affect the rootfs
- Switching between example configurations

With kexec/stage-0, kernel updates are also delivered through system.img,
so a single reflash covers both.

### 3.7 Kernel Config Changes

After editing the kernel source, config, or version:

```
# Normalize the config (required after any config change):
$ bin/kernel-normalize-config realme-RMX1851

# Or use menuconfig first, then normalize:
$ bin/menuconfig realme-RMX1851

# Rebuild:
$ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg
# Then use whichever update method you chose (kexec, dd, or fastboot).
```

---

## 4. Things You Should Know

### 4.1 Project Architecture

```
mobile-nixos/
  default.nix              # top-level entry point, reads local.nix
  lib/
    eval-with-configuration.nix  # wires NixOS eval + device + modules
    configuration.nix            # for importing into your own configuration.nix
    release-tools.nix            # CI/hydra eval helpers, all-devices list
  modules/
    module-list.nix         # all mobile-nixos NixOS modules
    kernel-config.nix       # structured kernel config requirements
    hardware-qualcomm.nix   # SoC registry for Qualcomm
    system-types/
      android/              # Android boot image builder, flashable zips
      u-boot/               # U-Boot based devices
      depthcharge/           # ChromeOS devices
      uefi/                 # UEFI x86 devices
  devices/
    <vendor-codename>/      # per-device config
    families/               # shared config for device families (SDM845, etc.)
  overlay/
    overlay.nix             # Nixpkgs overlay (kernel-builder, tools, etc.)
    mobile-nixos/
      kernel/builder.nix    # the kernel-builder derivation
  boot/                     # stage-1 init system (mruby-based)
  examples/
    hello/                  # minimal GUI test system
    phosh/                  # Phosh mobile shell
    installer/              # guided installer (PinePhone, etc.)
  bin/
    menuconfig              # kernel menuconfig wrapper
    kernel-normalize-config # kernel config normalizer
```

### 4.2 The Build Pipeline

1. `nix-build --argstr device <name> -A outputs.<attr>` resolves through
   `default.nix` -> `lib/eval-with-configuration.nix` -> NixOS module
   evaluation with the device imported from `devices/<name>/default.nix`.

2. The device sets `mobile.system.type = "android"`, which activates
   `modules/system-types/android/default.nix`.

3. The Android system type uses `mkbootimg` to pack the kernel + initrd
   into `boot.img`, using the offsets from `bootimg.flash`.

4. If `appendDTB` is set, the specified DTB files are concatenated onto
   the kernel image before packing.

5. The `outputs.default` for Android devices is `android-fastboot-images`,
   which bundles `boot.img`, `system.img`, and `flash-critical.sh`.

### 4.3 `local.nix` -- Per-User Configuration

Create `local.nix` at the repo root (gitignored) for personal overrides:

```nix
{ lib, ... }:

{
  # Disable splash for faster boot debugging
  mobile.boot.stage-1.splash.enable = false;

  # Enable serial console
  mobile.boot.enableDefaultSerial = true;
  mobile.boot.serialConsole = "ttyMSM0,115200";
}
```

This is automatically picked up by `default.nix` builds. It is *not* used
by example builds (`examples/hello/`, etc.) -- those use their own
`configuration.nix`.

### 4.4 Cross-Compilation

Building on x86_64 for aarch64 works out of the box:

```
$ nix-build --argstr device realme-RMX1851 -A outputs.android-bootimg
```

The build system detects the host/target mismatch and sets
`CROSS_COMPILE` automatically. No extra flags needed.

### 4.5 The Boot Process

1. **Bootloader** (device firmware) loads `boot.img`.
2. **Kernel** boots, shows the Mobile NixOS logo on the framebuffer.
3. **Stage-1** (mruby-based init in the initrd) runs:
   - Loads firmware, modules
   - Sets up USB gadget (ADB, RNDIS)
   - Finds and mounts the rootfs
   - Optionally shows a recovery/generation picker (hold volume keys)
4. **Stage-2** (NixOS systemd) takes over from the rootfs.

### 4.6 Recovery Mode / Generation Picker

Hold any of these keys during boot to enter the recovery menu instead of
auto-booting: Volume Up, Volume Down, Left/Right Shift, Left/Right Ctrl,
Escape.

For A/B devices that use boot-as-recovery (the default for A/B), the boot
partition itself handles recovery. For older devices with a separate
recovery partition:

```
$ nix-build --argstr device realme-RMX1851 -A outputs.android-recovery
$ fastboot flash recovery result
```

### 4.7 ADB Access

ADB is available in stage-1 (via the USB gadget) and in stage-2 if
enabled. The hello example enables it automatically when the device
supports gadgetfs.

```
$ adb shell
```

### 4.8 Using Mobile NixOS in Your Own `configuration.nix`

For a custom system (not an example):

```nix
# configuration.nix
{
  imports = [
    (import <mobile-nixos/lib/configuration.nix> { device = "realme-RMX1851"; })
  ];

  # Your NixOS config here
  users.users.me = { isNormalUser = true; };
  # ...
}
```

Build it:

```
$ nix-build '<nixpkgs/nixos>' \
  -I mobile-nixos=/path/to/mobile-nixos \
  -I nixos-config=./configuration.nix \
  -A config.mobile.outputs.default
```

### 4.9 Debugging Tips

- **Kernel doesn't boot at all**: Try `fastboot boot result` before
  flashing, to avoid bricking. Check kernel cmdline, DTB path, and boot
  image offsets.

- **Kernel boots but no display**: Check `FRAMEBUFFER_CONSOLE`,
  `DRM` driver for your panel, and backlight driver in kernel config.

- **Stage-1 hangs**: Enable debug logging in `local.nix`:
  ```nix
  mobile.boot.stage-1.bootConfig.log.level = "DEBUG";
  ```
  Connect via USB serial or ADB to read logs.

- **Config normalization fails**: This means your `.config` is stale.
  Run `bin/kernel-normalize-config realme-RMX1851` and review the diff.

- **Kernel build fails with compiler errors**: Try
  `enableRemovingWerror = true` in the kernel derivation.

- **Boot partition too small**: Use `xz` compression
  (`mobile.boot.stage-1.compression = "xz"`) and set `isCompressed = "gz"`
  or `false` in the kernel builder as appropriate. Also consider building
  a non-modular kernel to avoid module closure overhead in the initrd.

### 4.10 Nix Pinning

The repo pins its Nixpkgs via `npins/` (see `pkgs.nix`). The pinned
version tracks `nixos-unstable`. Breakage with `nixos-unstable` is
considered a bug. You can override the Nixpkgs version:

```
$ nix-build --argstr device realme-RMX1851 \
  --arg pkgs 'import <nixpkgs> {}' \
  -A outputs.default
```

### 4.11 Support Levels

Devices in this repo have a declared support level:

| Level | Meaning |
|---|---|
| `supported` | Actively maintained, expected to work |
| `best-effort` | Works but not regularly tested |
| `broken` | Known issues, may not build or boot |
| `vendor` | Uses vendor kernel, limited mainline features |
| `unsupported` | New ports, no guarantees |
| `abandoned` | No longer maintained |

Start your port at `unsupported` and promote as it matures.
