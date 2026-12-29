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

# Use a single private AVD location for the SDK tools and the emulator.
export ANDROID_USER_HOME="$RUNNER_TEMP/warehouse-android"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
mkdir -p "$ANDROID_AVD_HOME"
avdmanager create avd --name warehouse --package "$image" --device pixel_4 \
    --path "$ANDROID_AVD_HOME/warehouse.avd" --force <<<no
test -s "$ANDROID_AVD_HOME/warehouse.avd/config.ini"
if [[ ! -s "$ANDROID_AVD_HOME/warehouse.ini" ]]; then
    printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-34\n' \
        "$ANDROID_AVD_HOME/warehouse.avd" > "$ANDROID_AVD_HOME/warehouse.ini"
fi
emulator -list-avds | grep -Fx warehouse

adb start-server
emulator -avd warehouse -no-window -no-snapshot -no-boot-anim -no-audio -gpu software \
    > "$RUNNER_TEMP/emulator.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
deadline=$((SECONDS+240))
until timeout 10 adb shell getprop sys.boot_completed 2>/dev/null | grep -q 1; do
    if ! kill -0 "$pid" 2>/dev/null || (( SECONDS >= deadline )); then
        tail -60 "$RUNNER_TEMP/emulator.log"
        exit 1
    fi
    sleep 3
done
adb shell input keyevent 82
apk=build/warehouse-debug.apk
pkg=com.kirill455603.warehouseshift
adb install "$apk"
adb logcat -c
adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$pkg"
sleep 8
adb logcat -d -s godot AndroidRuntime | tee "$RUNNER_TEMP/start.log"
adb shell pidof "$pkg"
adb shell dumpsys activity activities | grep -E "(topResumedActivity|mResumedActivity).*$pkg"
if grep -Eq 'SCRIPT ERROR:|FATAL EXCEPTION|Failed to load' "$RUNNER_TEMP/start.log"; then
    exit 1
fi
