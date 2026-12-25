# FlClash (aarch64-linux)

独立 Flake 封装，通过纯 Nix 解析 AUR `flclash-bin` 的 `.SRCINFO` 自动追踪上游版本与 SHA-256，并在 `postFixup` 同步修补 `FlClashCore` 内嵌校验值，同时提供 NixOS 声明式 TUN 辅助服务（`flclash-helper.service`）。

## 按需启用

在你的系统 `flake.nix` 中添加输入并引入模块：

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flclash.url = "github:dezige131/gaokun-nixos?dir=apps/flclash";
    flclash.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, flclash, ... }: {
    nixosConfigurations.gaokun3 = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";
      modules = [
        flclash.nixosModules.default
        {
          services.flclash = {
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
sudo nix flake update flclash --flake /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
```
