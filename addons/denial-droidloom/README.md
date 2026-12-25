# Gaokun3 NixOS 独立 Flake 扩展：Denial + Droidloom (+ 可选 gaokun3-dev/mesa)

本目录是一个**独立于系统镜像之外的标准 Nix Flake**，专供华为 MateBook E Go (`gaokun3` / SC8280XP / `aarch64-linux`) 在装完 NixOS 后按需接入。

## 原生 `nix flake update` 自动追踪原理（零写死 SHA256、零额外更新脚本）

由于 `denialwm/denial` 与 `denialwm/droidloom` 各自的官方 Flake 目前均仅锁定了 `x86_64-linux`，本扩展在 [flake.nix](flake.nix) 中直接把两者的官方 `aarch64` 仓库索引作为标准 `tarball+` Flake input：

```nix
inputs = {
  denial-aarch64-db = {
    url = "tarball+https://packages.denialwm.org/arch/aarch64/denial.db.tar.zst";
    flake = false;
  };
  droidloom-aarch64-db = {
    url = "tarball+https://denialwm.github.io/droidloom/aarch64/droidloom.db.tar.gz";
    flake = false;
  };
};
```

- 两个索引文件均只有 **~1.5 KB**，内部包含每个官方 `aarch64` 包的最新版本号、文件名与官方 `SHA256SUM`。
- [pkgs/parse-pacman-db.nix](pkgs/parse-pacman-db.nix) 使用纯 Nix 解析这两个 Flake input，[pkgs/denial.nix](pkgs/denial.nix) 与 [pkgs/droidloom.nix](pkgs/droidloom.nix) **全程没有任何写死的版本号或 SHA256**。
- **以后每次运行标准的 `nix flake update`**，Nix 会自动把最新索引锁定到 `/etc/nixos/flake.lock` 里，和更新 `nixpkgs` 或任何其他 Flake 软件包完全一致！

## Linux 7.4 Rust Binder 与可选 `gaokun3-dev/mesa`

1. **Linux 7.4 Rust Binder（Droidloom 必需）**：
   - Linux 7.4 主线已移除旧版 C Binder（`binder.c`），仅保留 **Rust Binder**（`CONFIG_RUST=y` + `CONFIG_ANDROID_BINDER_IPC_RUST=y`，内置 `rust_binderfs`），并需同时开启 `CONFIG_SCHEDSTATS=y`（规避 `bindgen` 对 `task_struct` 的 48 字节偏移 Bug）。
   - [pkgs/kernel-binder.nix](pkgs/kernel-binder.nix) 已封装该内核配置（启用 Droidloom 时默认开启）。
   - **免平板本地编译**：从 GitHub Actions / Release 下载预编译的 `linux-gaokun3-binder-7.4.0-aarch64.nar.zst`，执行 `zstd -d -c linux-gaokun3-binder-7.4.0-aarch64.nar.zst | sudo nix-store --import` 导入后再运行 `install-to-system.sh` / `nixos-rebuild switch`，Nix 将直接命中缓存、无需在平板上现场编内核。
2. **可选 `gaokun3-dev/mesa` Turnip a6xx 补丁**：
   - [pkgs/mesa-gaokun3.nix](pkgs/mesa-gaokun3.nix) + [pkgs/mesa-gaokun3-tu.patch](pkgs/mesa-gaokun3-tu.patch) 提取了 `gaokun3-dev/mesa`（`mesa-26.3.3-gaokun3`）的 11 个纯 Freedreno/Turnip 补丁（a6xx 抢占/实时队列优先级、NV12/P010 2D 路径、Genshin/semaphore 修复）。
   - 仅替换 `hardware.graphics.package`，**不会触发 KDE/Qt6 重编译**。

## 刷机后如何使用

将整个 `addons/denial-droidloom` 目录拷贝到安装好 NixOS 的平板上，执行一次接入脚本：

```bash
# 方案 A：先极速体验 Denial 桌面（不编内核、不编 Mesa，约 1~2 分钟）
bash install-to-system.sh --denial-only

# 方案 B：完整启用 Denial + Droidloom（自动开启 Linux 7.4 Rust Binder 内核）
bash install-to-system.sh

# 方案 C：完整启用 + Google Play 服务 + gaokun3-dev/mesa Turnip 优化
bash install-to-system.sh --with-gapps --with-gaokun3-mesa
```

## 之后如何跟进最新版本（完全标准的 Flake 工作流）

```bash
# 1) 连同 nixpkgs 一起更新全部输入（包括 Denial 和 Droidloom 最新 aarch64 版本）
sudo nix flake update --flake /etc/nixos

# 或者：只更新 Denial 和 Droidloom，不动 nixpkgs
sudo nix flake update denial-droidloom --flake /etc/nixos

# 2) 正常切换系统代
sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
```

## 首次使用验证
1. 若启用了 Rust Binder 内核，先重启 `sudo reboot`，再运行 `grep binder /proc/filesystems` 确认 `binder` 就绪。
2. 注销/重启后在 SDDM 登录界面左下角选择 **Denial** 即可进入（Plasma 6 仍保留，随时可切回）。
   > 注：模块已自动写入 `/etc/denial/session.conf`（`export DENIAL_PLANES=off`，规避高通 `msm_dpu` 主图层 `zpos=255` 遮挡 overlay 图层问题，保持完整 120Hz Vulkan Impeller 合成）与 `/etc/denial/outputs.conf`（默认横屏 `transform=DSI-1,270` + `2.0` 倍 HiDPI 缩放）。
3. 在 Wayland 桌面终端以**普通用户**（不要 `sudo`）运行：
   ```bash
   droidloom-doctor
   droidloomctl start
   ```
   > 提示：若需 Google Play（`--with-gapps`），请务必在**首次**执行 `droidloomctl start` 前启用。
