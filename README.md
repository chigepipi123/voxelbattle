# 《VOXEL BATTLEFIELD · 体素战场》

MC 体素像素风的大型大战场 FPS 对抗游戏（Godot 4.8）。原创作物，玩法参考《战地》系列的征服模式；全部地图、枪模、贴图、UI 为原创，音效使用 CC0 / CC-BY 3.0 免费素材（清单见 `docs/CREDITS_AUDIO.md`，发布时请保留署名）。

## 立即游玩（Android）
- 安装包：`/sdcard/Download/voxelbattle.apk`（或工程内 `build/voxelbattle.apk`），横屏，包名 `com.dsh.voxelbattle`，应用名「体素战场」。
- 首次启动生成 192×192×48 体素地图「圣康坦的伤痕」（约 2 秒，含大陆远景），随后进入主菜单。
- 桌面/调试：`godot --path .`（主场景 `game.tscn`）；`godot --headless --path . -- --autotest=15 --bots=3` 自动跑一局并打印统计。

## 游戏内容
- **地图**：**圣康坦的伤痕 · St. Quentin Scar**（体素风 1:1 布局还原《战地1》同名征服地图，无海、大陆农田远景；对照表见 `docs/MAP_ST_QUENTIN.md`，参考图 `docs/ref/sqscar_conquest.webp`，原创重制非 EA 素材）。
- **阵营**：英军（蓝，西南农田/风车/农舍基地）vs 德军（红，东北 Petticoat 战壕/碉堡/拦阻气球基地）。
- **模式**：征服模式（Conquest）。双方各 300 兵力票，争夺 6 个初始中立据点 A 冒险农场 / B 修道院 / C 凹陷路 / D 市政厅 / E 贝克草甸 / F 朗克内农场；占点推进，旗多的一方持续消耗对方票数，击杀敌人扣 1 票，票数归零判负。
- **兵种**：突击兵（AK-47 / M4A1 + RPG-7 + 手雷）、医疗兵（MP18 / Thompson / M1 Garand + 医疗包）、支援兵（MG42 / Lewis Gun + 弹药箱）、侦察兵（Kar98k 狙击镜 / SPAS-12 霰弹）。
- **武器（11 把）**：真实枪械原型的体素像素模型，全部有独立数值、后坐力、散布、换弹动画、检视、近战、枪口焰、抛壳、音效；按 1/2/3 切枪与装备，G 手雷。
- **可破坏体素**：手雷 / RPG / 坦克炮 / 航弹 / 巨兽炮击爆炸会实时挖掉体素方块、焦化边缘并重建区块网格与碰撞体。
- **坦克（单机 1 辆/队，可被玩家或 AI 驾驶）**：互动键上下车；三座位 `X` 换座（车长=驾驶+主炮+机枪 / 炮手=主炮+机枪 / 机枪手=仅机枪）；`F` 切换第一人称潜望镜 / 第三人称追尾视角。AI 坦克会沿 A* 路径自行开往据点、爬 1 格台阶、炮塔自动索敌开火、被毁后 22-25s 基地重生（每队最多 2 次）。血量 420，RPG 伤害 ×0.55。
- **飞机（单机 1 架/队，可被玩家或 AI 驾驶）**：体素双翼机沿 66m 半径环线巡航→俯冲机枪扫射→每 8-12s 投弹→返航；`X` 换座（飞行员 / 后座机枪手，后座由自动驾驶保持盘旋）、`F` 切换第一人称座舱 / 第三人称追尾。玩家在己方机场停机坪或贴近飞机按互动键登机，互动键跳伞。血量 180，击毁坠落后 25-29s 重生。
- **战争巨兽 · 齐柏林飞艇 L30**：某方兵力票 ≤120 或落后 ≥120 票时首次触发（每方每局一次，可用 `--behemoth-fast` 调试）。~50m 体素硬式飞艇飞入战场绕场，5 座自动炮塔 + 每 5-7s 投弹，血量 2600（RPG/坦克炮/飞机/枪弹均可伤害），击毁连环爆炸下坠。**出场动画**约 5.2s：电影黑边、战术警报、巨型标题「战争巨兽抵达」、三段跟拍运镜（任意键/点击可跳过），结束自动回到战斗。
- **Bot 战斗 AI**：按武器控制交战距离、换弹/低血量选掩体后撤、医疗兵治友军、支援兵补弹、突击兵切 RPG 打载具/巨兽；目标选择优先争夺中/回防己方被夺据点并分散站位；A* 网格寻路、自动重生（4 兵种轮换，方块士兵外观+名字牌）。
- **开局动画**：战地一风格入场：黑场标题 → 圣康坦三段飞越镜头 + 大字幕 + 白闪 → 部署界面（点击/按键跳过）。
- **写实光影**：写实大气散射天空+体积云（高画质桌面用多层云；手机/中低画质用轻量云分支）、ACES 色调映射、软阴影、体素顶点 AO、PBR 分材质（湿泥/水洼/水面反光、金属/砖石/木）、距离雾、雨丝/火光/烟柱/燃烧余烬；画质 fast 保留轻量分支。
- **性能优化（手机默认「中」档）**：手机端首次启动自动切到手机中画质（3D 渲染比例 0.72、1024 软阴影 2 级 82m、轻量云、关泛光/FXAA、雨量 130、火光 3 盏、相机视距 225m、武器视图半分辨率无阴影、士兵 7 个合并网格+共享缓存+78m 裁剪）；设置里可实时切换 高/中/低/极速。
- **狙击镜**：开镜自动隐藏枪模，圆形镜筒遮罩（镜外纯黑、镜内边缘暗角）、十字分划+密位点+白色衬底（明暗背景都清晰）、4× 视距变焦；松开瞄准键收镜。
- **人机不扎堆**：每个 Bot 按编号黄金角分布在据点环上（半径 2.0–5.0m），带友军避让推力、被挤占时让位重选站位点，不再多人重叠站一个点。
- **联机**：ENet 房间（默认端口 27015）：主菜单「创建联机房间（主机）」→ 同一局域网其他设备「加入联机房间」填主机 IP。主机权威模拟 Bot/据点/票数/破坏，客户端本地操控、幽灵士兵同步；支持中途加入。目前联机模式下不生成坦克。
- **开局动画**：战地一风格入场：黑场标题 → 无人区/石桥/教堂三段飞越镜头 + 大字幕 + 白闪 → 部署界面（点击/按键跳过）。
- **移动端**：触屏左半屏浮动摇杆移动、右半屏拖动视角、可自定义按钮（开火/瞄准/换弹/跳跃/下蹲/切枪/手雷/互动/装备/检视）；支持自定义键鼠按键、触屏布局拖拽/缩放/透明度/显示开关/左右手模式、灵敏度、FOV、音量、画质（high/medium/low/fast）。
- **HUD**：据点条、兵力票、小地图、击杀信息流、准星（随散布扩张）、命中标记、血量/弹药/换弹进度、狙击镜遮罩、受伤红晕、记分板、载具面板；部署界面可选重生点/兵种/主武器。

