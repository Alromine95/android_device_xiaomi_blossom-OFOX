import os
from pathlib import Path
import subprocess
import tempfile

source = (Path(__file__).resolve().parents[1] / 'recovery/root/vendor/bin/blossom_wlan_up.sh').read_text()
mock = '''#!/bin/sh
case "${0##*/}" in
getprop) cat "$MOCK_ROOT/properties/$1" 2>/dev/null ;;
setprop)
    echo "$2" > "$MOCK_ROOT/properties/$1"
    case "$1:$2" in
    ctl.start:wmt_loader)
        if [ "$SCENARIO" != loader_failure ]; then
            echo yes > "$MOCK_ROOT/properties/vendor.connsys.driver.ready"
            [ "$SCENARIO" = missing_stpwmt ] || touch "$MOCK_ROOT/stpwmt"
        fi ;;
    ctl.start:wmt_launcher)
        [ -e "$MOCK_ROOT/stpwmt" ] || exit 7
        echo launcher >> "$MOCK_ROOT/order"
        [ "$SCENARIO" = missing_power_node ] || touch "$MOCK_ROOT/wmtWifi"
        [ "$SCENARIO" = missing_interface ] || touch "$MOCK_ROOT/wlan0" ;;
    ctl.start:wpa_supplicant) echo supplicant >> "$MOCK_ROOT/order" ;;
    esac ;;
sleep) : ;;
ifconfig) [ "$SCENARIO" != interface_up_failure ] ;;
firmware_prepare)
    echo firmware >> "$MOCK_ROOT/order"
    if [ "$SCENARIO" = firmware_failure ]; then
        echo 'incomplete radio firmware' > "$MOCK_ROOT/properties/sys.aera.wlan.error"
        exit 1
    fi ;;
esac
'''
for scenario in ('success', 'already_ready', 'loader_failure', 'missing_stpwmt',
                 'missing_power_node', 'missing_interface', 'interface_up_failure', 'firmware_failure'):
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        (root/'properties').mkdir()
        (root/'mock').write_text(mock)
        (root/'mock').chmod(0o755)
        for command in ('getprop', 'setprop', 'sleep', 'ifconfig', 'firmware_prepare'):
            (root/command).symlink_to(root/'mock')
        script = source.replace('/tmp/recovery/wlan-bringup.log', str(root/'log'))
        script = script.replace('/system/bin/sh /vendor/bin/blossom_wlan_firmware.sh', 'firmware_prepare')
        script = script.replace('/system/bin/ifconfig', str(root/'ifconfig'))
        for original, replacement in (('/dev/stpwmt', 'stpwmt'),
                                       ('/dev/wmtWifi', 'wmtWifi'),
                                       ('/sys/class/net/wlan0', 'wlan0')):
            script = script.replace(original, str(root/replacement))
        (root/'script').write_text(script)
        if scenario == 'already_ready':
            (root/'properties/vendor.connsys.driver.ready').write_text('yes')
            (root/'stpwmt').touch()
        env = dict(os.environ, PATH=str(root)+':'+os.environ['PATH'],
                   MOCK_ROOT=str(root), SCENARIO=scenario)
        result = subprocess.run(['sh', str(root/'script')], env=env, timeout=10)
        expected_success = scenario in ('success', 'already_ready')
        assert (result.returncode == 0) == expected_success, (scenario, (root/'log').read_text())
        order = (root/'order').read_text() if (root/'order').exists() else ''
        assert ('supplicant' in order) == expected_success, (scenario, order)
        if expected_success:
            assert order == 'firmware\nlauncher\nsupplicant\n', order
        else:
            assert (root/'properties/sys.aera.wlan.error').read_text().strip(), scenario
        print('PASS', scenario)
