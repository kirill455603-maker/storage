"""Replay verified touch gestures on the installed APK."""
import json
import subprocess
import sys
import time


def gesture(action, *args):
    subprocess.run(["adb", "shell", "input", action, *map(str, args)], check=True)


output = subprocess.check_output(
    ["godot", "--headless", "--script", "res://tests/android_route.gd"], text=True
)
orders = [json.loads(line[9:]) for line in output.splitlines() if line.startswith("GESTURES ")]
if len(orders) != 7:
    raise RuntimeError("Missing touch route")
start, end = {"first": (0, 1), "dock": (1, 5), "ribbon": (5, 7)}[sys.argv[1]]
for order in orders[start:end]:
    for x, y, tx, ty in order:
        if (x, y) == (tx, ty):
            gesture("tap", x, y)
        else:
            gesture("swipe", x, y, tx, ty, 780)
        time.sleep(0.35)
    if start:
        gesture("tap", 360, 1193)
        time.sleep(1.7)
if end == 5:
    gesture("tap", 360, 794)
    time.sleep(1)
