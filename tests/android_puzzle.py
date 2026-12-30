"""Read the actual Android frame and solve today's board with normal input."""
import collections
import struct
import subprocess
import time


def center(i):
    return 192 + i % 3 * 168, 506 + i // 3 * 144


def read_board():
    frame = subprocess.check_output(["adb", "exec-out", "screencap"])
    width, height, fmt = struct.unpack_from("<III", frame)
    if (width, height) != (720, 1280) or fmt not in (1, 2):
        raise RuntimeError("Unexpected frame format")
    pixels = memoryview(frame)[-width * height * 4:]
    palette = [bytes.fromhex(color) for color in ("ff8969", "61ccf7", "ffd45e")]
    board = []
    for i in range(9):
        x, y = center(i)
        counts = collections.Counter()
        for row in range(y - 35, y + 36, 4):
            for col in range(x - 44, x + 45, 4):
                offset = 4 * (row * width + col)
                rgb = pixels[offset:offset+3]
                for kind, color in enumerate(palette):
                    if all(abs(a - b) < 30 for a, b in zip(rgb, color)):
                        counts[kind] += 1
        if not counts or max(counts.values()) < 50:
            raise RuntimeError(f"No crate at {x},{y}")
        board.append(counts.most_common(1)[0][0])
    return tuple(board)


def solve(start):
    queue = collections.deque([(start, [])])
    seen = {start}
    while queue:
        state, path = queue.popleft()
        if state == (0, 1, 2) * 3:
            return path
        for a in range(9):
            for b in (a + 1, a + 3):
                if b >= 9 or (b == a + 1 and b % 3 == 0):
                    continue
                new = list(state)
                new[a], new[b] = new[b], new[a]
                key = tuple(new)
                if key not in seen:
                    seen.add(key)
                    queue.append((key, path + [(a, b)]))
    raise RuntimeError(f"No solution for screen {start}")


start = read_board()
solution = solve(start)
print("Daily puzzle", start, "shortest solution", solution, flush=True)
if not 4 <= len(solution) <= 8:
    raise RuntimeError("Unexpected daily difficulty")
for i, (a, b) in enumerate(solution):
    if i == 0:
        subprocess.run(["adb", "shell", "input", "swipe", *map(str, center(a) + center(b)), "480"], check=True)
    else:
        for slot in (a, b):
            subprocess.run(["adb", "shell", "input", "tap", *map(str, center(slot))], check=True)
    time.sleep(0.55)
time.sleep(1.5)
if read_board() != (0, 1, 2) * 3:
    raise RuntimeError("Daily puzzle did not finish")
