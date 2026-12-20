import struct, zlib, math

def png_write(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(row) for row in rows)
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(sig + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))

N = 192
img = [[(0, 0, 0, 0) for _ in range(N)] for _ in range(N)]

def put(x, y, c):
    if 0 <= x < N and 0 <= y < N:
        img[y][x] = (c[0], c[1], c[2], 255)

def blend(x, y, c, a=1.0):
    if 0 <= x < N and 0 <= y < N:
        r, g, b, _ = img[y][x]
        img[y][x] = (int(r*(1-a)+c[0]*a), int(g*(1-a)+c[1]*a), int(b*(1-a)+c[2]*a), 255)

# 背景：深蓝灰渐变 + 细网格
for y in range(N):
    t = y / (N - 1)
    r = int(16 + 26 * t); g = int(24 + 34 * t); b = int(34 + 44 * t)
    for x in range(N):
        img[y][x] = (r, g, b, 255)
for i in range(0, N, 16):
    for k in range(N):
        blend(i, k, (120, 160, 190), 0.07)
        blend(k, i, (120, 160, 190), 0.07)

# 等距方块绘制函数（顶面 + 左面 + 右面）
def iso_cube(cx, cy, s, top, left, right, outline=None):
    # 顶点：中心上方
    hw = s * 0.866; hh = s * 0.5; vh = s
    top_pts = [(cx, cy - vh*0.5 - hh), (cx + hw, cy - vh*0.5), (cx, cy - vh*0.5 + hh), (cx - hw, cy - vh*0.5)]
    # 简化：用菱形扫描线填充
    def fill_diamond(pts, col):
        ys = [p[1] for p in pts]
        for yy in range(int(min(ys)), int(max(ys)) + 1):
            xs = []
            for i in range(4):
                x1, y1 = pts[i]; x2, y2 = pts[(i+1) % 4]
                if (y1 <= yy < y2) or (y2 <= yy < y1):
                    tt = (yy - y1) / (y2 - y1)
                    xs.append(x1 + (x2 - x1) * tt)
            if len(xs) >= 2:
                for xx in range(int(min(xs)), int(max(xs)) + 1):
                    put(xx, yy, col)
    def fill_poly(pts, col):
        ys = [p[1] for p in pts]
        for yy in range(int(min(ys)), int(max(ys)) + 1):
            xs = []
            for i in range(len(pts)):
                x1, y1 = pts[i]; x2, y2 = pts[(i+1) % len(pts)]
                if (y1 <= yy < y2) or (y2 <= yy < y1):
                    tt = (yy - y1) / (y2 - y1)
                    xs.append(x1 + (x2 - x1) * tt)
            xs.sort()
            if len(xs) >= 2:
                for xx in range(int(xs[0]), int(xs[-1]) + 1):
                    put(xx, yy, col)
    # 顶面
    fill_diamond(top_pts, top)
    # 左右侧面
    left_pts = [top_pts[3], top_pts[2], (cx, cy - vh*0.5 + hh + vh*0.85), (cx - hw, cy - vh*0.5 + vh*0.85)]
    right_pts = [top_pts[2], top_pts[1], (cx + hw, cy - vh*0.5 + vh*0.85), (cx, cy - vh*0.5 + hh + vh*0.85)]
    fill_poly(left_pts, left)
    fill_poly(right_pts, right)

# 地面基座
iso_cube(96, 122, 30, (86, 74, 58), (58, 48, 38), (44, 36, 28))
# 用方块拼一个大写 V（橙色/金色）
ORANGE = (255, 158, 72)
ORANGE_T = (255, 196, 120)
ORANGE_L = (196, 104, 40)
ORANGE_R = (140, 70, 26)
# V 左臂（从左上到中心下，5 块）与右臂
cells = [(60, 74), (68, 86), (76, 98), (84, 110), (92, 122), (100, 110), (108, 98), (116, 86), (124, 74)]
for (px, py) in cells:
    iso_cube(px, py - 30, 13, ORANGE_T, ORANGE_L, ORANGE_R)

# 四角橙色取景框
for i in range(10):
    for w in range(4):
        blend(12 + i, 12 + w, ORANGE, 0.95); blend(12 + w, 12 + i, ORANGE, 0.95)
        blend(N - 13 - i, 12 + w, ORANGE, 0.95); blend(N - 13 - w, 12 + i, ORANGE, 0.95)
        blend(12 + i, N - 13 - w, ORANGE, 0.95); blend(12 + w, N - 13 - i, ORANGE, 0.95)
        blend(N - 13 - i, N - 13 - w, ORANGE, 0.95); blend(N - 13 - w, N - 13 - i, ORANGE, 0.95)

# 边缘暗角
for y in range(N):
    for x in range(N):
        d = min(x, y, N - 1 - x, N - 1 - y)
        if d < 10:
            a = (10 - d) / 10.0 * 0.45
            r, g, b, _ = img[y][x]
            img[y][x] = (int(r*(1-a)), int(g*(1-a)), int(b*(1-a)), 255)

rows = []
for y in range(N):
    row = []
    for x in range(N):
        row.extend(img[y][x])
    rows.append(row)
png_write("/data/user/0/com.dsh.android/files/workspace/deepseek-harness/default-workspace/voxelbattle/icon.png", N, N, rows)
print("icon written")