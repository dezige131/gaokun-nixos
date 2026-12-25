# gaokun-nixos

华为 MateBook E Go 2022/2023（`gaokun3` / Snapdragon 8cx Gen 3 `SC8280XP` / `aarch64-linux`）的 NixOS 硬件移植、可启动 Live/安装镜像构建脚本，以及按需引入的可选扩展与第三方应用打包。

> **设计原则**：主 `flake.nix` 与 Live/安装镜像**仅包含基础系统、硬件驱动与图形安装器**（仅依赖 `nixpkgs`），**默认不打包任何第三方代理软件或可选扩展**；`addons/` 与 `apps/` 下的组件均为独立子 Flake，由用户按需自行接入。

---

## 目录结构

```text
.
├── flake.nix                       # 主 Flake（仅基础系统、硬件模块与 Live/安装镜像，只依赖 nixpkgs）
├── flake.lock
├── AGENTS.md                       # 仓库移植与打包规范
├── hardware/
│   └── gaokun3/                    # NixOS 硬件支持模块（按子系统拆分）
│       ├── default.nix             # 硬件模块入口
│       ├── kernel.nix              # 内核、initrd 与基础启动参数
│       ├── boot-el2.nix            # Visor + slbounce + qebspil 直启 EL2 引导安装
│       ├── firmware.nix            # 设备固件与 DSP 镜像
│       ├── audio.nix               # PipeWire / WirePlumber / ALSA UCM
│       ├── bluetooth-wifi.nix      # QCA 蓝牙 BDADDR 修补与 ath11k 稳定 MAC
│       ├── sensors.nix             # qrtr-ns / hexagonrpcd / iio-sensor-proxy
│       ├── touchscreen.nix         # Himax HX83121A 触控假死自愈看门狗（保留 IDLE 省电）
│       ├── video-camera.nix        # Iris 视频硬解、libcamera 与 PipeWire 相机插件
│       └── fingerprint.nix         # fprintd + libfprint-gaokun（FTE7001 / GDIX5125）
├── hosts/
│   └── gaokun3/                    # 基础主机配置（Live U 盘与安装后共享底座，不含私人配置）
│       ├── configuration.nix       # KDE Plasma 6 (Wayland)、SDDM 虚拟键盘、KVM、中文字体与 fcitx5
│       └── filesystems.nix         # Live 内存盘优化与 zramSwap
├── pkgs/                           # 设备核心包（按类别清晰分层）
│   ├── default.nix                 # Overlay 统一出口
│   ├── sources.nix                 # 上游源码、固件与 UEFI 组件清单（固定哈希）
│   ├── kernel/                     # Linux 7.4 EL2/KVM 内核、配置与内核补丁
│   │   ├── default.nix
│   │   ├── gaokun3.config
│   │   └── patches/
│   ├── boot/                       # EL2 引导链资产打包（slbounce / qebspil / tcblaunch / Visor）
│   │   └── gaokun3-el2-assets.nix
│   ├── firmware/                   # 固件、ALSA UCM、SDSP 传感器配置与蓝牙 BDADDR 修补器
│   │   ├── gaokun3-firmware.nix
│   │   ├── gaokun3-sensors-config.nix
│   │   ├── gaokun3-ucm-conf.nix
│   │   └── patch-nvm-bdaddr.nix
│   ├── drivers/                    # 用户态硬件驱动与补丁库（传感器 / 硬解 / 指纹 / 相机）
│   │   ├── hexagonrpc-gaokun.nix
│   │   ├── libssc-gaokun.nix
│   │   ├── pd-mapper.nix
│   │   ├── qcom-va-driver.nix
│   │   ├── libfprint-gaokun.nix
│   │   ├── libcamera-gaokun.nix
│   │   ├── pipewire-libcamera-gaokun.nix
│   │   └── patches/
│   └── installer/                  # 定制版 Calamares 图形化安装器（支持换源与离线复用内核）
│       ├── calamares-gaokun3.nix
│       └── calamares-gaokun3/
├── addons/                         # 可选系统级扩展（独立 Flake，默认不打入镜像）
│   └── denial-droidloom/           # Denial 桌面 + Droidloom 安卓容器 + Gaokun3 Mesa + Binder 内核
├── apps/                           # 可选第三方应用移植（各自独立 Flake，默认不打入镜像）
│   ├── README.md
│   ├── flclash/                    # FlClash + NixOS 声明式 TUN 辅助服务
│   └── clash-party/                # Clash Party + NixOS 声明式 TUN socket 辅助服务
└── scripts/
    └── build-image.sh              # 可刷写 GPT Live/安装镜像打包与严格校验脚本
```

---

## 核心特性

