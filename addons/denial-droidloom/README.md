# Gaokun3 NixOS 独立 Flake 扩展：Denial + Droidloom（+ 可选 `gaokun3-dev/mesa`）

本目录是一个**独立于系统安装镜像之外的标准 Nix Flake**，用于在已经安装好 Gaokun3 NixOS 的华为 MateBook E Go 2022/2023（`gaokun3` / `SC8280XP` / `aarch64-linux`）上，按需一键接入：

- **Denial**：Wayland 桌面合成器与 Flutter/GPUI 桌面环境（与 KDE Plasma 6 共存，在 SDDM 登录界面自由切换），默认附带插件管理器与原生 GPUI 应用（Files 文件管理器、Gallery 图库、Camera 相机 + `braun` 高通相机服务）
- **Droidloom**：原生 Wayland 窗口运行的 Android 应用容器（已集成摄像头 PipeWire 兼容垫片）
- **Linux 7.4 Rust Binder 内核**：为 Droidloom 启用 `CONFIG_RUST=y`、`CONFIG_ANDROID_BINDER_IPC_RUST=y`、`CONFIG_SCHEDSTATS=y` 与 EROFS 支持
- **可选 `gaokun3-dev/mesa`**：集成 Turnip a6xx 补丁（仅替换 `hardware.graphics.package`，不触发 KDE/Qt6 重编译）

---

## 一、安装前准备

### 1. 在平板上获取本目录

在安装完 NixOS 并联网的平板终端中克隆本仓库并进入扩展目录：

```bash
git clone https://github.com/dezige131/gaokun-nixos.git
cd gaokun-nixos/addons/denial-droidloom
```

### 2. （强烈推荐）导入 Release 预编译 Binder 内核，跳过本地 ~40 分钟编译

