# 架构与模块契约

## 目录结构
```
voxelbattle/
  project.godot            # autoload: Sfx, Settings；主场景 game.tscn（preview 保留 main.tscn）
  game.tscn                # → scripts/game_main.gd（全流程：菜单/部署/战斗/暂停/结算）
  main.tscn                # 预览场景（scripts/main.gd，旧截图工具仍可用）
  scripts/
    core/
      fonts.gd             # Fonts.cjk(weight) / Fonts.latin(kind, weight)
      settings.gd          # [autoload Settings] 配置、输入映射、触控布局持久化
      sfx.gd               # [autoload Sfx] 程序化音效
      layers.gd            # 物理层常量 Layers.WORLD/SOLDIER/VEHICLE/PROP/SHOOT_MASK
      sky_env.gd           # 天空/环境/光照（按地图/天气参数）
    world/
      blocks.gd atlas.gd   # 方块定义 + 像素图集
      voxel_world.gd       # 地图生成（generate()，字段 capture_points/team_spawns/chunk_nodes/carve_sphere）
      voxel_gameplay.gd    # 旗帜/出生点/据点元数据/体素破坏 carve_sphere
      voxel_mesher.gd      # 区块网格化 + StaticBody3D 碰撞 + rebuild_chunk(world,cx,cz)
      voxel_decor.gd       # 树/云/烟/海面/雨雪/氛围
    game/
      game_main.gd         # 根节点：状态机 + 世界 + 玩家 + bots + flags + UI
      player.gd            # 第一人称玩家 CharacterBody3D（层 SOLDIER）
      weapon_controller.gd # 武器逻辑：开火/换弹/切枪/ADS/后坐/弹药/投影物
      fx.gd                # 世界 FX：曳光、弹孔、命中粒子、爆炸、烟
      flag_point.gd        # 据点捕获逻辑与可视化
      bot.gd               # Bot AI 士兵
      vehicle_tank.gd      # 坦克载具
      projectile.gd        # 火箭弹/手雷
      weapons/             # [子代理 weapons] weapon_db.gd / voxel_gun_model.gd / weapon_view.gd
    ui/
      ui_theme.gd          # 配色/字体/工具绘制
      menu_ui.gd           # 主菜单 / 房间 / 设置入口
      deploy_ui.gd         # 部署界面（地图、出生点、兵种武器）
      hud.gd               # 战斗 HUD + 小地图 + 击杀流 + 据点条
      touch_ui.gd          # 触屏摇杆/按钮（可自定义布局，含布局编辑器）
      settings_ui.gd       # 按键重绑定 + 触控布局 + 灵敏度/音量/画质
      pause_ui.gd / result_ui.gd
```

## 物理层（scripts/core/layers.gd）
- WORLD=1（静态体素/碰撞体）、SOLDIER=2、VEHICLE=4、PROP=8
- SHOOT_MASK=1|2|4|8；SOLDIER_MOVE_MASK=1|4|8；VEHICLE_MOVE_MASK=1|2|4|8

## 关键接口
- VoxelWorld.generate() -> {gen_ms, mesh_ms, opaque_quads, water_quads, chunks}
  - 字段：capture_points（[{id,label,center:Vector3,flag_pos,radius,initial_team}]）、team_spawns{blue:[Vector3], red:[Vector3]}、chunk_nodes{cx+cz*CX: {opaque,water,body}}、map_id/map_title、bridge_x/zc/zs/ze
  - get_top_solid_y(x,z)、get_block/set_block、get_spawn_points(team)、carve_sphere(center,radius,scorch)
- VoxelGameplay.carve_sphere(world, center, radius, scorch) -> removed：删方块+焦化边缘+重建受影响区块（含碰撞体）
- Sfx（autoload）：play(name, pitch=1.0, vol_db=0.0)、has(name)、start_loop(name, vol_db)、stop_loop(name)、stop_all()
- Settings（autoload）：读写 user://settings.cfg；apply_input_map()；触控布局与按键绑定；见 settings.gd
- WeaponDB（子代理 weapons）：静态字典；WeaponView（SubViewportContainer）API 见 weapons 子代理说明。
- 可被射击实体：加入 group soldiers 或 vehicles，提供 take_damage(amount, attacker, weapon_id, hit_pos, is_head)；team ∈ {blue, red}；物理层 SOLDIER/VEHICLE。
- 多人同步（后续）：host 权威；rpc 同步开火/伤害/占点/票数；bots 仅 host 模拟。

## 开发顺序
1. [done] 世界碰撞/据点/出生点/破坏 API
2. [进行中] 音效系统（audio 子代理）、参考文档（research 子代理）、武器表现层（weapons 子代理）
3. Settings + 触控 UI + 玩家控制器（移动/视角/台阶/输入）
4. WeaponController（数据/开火/换弹/ADS/切枪/投影物）+ FX
5. GameMain：菜单→部署→战斗→结算；FlagPoint；票数；Bot；HUD/小地图/触屏
6. 坦克、体素破坏演出、医疗/支援装备、多人 ENet
7. 战场氛围升级 + 第二/三地图 + 自审/真机验证/APK
