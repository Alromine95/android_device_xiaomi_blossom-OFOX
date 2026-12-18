#!/system/bin/sh
# WMT calibrates the shared radio before enabling WLAN. The BT ROM image is
# needed at this stage even though recovery does not expose Bluetooth.

firmware=/vendor/firmware
source_mount=/tmp/recovery/wmt-vendor
staged=/tmp/recovery/wmt-firmware
required='WMT_SOC.cfg soc1_0_patch_mcu_1_1_hdr.bin soc1_0_ram_mcu_1_1_hdr.bin soc1_0_ram_bt_1_1_hdr.bin soc1_0_ram_wifi_1_1_hdr.bin WIFI_RAM_CODE_soc1_0_1_1.bin'
source_mounted=0

fail() {
    echo "WLAN firmware: $*"
    setprop sys.aera.wlan.error "$*"
    exit 1
}

complete() {
    for name in $required; do
        [ -s "$1/$name" ] || return 1
    done
}

cleanup() {
    if [ "$source_mounted" = 1 ]; then
        umount "$source_mount"
    fi
}
trap cleanup EXIT

# A complete bundled set (or an already published RAM copy) needs no mount.
if complete "$firmware"; then
    echo "WLAN firmware: complete shared-radio firmware is available"
    exit 0
fi

# Do not replace firmware while the launcher is serving kernel requests.
if [ "$(getprop init.svc.wmt_launcher)" = running ]; then
    setprop ctl.stop wmt_launcher
    remaining=50
    while [ "$(getprop init.svc.wmt_launcher)" != stopped ]; do
        [ "$remaining" -gt 0 ] || fail "wmt_launcher did not stop for firmware preparation"
        sleep 0.1
        remaining=$((remaining - 1))
    done
fi

mkdir -p "$source_mount" || fail "cannot create vendor firmware mount point"
for device in /dev/block/mapper/vendor /dev/block/by-name/vendor /dev/block/platform/bootdevice/by-name/vendor; do
    [ -e "$device" ] || continue
    # noload prevents ext4 journal replay even on a read-only mount.
    if mount -t ext4 -o ro,noload "$device" "$source_mount" ||
       mount -t erofs -o ro "$device" "$source_mount"; then
        source_mounted=1
        break
    fi
done
[ "$source_mounted" = 1 ] || fail "incomplete WMT firmware; cannot mount installed vendor read-only"
complete "$source_mount/firmware" || fail "installed vendor lacks the complete SOC1 shared-radio firmware set (including BT ROM)"

# Preserve the other ramdisk firmware, then take the entire radio set from one
# source. Never mix a single replacement BT image with unrelated MCU patches.
rm -rf "$staged"
mkdir -p "$staged" || fail "cannot create RAM firmware directory"
cp -R "$firmware/." "$staged/" || fail "cannot preserve ramdisk firmware"
for name in $required; do
    # Remove a bundled symlink before copying so it cannot redirect the write.
    rm -f "$staged/$name" || fail "cannot replace staged firmware $name"
    cp -L "$source_mount/firmware/$name" "$staged/$name" || fail "cannot stage $name"
done
complete "$staged" || fail "RAM firmware copy is incomplete"
umount "$source_mount" || fail "cannot release vendor firmware source"
source_mounted=0
mount -o bind "$staged" "$firmware" || fail "cannot publish RAM firmware"
echo "WLAN firmware: published complete installed-vendor radio set in RAM (including BT ROM)"
