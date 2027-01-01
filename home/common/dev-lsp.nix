{ pkgs, config, ... }:

{
  home.packages = with pkgs; [
    # editor.nix 中 vim.lsp.enable('nil_ls') 依赖
    nil
    nixpkgs-fmt

    clang-tools          # 含 clangd / clang / clang-tidy
    llvm
    cmake
    ninja
    gdb
    lldb

    go
    gopls

    python3
    pyright

    rustc
    rust-analyzer
    rustfmt
    cargo
  ];
}
