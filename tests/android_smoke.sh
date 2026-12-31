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
# Set the initial display before boot. Reconfiguring Pixel Launcher during
# first boot can provoke a system ANR on slow software renderers.
config="$ANDROID_AVD_HOME/warehouse.avd/config.ini"
sed -i '/^hw\.lcd\.\(width\|height\|density\) *=/d' "$config"
printf '\nhw.lcd.width=720\nhw.lcd.height=1280\nhw.lcd.density=320\n' >> "$config"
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
pkg=com.kirill455603.warehouseshift.preview.v22
# Finish display configuration before installing the game. A density change
# during engine startup can recreate the Android activity.
adb shell wm size 720x1280
adb shell wm density 320
adb shell wm dismiss-keyguard
# Let the launcher complete first boot at the new density before installing.
adb shell am wait-for-broadcast-idle
sleep 8
# Fresh Android 14 devices show the system full-screen tutorial above the game.
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb install --no-incremental --no-streaming "$apk"
adb shell dumpsys package "$pkg" | grep -F 'versionCode=22 '
adb shell am wait-for-broadcast-idle

launch_game() {
    adb logcat -d -s godot | grep "Warehouse profile:" > "$RUNNER_TEMP/last-profile" || true
    if [[ -s "$RUNNER_TEMP/last-profile" ]]; then
        cat "$RUNNER_TEMP/last-profile" >> build/profile.log
    fi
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

mkdir -p build/screens
capture() {
    sleep 1
    adb exec-out screencap -p > "build/screens/$1.png"
    test -s "build/screens/$1.png"
}

# Wait for the actual game surface. On a cold software renderer _ready()
# may run several seconds before the first frame is presented.
wait_for_color() {
    local x=$1 y=$2 rgb=$3
    for attempt in {1..20}; do
        # Only handle an unrelated launcher ANR. Never dismiss a game ANR.
        if (( attempt % 4 == 0 )); then
            if adb shell dumpsys window | grep -E "mCurrentFocus=.*Application Not Responding: com.google.android.apps.nexuslauncher" >/dev/null; then
                adb shell input tap 255 640
                sleep 1
            fi
        fi
        adb exec-out screencap > "$RUNNER_TEMP/frame"
        if python3 - "$RUNNER_TEMP/frame" "$x" "$y" "$rgb" <<'PYTHON'
import struct, subprocess, sys
data = open(sys.argv[1], "rb").read()
w,h,fmt = struct.unpack_from("<III", data)
x,y = map(int,sys.argv[2:4])
rgb = bytes.fromhex(sys.argv[4])
if (w,h) != (720,1280) or fmt not in (1,2):
    sys.exit(f"Unexpected display: {w}x{h} format {fmt}")
pixels = memoryview(data)[-4*w*h:]
# On images which still show the tutorial, dismiss only its blue panel.
# Its button is over an empty cell at this resolution.
def tutorial_pixel(x, y):
    i = (w*y+x)*4
    return all(abs(a-b)<10 for a,b in zip(pixels[i:i+3], (0, 100, 133)))
if tutorial_pixel(46, 60) and tutorial_pixel(640, 450) and tutorial_pixel(250, 384):
    print("Dismissing the Android immersive mode tutorial")
    subprocess.run(["adb", "shell", "input", "tap", "552", "403"], check=True)
    sys.exit(1)
hits = 0
for row in range(y-44,y+45,3):
    for col in range(x-44,x+45,3):
        start = (row*w+col)*4
        if all(abs(a-b)<25 for a,b in zip(pixels[start:start+3],rgb)):
            hits += 1
sys.exit(0 if hits>30 else 1)
PYTHON
        then
            return 0
        fi
        sleep 1
    done
    echo "::error::Missing expected game color $rgb at $x,$y"
    capture failed-frame
    return 1
}

receive() {
    # Allow SwiftShader time to render the last drag position before release.
    adb shell input swipe 180 1031 "$1" "$2" 900
    sleep 0.35
}
dispatch() {
    wait_for_color 262 1193 66f2bd
    adb shell input tap 360 1193
    sleep 1
}

# Start the distributed APK with its own clean data and follow the real tutorial.
launch_game
wait_for_color 180 1031 ff8969
capture first-launch
receive 108 585
wait_for_color 262 1193 66f2bd
capture first-ready
dispatch
wait_for_color 180 1031 ffd45e
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=1 completed=1 cursor=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=5 history=0 claimed=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse stars: first=0 trained=1' "$RUNNER_TEMP/start.log"
wait_for_color 180 1031 ffd45e

finish_shift() {
    capture "$pkg-board"
    adb shell input swipe 108 837 360 711 450
    receive 612 711
    capture "$pkg-ready"
    dispatch
    sleep 2
    # Use the nearest empty row for the baseline, the L for the candidate.
    for y in 837 585; do
        if [[ $pkg == *.v22 && $y == 837 ]]; then
            sleep 1
            capture scotch-trail
            receive 234 585
            receive 234 711
            receive 360 711
            receive 486 711
            wait_for_color 262 1193 66f2bd
            capture scotch-ready
            dispatch
            sleep 1
            adb shell input tap 68 54
            wait_for_color 260 1150 66f2bd
            adb shell input tap 360 237
            sleep 1
            adb shell input tap 511 650
            sleep 1
            capture scotch-album
            adb shell input tap 360 1150
            sleep 1
            continue
        fi
        for x in 108 234 360 486; do
            receive "$x" "$y"
        done
        if [[ $y == 585 ]]; then
            # The express streak enables a one-move swap.
            wait_for_color 108 585 ffd45e
            adb shell input swipe 108 585 234 585 550
            wait_for_color 108 585 61ccf7
            capture "$pkg-express-swap"
            adb shell input tap 590 1193
            wait_for_color 108 585 ffd45e
        fi
        dispatch
    done
    for x in 108 234 360 486 612; do
        receive "$x" 711
    done
    dispatch
    wait_for_color 215 785 66f2bd
}
finish_shift
sleep 1
capture first-result
adb shell input tap 185 60
sleep 1
adb shell input tap 633 175
wait_for_color 633 175 ffcd68
capture depot-tour
adb shell input tap 520 611
wait_for_color 113 690 66f2bd
capture home-start
adb shell input tap 145 755
sleep 1
adb shell input tap 230 520
capture home-toy
adb shell input tap 360 1145
sleep 1
adb shell input tap 360 1145
sleep 1
adb shell input tap 360 794
wait_for_color 180 1031 61ccf7
capture second-start
receive 540 1031
wait_for_color 540 1031 61ccf7
capture second-reserve
receive 108 459
wait_for_color 262 1193 66f2bd
capture second-ready
dispatch
# Complete shift two via ordinary drags and open the first gold dock.
python3 tests/android_dock.py
wait_for_color 180 1031 61ccf7
capture third-dock
adb shell am force-stop "$pkg"
launch_game
grep -Eq 'Scotch: prints=[1-6] ink=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse restored: shift=3 completed=0 cursor=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse stars: first=3 trained=1' "$RUNNER_TEMP/start.log"

# Solve two orders in shift 3, then follow the ribbon without touching cargo.
wait_for_color 419 205 fff4d9
adb shell input swipe 234 459 108 459 900
sleep 1
adb shell input swipe 360 459 234 459 900
sleep 1
receive 612 837
receive 486 837
receive 234 837
receive 360 459
dispatch
sleep 2
receive 108 459
for move in "486 585 234 459" "360 837 360 459" "234 711 486 459" "234 837 612 459"; do
    adb shell input swipe $move 900
    sleep 1
done
dispatch
sleep 2
capture mischief-offer
adb shell input tap 350 293
wait_for_color 360 1152 ffcd68
capture mischief-ribbon
for slot in 0 1 2 3 7 6 5 4 8 9 10 11 15 14 13 12; do
    adb shell input tap $((132+151*(slot%4))) $((464+151*(slot/4)))
    sleep 0.18
done
wait_for_color 419 205 fff4d9
capture mischief-reward
adb shell input tap 189 60
sleep 1
adb shell input tap 222 173
sleep 1
adb shell input tap 360 1041
wait_for_color 360 500 ffcd68
capture calendar
adb shell input tap 360 500
sleep 1
adb shell input tap 360 1000
capture album
adb shell input tap 125 381
capture photo
adb shell am force-stop "$pkg"
# Prepare progress, purchases, decor and sound preferences in 0.19.0.
pkg="$pkg.upgrade"
adb install --no-incremental --no-streaming "$RUNNER_TEMP/warehouse-0.19.0.apk"
adb shell dumpsys package "$pkg" | grep -F 'versionCode=19 '
adb shell am wait-for-broadcast-idle
launch_game
wait_for_color 180 1031 ff8969
adb shell input tap 507 58
sleep 1
receive 108 585
wait_for_color 262 1193 66f2bd
dispatch
wait_for_color 180 1031 ffd45e
finish_shift
capture 03-result
adb shell input tap 355 190
wait_for_color 360 1145 66f2bd
adb shell input tap 512 572
wait_for_color 429 567 ffb169
capture express-themes
adb shell input tap 360 1145
wait_for_color 215 785 66f2bd
adb shell input tap 185 60
capture 04-shifts
adb shell input tap 222 175
capture 05-daily
adb shell input tap 560 452
sleep 1
adb shell input tap 360 175
adb shell input tap 565 397
capture 06-store
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/play.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/play.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=1 completed=5 cursor=15' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse express: points=5 theme=1 chain=5 used=0' "$RUNNER_TEMP/start.log"
# 5 orders × 5 + 20 first win + 15 daily reward - 45 for extra undo.
grep -Fq 'Warehouse wallet: coins=15 history=1 claimed=1' "$RUNNER_TEMP/start.log"

wait_for_color 215 785 66f2bd
adb shell input tap 185 60
sleep 1
adb shell input tap 495 175
wait_for_color 495 175 ffcd68
capture 07-puzzle
python3 tests/android_puzzle.py || { capture failed-puzzle; exit 1; }
capture 08-solved
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/puzzle.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/puzzle.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=1 completed=5 cursor=15' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=45 history=1 claimed=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse puzzle: solved=1 streak=1' "$RUNNER_TEMP/start.log"

# Earn a medal, buy lights and check both persist across a process restart.
wait_for_color 215 785 66f2bd
adb shell input tap 185 60
sleep 1
adb shell input tap 633 175
wait_for_color 633 175 ffcd68
capture 09-depot
adb shell input tap 581 279
wait_for_color 535 393 ffcd68
capture 10-medals
adb shell input tap 566 396
sleep 1
adb shell input tap 352 276
wait_for_color 488 720 ffcd68
adb shell input tap 549 718
sleep 1
capture 11-decor
adb shell input tap 360 1150
sleep 1
adb shell input tap 355 794
wait_for_color 180 1031 61ccf7
capture 12-lights
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/depot.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/depot.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=2 completed=0 cursor=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=35 history=1 claimed=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse depot: level=2 lights=1 medal=1' "$RUNNER_TEMP/start.log"

# Replay both practice orders over a real save. Audio switches must persist.
wait_for_color 180 1031 61ccf7
adb shell input tap 650 60
wait_for_color 115 911 ffcd68
adb shell input tap 180 910
adb shell input tap 520 910
capture 13-settings
adb shell am force-stop "$pkg"
adb install -r --no-incremental --no-streaming "$RUNNER_TEMP/warehouse-upgrade.apk"
adb shell dumpsys package "$pkg" | grep -F 'versionCode=22 '
adb shell am wait-for-broadcast-idle
launch_game
grep -Fq 'Warehouse restored: shift=2 completed=0 cursor=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse stars: first=3 trained=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=35 history=1 claimed=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse depot: level=2 lights=1 medal=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse sound: music=0 effects=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse puzzle: solved=1 streak=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse express: points=5 theme=1' "$RUNNER_TEMP/start.log"
wait_for_color 180 1031 61ccf7
capture upgraded-board
adb shell input tap 650 60
sleep 1
adb shell input tap 541 1015
capture vibration-disabled
adb shell input tap 520 185
sleep 1
adb shell input tap 260 857
capture mixer
adb shell input tap 166 993
sleep 1
adb shell input tap 528 993
capture reduced
adb shell input keyevent 4
sleep 1
wait_for_color 115 911 234658
adb shell input tap 520 185
sleep 1
adb shell input tap 360 1145
sleep 1
adb shell input tap 360 1145
sleep 1
adb shell input tap 185 60
sleep 1
adb shell input tap 633 175
wait_for_color 633 175 ffcd68
capture upgraded-depot
adb shell input tap 360 1145
wait_for_color 180 1031 61ccf7
adb shell input tap 650 60
wait_for_color 115 911 234658
adb shell input tap 189 1015
wait_for_color 180 1031 ff8969
capture 14-training
receive 108 585
dispatch
adb shell input swipe 108 837 360 711 550
receive 612 711
dispatch
wait_for_color 180 1031 61ccf7
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/training.log"
grep -Fq 'Warehouse training completed' "$RUNNER_TEMP/training.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/training.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=2 completed=0 cursor=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=35 history=1 claimed=1' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse sound: music=0 effects=0' "$RUNNER_TEMP/start.log"

# Drive all three routes by reading the board and using touch input only.
wait_for_color 180 1031 61ccf7
adb shell input tap 185 60
sleep 1
adb shell input tap 222 175
wait_for_color 95 270 ffcd68
adb shell input tap 532 268
wait_for_color 409 270 ffcd68
capture 15-cup
for y in 546 722 898; do
    adb shell input tap 565 "$y"
    wait_for_color 127 1015 ffcd68
    capture "16-route-$y"
    python3 tests/android_cup.py || { capture failed-cup; exit 1; }
    wait_for_color 127 1015 375566
    capture "17-finish-$y"
    adb shell input tap 360 1145
    sleep 1
done
capture 18-trophy
adb logcat -d -s godot AndroidRuntime > "$RUNNER_TEMP/cup.log"
if grep -E 'ERROR:|FATAL EXCEPTION' "$RUNNER_TEMP/cup.log"; then
    exit 1
fi
adb shell am force-stop "$pkg"
launch_game
grep -Fq 'Warehouse restored: shift=2 completed=0 cursor=0' "$RUNNER_TEMP/start.log"
grep -Fq 'Warehouse wallet: coins=145 history=1 claimed=1' "$RUNNER_TEMP/start.log"
grep -Eq 'Warehouse cup: wins=3 cups=1 first=[4-6] record=16' "$RUNNER_TEMP/start.log"
adb logcat -d -s godot | grep 'Warehouse profile:' || true
adb shell wm size 720x1600
sleep 5
capture tall-phone
adb shell wm size 960x1280
sleep 5
capture wide-screen
adb logcat -d -s godot | grep "Warehouse profile:" >> build/profile.log || true
if [[ -s build/profile.log ]]; then
    cat build/profile.log
fi
