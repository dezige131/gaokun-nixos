# Clash Party (aarch64-linux)

独立 Flake 封装，通过纯 Nix 解析官方 CI 维护的 AUR `mihomo-party-bin` `.SRCINFO` 自动追踪上游版本与 SHA-256，适配 Wayland + `fcitx5` 中文输入法，并提供 NixOS 声明式 TUN 特权 socket 辅助服务（`clash-party-helper.{socket,service}`）。

## 按需启用

在你的系统 `flake.nix` 中添加输入并引入模块：

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    clash-party.url = "github:dezige131/gaokun-nixos?dir=apps/clash-party";
    clash-party.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, clash-party, ... }: {
    nixosConfigurations.gaokun3 = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";
      modules = [
        clash-party.nixosModules.default
        {
          services.clash-party = {
            enable = true;
            ownerUid = 1000; # 可按实际用户 UID 调整
            ownerGid = 100;
          };
        }
      ];
    };
  };
}
```

## 追更升级

```bash
sudo nix flake update clash-party --flake /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
```