若准备启用 Droidloom，建议先从与当前安装镜像对应的 [GitHub Releases](https://github.com/dezige131/gaokun-nixos/releases) 页面下载 `linux-gaokun3-binder-7.4.0-aarch64.nar.zst`（约 19 MiB）与 `.sha256` 校验文件，导入 Nix Store：

```bash
sha256sum -c linux-gaokun3-binder-7.4.0-aarch64.nar.zst.sha256
zstd -d -c linux-gaokun3-binder-7.4.0-aarch64.nar.zst | sudo nix-store --import
```

> **缓存命中说明**：只要平板 `/etc/nixos/flake.lock` 里的 `nixpkgs` 版本与该 Release 一致，后续执行 `install-to-system.sh` 或 `nixos-rebuild switch` 时将 **0 秒直接命中缓存**，完全无需在平板本地编译内核。若你此前在平板上单独执行过 `nix flake update` 导致 `nixpkgs` 版本不一致，可将 Release 附件里的 `flake.lock` 同步到 `/etc/nixos/flake.lock` 后再导入，或者跳过导入直接由平板本地自动编译（约 40 分钟）。

---

## 二、`install-to-system.sh` 完整用法

### 基本调用方式

```bash
bash install-to-system.sh [选项...]
```

- **权限要求**：以**普通用户**直接运行即可，脚本在修改 `/etc/nixos` 和调用 `nixos-rebuild` 时会自动通过 `sudo` 提权（直接 `sudo bash ...` 同样支持）。
- **自定义配置目录**：脚本默认操作 `/etc/nixos`，如果你的系统配置在其他路径，可通过环境变量指定：
  ```bash
  GAOKUN3_FLAKE_DIR=/path/to/your/nixos-config bash install-to-system.sh [选项...]
  ```
- **不带任何参数的默认行为**：同时启用 **Denial（含插件管理器 `denial-plugin-manager` 与原生应用 Files / Gallery / Camera + `braun`）+ Droidloom（含 `droidloom-gui`）+ Linux 7.4 Rust Binder 内核**；默认不包含 Google Play 服务、不启用 `gaokun3-dev/mesa`。

### 全部命令行选项一览

| 选项 | 作用说明 | 默认状态 |
| :--- | :--- | :--- |
| *（无选项）* | 启用 Denial + Droidloom (+ GUI) + Linux 7.4 Rust Binder 内核 | 默认 |
| `--denial-only` | **仅安装 Denial 桌面**，关闭 Droidloom 与 Binder 内核；自动复用当前已运行内核，约 1~2 分钟即可完成 | 关闭 |
| `--droidloom-only` | **仅安装 Droidloom（含 Rust Binder 内核）**，不安装 Denial，继续使用 KDE Plasma 6 | 关闭 |
| `--with-plugins` | 安装 Denial 插件管理器（`denial-plugin-manager`，默认已开启） | 默认开启 |
| `--no-plugins` | 不安装 Denial 插件管理器（`denial-plugin-manager`） | 关闭 |
| `--no-apps` | 不安装 Denial 原生应用套件（Files / Gallery / Camera + `braun`，默认随 Denial 开启） | 关闭 |
| `--with-gapps` | 为 Droidloom 包含 Google Play 服务与 Play 商店（⚠️ **必须在首次启动 Android 前启用**） | 关闭 |
| `--no-gui` | 不安装 Droidloom 图形管理窗口（`droidloom-gui`），仅保留命令行 `droidloomctl` | 默认安装 GUI |
| `--no-binder-kernel` | 暂不切换/编译 Rust Binder 内核，强制复用当前内核（仅适合先装包测试；未切入 Binder 内核前 Droidloom 无法启动容器） | 默认启用 Binder 内核 |
| `--with-gaokun3-mesa` | 启用 `gaokun3-dev/mesa`（`mesa-26.3.3-gaokun3`）Turnip a6xx 补丁（仅编译 Mesa，不重编 KDE/Qt6） | 关闭 |
| `--dry-run` | 仅拷贝文件并写入 `/etc/nixos` 配置，**不执行** `nix flake update` 与 `nixos-rebuild switch`（便于先审查改动） | 关闭 |
| `--uninstall` | 从 `/etc/nixos/flake.nix` 与 `local-install.nix` 移除本扩展集成，并删除 `denial-droidloom-enable.nix` | — |
| `-h`, `--help` | 显示脚本内置帮助信息 | — |

### 常见场景示例（直接复制使用）

```bash
# 场景 1：先极速体验 Denial 桌面（不装安卓、不编内核、不编 Mesa，约 1~2 分钟）
bash install-to-system.sh --denial-only

# 场景 2：标准安装 Denial + Droidloom（推荐；若已导入预编译 Binder 内核则几分钟完成）
bash install-to-system.sh

# 场景 3：保留 KDE Plasma 6，只安装 Droidloom 安卓容器
bash install-to-system.sh --droidloom-only

# 场景 4：满血配置（Denial + 插件管理器 + Droidloom + Google Play + gaokun3-dev/mesa）
bash install-to-system.sh --with-plugins --with-gapps --with-gaokun3-mesa

# 场景 5：只生成/更新配置但不立即切换系统（方便先检查 diff 或微调参数）
bash install-to-system.sh --with-gapps --dry-run

# 场景 6：以后想修改功能开关（例如原本 --denial-only，现在想补装 Droidloom + GApps）
# 直接重新运行脚本传入新组合即可，脚本会幂等覆盖 denial-droidloom-enable.nix：
bash install-to-system.sh --with-gapps

# 场景 7：彻底移除 Denial + Droidloom 集成
bash install-to-system.sh --uninstall
sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
```

### 脚本执行时会修改哪些文件？

脚本全程自动备份被修改的原文件，共执行 5 个透明步骤：

1. **拷贝扩展**：将当前目录复制到 `/etc/nixos/addons/denial-droidloom/`。
2. **注册 Flake Input**：备份 `/etc/nixos/flake.nix` 为 `flake.nix.bak.YYYYMMDD-HHMMSS`，并自动在 `inputs`、`outputs` 及系统 `modules` 中接入 `denial-droidloom.url = "path:./addons/denial-droidloom";` 与 `denial-droidloom.nixosModules.default`。
3. **生成开关文件**：写入 `/etc/nixos/hosts/gaokun3/denial-droidloom-enable.nix`，内容对应你传入的命令行选项。
4. **挂载模块**：备份 `/etc/nixos/hosts/gaokun3/local-install.nix`，将其 `imports` 中自动加入 `./denial-droidloom-enable.nix`。
5. **锁版本并切换系统**（`--dry-run` 时跳过）：
   - 运行 `sudo nix flake update denial-droidloom --flake path:/etc/nixos` 拉取最新上游 `aarch64` 仓库索引；
   - 运行 `nixos-rebuild switch` 激活配置（若当前内核已支持 `binder` 或本次未启用 Binder 内核，脚本会自动检测并复用当前已运行内核走 `#gaokun3-calamares --impure`，避免多余编译）。

---

## 三、手动调整 NixOS 模块选项

安装完成后，你也可以随时直接编辑 `/etc/nixos/hosts/gaokun3/denial-droidloom-enable.nix`，再执行 `sudo nixos-rebuild switch --flake /etc/nixos#gaokun3` 生效。

所有可用选项（定义见 [default.nix](default.nix)）：

| 选项路径 | 类型 | 默认值 | 说明 |
| :--- | :--- | :--- | :--- |
| `gaokun3.denial.enable` | `bool` | `false` | 启用 Denial Wayland 合成器与桌面会话 |
| `gaokun3.denial.plugins.enable` | `bool` | `true` | 安装 `denial-plugin-manager`（含插件编译套件与配套 Dart SDK，默认随 Denial 开启） |
| `gaokun3.denial.apps.files.enable` | `bool` | `true` | 安装 Denial 原生 GPUI 文件管理器（`denial-app-files`，默认随 Denial 开启） |
| `gaokun3.denial.apps.gallery.enable` | `bool` | `true` | 安装 Denial 原生 GPUI 图库与视频播放器（`denial-app-gallery`，支持直设 Denial 壁纸，默认随 Denial 开启） |
| `gaokun3.denial.apps.camera.enable` | `bool` | `true` | 安装 Denial 原生 GPUI 相机（`denial-app-camera`）与高通 `qcom-camss` 相机服务 `braun`（集成 Gaokun3 后置 13MP `ov13b10` / 前置 8MP `hi846` 增益、AWB/CCM/LSC 校准及与 `libcamera` 链路共存保护，默认随 Denial 开启） |
| `gaokun3.denial.polkitAgent.enable` | `bool` | `true` | 在 Denial 会话中自动启动内置 Polkit 认证代理 |
| `gaokun3.denial.ddc.enable` | `bool` | `true` | 为外接显示器启用 I2C DDC/CI 亮度控制权限 |
| `gaokun3.droidloom.enable` | `bool` | `false` | 启用 Droidloom 运行时、系统服务与必要内核模块 |
| `gaokun3.droidloom.gapps` | `bool` | `false` | 包含 Google Play 服务（须在首次启动 Android 前决定） |
| `gaokun3.droidloom.gui` | `bool` | `true` | 安装 `droidloom-gui` 图形管理窗口 |
| `gaokun3.droidloom.autoStart` | `bool` | `false` | 图形登录后自动启动 Droidloom（默认关闭，避免登录桌面时冷启动安卓造成卡顿；按需运行 `droidloomctl start` 或打开应用即可启动） |
| `gaokun3.droidloom.enableBinderKernel` | `bool` | `true` | 切换到带 Rust Binder + EROFS 的 Linux 7.4 内核 |
| `gaokun3.mesa.useGaokun3Mesa` | `bool` | `false` | 启用 `gaokun3-dev/mesa` Turnip a6xx 补丁 |

---

## 四、首次使用与验证步骤

1. **重启进入 Rust Binder 内核**（首次启用 Droidloom 时必需）：
   ```bash
   sudo reboot
   ```
   重启后确认内核已带 `binder` 文件系统：
   ```bash
   grep binder /proc/filesystems
   ```
   看到 `nodev binder` 即表示 Rust Binder 已就绪。

2. **切换进入 Denial 桌面**（若启用了 Denial）：
   - 注销或重启后，在 SDDM 登录界面左下角会话菜单中选择 **Denial** 即可进入（KDE Plasma 6 仍保留，可随时切回）。
   - 模块已自动写入适配 Gaokun3 的默认配置：
     - `/etc/denial/session.conf`：`export DENIAL_PLANES=off` 与 `export DENIAL_NO_HARDWARE_CURSOR=1`（规避高通 `msm_dpu` 主图层 `zpos=255` 遮挡桌面 overlay 与硬件光标图层 `zpos=0` 的问题，保持 120Hz Vulkan Impeller 合成与鼠标光标正常显示）；
     - `/etc/denial/outputs.conf`：默认 `2.0` 倍 HiDPI 缩放（不叠加固定旋转偏移，避免与传感器自动旋转冲突）；
     - `/etc/xdg/denial/settings.json`：默认 `DSI-1` 界面缩放 `1.0`（100%）并开启自动旋转（由 `iio-sensor-proxy` 自动匹配横/竖屏方向）。

3. **启动并检查 Droidloom**（请在 Wayland 桌面终端中以**普通用户**执行，**不要加 `sudo`**）：
   ```bash
   droidloom-doctor     # 检查 binderfs、Wayland、音频、GPU 等依赖状态
   droidloomctl start   # 启动 Android 容器（首次启动会初始化镜像，请稍候）
   ```
   - 若安装了图形窗口，可直接运行 `droidloom-gui` 或从应用菜单打开 Droidloom 管理器安装 APK、管理应用与外设映射。
   - **关于网络代理**：如需使用代理 TUN 模式，建议直接在 Linux 宿主机侧开启（如 `apps/flclash`），Droidloom 容器会自动共享宿主机网络，无需在 Android 内部重复开 VPN/TUN。
   - **关于 Google Play（`--with-gapps`）**：必须在**首次**执行 `droidloomctl start` 生成 Android 数据目录前开启；若之前已无 GApps 启动过，需先清理旧容器数据再切换。

---

## 五、日常升级（原生 `nix flake update` 自动追更）

本扩展在 [flake.nix](flake.nix) 中直接把上游官方 `aarch64` pacman 仓库索引作为标准 `tarball+` Flake input（每个仅 ~1.5 KB），由 [pkgs/parse-pacman-db.nix](pkgs/parse-pacman-db.nix) 纯 Nix 解析版本号、文件名与官方 `SHA256SUM`，**全程不写死任何版本号或下载哈希**。

以后更新 Denial 和 Droidloom 只需执行标准 NixOS Flake 命令：

```bash
# 仅更新 Denial 和 Droidloom 到上游最新 aarch64 版本（不动 nixpkgs，不触发内核重编）
sudo nix flake update denial-droidloom --flake /etc/nixos

# 或者连同 nixpkgs 一起全量更新
sudo nix flake update --flake /etc/nixos

# 应用更新
sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
```

---

## 六、技术背景参考

1. **为什么 Droidloom 在 Linux 7.4 上需要单独开启 Rust Binder？**
   - Linux 7.4 上游已移除旧版 C Binder（`binder.c`），仅保留 **Rust Binder**（`CONFIG_RUST=y` + `CONFIG_ANDROID_BINDER_IPC_RUST=y`，内置 `rust_binderfs`），同时必须开启 `CONFIG_SCHEDSTATS=y`（规避 `bindgen` 对 `struct task_struct` 的 48 字节偏移问题）。
   - [pkgs/kernel-binder.nix](pkgs/kernel-binder.nix) 已完整封装该配置，并与仓库根目录的 GitHub Actions 预编译产物保持逐字节相同的 Nix Store 哈希。
2. **`gaokun3-dev/mesa` 补丁说明**
   - [pkgs/mesa-gaokun3.nix](pkgs/mesa-gaokun3.nix) + [pkgs/mesa-gaokun3-tu.patch](pkgs/mesa-gaokun3-tu.patch) 提取了 `gaokun3-dev/mesa`（`mesa-26.3.3-gaokun3`）的 11 个 Freedreno/Turnip a6xx 补丁（抢占/实时队列优先级、NV12/P010 2D 路径、Genshin/semaphore 修复），仅覆盖 `hardware.graphics.package`。
