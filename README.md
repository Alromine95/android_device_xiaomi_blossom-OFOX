# Blossom AERA recovery (Android 16 QPR0)

```sh
git clone https://github.com/Alromine95/android_device_xiaomi_blossom-OFOX.git -b aera-16.0 device/xiaomi/blossom
```

## Wi-Fi

The prebuilt kernel contains the MT6765 connectivity and WLAN drivers. Build
the NL80211 supplicant and platform libraries from the Android 16 QPR0 checkout.

WMT needs the BT ROM image during shared-radio RF calibration, even when only
Wi-Fi is requested. The original recovery firmware set omits
`soc1_0_ram_bt_1_1_hdr.bin`; the failure log shows no type-0 ROM patch followed
by a firmware exception during calibration. `blossom_wlan_firmware.sh` checks
the complete SOC1 set before starting WMT. If the bundled set is incomplete,
it mounts the installed vendor partition read-only (with journal replay
disabled for ext4), copies all six radio firmware/configuration files from
that single source into RAM, and releases the source mount. It preserves the
other ramdisk firmware and bind-mounts the completed RAM directory over
`/vendor/firmware`. No installed partition is modified. This requires a mapped,
readable vendor partition containing the complete set; otherwise startup stops
with a specific firmware error before attempting radio power-on.

The host checks validate preparation and failure handling. The calibration
failure still requires a phone test with the complete firmware set.

`blossom_nvram_daemon.recovery` declares the stock ARM32 daemon's platform
dependencies so its 32-bit recovery linker and libraries are installed alongside
the 64-bit recovery runtime. Init starts it from `/system/bin/nvram_daemon`.
Vendor NVRAM libraries remain in `/vendor/lib`.

The Wi-Fi request launches a bounded helper outside init's action queue.
It waits for the WMT loader and device nodes before powering WLAN, bringing
up `wlan0`, and starting the source-built supplicant. Its init service resets
the request after success, failure, or timeout, allowing another toggle attempt.

Host checks (from the Android source root):

```sh
python3 device/xiaomi/blossom/tests/check_wlan_bringup.py
python3 device/xiaomi/blossom/tests/check_wlan_firmware.py
```

The checks mock Android properties and driver nodes; they do not prove radio,
firmware, calibration, or network connectivity on a phone.

After rebuilding and booting recovery, test enable, scanning, connecting,
DHCP, and disable/re-enable. If it fails, collect these immediately after the
toggle:

```sh
adb pull /tmp/recovery.log
adb pull /tmp/recovery/wlan-bringup.log
adb shell getprop sys.aera.wlan.error
adb shell logcat -b all -d > blossom-logcat.txt
adb shell dmesg > blossom-dmesg.txt
```

## Software rendering

The lag fix also changes `bootable/recovery`; copying only this device tree
will not include it. The changes are already applied in the working checkout.
For another checkout at the same recovery revision, apply the included patch
once from the Android source root:

```sh
git -C bootable/recovery apply ../../device/xiaomi/blossom/patches/0003-recovery-optimize-software-framebuffer.patch
```

This preserves the 1440x3200 logical layout needed by fixed-size dialogs.
The software backend retains its complete frame while LVGL redraws dirty
regions. Exact 2:1 framebuffer scaling uses a reusable buffer and an integer
four-pixel box filter instead of allocating a pixelflinger context and output
surface on every refresh. Other scaling ratios retain their existing filter.

The `software_framebuffer` CTest checks filtering against a per-channel
reference, buffer boundaries, and preservation of unchanged pixels in portrait
and landscape. Build/run with the recovery UI host-test dependencies installed:

```sh
cmake -S bootable/recovery/aeraui/tests -B /tmp/aera-ui-tests -DLVGL_DIR="$PWD/external/lvgl"
cmake --build /tmp/aera-ui-tests --target software_framebuffer_test -j8
ctest --test-dir /tmp/aera-ui-tests -R '^software_framebuffer$' --output-on-failure
```

Full image build and device validation remain necessary. In this checkout,
build bootstrap fails because `prebuilts/go/linux-x86/src` lacks standard Go
packages (including `bytes` and `fmt`). The full UI test configuration also
needs host FreeType development files. A separate minimal LVGL host build was
used to run the framebuffer regression test successfully.
