import base64, os, html
D = "/data/user/0/com.dsh.android/files/workspace/deepseek-harness/default-workspace/voxelbattle/shots/final_jpg"
items = [
    ("00_overview_clean.jpg", "高空总览（无 HUD）", "192×192×48 的体素战场全景：村庄、教堂钟楼、风车、农田、河流石桥、战壕无人区、北山碉堡，四周是海与天空。"),
    ("01_overview.jpg", "① 高空总览 · OVERVIEW", "预览 6 个预设机位之一，带标题与视角名。"),
    ("02_village.jpg", "② 村庄街道 · VILLAGE", "木板墙、木骨架灰泥墙、砖墙与红瓦屋顶的民居，尽头是教堂钟楼。"),
    ("03_bridge.jpg", "③ 石桥与河 · STONE BRIDGE", "从桥面向北看：圆石桥面、长苔的护栏、桥头堡柱，对岸是被炮火犁过的北坡。"),
    ("04_trench.jpg", "④ 战壕无人区 · NO MAN'S LAND", "之字形战壕、沙袋胸墙、弹坑与烟柱，远处是北山碉堡（据点 C）。"),
    ("05_hill.jpg", "⑤ 北山碉堡 · HILL C", "山顶碉堡与红旗据点 C，面向村庄、风车、教堂、石桥与河。"),
    ("06_church.jpg", "⑥ 教堂钟楼 · CHURCH TOWER", "从教堂钟楼俯瞰全村：红瓦屋顶、集市摊位、据点 A，远处是河与战场。"),
]
cards = []
for fn, title, desc in items:
    p = os.path.join(D, fn)
    with open(p, "rb") as f:
        b64 = base64.b64encode(f.read()).decode()
    cards.append(f'<figure class="card"><img src="data:image/jpeg;base64,{b64}" alt="{html.escape(title)}" loading="lazy"><figcaption><h2>{html.escape(title)}</h2><p>{html.escape(desc)}</p></figcaption></figure>')
page = """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>VOXEL BATTLEFIELD · MC 风格体素大战场预览</title>
<style>
*{box-sizing:border-box}
body{margin:0;background:#0b1118;color:#e8eef2;font-family:system-ui,-apple-system,"Noto Sans SC","PingFang SC",sans-serif;line-height:1.6}
header{padding:28px 20px 12px;max-width:1100px;margin:0 auto}
h1{margin:0;font-size:24px;color:#ffb066;letter-spacing:1px}
.sub{color:#9fb0bd;margin:6px 0 14px;font-size:14px}
.chips{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0 4px}
.chip{background:#131d28;border:1px solid #2a3a4a;border-radius:999px;padding:4px 12px;font-size:13px;color:#bcd0de}
main{max-width:1100px;margin:0 auto;padding:12px 20px 48px}
.intro{background:#101923;border:1px solid #22303e;border-radius:12px;padding:14px 16px;font-size:14px;color:#c4d2dd;margin-bottom:18px}
.card{margin:0 0 22px;background:#101923;border:1px solid #22303e;border-radius:14px;overflow:hidden}
.card img{display:block;width:100%;height:auto;background:#000}
figcaption{padding:12px 16px 14px}
figcaption h2{margin:0 0 4px;font-size:17px;color:#ffb066}
figcaption p{margin:0;font-size:14px;color:#b9c8d4}
footer{max-width:1100px;margin:0 auto;padding:0 20px 40px;font-size:12px;color:#6f8293}
</style></head><body>
<header>
<h1>VOXEL BATTLEFIELD</h1>
<div class="sub">MC 风格体素大战场 · 192×192×48 · Godot 4.8 离线渲染预览</div>
<div class="chips"><span class="chip">192 × 192 × 48 体素</span><span class="chip">125,670 个不透明面</span><span class="chip">2,478 个水面</span><span class="chip">144 个区块</span><span class="chip">生成 0.9s + 网格化 1.1s</span><span class="chip">6 个预设机位 + 自动巡游</span></div>
</header>
<main>
<div class="intro"><b>地图内容：</b>起伏丘陵与海、蜿蜒河流与圆石石桥、村庄（9 栋民居，其中 4 栋带炮击战损、集市摊位、水井）、教堂钟楼、风车农田、之字形战壕与沙袋胸墙、无人区弹坑群、两座碉堡、A/B/C 三个据点旗帜、约 150 棵橡树、方块云与 6 处烟柱。全部由程序化像素图集（27 种 16×16 方块贴图）+ 区块网格化在 Godot 4.8 中实时生成，可自由飞行或自动巡游观看。</div>
""" + "\n".join(cards) + """
</main>
<footer>由 Godot 4.8（Termux / Xvfb + Vulkan 软渲染）离线截图生成 · 工程：voxelbattle</footer>
</body></html>"""
out = "/data/user/0/com.dsh.android/files/workspace/deepseek-harness/default-workspace/voxelbattle/voxel_battlefield_preview.html"
with open(out, "w", encoding="utf-8") as f:
    f.write(page)
print("wrote", out, os.path.getsize(out))
