"""Touch-only route from the second order of shift two to the first gold dock."""
import subprocess
import time

INTAKE = 20
RESERVE = 21
ORDERS = [
    [(12, 0), (INTAKE, 19), (INTAKE, 17), (INTAKE, 16), (INTAKE, 1), (16, 2), (18, 3)],
    [(INTAKE, 0), (17, 1), (19, 2), (INTAKE, 19), (INTAKE, 3)],
    [(INTAKE, 18), (INTAKE, 17), (INTAKE, 0), (INTAKE, 16), (INTAKE, 15),
     (INTAKE, 1), (16, 2), (15, 3)],
    [(INTAKE, 0), (19, 1), (RESERVE, 2), (17, 3), (18, 4)],
]


def center(slot):
    if slot in (INTAKE, RESERVE):
        return (180 if slot == INTAKE else 540), 1031
    return 108 + (slot % 5) * 126, 459 + (slot // 5) * 126


def gesture(action, *args):
    subprocess.run(["adb", "shell", "input", action, *map(str, args)], check=True)


for order in ORDERS:
    for source, target in order:
        gesture("swipe", *center(source), *center(target), 840)
        time.sleep(0.25)
    gesture("tap", 360, 1193)
    time.sleep(1.5)
gesture("tap", 360, 794)
time.sleep(1)
