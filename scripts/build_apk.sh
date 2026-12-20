#!/system/bin/sh
# 《VOXEL BATTLEFIELD》Android arm64 APK 构建脚本（Godot 4.8 / Termux）
#
# 用法:
#   sh scripts/build_apk.sh [输出 APK 路径]
# 不带参数时导出到 <工程>/build/voxelbattle.apk，并复制到 /sdcard/Download/voxelbattle.apk。
# 相对输出路径按“当前工作目录”解析。
#
# 可选环境变量（默认值即为正式工程配置，一般不需要设置）:
#   VOXELBATTLE_PROJECT_DIR  工程根目录（默认：本脚本所在目录的上一级）
#   DEPLOY_DIR             部署目录（默认：/sdcard/Download）
#   DEPLOY_NAME            部署文件名（默认：voxelbattle.apk）
#   SKIP_DEPLOY=1          跳过部署步骤
#
# 流程: 自检/修复环境 -> --import -> --export-release "Android" -> 校验(必要时补签) -> 部署

set -eu

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

say() {
  printf '[build_apk] %s\n' "$*"
}

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'ERROR: 缺少命令 %s。请执行: apt-get install -y openjdk-17 apksigner aapt2 aapt d8 zip unzip python3\n' "$1" >&2
    exit 1
  fi
}

# ---------------------------------------------------------------- 环境与路径
PREFIX="${PREFIX:-/data/user/0/com.dsh.android/files/termux/usr}"
export PREFIX
PATH="$PREFIX/bin:${PATH:-/system/bin:/system/xbin}"
export PATH
HOME="${HOME:-/data/user/0/com.dsh.android/files/home}"
export HOME

if [ -n "${VOXELBATTLE_PROJECT_DIR:-}" ]; then
  PROJECT_DIR=$(CDPATH= cd -- "$VOXELBATTLE_PROJECT_DIR" 2>/dev/null && pwd) || die "工程目录不存在: $VOXELBATTLE_PROJECT_DIR"
else
  SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || die "无法定位脚本目录"
  PROJECT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." 2>/dev/null && pwd) || die "无法定位工程目录"
fi

BUILD_DIR="$PROJECT_DIR/build"
CANON_APK="$BUILD_DIR/voxelbattle.apk"
IMPORT_LOG="$BUILD_DIR/import.log"
EXPORT_LOG="$BUILD_DIR/export.log"
KEYSTORE="$HOME/.local/share/godot/keystores/debug.keystore"
KEY_USER="androiddebugkey"
KEY_PASS="android"
TEMPLATE_VER="4.8.stable"
TEMPLATE_DIR="$HOME/.local/share/godot/export_templates/$TEMPLATE_VER"
TPZ="$HOME/dl/godot_templates_4.8.tpz"
SDK_DIR="$HOME/Android/Sdk"
BUILD_TOOLS_VER="36.1.0"
BT_DIR="$SDK_DIR/build-tools/$BUILD_TOOLS_VER"
EDITOR_SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-4.8.tres"

