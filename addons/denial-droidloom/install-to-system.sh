#!/usr/bin/env bash
# Gaokun3 NixOS: Denial + Droidloom (+ optional gaokun3-dev/mesa) native Flake installer
#
# Run this script ON your installed Gaokun3 NixOS system after flashing/installing.
# It copies this standalone Flake into /etc/nixos/addons/denial-droidloom/,
# registers it as a normal Flake input in /etc/nixos/flake.nix (so standard
# `nix flake update` tracks upstream Denial & Droidloom automatically in flake.lock!),
# generates /etc/nixos/hosts/gaokun3/denial-droidloom-enable.nix, and runs nixos-rebuild.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET_FLAKE="${GAOKUN3_FLAKE_DIR:-/etc/nixos}"
TARGET_ADDON="$TARGET_FLAKE/addons/denial-droidloom"
FLAKE_NIX="$TARGET_FLAKE/flake.nix"
ENABLE_NIX="$TARGET_FLAKE/hosts/gaokun3/denial-droidloom-enable.nix"
LOCAL_NIX="$TARGET_FLAKE/hosts/gaokun3/local-install.nix"

ENABLE_DENIAL=1
ENABLE_DENIAL_PLUGINS=1
ENABLE_DENIAL_APPS=1
ENABLE_DROIDLOOM=1
ENABLE_GAPPS=0
ENABLE_DROIDLOOM_GUI=1
ENABLE_BINDER_KERNEL=1
ENABLE_GAOKUN3_MESA=0
DRY_RUN=0
UNINSTALL=0

usage() {
  cat <<'EOF'
用法: bash install-to-system.sh [选项]

默认行为: 将 denial-droidloom 注册为 /etc/nixos/flake.nix 的标准 Flake input，
         并启用 Denial + Droidloom (+ GUI) + Linux 7.4 Rust Binder 内核。
         以后只需常规执行 `sudo nix flake update --flake /etc/nixos` 即可自动追踪最新版！

选项:
  --denial-only         仅启用 Denial 桌面合成器（复用当前预编译内核，免内核编译，约 1~2 分钟）
  --droidloom-only      仅启用 Droidloom（保留 KDE Plasma 6，不装 Denial）
  --with-plugins        安装 Denial 插件管理器 (denial-plugin-manager，默认已开启)
  --no-plugins          不安装 Denial 插件管理器 (denial-plugin-manager)
  --no-apps             不安装 Denial 原生应用套件 (Files / Gallery / Camera + braun，默认已开启)
  --with-gapps          为 Droidloom 包含 Google Play 服务（需在首次启动 Android 前开启）
  --no-gui              不安装 Droidloom 图形管理窗口 (droidloom-gui)
  --no-binder-kernel    暂不重编 Rust Binder 内核（复用当前内核；仅适合先装包测试 Denial）
  --with-gaokun3-mesa   启用 gaokun3-dev/mesa Turnip a6xx 补丁（仅编译 Mesa，不触发 KDE 重编）
  --dry-run             仅写入配置与 flake.nix，不执行 nix flake update / nixos-rebuild
  --uninstall           从 /etc/nixos/flake.nix 和 local-install.nix 中移除集成
  -h, --help            显示本帮助

示例:
  # 1) 快速实机体验 Denial 桌面（不编内核、不编 Mesa）:
  bash install-to-system.sh --denial-only

  # 2) 完整启用 Denial + Droidloom（含 Rust Binder 内核）:
  bash install-to-system.sh

  # 3) 完整启用 Denial + Droidloom + GApps + gaokun3-dev/mesa Turnip 优化:
  bash install-to-system.sh --with-gapps --with-gaokun3-mesa
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --denial-only)
      ENABLE_DENIAL=1
      ENABLE_DROIDLOOM=0
      ENABLE_BINDER_KERNEL=0
      ;;
    --droidloom-only)
      ENABLE_DENIAL=0
      ENABLE_DROIDLOOM=1
      ;;
    --with-plugins)
      ENABLE_DENIAL_PLUGINS=1
      ;;
    --no-plugins)
      ENABLE_DENIAL_PLUGINS=0
      ;;
    --no-apps)
      ENABLE_DENIAL_APPS=0
      ;;
    --with-gapps)
      ENABLE_GAPPS=1
      ;;
    --no-gui)
      ENABLE_DROIDLOOM_GUI=0
      ;;
    --no-binder-kernel)
      ENABLE_BINDER_KERNEL=0
      ;;
    --with-gaokun3-mesa)
      ENABLE_GAOKUN3_MESA=1
      ;;
    --dry-run)
      DRY_RUN=1
      ;;
    --uninstall)
      UNINSTALL=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