## 操作（默认，全部可在 设置 中重绑/改布局）
| 动作 | 键鼠 | 触屏 |
|---|---|---|
| 移动 | WASD | 左摇杆 |
| 视角 | 鼠标 | 右半屏拖动 |
| 开火 / 瞄准 | 鼠标左键 / 右键 | 开火 / 瞄准按钮 |
| 换弹 / 检视 / 近战 | R / I / V | 换弹 / 检视（默认隐藏可开启） |
| 跳 / 蹲 / 冲刺 | Space / C / Shift | 跳跃 / 下蹲 / 摇杆推满 |
| 互动（上下车） | E | 互动 |
| 切枪 / 装备 | 1 / 2 / 3 | 切枪 / 装备 |
| 手雷 | G | 手雷 |
| 记分板 / 暂停 | Tab / Esc | 右上角暂停键 |
| 载具视角切换（第一/第三人称） | F | 载具模式「视角」按钮 |
| 载具换座 | X | 载具模式「换座」按钮 |
| 登机 / 跳伞（飞机）；上下坦克 | E | 互动 |

## 工程结构
- `game.tscn` → `scripts/game_main.gd`：全流程（菜单/部署/战斗/暂停/结算/开局动画/联机回调）
- `scripts/core/`：`settings.gd`（设置+按键绑定+触屏布局，autoload Settings）、`sfx.gd`（autoload Sfx，优先外部素材）、`layers.gd`、`sky_env.gd`、`fonts.gd`
- `scripts/world/`：`blocks.gd`、`atlas.gd`（16×16 像素图集，阴雨做旧调色 + 新泥地 tile）、`voxel_world.gd`（圣康坦地形/小溪/石桥/道路/区域做旧）、`voxel_gameplay.gd`（6 据点/12+12 出生点/破坏）、`voxel_mesher.gd`（区块网格 + 顶点 AO + 碰撞 + 重建）、`voxel_materials.gd`（PBR 分材质着色器）、`voxel_town.gd`（Travecy 镇/六据点/三风车/双基地/拦阻气球）、`voxel_backdrop.gd`（无海大陆远景/农田丘陵/树线/亚眠大教堂剪影）、`voxel_ruins.gd`、`voxel_frontline.gd`（战壕网/弹坑/铁丝网/木栏/枯木）、`voxel_atmosphere.gd`（火焰+闪烁点光）、`voxel_weather.gd`（雨丝）、`voxel_decor.gd`；详见 `docs/ATMOSPHERE.md`
- `scripts/game/`：`player.gd`、`weapon_controller.gd`、`weapons/`（WeaponDB、体素枪模、WeaponView）、`fx.gd`、`projectile.gd`、`flag_point.gd`、`conquest.gd`、`bot.gd`、`bot_nav.gd`、`soldier_visual.gd`、`vehicle_tank.gd`、`soldier_ghost.gd`、`net_sync.gd`
- `scripts/ui/`：`game_hud.gd`、`touch_ui.gd`、`menu_ui.gd`、`deploy_ui.gd`、`pause_result_ui.gd`、`intro_cinematic.gd`、`settings_ui.gd`（+ `ui_kit.gd`、`settings_*_page.gd`、`settings_touch_canvas.gd`）、`btn_kit.gd`；`preview_ui.gd` 为旧预览用
- `main.tscn` → `scripts/main.gd`：场景预览/截图工具（`--view=1..8 --shot=... --no-ui --quality=high` 等）；`tests/`：无头/场景自测；`assets/audio/`：51 个 OGG + manifest；`docs/`：设计、架构、参考、音频许可、`MAP_ST_QUENTIN.md`（1:1 布局对照）、`ATMOSPHERE.md`（写实光影/氛围）；`shots/map_*.png` 为新地图干净实拍（总览/镇中心/修道院/A 农场/F 农场/英军基地/德军战壕气球/风车渡口）

