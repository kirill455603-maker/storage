"""Find shortest drives independently from the pixels on an Android device."""
import collections
import struct
import subprocess
import time


def center(cell):
    return 136 + 112 * (cell % 5), 450 + 112 * (cell // 5)


def read_course():
    frame = subprocess.check_output(["adb", "exec-out", "screencap"])
    width, height, fmt = struct.unpack_from("<III", frame)
    if (width, height) != (720, 1280) or fmt not in (1, 2):
        raise RuntimeError("Unexpected screen format")
    pixels = memoryview(frame)[-width * height * 4:]
    palette = [bytes.fromhex(color) for color in ("f27692", "ffcd68", "66f2bd", "839ab2")]
    groups = [[] for _ in palette]
    for cell in range(25):
        x, y = center(cell)
        counts = collections.Counter()
        for row in range(y-40, y+41, 4):
            for col in range(x-40, x+41, 4):
                offset = 4 * (row * width + col)
                rgb = pixels[offset:offset+3]
                for kind, color in enumerate(palette):
                    if all(abs(a-b) < 20 for a, b in zip(rgb, color)):
                        counts[kind] += 1
        if counts and max(counts.values()) >= 40:
            groups[counts.most_common(1)[0][0]].append(cell)
    van, box, depot, walls = groups
    if not (len(van) == len(box) == len(depot) == 1 and len(walls) >= 4):
        raise RuntimeError(f"Cannot identify delivery map: {groups}")
    return van[0], box[0], depot[0], walls


def shortest(start, pickup, depot, walls):
    queue = collections.deque([(start, False, [])])
    seen = set()
    while queue:
        cell, loaded, path = queue.popleft()
        if (cell, loaded) in seen:
            continue
        seen.add((cell, loaded))
        if loaded and cell == depot:
            return path
        for direction in (-5, 1, 5, -1):
            stop = cell
            while 0 <= stop+direction < 25 and stop+direction not in walls:
                if abs(direction) == 1 and stop//5 != (stop+direction)//5:
                    break
                stop += direction
            if stop != cell:
                queue.append((stop, loaded or stop == pickup, path + [(cell, stop)]))
    raise RuntimeError("No route on screen")


course = read_course()
solution = shortest(*course)
print("Weekly map", course, "shortest drive", solution, flush=True)
for i, (start, end) in enumerate(solution):
    if i % 2:
        command = ["tap", *map(str, center(end))]
    else:
        command = ["swipe", *map(str, center(start) + center(end)), "300"]
    subprocess.run(["adb", "shell", "input", *command], check=True)
    time.sleep(0.55)
time.sleep(1.5)