if [ $# -ge 1 ] && [ -n "$1" ]; then
  case "$1" in
    /*) OUT_APK="$1" ;;
    *) OUT_APK="$(pwd)/$1" ;;
  esac
else
  OUT_APK="$CANON_APK"
fi

# ---------------------------------------------------------------- 工程检查
[ -f "$PROJECT_DIR/project.godot" ] || die "找不到 project.godot: $PROJECT_DIR"
[ -f "$PROJECT_DIR/export_presets.cfg" ] || die "找不到 export_presets.cfg: $PROJECT_DIR"
grep -q '^name="Android"' "$PROJECT_DIR/export_presets.cfg" || die "export_presets.cfg 中缺少名为 \"Android\" 的导出预设"
# 跨设备：把导出预设里的 keystore 路径改写为本机路径，避免换设备后路径失效
if command -v python3 >/dev/null 2>&1; then
  python3 - "$PROJECT_DIR/export_presets.cfg" "$KEYSTORE" <<'PY_EOF'
import re, sys
path, keystore = sys.argv[1:3]
with open(path, encoding="utf-8") as f:
    s = f.read()
updates = {"keystore/release": keystore, "keystore/release_user": "androiddebugkey", "keystore/release_password": "android"}
for key, val in updates.items():
    line = key + '="' + val + '"'
    pat = r"^" + re.escape(key) + r"=.*$"
    s = re.sub(pat, lambda m: line, s, count=1, flags=re.M) if re.search(pat, s, re.M) else s.rstrip("\n") + "\n" + line + "\n"
with open(path, "w", encoding="utf-8") as f:
    f.write(s)
PY_EOF
fi

MAIN_SCENE=$(sed -n 's|^run/main_scene="res://\(.*\)"$|\1|p' "$PROJECT_DIR/project.godot" | head -n 1)
if [ -n "$MAIN_SCENE" ] && [ ! -f "$PROJECT_DIR/$MAIN_SCENE" ]; then
  die "主场景 res://$MAIN_SCENE 不存在（缺少 $PROJECT_DIR/$MAIN_SCENE）。请先创建主场景后再构建。"
fi

require_cmd godot
require_cmd java
require_cmd keytool
require_cmd apksigner
require_cmd zipalign
require_cmd aapt2

mkdir -p "$BUILD_DIR" "$(dirname -- "$OUT_APK")" || die "无法创建构建目录 $BUILD_DIR"

# ---------------------------------------------------------------- 自检 / 修复环境
if [ ! -s "$TEMPLATE_DIR/android_release.apk" ] || [ ! -s "$TEMPLATE_DIR/android_debug.apk" ]; then
  [ -f "$TPZ" ] || die "缺少导出模板 $TEMPLATE_DIR/android_release.apk，且找不到原始包 $TPZ"
  require_cmd unzip
  say "解压 Android 导出模板到 $TEMPLATE_DIR ..."
  mkdir -p "$TEMPLATE_DIR" || die "无法创建 $TEMPLATE_DIR"
  ( cd "$TEMPLATE_DIR" && unzip -o -j "$TPZ" templates/version.txt templates/android_debug.apk templates/android_release.apk >/dev/null ) || die "解压导出模板失败"
fi

if [ ! -f "$KEYSTORE" ]; then
  say "生成 debug keystore: $KEYSTORE ..."
  mkdir -p "$(dirname -- "$KEYSTORE")" || die "无法创建 keystore 目录"
  keytool -keyalg RSA -genkeypair -alias "$KEY_USER" -keypass "$KEY_PASS" \
    -keystore "$KEYSTORE" -storepass "$KEY_PASS" \
    -dname "CN=Android Debug,O=Android,C=US" -validity 9999 -deststoretype pkcs12 >/dev/null 2>&1 \
    || die "生成 keystore 失败（keytool 返回非零）"
fi

# 最小 Android SDK 布局：Godot 4.8 非 gradle 导出校验要求存在
# build-tools/36.1.0（内含 apksigner）、platforms/android-36、platform-tools/adb。
mkdir -p "$BT_DIR" "$SDK_DIR/platforms/android-36" "$SDK_DIR/platform-tools"
for tool in apksigner zipalign aapt2 aapt; do
  if [ ! -x "$BT_DIR/$tool" ] && [ -x "$PREFIX/bin/$tool" ]; then
    ln -sf "$PREFIX/bin/$tool" "$BT_DIR/$tool"
  fi
done
if [ ! -x "$SDK_DIR/platform-tools/adb" ]; then
  cat > "$SDK_DIR/platform-tools/adb" <<'ADB_EOF'
#!/system/bin/sh
echo "adb stub: adb not installed (non-gradle Godot export does not use adb)" >&2
exit 1
ADB_EOF
  chmod +x "$SDK_DIR/platform-tools/adb" 2>/dev/null || true
fi

if [ -x "$PREFIX/lib/jvm/java-17-openjdk/bin/java" ]; then
  JAVA_SDK="$PREFIX/lib/jvm/java-17-openjdk"
elif [ -x "$PREFIX/lib/jvm/java-21-openjdk/bin/java" ]; then
  JAVA_SDK="$PREFIX/lib/jvm/java-21-openjdk"
else
  JAVA_SDK="$PREFIX"
fi

if [ ! -f "$EDITOR_SETTINGS" ]; then
  godot --headless --editor --path "$PROJECT_DIR" --quit >"$BUILD_DIR/editor_init.log" 2>&1 || true
fi

if [ -f "$EDITOR_SETTINGS" ] && command -v python3 >/dev/null 2>&1; then
  python3 - "$EDITOR_SETTINGS" "$SDK_DIR" "$JAVA_SDK" "$KEYSTORE" <<'PY_EOF'
import os
import re
import sys

path, sdk, java_sdk, keystore = sys.argv[1:5]
with open(path, encoding="utf-8") as f:
    s = f.read()
updates = {
    "export/android/android_sdk_path": sdk,
    "export/android/java_sdk_path": java_sdk,
    "export/android/debug_keystore": keystore,
    "export/android/debug_keystore_pass": "android",
    "export/android/debug_keystore_user": "androiddebugkey",
}
changed = False
for key, value in updates.items():
    line = key + ' = "' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'
    pat = r"^" + re.escape(key) + r" = .*$"
    if re.search(pat, s, re.M):
        new_s = re.sub(pat, lambda m: line, s, count=1, flags=re.M)
    else:
        new_s = s.rstrip("\n") + "\n" + line + "\n"
    if new_s != s:
        s = new_s
        changed = True
if changed:
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(s)
    os.replace(tmp, path)
PY_EOF
fi

# ---------------------------------------------------------------- 1. 导入
say "1/4 导入工程资源 (--import) ..."
if ! godot --headless --path "$PROJECT_DIR" --import >"$IMPORT_LOG" 2>&1; then
  printf 'ERROR: --import 失败，日志: %s\n' "$IMPORT_LOG" >&2
  tail -n 30 "$IMPORT_LOG" >&2
  exit 1
fi

# ---------------------------------------------------------------- 2. 导出
say "2/4 导出 release APK -> $OUT_APK ..."
rm -f "$OUT_APK" "$OUT_APK.idsig"
set +e
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE" \
GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KEY_USER" \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEY_PASS" \
godot --headless --path "$PROJECT_DIR" --export-release "Android" "$OUT_APK" >"$EXPORT_LOG" 2>&1
EXPORT_RC=$?
set -e
if [ ! -f "$OUT_APK" ] || [ ! -s "$OUT_APK" ]; then
  printf 'ERROR: Godot 导出未生成 APK (exit=%s)，日志: %s\n' "$EXPORT_RC" "$EXPORT_LOG" >&2
  tail -n 40 "$EXPORT_LOG" >&2
  exit 1
fi
if [ "$EXPORT_RC" -ne 0 ]; then
  say "提示: Godot 导出返回 $EXPORT_RC（常见于内置签名阶段失败），APK 已生成，继续校验/补签。"
fi

# ---------------------------------------------------------------- 3. 校验 / 补签
say "3/4 校验 APK 签名与内容 ..."
if ! apksigner verify "$OUT_APK" >/dev/null 2>&1; then
  say "APK 尚未签名或签名校验失败，使用 apksigner 手工补签 ..."
  rm -f "$OUT_APK.idsig"
  if ! zipalign -c -P 16 4 "$OUT_APK" >/dev/null 2>&1; then
    say "重新对齐 APK（16KB page size）..."
    rm -f "$OUT_APK.aligned"
    zipalign -f -P 16 4 "$OUT_APK" "$OUT_APK.aligned" >/dev/null || die "zipalign 失败"
    mv -f "$OUT_APK.aligned" "$OUT_APK" || die "无法替换对齐后的 APK"
  fi
  apksigner sign --ks "$KEYSTORE" --ks-key-alias "$KEY_USER" \
    --ks-pass "pass:$KEY_PASS" --key-pass "pass:$KEY_PASS" "$OUT_APK" >/dev/null \
    || die "apksigner sign 失败"
  apksigner verify "$OUT_APK" >/dev/null 2>&1 || die "手工签名后 apksigner verify 仍然失败"
fi

if [ "$OUT_APK" != "$CANON_APK" ]; then
  cp -f "$OUT_APK" "$CANON_APK.tmp" && mv -f "$CANON_APK.tmp" "$CANON_APK" || die "无法保留副本 $CANON_APK"
fi
chmod 644 "$OUT_APK" 2>/dev/null || true

say "--- apksigner verify --verbose ---"
apksigner verify --verbose "$OUT_APK" || die "apksigner verify --verbose 失败"

BADGING=$(aapt2 dump badging "$OUT_APK" 2>/dev/null) || die "aapt2 dump badging 失败"
say "--- aapt2 dump badging 摘要 ---"
printf '%s\n' "$BADGING" | grep -E "^(package:|minSdkVersion:|targetSdkVersion:|application-label:|native-code:)" || true
ORIENT=$(aapt2 dump xmltree --file AndroidManifest.xml "$OUT_APK" 2>/dev/null | sed -n 's/.*screenOrientation[^=]*=\([0-9]*\).*/\1/p' | head -n 1)
if [ -n "$ORIENT" ]; then
  say "screenOrientation=$ORIENT（11=userLandscape，来自 project.godot 的 handheld/orientation=4）"
fi
printf '%s\n' "$BADGING" | grep -q "native-code: 'arm64-v8a'" || die "APK 中未找到 arm64-v8a 原生库"
APK_SIZE=$(ls -lh "$OUT_APK" | awk '{print $5}')
say "构建完成: $OUT_APK ($APK_SIZE)"

# ---------------------------------------------------------------- 4. 部署
if [ "${SKIP_DEPLOY:-0}" = "1" ]; then
  say "4/4 跳过部署 (SKIP_DEPLOY=1)"
else
  DEPLOY_DIR="${DEPLOY_DIR:-/sdcard/Download}"
  DEPLOY_NAME="${DEPLOY_NAME:-voxelbattle.apk}"
  say "4/4 部署到 $DEPLOY_DIR/$DEPLOY_NAME ..."
  mkdir -p "$DEPLOY_DIR" || die "无法创建部署目录 $DEPLOY_DIR"
  DEPLOY_TMP="$DEPLOY_DIR/.$DEPLOY_NAME.tmp.$$"
  cp -f "$CANON_APK" "$DEPLOY_TMP" || die "复制 APK 到 $DEPLOY_DIR 失败"
  mv -f "$DEPLOY_TMP" "$DEPLOY_DIR/$DEPLOY_NAME" || { rm -f "$DEPLOY_TMP"; die "部署到 $DEPLOY_DIR/$DEPLOY_NAME 失败"; }
  chmod 644 "$DEPLOY_DIR/$DEPLOY_NAME" 2>/dev/null || true
  DEPLOY_SIZE=$(ls -lh "$DEPLOY_DIR/$DEPLOY_NAME" | awk '{print $5}')
  say "已部署: $DEPLOY_DIR/$DEPLOY_NAME ($DEPLOY_SIZE)"
fi

say "全部完成。"
