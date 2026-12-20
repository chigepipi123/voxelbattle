# 氛围与写实光影说明（ATMOSPHERE）

> 对应地图：**圣康坦的伤痕 St. Quentin Scar**（见 `docs/MAP_ST_QUENTIN.md`）。目标：像素体素方块风 + 写实阴雨黄昏光照/阴影/大气；无海、大陆远景。所有内容原创、程序化生成，无 EA 素材。

## 1. 天空与大气（`scripts/core/sky_env.gd` + `shaders/sky.gdshader`）
- **写实大气散射天空着色器**（保留全部旧 uniform 名）：Rayleigh 风格天顶→中层→地平线渐变（向阳暖橙、背阳冷灰）；Mie 前向散射宽/中/内三层光晕（`pow(sun_dot, 4/20/110)`）；太阳盘 `smoothstep(0.99980, 0.99993)` + 柔光晕，且会被云层透射削弱（`sun_vis = mix(1, 0.34, cloud_a)`）。
- **体积感云层**：域扭曲 fbm 大尺度云团 + 细节层；朝太阳方向多采一次密度估算自阴影/受光面（`occlusion = 0.5 + (f_sun - f)*2.8`）；厚度压暗云底；薄云+近太阳处加逆光银边/金边；贴近地平线渐暗并融入雾霭；高层薄云丝增加层次。
- **云量 80%**（`cloud_cover=0.80`），`cloud_scale=1.05`，`cloud_detail=1.25`，`sun_intensity=3.4`，`horizon_glow=0.68`。
- **太阳方向** `SUN_DIR = (-0.58, 0.34, 0.56)` 归一化：西偏南、仰角约 20°，长影侧逆光。
- **Environment**：ACES 色调映射 `tonemap_exposure=1.12`、`white=5.0`；冷灰蓝天光主导环境光（`ambient_light_color=(0.58,0.65,0.74)`、`ambient_light_sky_contribution=0.45`、`ambient_light_energy=0.96` desktop / `1.06` mobile）；`adjustment`：brightness 1.02 / contrast 1.07 / saturation 0.88（低饱和写实，不是卡通绿）。
- **距离雾**：`fog_density=0.0036`、`fog_light_color=(0.52,0.57,0.60)`、`fog_light_energy=0.86`、`fog_sky_affect=0.45`、`fog_aerial_perspective=0.50`、`fog_sun_scatter=0.26`。
- **主光/补光**：`DirectionalLight3D Sun` 暖橙 `(1.0, 0.72, 0.48)`，energy 2.35，`light_angular_distance=2.6`、`shadow_blur=2.2`、`shadow_normal_bias=1.6`，desktop 4 级级联（max_distance 150）/ mobile 2 级（100，2048 阴影图）；冷灰蓝补光 `SkyFill (0.56,0.68,0.86)` energy 0.62，无阴影。
- **quality=fast**：保留快速分支——无阴影、无雾、无 glow、`radiance_size=32`、`PROCESS_MODE_INCREMENTAL`，天空材质同色但更轻。
- 兼容 mobile：不启用 SSAO / SSR / 体积雾 / 景深（世界内无景深）。

## 2. 写实材质响应（`scripts/world/voxel_materials.gd`、`voxel_world.gd::_make_materials`）
- **不透明体素**：`opaque_mat` 为 `VoxelMaterials.make_voxel_material(atlas)` 生成的 `ShaderMaterial`（`diffuse_burley, specular_schlick_ggx`），顶点色 RGB = 面朝向明暗 × 顶点 AO，按图集 tile 索引给出不同粗糙度/金属度/高光：

| tile | 方块 | roughness | metallic | specular |
|---|---|---|---|---|
| 16 | MUD 湿泥 | 0.34 | 0.03 | 0.62 |
| 27 / 28 | DEEP_MUD / WET_DIRT | 0.27 / 0.40 | 0.04 | 0.68 |
| 13 | GRAVEL 湿碎石 | 0.60 | 0 | 0.48 |
| 4 / 12 | COBBLE / MOSSY 湿旧石 | 0.70 | 0 | 0.50 |
| 3,11,15,17,18,21 | 石/砖/玄武岩/灰泥/陶瓦/屋瓦 | 0.88 | 0 | 0.40 |
| 7,8,9,14 | 木板/原木 | 0.86 | 0 | 0.35 |
| 20 | METAL 锈铁 | 0.42 | 0.65 | 0.55 |
| 22 | GLASS 破损脏玻璃 | 0.18 | 0.15 | 0.75 |
| 23-25 | 布/旗 | 0.95 | 0 | 0.25 |
| 26 及其他 | SCORCHED / 土草叶等 | 0.80 / 0.92 | 0 | 0.40 / 0.38 |