- **直启 EL2 / KVM**：通过 `Visor` + `qebspil` + `slbounce` + `tcblaunch` 进入 EL2 VHE，启用硬件 PAC、`/dev/kvm` 与 `libvirt`/`QEMU`。
- **完整硬件适配**：
  - **显示与触控**：BOE/CSOT `HX83121A` 120Hz DSC 屏；`gaokun3-touch-watchdog` 保留触控 IC 省电 IDLE（`idle_ms = 3000`），偶发无帧假死时自动通过 `inplace_reset` 约 150ms 无闪烁原地恢复。
  - **前后置摄像头**：`gaokun3/libcamera-gaokun`（`qcom-ife` ISP）+ 补丁版 PipeWire `libspa-libcamera`（补齐 `SPA_FORMAT_VIDEO_framerate` 输出，兼容 Linux 与 Droidloom）。
  - **指纹识别**：支持 FocalTech `FTE7001` 与 Goodix `GDIX5125`（含内核重试补丁与 `libfprint` 原生适配补丁）。
  - **音频 / 无线 / 传感器 / 硬解**：ALSA UCM、`ath11k` 稳定 MAC、QCA 蓝牙 BDADDR、SDSP FastRPC（`hexagonrpcd` + `libssc` + `iio-sensor-proxy`）、`qcom-va-driver` 视频硬解。
- **开箱即用安装体验**：Live U 盘镜像预装定制 Calamares 图形安装器，支持国内 Nix 二进制缓存换源、离线直接复用预编译内核安装到内置 NVMe，无需在平板上现场编内核；SDDM 登录界面内置 `plasma-keyboard` 触控虚拟键盘。

---

## 构建与使用

### 1. 通过 GitHub Actions 云端编译（推荐，手动触发）

仓库已配置原生 `aarch64-linux`（`ubuntu-24.04-arm`）手动工作流 [`.github/workflows/build.yml`](.github/workflows/build.yml)，在仓库 **Actions → Build Gaokun3 NixOS Image & Binder Kernel → Run workflow** 中可按需勾选并行构建并自动发布 Release：

- **`update_inputs`**（默认开启）：构建前先统一执行一次 `nix flake update` 拉取最新 `nixos-unstable`，并将同一份 `flake.lock` 分发给下游镜像与内核并行任务，确保两者 Nix Store 哈希严格一致（若遇到上游破坏性更新，可临时关闭以回退仓库已验证版本）；
- **`build_live_image`**：原生编译 `aarch64` Live/Calamares 安装镜像（超 1900 MiB 时自动分卷并附带 `SHA256SUMS`）；
- **`build_binder_kernel`**：提前编译 Droidloom 所需的 Linux 7.4 Rust Binder 内核并导出为 `linux-gaokun3-binder-7.4.0-aarch64.nar.zst`（约 45 MiB）。在平板上只需执行一行导入即可跳过本地约 40 分钟的内核编译：
  ```bash
  zstd -d -c linux-gaokun3-binder-7.4.0-aarch64.nar.zst | sudo nix-store --import
  ```
- **`publish_release`**（默认开启）：构建完成后自动发布 GitHub Release（附带分卷镜像、预编译内核 `.nar.zst`、校验和与当次 `flake.lock`）；
- **`commit_updated_lock`**（默认开启）：构建全绿后自动将验证通过的新 `flake.lock` 回写提交到 `main`。

### 2. 本地 Linux 构建机编译 Live / 安装镜像

在 `x86_64-linux` 主机上使用交叉编译内核加速构建（推荐）：

```bash
TOPLEVEL=$(nix build .#packages.x86_64-linux.toplevel --no-link --print-out-paths)
sudo ./scripts/build-image.sh "$TOPLEVEL" . ./out nixos-gaokun3-live
```

或在原生 `aarch64-linux` 主机上构建：

```bash
TOPLEVEL=$(nix build .#packages.aarch64-linux.toplevel --no-link --print-out-paths)
sudo ./scripts/build-image.sh "$TOPLEVEL" . ./out nixos-gaokun3-live
```

将生成的 `out/nixos-gaokun3-live.img.zst` 解压后写入 U 盘，从平板 UEFI 启动进入 Live 桌面，双击桌面「安装 NixOS」即可图形化安装到内置硬盘。

### 3. 在已安装系统上按需启用可选组件

所有可选扩展与应用均为独立子 Flake，不修改主镜像即可按需引入并通过 `nix flake update` 自动追更：

- **Denial 桌面 + Droidloom 安卓容器 + Gaokun3 Mesa**：见 [addons/denial-droidloom/README.md](addons/denial-droidloom/README.md)
- **FlClash / Clash Party 等第三方应用**：见 [apps/README.md](apps/README.md)

---

## 内核上游与依赖库参考

本仓库的内核、固件、引导链与外设驱动建立在以下上游社区项目的成果之上，特此说明并致谢：

