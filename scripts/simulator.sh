#!/bin/bash
set -euo pipefail
mkdir -p build
DEVICE_ID=$(python3 - <<'PY'
import json, subprocess
data=json.loads(subprocess.check_output(['xcrun','simctl','list','devices','available','-j']))
for runtime, devices in data['devices'].items():
    if 'iOS-18-' in runtime:
        for device in devices:
            if device['name']=='iPhone 15 Pro Max':
                print(device['udid']); raise SystemExit
runtimes=json.loads(subprocess.check_output(['xcrun','simctl','list','runtimes','-j']))['runtimes']
ios=[r for r in runtimes if 'iOS' in r['name'] and r.get('isAvailable') and r['version'].startswith('18.')]
assert ios, 'An iOS 18 simulator runtime is required for Xcode 16.4'
runtime=sorted(ios,key=lambda r:tuple(map(int,r['version'].split('.'))))[-1]
print(subprocess.check_output(['xcrun','simctl','create','Bookshelf iPhone 15 Pro Max','com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro-Max',runtime['identifier']],text=True).strip())
PY
)
xcrun simctl boot "$DEVICE_ID" || true
xcrun simctl bootstatus "$DEVICE_ID" -b
xcrun simctl status_bar "$DEVICE_ID" override --time '9:41' --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState charged --batteryLevel 100
echo "DEVICE_ID=$DEVICE_ID" >> "$GITHUB_ENV"
echo "$DEVICE_ID" > build/simulator-id.txt