- **水面/水洼**：`water_mat`（StandardMaterial3D）`roughness=0.07`、`metallic=0.22`、`metallic_specular=0.72`、半透明暗浑水色（顶点色 `C_WATER=(0.78,0.86,0.84,0.82)` + 暗色水纹 tile 6），低粗糙度强烈反射天空（实拍可见溪流/弹坑积水映出晚霞与云）。
- **湿面**：湿泥/深泥/湿土 tile（roughness 0.27–0.40）在低角度阳光下出现柔和镜面高光。

## 3. 顶点环境光遮蔽 AO（`scripts/world/voxel_mesher.gd`）
- 经典 Minecraft 式 4 角 AO：每个面在外侧平面取 3 个邻接实心块（两侧 + 对角），遮挡数 0–3 映射亮度 `AO_LEVELS = [1.0, 0.80, 0.63, 0.47]`；两侧都被挡时直接取最暗级。
- 三角划分按 `a0 + a2 > a1 + a3` 翻转对角线，避免各向异性暗带；底面不做 AO（罕见可见，省算力）。
- 邻接查询用带 1 格空气边框的实心表 `world.solid_pad`（尺寸 `(WX+2)*(WZ+2)*(WY+2)`），`build_all` 时构建一次，`set_block` 在表存在时增量维护（生成阶段表为空自动跳过）——所以 `carve_sphere` 破坏后 `rebuild_chunk` 的 AO 依然正确。
- 面朝向明暗常量：`C_TOP 1.0 / C_PX 0.86 / C_NX 0.80 / C_PZ 0.90 / C_NZ 0.74 / C_BOT 0.55`。

## 4. 新方块与图集做旧（`blocks.gd`、`atlas.gd`）
- 新增 `DEEP_MUD = 26`（tile 27 黑亮烂泥+积水反光）、`WET_DIRT = 27`（tile 28 湿土+碎石），`Blocks.COUNT = 28`；`T_TOP/T_SIDE/T_BOTTOM` 已追加映射。
- `BotNav.WALK_IDS` 仅追加 `Blocks.DEEP_MUD, Blocks.WET_DIRT` 两个 id（未改逻辑）；`VoxelGameplay.SPAWN_GROUND_IDS` 同步追加。
- `atlas.gd` 全量重调色为阴雨低饱和泥褐/暗橄榄/脏石灰/烟熏调：草更暗更泥、泥更深、石/砖/灰泥/木板脏旧、水暗浑、叶暗橄榄带枯叶、屋顶烟熏、金属锈蚀、玻璃脏且带裂纹；新增 tile 27/28。

## 5. 模块一览（`scripts/world/`）
| 文件 | 职责 |
|---|---|
| `voxel_world.gd` | 地形/小溪/双石桥/道路/区域做旧 `_weather_ground`/弹坑 `_crater`（坑底积水）+ 生成顺序 |
| `voxel_town.gd` | Travecy 镇/教堂、六据点建筑群、三座风车（含半塌风车）、英军基地、德军基地、拦阻气球+缆绳、凹陷路 `_sunken_lane`、沙袋炮位 |
| `voxel_ruins.gd` | 半塌民居 `ruin_house`（屋顶掀半/无顶残楼/断墙锯齿/垮角/熏黑/瓦砾/火点）、`rubble_pile`、`collapsed_wall`、`low_wall_rect`、`mark_keepouts` |
| `voxel_frontline.gd` | Petticoat 战壕网（去重下挖）、分区弹坑 `carve_craters`、铁丝网（METAL/LOG 桩 + 细铁丝网格 + 倒刺）、木栏栅、枯木/倒木/树桩、散落瓦砾、残骸火点、细杆网格工具 |
| `voxel_backdrop.gd` | 大陆远景（192+2×228m 农田/丘陵，sRGB→线性顶点色，边界 12m 内取样体素边界方块同色）、溪流延伸水带、树线/树篱 MultiMesh（线性暗色，约 240 树冠 + 170 树篱）、亚眠大教堂剪影+火焰+烟柱+暖光 |
| `voxel_atmosphere.gd` | 8 处火焰（CPUParticles3D 加色火焰+火星+黑烟 + 无阴影橙红 OmniLight3D，`VoxelWorld._process` 做能量/位置抖动闪烁） |
| `voxel_weather.gd` | 雨丝：跟随 `get_viewport().get_camera_3d()`，相机上方 14m 发射 340 根细长浅灰半透明 box（0.05×1.25×0.05，lifetime 1.15，风速斜落，`local_coords=false`），headless/无相机自动跳过 |
| `voxel_materials.gd` | 内嵌 PBR 体素着色器（按 tile 粗糙度/金属度/高光） |
| `voxel_mesher.gd` | 面剔除 + 顶点 AO + 碰撞体（逻辑不变） |
| `voxel_decor.gd` | 树木（只长在草地；西南农田/边缘多、镇区与焦土区少）、铅灰扁平方块云（albedo 0.40/0.42/0.47，16 团）、4 处远处持续烟柱（(120,44)/(162,32)/(176,86)/(142,58)） |

