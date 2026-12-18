"""Exercise firmware publication with ordinary files and mocked mount/property tools."""
import os
from pathlib import Path
import shlex
import subprocess
import tempfile

tree = Path(__file__).resolve().parents[1]
source = (tree / 'recovery/root/vendor/bin/blossom_wlan_firmware.sh').read_text()
required = shlex.split(source.split("required=", 1)[1].splitlines()[0])[0].split()
assert 'soc1_0_ram_bt_1_1_hdr.bin' in required
mock = '''#!/bin/sh
case "${0##*/}" in
getprop) cat "$MOCK_ROOT/properties/$1" 2>/dev/null ;;
setprop)
    echo "$2" > "$MOCK_ROOT/properties/$1"
    if [ "$1:$2" = ctl.stop:wmt_launcher ] && [ "$SCENARIO" != launcher_stuck ]; then
        echo stopped > "$MOCK_ROOT/properties/init.svc.wmt_launcher"
    fi ;;
sleep) : ;;
mount)
    echo "$*" >> "$MOCK_ROOT/mounts"
    if [ "$1" = -t ]; then
        [ "$SCENARIO" != mount_failure ] || exit 1
        if [ "$SCENARIO" = erofs ] && [ "$2" = ext4 ]; then exit 1; fi
        cp -R "$MOCK_ROOT/installed/." "$6/"
    else
        [ "$SCENARIO" != bind_failure ] || exit 1
        cp -R "$3/." "$4/"
        touch "$MOCK_ROOT/published"
    fi ;;
umount) echo "$*" >> "$MOCK_ROOT/unmounts" ;;
cp)
    if [ "$SCENARIO" = copy_failure ] && [ "$1" = -L ]; then exit 1; fi
    /bin/cp "$@" ;;
esac
'''

scenarios = ('bundled', 'installed', 'erofs', 'already_running', 'launcher_stuck',
             'mount_failure', 'missing_bt', 'missing_mcu', 'empty_bt', 'copy_failure', 'bind_failure')
for scenario in scenarios:
    with tempfile.TemporaryDirectory(prefix='aera-firmware-test-') as directory:
        root = Path(directory)
        for path in ('properties', 'installed/firmware', 'ramdisk', 'bin', 'recovery'):
            (root / path).mkdir(parents=True, exist_ok=True)
        for name in required:
            (root / 'installed/firmware' / name).write_text('installed:' + name)
            if name != 'soc1_0_ram_bt_1_1_hdr.bin' or scenario == 'bundled':
                (root / 'ramdisk' / name).write_text('bundled:' + name)
        (root / 'ramdisk/touchscreen.bin').write_text('keep touchscreen firmware')
        if scenario in ('missing_bt', 'missing_mcu'):
            name = 'soc1_0_ram_bt_1_1_hdr.bin' if scenario == 'missing_bt' else 'soc1_0_ram_mcu_1_1_hdr.bin'
            (root / 'installed/firmware' / name).unlink()
        if scenario == 'empty_bt':
            (root / 'installed/firmware/soc1_0_ram_bt_1_1_hdr.bin').write_bytes(b'')
        if scenario in ('already_running', 'launcher_stuck'):
            (root / 'properties/init.svc.wmt_launcher').write_text('running')
        (root / 'device').touch()
        (root / 'bin/mock').write_text(mock)
        (root / 'bin/mock').chmod(0o755)
        for name in ('getprop', 'setprop', 'sleep', 'mount', 'umount', 'cp'):
            (root / 'bin' / name).symlink_to(root / 'bin/mock')
        script = source.replace('/vendor/firmware', str(root / 'ramdisk'))
        script = script.replace('/tmp/recovery', str(root / 'recovery'))
        script = script.replace('/dev/block/mapper/vendor', str(root / 'device'))
        script = script.replace('/dev/block/by-name/vendor', str(root / 'missing-device'))
        script = script.replace('/dev/block/platform/bootdevice/by-name/vendor', str(root / 'missing-device2'))
        (root / 'script').write_text(script)
        result = subprocess.run(['sh', str(root / 'script')], capture_output=True, text=True,
                                env=dict(os.environ, PATH=str(root / 'bin') + ':' + os.environ['PATH'],
                                         MOCK_ROOT=str(root), SCENARIO=scenario), timeout=10)
        success = scenario in ('bundled', 'installed', 'erofs', 'already_running')
        assert (result.returncode == 0) == success, (scenario, result.stdout, result.stderr)
        published = (root / 'published').exists()
        assert published == (success and scenario != 'bundled'), scenario
        for name in required:
            if success:
                expected = ('bundled:' if scenario == 'bundled' else 'installed:') + name
                assert (root / 'ramdisk' / name).read_text() == expected, (scenario, name)
        assert (root / 'ramdisk/touchscreen.bin').read_text() == 'keep touchscreen firmware'
        if not success:
            assert (root / 'properties/sys.aera.wlan.error').read_text().strip(), scenario
            assert (root / 'ramdisk/soc1_0_ram_mcu_1_1_hdr.bin').read_text().startswith('bundled:')
        mounts = (root / 'mounts').read_text() if (root / 'mounts').exists() else ''
        for line in mounts.splitlines():
            if line.startswith('-t ext4 '):
                assert '-o ro,noload ' in line, line
            if line.startswith('-t erofs '):
                assert '-o ro ' in line, line
        if scenario not in ('bundled', 'mount_failure', 'launcher_stuck'):
            assert (root / 'unmounts').exists(), scenario
        print('PASS', scenario)
