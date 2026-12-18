#!/system/bin/sh
# The MT6765 connectivity driver is built into Image.gz. Keep the matching
# WMT userspace/firmware, and use the supplicant built from Android 16 sources.

exec >>/tmp/recovery/wlan-bringup.log 2>&1

fail() {
    echo "WLAN: $*"
    setprop sys.aera.wlan.error "$*"
    exit 1
}

wait_path() {
    remaining=50
    while [ ! -e "$1" ]; do
        [ "$remaining" -gt 0 ] || return 1
        sleep 0.1
        remaining=$((remaining - 1))
    done
}

setprop sys.aera.wlan.error ""
echo "WLAN: starting MediaTek connectivity"

# Resolve the shared-radio firmware before the launcher registers ROM patches.
# A missing BT ROM image makes RF calibration crash before wlan0 can exist.
/system/bin/sh /vendor/bin/blossom_wlan_firmware.sh || exit 1

# wmt_loader creates the connectivity nodes. Starting the launcher in parallel
# with it races its open of /dev/stpwmt. The loader's ready property alone also
# does not mean that wlan0 has been powered on.
if [ "$(getprop vendor.connsys.driver.ready)" != yes ]; then
    setprop ctl.start wmt_loader
    remaining=50
    while [ "$(getprop vendor.connsys.driver.ready)" != yes ]; do
        [ "$remaining" -gt 0 ] || fail "wmt_loader did not become ready"
        sleep 0.1
        remaining=$((remaining - 1))
    done
fi
wait_path /dev/stpwmt || fail "missing /dev/stpwmt"
setprop ctl.start wmt_launcher
wait_path /dev/wmtWifi || fail "missing /dev/wmtWifi"

printf '1' > /dev/wmtWifi || fail "could not power on WLAN"
wait_path /sys/class/net/wlan0 || fail "driver did not create wlan0"
/system/bin/ifconfig wlan0 up || fail "could not bring wlan0 up"

setprop ctl.start wpa_supplicant
echo "WLAN: requested wpa_supplicant startup"