## 6. 火 / 烟 / 雨清单
- **火焰 8 处**：C 两座无顶砖楼各 1、D 后院火盆 1、B 修道院塌梁 1、A 半塌风车 1、德军基地篝火 1、A 台地残骸 1 (149,106)、弹坑带残骸 1 (124,52)。
- **烟柱 4 处**（远处持续）+ 教堂远景烟柱 + 各火焰自带黑烟。
- **区域做旧** `_weather_ground`：东北/东侧焦土泥泞（x≥112, z≤96 → mud 0.86+；x≥132, z≤132 → 0.62+）；C/B 街区 0.50+；镇区 0.34–0.68 带状；西南英军农田 ×0.30 偏绿；E 贝克草甸 ×0.12 保绿；溪岸沙地泥化/碎石；低洼平坦深泥处下挖 1 格水洼（上限 130 格，避开 `safe` 区）。

## 7. 性能与预算（2026-12-21 实测）
- `--selftest`：`opaque_quads = 131,512`（预算 <190,000）、`water_quads = 2,622`（预算 <6,000）、144 区块、全部含碰撞体。
- 生成耗时：`gen_ms ≈ 2.2–2.5s`（含远景网格/树线/建筑/弹坑）；`mesh_ms ≈ 1.8–2.0s`（含 AO 与 solid_pad）。
- 远景网格约 24k 单元（ArrayMesh 单节点），树线/树篱 2 个 MultiMesh（~410 实例），火焰 8 盏无阴影 OmniLight，雨 340 粒子，全部 mobile 渲染器兼容。
- BotNav 寻路验证：12 蓝 + 12 红出生点 → 6 据点全部可达（0 失败）；坦克/飞机自动测试可正常行动。

## 8. 调试参数与命令
- 截图/预览：`godot --path . res://main.tscn --rendering-method forward_plus --rendering-driver vulkan --resolution 960x540 -- --shot=<abs>/shots/x.png --view=<1..8> --frames=3 --quality=high --no-ui`
  - view 1 总览 / 2 E 草甸镇中心 / 3 B 修道院 / 4 A 冒险农场 / 5 F 朗克内农场 / 6 英军基地 / 7 德军战壕与气球 / 8 风车渡口石桥（`scripts/game/preview_camera.gd::_build_views`）。
- 自测：`godot --headless --path . res://main.tscn -- --selftest`；`godot --headless --path . -- --autotest=20 --bots=3`。
- 常用调参位置：太阳角度/天空色/云量/雾/曝光/环境光/补光 → `scripts/core/sky_env.gd`；云自阴影/银边 → `shaders/sky.gdshader`；AO 级别 → `voxel_mesher.gd::AO_LEVELS`；PBR 分材质表 → `voxel_materials.gd::VOXEL_SHADER_CODE`；水面粗糙度/金属度 → `voxel_world.gd::_make_materials`；雨量/尺寸 → `voxel_weather.gd` 常量；火/烟 → `voxel_atmosphere.gd`、`voxel_decor.gd::build_smoke`；表面调色 → `atlas.gd`。
- 画质档：`high/medium/low/fast`；`fast` 无阴影/雾/glow 且低 radiance，用于快速测试。

## 9. 实拍自查（`shots/map_*.png`，960×540，`--no-ui --quality=high`）
- `map_overview.png`：大陆农田延伸 + 远处丘陵与雾，无孤岛/海；镇中心教堂、溪流双桥、三风车、烟柱火光、东北焦土层次清晰，无旧预览 UI。
- `map_town.png`：E 贝克草甸草地广场 + 集市棚 + 旗杆 + 镇屋 + 低角度暖阳，暗部可读。
- `map_abbey.png`：B 修道院残墙/石柱/十字路口废墟可读。
- `map_farm_a.png`：A 台地半塌风车、余火、弹坑、枯木、远处拦阻气球。
- `map_farm_f.png`：F 丘顶完好风车 + 谷仓/农舍 + 木栏 + 远山晚霞。
- `map_british_base.png`：英军基地完好风车/农舍/谷仓/牧场木栏/溪流。
- `map_ruins_trench.png`：德军 Petticoat 战壕/碉堡/兵营/拦阻气球与缆绳/弹坑/烟柱火光/枯木。
- `map_bridge.png`：Windmill Crossing 石桥桥面/栏柱/溪流反光/F 风车丘剪影。
- 已知小瑕疵：方块云仍为扁平体素块状（MC 风格保留）；远景树线为低模深色剪影；无景深（符合世界内不用景深要求）。