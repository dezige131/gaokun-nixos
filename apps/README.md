# 可选第三方应用（按需引入）

本目录收录针对 `aarch64-linux` / NixOS 适配的第三方应用打包与 NixOS 模块。

> **注意**：本目录中的应用**均不会被主仓库 `flake.nix` 或 Live/安装镜像默认引用和打包**。所有应用均作为独立子 Flake 提供，支持按需启用并通过原生 `nix flake update` 自动追更。

| 应用 | 目录 | 说明 |
| --- | --- | --- |
| **FlClash** | [flclash/](flclash/) | 基于 ClashMeta 的多平台代理客户端，含 Wayland/fcitx5 适配与声明式 TUN 辅助服务 |
| **Clash Party** | [clash-party/](clash-party/) | 基于 Electron + Mihomo 的代理客户端，含 Wayland/fcitx5 适配与声明式 TUN socket 辅助服务 |

使用方式请查看各子目录下的 `README.md`。