## 测试命令
```sh
cd voxelbattle
godot --headless --path . --import
godot --headless --path . res://main.tscn -- --selftest          # 世界/碰撞/破坏自测
godot --headless --path . res://tests/test_player.tscn            # 玩家控制/设置重绑定
godot --headless --path . --script res://tests/test_sfx.gd        # 音效（外部素材 51/51）
godot --headless --path . --script res://tests/test_weapons.gd    # 11 把武器/视图模型
godot --headless --path . res://tests/test_settings_ui.tscn       # 设置界面 135 项
godot --headless --path . res://tests/test_warfare.tscn           # AI坦克/飞机/巨兽/座位视角 37 项
godot --headless --path . -- --autotest=20 --bots=3               # 单人整局自动测试
godot --headless --path . -- --autotest=18 --bots=3 --behemoth-fast  # 巨兽出场动画与炮塔测试
godot --headless --path . -- --flowtest --bots=1                  # 暂停/恢复/结算流程
godot --headless --path . -- --introotest                         # 开局动画自动走完→部署
# 联机（两个终端）：
godot --headless --path . -- --online-host --auto --bots=2 --autotest=13
godot --headless --path . -- --online-join=127.0.0.1 --auto --autotest=7
# APK：
sh scripts/build_apk.sh
```

## 已知限制 / 后续
- 当前一张 1:1 还原地图「圣康坦的伤痕 St. Quentin Scar」（6 据点 A–F）；雪地工业、沙漠前哨为后续规划。
- 联机（主机权威 + 幽灵同步）目前仅支持步兵/Bot/据点/票数/破坏/巨兽事件同步：**AI 坦克与 AI 飞机仅单机生成**；联机客户端不参与巨兽伤害结算。无聊天/房间列表（直连 IP:27015）。
- 飞机不支持地面起降（机场停机坪/贴近远程登机）；坦克翻越 >1 格高差可能卡住（会倒车重寻路）；巨兽暂未开放玩家乘坐/炮手位。
- 角色为方块体素造型；枪械为原创体素像素模型（真实枪械原型，不含任何游戏原作素材/名称/音乐）。
- 音频署名（必须保留）：Gunshot Sounds by Vincent Sevedge (Tabasco) — CC-BY 3.0；Engine-loop heavy vehicle/tank by Nayckron — CC-BY 3.0；其余 CC0 来源见 `docs/CREDITS_AUDIO.md`。
