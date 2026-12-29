#!/usr/bin/env bash
set -euo pipefail
if [[ ! -e /dev/kvm ]]; then
    echo "::warning::No KVM device. Android launch skipped."
    exit 0
fi
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/emulator:$ANDROID_HOME/platform-tools:$PATH"
sudo chgrp "$(id -gn)" /dev/kvm
sudo chmod g+rw /dev/kvm
image='system-images;android-34;google_apis;x86_64'
sdkmanager "emulator" "$image" >/dev/null
echo no | avdmanager create avd --name warehouse --package "$image" --force
emulator -avd warehouse -no-window -no-snapshot -no-boot-anim -no-audio -gpu swiftshader_indirect > "$RUNNER_TEMP/emulator.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
timeout 240 bash -c 'until adb shell getprop sys.boot_completed 2>/dev/null | grep -q 1; do sleep 3; done' || {
    tail -60 "$RUNNER_TEMP/emulator.log"
    exit 1
}
adb shell input keyevent 82
apk=build/warehouse-debug.apk
pkg=com.kirill455603.warehouseshift
adb install "$apk"
adb logcat -c
adb shell am start -W -n "$(adb shell cmd package resolve-activity --brief "$pkg" | tail -1 | tr -d '\r')"
sleep 8
adb logcat -d -s godot AndroidRuntime | tee "$RUNNER_TEMP/start.log"
adb shell pidof "$pkg"
if grep -Eq 'SCRIPT ERROR:|FATAL EXCEPTION|Failed to load' "$RUNNER_TEMP/start.log"; then
    exit 1
fi