### 内核与补丁
| 组件 | 上游仓库 | 当前基线 / 说明 |
| --- | --- | --- |
| **Linux 7.4 Gaokun3 内核** | [gaokun3-dev/linux](https://github.com/gaokun3-dev/linux) | `1d156293`（基于 Linux 7.4.0，含 common + desktop + EL2 补丁、BBRv3 与 BORE 调度器） |
| **Gaokun3 内核补丁集** | [gaokun3-dev/linux-patches](https://github.com/gaokun3-dev/linux-patches) | 补丁上游源码（Himax 触控/面板、qcom-ife 相机、音频、EL2、Android/Binder 配置参考） |
| **Gaokun3 桌面发行内核** | [gaokun3/linux](https://github.com/gaokun3/linux) | 参考其 `fpcmd` FocalTech FTE7001 寄存器读取重试补丁（`pkgs/kernel/patches/0001-fpcmd-fte7001-retry.patch`） |

### 固件、板级配置与 EL2 引导链
| 组件 | 上游仓库 | 当前基线 / 说明 |
| --- | --- | --- |
| **设备固件** | [gaokun3/firmware](https://github.com/gaokun3/firmware) | `922f5fb7`（ADSP / CDSP / SLPI / GPU / Wi-Fi / 蓝牙 / 指纹 TA / SDSP `RSCS.bin`） |
| **板级配置与工具** | [gaokun3/packages](https://github.com/gaokun3/packages) | `61a4a1ef`（ALSA UCM、传感器配置、蓝牙 NVM BDADDR 修补、EL2 `tcblaunch.exe` 与用户态参考补丁） |
| **Visor 图形引导器** | [gaokun3/Visor-BootManager](https://github.com/gaokun3/Visor-BootManager) | `v1.6.4-gaokun3.3`（Gaokun3 适配版 UEFI 触控引导管理器） |
| **EL2 Secure Launch 驱动** | [TravMurav/slbounce](https://github.com/TravMurav/slbounce) | `v5`（通过 `tcblaunch.exe` 跳转回 EL2 VHE 以启用 KVM） |
| **Qualcomm PIL UEFI 驱动** | [stephan-gh/qebspil](https://github.com/stephan-gh/qebspil) | `v1`（在 ExitBootServices 阶段加载高通子系统固件） |

### 用户态驱动与补丁库
| 组件 | 上游仓库 | 当前基线 / 说明 |
| --- | --- | --- |
| **相机驱动（ISP）** | [gaokun3/libcamera-gaokun](https://github.com/gaokun3/libcamera-gaokun) | `v0.8.0-gaokun3`（支持 SC8280XP `qcom-ife` 硬件 ISP、后置 `ov13b10` 与前置 `hi846`） |
| **PipeWire 相机插件** | [PipeWire](https://gitlab.freedesktop.org/pipewire/pipewire) | 基于 `nixpkgs` PipeWire 源码单独编译 `libspa-libcamera.so`，附加帧率通告补丁（`pkgs/drivers/patches/0001-spa-libcamera-advertise-framerate.patch`） |
| **指纹驱动** | [gaokun3/libfprint-gaokun](https://github.com/gaokun3/libfprint-gaokun) | `50372c2d` + FocalTech FTE7001 原生检测补丁（`pkgs/drivers/patches/0001-libfprint-fte7001-native.patch`） |
| **SDSP / 传感器通信栈** | [linux-msm/hexagonrpc](https://github.com/linux-msm/hexagonrpc) · [linux-msm/qrtr](https://github.com/linux-msm/qrtr) · [linux-msm/pd-mapper](https://github.com/linux-msm/pd-mapper) · [libssc](https://codeberg.org/DylanVanAssche/libssc) | `hexagonrpc v0.5.0`、`qrtr v1.2`、`pd-mapper v1.2`、`libssc 0.4.4`（配合 `iio-sensor-proxy` 提供自动旋转与环境光） |
| **视频硬件加速** | [radxa-pkg/qcom-va-driver](https://github.com/radxa-pkg/qcom-va-driver) | `v1.2.0`（高通 V4L2 M2M VA-API 视频编解码驱动） |
| **图形安装器基础** | [NixOS/calamares-nixos-extensions](https://github.com/NixOS/calamares-nixos-extensions) | 复用 NixOS 官方 Calamares 品牌与框架，定制换源页与 EL2 离线安装后端 |

### 可选扩展与第三方应用上游
| 组件 | 上游仓库 | 说明 |
| --- | --- | --- |
| **Denial 桌面** | [denialwm/denial](https://github.com/denialwm/denial) | 通过 `addons/denial-droidloom` 自动追踪官方 Arch `aarch64` 仓库索引 |
| **Droidloom 安卓容器** | [denialwm/droidloom](https://github.com/denialwm/droidloom) | 通过 `addons/denial-droidloom` 自动追踪官方 Arch `aarch64` 仓库索引，附相机朝向 `LD_PRELOAD` shim |
| **Gaokun3 Mesa 补丁** | [gaokun3-dev/mesa](https://github.com/gaokun3-dev/mesa) | `mesa-26.3.3-gaokun3` Freedreno/Turnip a6xx 补丁集（在 `addons/denial-droidloom` 中按需启用） |
| **FlClash** | [concord-net/FlClash](https://github.com/concord-net/FlClash) / AUR `flclash-bin` | 独立子 Flake `apps/flclash`，纯 Nix 解析 `.SRCINFO` 自动追更 |
| **Clash Party** | [mihomo-party-org/clash-party](https://github.com/mihomo-party-org/clash-party) / AUR `mihomo-party-bin` | 独立子 Flake `apps/clash-party`，纯 Nix 解析 `.SRCINFO` 自动追更 |
