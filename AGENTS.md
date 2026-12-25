# Gaokun3 NixOS 仓库移植与打包规则

本仓库维护华为 MateBook E Go 2022/2023（`gaokun3` / SC8280XP / `aarch64-linux`）的 NixOS 移植、外设驱动、可选扩展与第三方应用打包。所有新增或修改的移植包默认须遵从以下规则。

## 1. 第三方应用必须支持原生 `nix flake update` 自动追更（强制默认）

以后为本仓库新增或移植任何应用（尤其是 `nixpkgs` 中缺失、已移除或需从 `.deb` / `.pkg.tar.zst` / Release 自行打包的软件），**必须默认支持随标准 `nix flake update` 自动追更**，禁止把版本号与下载哈希长期硬编码在 `.nix` 文件中（除非存在明确特殊情况）。

### 标准实现方式
1. **接入 Flake Input**：在对应 `flake.nix` 的 `inputs` 中声明一个 `flake = false;` 的上游元数据输入，由 `flake.lock` 统一锁版本。
2. **纯 Nix 解析元数据**：在打包推导中纯 Nix 解析版本号、目标架构（`aarch64-linux`）下载地址与校验和（不引入 IFD、不依赖 `--impure`），交给 `fetchurl` 拉取。
3. **元数据来源优先级**：
   - **优先**：上游官方仓库索引（如 Arch pacman `.db.tar.gz` / `.db.tar.zst`，参考 `addons/denial-droidloom/pkgs/parse-pacman-db.nix`）；
   - **其次**：上游官方 CI 推送或活跃维护的 AUR 快照（`https://aur.archlinux.org/cgit/aur.git/snapshot/<pkg>.tar.gz`，纯 Nix 解析 `.SRCINFO` 中的 `pkgver`、`source_aarch64`、`sha256sums_aarch64`，参考 `apps/clash-party/package.nix`、`apps/flclash/package.nix`）；
   - **再次**：上游自身就是 Nix Flake 或提供带校验和的稳定清单 URL。
4. **用户更新体验**：用户只需运行 `sudo nix flake update <input> --flake /etc/nixos`（或全局 `nix flake update`）加 `nixos-rebuild switch`，即可完成升级，无需手动修改版本号或 SHA-256。

### 特殊情况豁免
仅在以下情形允许显式写死版本与哈希，但**必须在包文件顶部注释说明原因**：
- 上游及社区均没有任何可机读的带校验和版本索引；
- 因硬件兼容或补丁依赖必须锁定某个特定历史版本/提交（例如设备内核与固件源码）。

## 2. 避免无关改动触发内核重编
- 所有内核推导（如 `pkgs/kernel/default.nix`、`addons/denial-droidloom/pkgs/kernel-binder.nix`）引用仓库内配置文件或补丁时，必须通过 `writeText` + `builtins.readFile` 按单文件内容隔离哈希，禁止将整个 `${self}` store 路径直接带入内核构建命令。
- 注意：`writeText` 返回的是 derivation（`builtins.isPath` 为 `false`），传给 `linuxKernel.manualConfig` 的 `configfile` 时，**必须**同步在纯 Nix 中解析 `configText` 并显式传入 `config` 属性集，否则 `manualConfig` 会将 `isModular` 误判为 `false`、跳过 `modules` 输出构建。

## 3. NixOS 桌面与特权服务适配要点
- **Wayland / 中文输入法**：GUI 应用（Electron / Flutter / GTK / Qt）应默认适配 Wayland 与 `fcitx5` 输入法（如 Electron 传递 `--ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3`）。
- **只读 `/nix/store` 与特权服务**：需要 TUN 虚拟网卡或 root 辅助服务的应用，须先核查上游源码的权限与校验机制，通过 NixOS 声明式 `systemd` 单元、`activationScripts` 或 `security.wrappers` 预置，确保开箱即用；若 `autoPatchelfHook` 修改了带内嵌 SHA-256 校验的二进制（如 `FlClashCore`），必须在 `postFixup` 中同步更新校验值。
- **反路径校验**：涉及 TUN 代理客户端的模块须配置 `networking.firewall.checkReversePath = "loose";`。

## 4. 安全与凭据红线
- 严禁读取输出、提交到 Git、复制到虚拟机/平板或打入镜像任何本地凭据文件（如 `token.txt`）。
