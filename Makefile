# 本仓库只导出 nixosConfigurations，不导出 homeConfigurations ——
# Home Manager 配置内嵌在每台主机的 nixosConfiguration 里，
# 所以「只更新用户环境」和「更新整个系统」是同一条命令，只有 switch 一个入口。

# 默认主机：仓库自带的 demo（VM 示例）。用 make HOST=<name> 覆盖。
HOST ?= demo

.PHONY: all build switch update clean setup-direnv

all: build

build:
	nix build .#nixosConfigurations.$(HOST).config.system.build.toplevel

switch:
	sudo nixos-rebuild switch --flake .#$(HOST)

update:
	nix flake update

clean:
	nix store gc --print-roots

setup-direnv:
	direnv allow