bool_nix() {
  if [ "$1" = "1" ]; then echo "true"; else echo "false"; fi
}

run_root() {
  if [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

PYTHON3="$(command -v python3 2>/dev/null || ls /nix/store/*-python3-3.*/bin/python3 2>/dev/null | head -n1 || true)"
if [ -z "$PYTHON3" ] || [ ! -x "$PYTHON3" ]; then
  echo "错误: 未找到 python3 解释器。" >&2
  exit 1
fi

if [ ! -f "$FLAKE_NIX" ]; then
  echo "错误: 未找到 $FLAKE_NIX，请在 Gaokun3 NixOS 系统上运行此脚本。" >&2
  exit 1
fi

if [ "$UNINSTALL" = "1" ]; then
  echo "==> 正在从 $FLAKE_NIX 和 $LOCAL_NIX 移除 denial-droidloom 集成..."
  run_root cp -a "$FLAKE_NIX" "${FLAKE_NIX}.bak.$(date +%Y%m%d-%H%M%S)"
  run_root "$PYTHON3" - "$FLAKE_NIX" "$LOCAL_NIX" <<'PY'
import pathlib, re, sys

flake_p = pathlib.Path(sys.argv[1])
ftxt = flake_p.read_text(encoding="utf-8")
ftxt = re.sub(r'^\s*denial-droidloom\.url\s*=\s*"[^"]*";\s*\n', '', ftxt, flags=re.MULTILINE)
ftxt = re.sub(r'^\s*denial-droidloom,\s*\n', '', ftxt, flags=re.MULTILINE)
ftxt = re.sub(r'^\s*denial-droidloom\.nixosModules\.default\s*\n', '', ftxt, flags=re.MULTILINE)
flake_p.write_text(ftxt, encoding="utf-8")

local_p = pathlib.Path(sys.argv[2])
if local_p.exists():
    ltxt = local_p.read_text(encoding="utf-8")
    ltxt = re.sub(r'^\s*\./denial-droidloom-enable\.nix\s*\n?', '', ltxt, flags=re.MULTILINE)
    local_p.write_text(ltxt, encoding="utf-8")
PY
  run_root rm -f "$ENABLE_NIX"
  echo "已移除集成。如需立即生效，请运行 nixos-rebuild switch。"
  exit 0
fi

echo "==> 1/5 拷贝 Flake 扩展到 $TARGET_ADDON ..."
run_root mkdir -p "$TARGET_FLAKE/addons"
if [ "$(readlink -f "$SCRIPT_DIR")" != "$(readlink -f "$TARGET_ADDON" 2>/dev/null || echo "")" ]; then
  run_root rm -rf "$TARGET_ADDON"
  run_root cp -a "$SCRIPT_DIR" "$TARGET_ADDON"
  run_root chown -R 0:0 "$TARGET_ADDON"
fi

echo "==> 2/5 将 denial-droidloom 注册为 $FLAKE_NIX 的标准 Flake input..."
run_root cp -a "$FLAKE_NIX" "${FLAKE_NIX}.bak.$(date +%Y%m%d-%H%M%S)"
run_root "$PYTHON3" - "$FLAKE_NIX" <<'PY'
import pathlib, re, sys

p = pathlib.Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")

# 1) Add denial-droidloom input inside `inputs = { ... };`
if "denial-droidloom.url" not in txt:
    m = re.search(r'(nixpkgs\.url\s*=\s*"[^"]*";)', txt)
    if not m:
        raise SystemExit("无法定位 flake.nix 中的 nixpkgs.url，请手动添加 denial-droidloom input。")
    insert = m.group(1) + '\n    denial-droidloom.url = "path:./addons/denial-droidloom";'
    txt = txt[:m.start()] + insert + txt[m.end():]

# 2) Add `denial-droidloom,` to `outputs = { self, nixpkgs, ... }:`
if not re.search(r'outputs\s*=\s*\{[^}]*\bdenial-droidloom\b', txt, flags=re.DOTALL):
    m = re.search(r'(outputs\s*=\s*\{[^}]*?\bnixpkgs,?)', txt, flags=re.DOTALL)
    if not m:
        raise SystemExit("无法定位 flake.nix 中的 outputs 参数列表。")
    matched = m.group(1)
    if not matched.endswith(","):
        matched += ","
    txt = txt[:m.start()] + matched + "\n      denial-droidloom," + txt[m.end():]

# 3) Add `denial-droidloom.nixosModules.default` into mkGaokun3System modules
if "denial-droidloom.nixosModules.default" not in txt:
    m = re.search(r'(\./hosts/gaokun3/configuration\.nix)', txt)
    if not m:
        raise SystemExit("无法定位 flake.nix 中的 ./hosts/gaokun3/configuration.nix。")
    txt = txt[:m.start()] + m.group(1) + "\n            denial-droidloom.nixosModules.default" + txt[m.end():]

p.write_text(txt, encoding="utf-8")
print("  已将 denial-droidloom 注册进 flake.nix（以后运行 nix flake update 即可自动追踪最新版）。")
PY

echo "==> 3/5 生成开关配置 $ENABLE_NIX ..."
run_root tee "$ENABLE_NIX" >/dev/null <<EOF
# Auto-generated by addons/denial-droidloom/install-to-system.sh
{ ... }:
{
  gaokun3.denial = {
    enable = $(bool_nix "$ENABLE_DENIAL");
    plugins.enable = $(bool_nix "$ENABLE_DENIAL_PLUGINS");
    apps = {
      files.enable = $(bool_nix "$ENABLE_DENIAL_APPS");
      gallery.enable = $(bool_nix "$ENABLE_DENIAL_APPS");
      camera.enable = $(bool_nix "$ENABLE_DENIAL_APPS");
    };
  };

  gaokun3.droidloom = {
    enable = $(bool_nix "$ENABLE_DROIDLOOM");
    gapps = $(bool_nix "$ENABLE_GAPPS");
    gui = $(bool_nix "$ENABLE_DROIDLOOM_GUI");
    enableBinderKernel = $(bool_nix "$ENABLE_BINDER_KERNEL");
  };

  gaokun3.mesa = {
    useGaokun3Mesa = $(bool_nix "$ENABLE_GAOKUN3_MESA");
  };
}
EOF

echo "==> 4/5 将 ./denial-droidloom-enable.nix 挂载到 $LOCAL_NIX ..."
if [ ! -f "$LOCAL_NIX" ]; then
  echo "提示: 未找到 $LOCAL_NIX（当前可能为 Live U 盘环境，自动保留 NIXOS_ROOT/EFI 挂载与 nixos 用户）..."
  run_root tee "$LOCAL_NIX" >/dev/null <<'EOF'
{ ... }:
{
  imports = [
    ./denial-droidloom-enable.nix
  ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_ROOT";
    fsType = "ext4";
    options = [ "noatime" "nodiratime" "commit=60" ];
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/EFI";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };
  users.users.nixos = {
    isNormalUser = true;
    uid = 1000;
    description = "NixOS Live";
    extraGroups = [ "wheel" "networkmanager" "libvirtd" "kvm" "video" "audio" "input" ];
    initialPassword = "nixos";
  };
}
EOF
else
  run_root cp -a "$LOCAL_NIX" "${LOCAL_NIX}.bak.$(date +%Y%m%d-%H%M%S)"
  run_root "$PYTHON3" - "$LOCAL_NIX" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
txt = p.read_text(encoding="utf-8")
if "./denial-droidloom-enable.nix" in txt:
    print("  local-install.nix 已包含 ./denial-droidloom-enable.nix，跳过插入。")
    sys.exit(0)
m = re.search(r'(imports\s*=\s*\[)', txt)
if m:
    pos = m.end()
    txt = txt[:pos] + "\n    ./denial-droidloom-enable.nix" + txt[pos:]
else:
    idx = txt.find("{", txt.find(":") + 1)
    if idx == -1:
        raise SystemExit("无法自动定位 local-install.nix 中的模块主体。")
    txt = txt[:idx+1] + "\n  imports = [\n    ./denial-droidloom-enable.nix\n  ];\n" + txt[idx+1:]
p.write_text(txt, encoding="utf-8")
print("  已自动将 ./denial-droidloom-enable.nix 加入 imports。")
PY
fi

echo ""
echo "当前已写入配置摘要:"
echo "  - Flake 原生追更:              已接入 /etc/nixos/flake.nix (nix flake update 自动追更)"
echo "  - Denial Wayland 合成器:       $(bool_nix "$ENABLE_DENIAL") (插件管理器: $(bool_nix "$ENABLE_DENIAL_PLUGINS"), 原生应用 Files/Gallery/Camera: $(bool_nix "$ENABLE_DENIAL_APPS"))"
echo "  - Droidloom Android 运行时:    $(bool_nix "$ENABLE_DROIDLOOM") (GApps: $(bool_nix "$ENABLE_GAPPS"), GUI: $(bool_nix "$ENABLE_DROIDLOOM_GUI"))"
echo "  - Linux 7.4 Rust Binder 内核:  $(bool_nix "$ENABLE_BINDER_KERNEL")"
echo "  - gaokun3-dev/mesa Turnip:     $(bool_nix "$ENABLE_GAOKUN3_MESA")"
echo ""

if [ "$DRY_RUN" = "1" ]; then
  echo "==> --dry-run 模式结束，未执行 nix flake update / nixos-rebuild switch。"
  exit 0
fi

echo "==> 5/5 锁定上游最新 aarch64 仓库索引并执行 nixos-rebuild switch ..."
run_root nix flake update denial-droidloom --flake "path:$TARGET_FLAKE"

if [ "$ENABLE_BINDER_KERNEL" = "1" ] && [ "$ENABLE_DROIDLOOM" = "1" ] && ! grep -qw binder /proc/filesystems 2>/dev/null; then
  echo "提示: 已开启 Linux 7.4 Rust Binder 内核，首次构建会编译内核（原生 8 核约需 10~20 分钟），编译完成后请重启进入新内核。"
  run_root nixos-rebuild switch --flake "path:$TARGET_FLAKE#gaokun3" --option max-jobs 1 --option cores 0
else
  KIMG="$(readlink -f /run/current-system/kernel)"
  KOUT="$(dirname "$KIMG")"
  if [ -d /run/current-system/kernel-modules/lib ]; then
    KMODS="$(dirname "$(readlink -f /run/current-system/kernel-modules/lib)")"
  else
    KMODS="$(readlink -f /run/current-system/kernel-modules)"
  fi
  echo "提示: 正在复用当前预编译内核 ($KOUT)，免内核编译..."
  run_root env \
    GAOKUN3_PREBUILT_KERNEL="$KOUT" \
    GAOKUN3_PREBUILT_MODULES="$KMODS" \
    nixos-rebuild switch --flake "path:$TARGET_FLAKE#gaokun3-calamares" --impure --option max-jobs 1 --option cores 0
fi

cat <<'EOF'

====================================================================
安装完成！
以后如何追踪最新版本的 Denial 和 Droidloom（和普通 Flake 软件包完全一样）：
  # 只更新 Denial + Droidloom（不动 nixpkgs）：
  sudo nix flake update denial-droidloom --flake /etc/nixos
  # 或者和 nixpkgs 一起全量更新：
  sudo nix flake update --flake /etc/nixos

  # 然后正常重建即可：
  sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
  （注：如果只想秒级更新 Denial/Droidloom 且复用当前已运行内核，也可加
   GAOKUN3_PREBUILT_KERNEL / GAOKUN3_PREBUILT_MODULES 走 #gaokun3-calamares --impure）

首次体验步骤：
1. 若本次启用了 Rust Binder 内核（Droidloom 必需），先重启：`sudo reboot`
   重启后执行 `grep binder /proc/filesystems` 确认 binderfs 已就绪。
2. 注销后在 SDDM 登录界面左下角选 "Denial" 即可进入（Plasma 6 仍保留可切回）。
3. 在 Wayland 桌面终端以普通用户（不要 sudo）执行：
     droidloom-doctor
     droidloomctl start
====================================================================
EOF
