#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# NixOS compatibility: /usr/bin/env may not exist in installer environment
if [ -z "$BASH_VERSION" ]; then
    if [ -x /run/current-system/sw/bin/bash ]; then
        exec /run/current-system/sw/bin/bash "$0" "$@"
    elif ls /nix/store/*-bash*/bin/bash 2>/dev/null | head -n 1 | grep -q .; then
        exec "$(ls /nix/store/*-bash*/bin/bash | head -n 1)" "$0" "$@"
    elif [ -x /bin/bash ]; then
        exec /bin/bash "$0" "$@"
    elif [ -x /usr/bin/bash ]; then
        exec /usr/bin/bash "$0" "$@"
    fi
    echo "Error: bash not found" >&2
    exit 1
fi
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

confirm() {
    if [ "$NON_INTERACTIVE" = "true" ]; then
        return 0
    fi
    read -p "$1 (y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]]
}

usage() {
    echo "用法: $0 [选项]"
    echo
    echo "选项:"
    echo "  -h, --help          显示此帮助信息"
    echo "  -y, --yes           非交互式模式，自动确认所有提示"
    exit 0
}

# 默认值
NON_INTERACTIVE="false"

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            usage
            ;;
        -y|--yes)
            NON_INTERACTIVE="true"
            shift
            ;;
        *)
            error "未知选项: $1"
            ;;
    esac
done

info "=========================================="
info "      HL4W Direnv Setup Utility"
info "=========================================="
echo

# direnv hook 已由 Home Manager 声明式处理
# （programs.direnv.enable = true; 自动写入 ~/.zshrc / ~/.bashrc / fish config）
# 本脚本只负责确保 direnv 已安装 + 允许当前项目目录

info "检查 direnv 安装..."
if ! command -v direnv &> /dev/null; then
    warn "direnv 未安装，尝试通过 nix profile 安装..."
    # nix-env -iA nixos.* 依赖已配置的 nixos channel，在 flakes 环境下不可用
    nix profile install nixpkgs#direnv
fi

if [ ! -f .envrc ]; then
    warn "当前目录没有 .envrc，跳过 direnv allow"
else
    info "允许当前目录的 direnv 配置..."
    direnv allow
fi

echo
info "=========================================="
info "           配置完成!"
info "=========================================="
echo
info "direnv hook 已由 Home Manager 自动注入 Shell 配置，"
info "如果 direnv 没有自动启用，请运行:"
info "  direnv setup --shell auto | bash | zsh | fish"