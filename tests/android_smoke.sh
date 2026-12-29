#!/usr/bin/env bash
set -euo pipefail
if [[ ! -e /dev/kvm ]]; then
    echo "::error::Android update cannot be verified without KVM."
    exit 1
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
apk=build/warehouse-preview.apk
pkg=com.kirill455603.warehouseshift.preview.v4
# Finish display configuration before installing the game. A density change
# during engine startup can recreate the Android activity.
adb shell wm size 720x1280
adb shell wm density 320
adb shell wm dismiss-keyguard
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb install --no-incremental --no-streaming "$RUNNER_TEMP/warehouse-0.3.0.apk"
adb shell dumpsys package "$pkg" | grep -F 'versionCode=3 '
adb shell am wait-for-broadcast-idle

launch_game() {
    adb logcat -c
    adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p "$pkg"
    for attempt in {1..60}; do
        adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/start.log"
        if grep -Eq 'Warehouse ready|FATAL EXCEPTION|ERROR:' "$RUNNER_TEMP/start.log"; then
            break
        fi
        sleep 1
    done
    cat "$RUNNER_TEMP/start.log"
    grep -Fq 'Warehouse ready' "$RUNNER_TEMP/start.log"
    adb shell pidof "$pkg"
    adb shell dumpsys activity activities | grep -E "(topResumedActivity|mResumedActivity).*$pkg"
    # SwiftShader may rebuild the GLES cache after a cold start.
    if grep -Fv 'WARNING: Failed to load cached shader, recompiling.' "$RUNNER_TEMP/start.log" |
        grep -E 'ERROR:|FATAL EXCEPTION|Failed to load'; then
        exit 1
    fi
}

# On a fresh install, drag the shoes to slot 5 and ship order one.
launch_game
sleep 3
adb shell input swipe 180 1031 108 585 700
sleep 2
adb shell input tap 360 1193
sleep 3
adb shell am force-stop "$pkg"
# Require a real package replacement. Never clear or reinstall after a failure.
adb install -r --no-incremental --no-streaming "$apk"
adb shell dumpsys package "$pkg" | grep -F 'versionCode=4 '
adb shell am wait-for-broadcast-idle
launch_game
grep -Fq 'Warehouse restored: shift=1 completed=1 cursor=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=5 history=0 claimed=0' "$RUNNER_TEMP/start.log"

# Finish the first shift using the same fixed deliveries as the rule tests.
mkdir -p build/screens
capture() {
    sleep 1
    adb exec-out screencap -p > "build/screens/$1.png"
    test -s "build/screens/$1.png"
}
receive() {
    adb shell input swipe 180 1031 "$1" "$2" 450
}
dispatch() {
    adb shell input tap 360 1193
    sleep 1
}
sleep 2
capture 01-board
adb shell input swipe 108 837 360 711 450
receive 612 711
capture 02-ready
dispatch
for y in 459 585; do
    for x in 108 234 360 486; do
        receive "$x" "$y"
    done
    dispatch
done
for x in 108 234 360 486 612; do
    receive "$x" 711
done
dispatch
capture 03-result
adb shell input tap 185 60
capture 04-shifts
adb shell input tap 360 175
capture 05-daily
adb shell input tap 560 452
sleep 1
adb shell input tap 580 175
adb shell input tap 565 397
capture 06-store
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/play.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/play.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=1 completed=5 cursor=15' "$RUNNER_TEMP/start.log"
# 5 orders × 5 + 20 first win + 15 daily reward - 45 for extra undo.
grep -Fq 'Warehouse wallet: coins=15 history=1 claimed=1' "$RUNNER_TEMP/start.log"
