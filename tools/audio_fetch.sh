#!/data/data/com.termux/files/usr/bin/env bash
# VOXEL BATTLEFIELD 音频素材获取脚本（仅供复现/替换素材使用；成品已随仓库提供，无需运行）
# 用法：在 voxelbattle/ 目录下执行 bash tools/audio_fetch.sh [目标目录，默认 assets/audio/_raw/dl]
# 依赖：curl、unzip、ffmpeg(含 libvorbis)。全部来源为 CC0 1.0 或 CC-BY 3.0，详见 docs/CREDITS_AUDIO.md。
set -u
export PATH=/data/user/0/com.dsh.android/files/termux/usr/bin:$PATH
DEST="${1:-assets/audio/_raw/dl}"
mkdir -p "$DEST"
UA='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/130 Safari/537.36'
OGA='https://opengameart.org/sites/default/files'

# ---- CC-BY 3.0（必须署名：见 docs/CREDITS_AUDIO.md）----
curl -sS --max-time 60 -L -A "$UA" "$OGA/sounds.zip" -o "$DEST/sounds.zip"                     # Gunshot Sounds — Vincent Sevedge (Tabasco), CC-BY 3.0
curl -sS --max-time 60 -L -A "$UA" "$OGA/engine_heavy_loop_0.wav" -o "$DEST/engine_heavy_loop_0.wav"  # Engine-loop heavy vehicle/tank — Nayckron, CC-BY 3.0
# ---- CC0 1.0（无需署名）----
curl -sS --max-time 60 -L -A "$UA" "$OGA/25-CC0-bang-sfx.zip" -o "$DEST/25-CC0-bang-sfx.zip"       # 25 CC0 bang / firework SFX — rubberduck
curl -sS --max-time 60 -L -A "$UA" "$OGA/80-CC0-RPG-SFX_0.zip" -o "$DEST/80-CC0-RPG-SFX_0.zip"     # 80 CC0 RPG SFX — rubberduck
curl -sS --max-time 60 -L -A "$UA" "$OGA/reload.wav" -o "$DEST/reload.wav"                         # Handgun Reload Sound Effect — zer0_sol
curl -sS --max-time 60 -L -A "$UA" "$OGA/shotgunsounds.zip" -o "$DEST/shotgunsounds.zip"           # Shotgun Reload Sound effects — zer0_sol
curl -sS --max-time 60 -L -A "$UA" "$OGA/gunreload1.wav" -o "$DEST/gunreload1.wav"                 # Gun reload sounds — SpringySpringo
curl -sS --max-time 60 -L -A "$UA" "$OGA/equipmentclicks.wav" -o "$DEST/equipmentclicks.wav"       # Equipment Clicks II — LFA
curl -sS --max-time 60 -L -A "$UA" "$OGA/equipment_clicks3.wav" -o "$DEST/equipment_clicks3.wav"   # equipment clicks III — LFA
curl -sS --max-time 60 -L -A "$UA" "$OGA/kenney_interfaceSounds.zip" -o "$DEST/kenney_interfaceSounds.zip"  # Interface Sounds — Kenney
curl -sS --max-time 60 -L -A "$UA" "$OGA/wind.zip" -o "$DEST/wind.zip"                             # Wind — IgnasD
curl -sS --max-time 60 -L -A "$UA" "$OGA/Rain%20OGG.zip" -o "$DEST/Rain_OGG.zip"                   # Rain (loopable) — Ylmir
curl -sS --max-time 60 -L -A "$UA" "$OGA/fire.wav" -o "$DEST/fire.wav"                             # Fireplace Sound loop — PagDev
curl -sS --max-time 60 -L -A "$UA" "$OGA/Win%20sound.wav" -o "$DEST/win_sound.wav"                 # Win sound effect — Listener
# Kenney Impact Sounds (CC0 1.0)：页面 https://kenney.nl/assets/impact-sounds 的 Download 按钮 → kenney.nl/download-link 签名直链；
# 或用浏览器 UA 直接抓包页：KENNEY_UA='Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 Chrome/130 Mobile Safari/537.36'
#   id=$(printf 'assets/impact-sounds' | xxd -p | tr -d '\n'); curl -s -A "$KENNEY_UA" "https://kenney.nl/download-link/$id"

cd "$DEST" || exit 1
for z in *.zip; do mkdir -p "extracted/${z%.zip}"; unzip -q -o "$z" -d "extracted/${z%.zip}"; done
echo "下载并解压完成：$DEST/extracted"
echo "成品由 ffmpeg 裁剪/归一化/编码（OGG Vorbis -q:a 4, 44.1kHz）；逐音效截取点、增益与处理说明见 docs/CREDITS_AUDIO.md 第 3 节。"