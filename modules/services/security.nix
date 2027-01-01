# 安全配置模块
# 参考: https://nixos.wiki/wiki/Security
{ pkgs, lib, ... }:

{
  security = {
    sudo = {
      enable = true;
      wheelNeedsPassword = false;    # wheel 组免密 sudo（仅限受信主机）
    };

    # faillock / pam_faillock 要通过 security.pam 加自定义规则实现，没有
    # security.faillock.enable 选项；默认 PAM 已含基本登录失败限制。

    # SSH Agent 授权登录（可选）：启用后 sudo 可用 agent 里的密钥授权
    # pam.enableSSHAgentAuth = true;

    # 安全加固（可选）
    # lockKernelModules = true;
    # forcePageTableIsolation = true;
  };

  programs.firejail.enable = true;

  networking.firewall = {
    enable = true;
    # 只开 TCP 80/443（HTTP/HTTPS 都是 TCP，UDP 规则无意义）
    allowedTCPPorts = [ 80 443 ];
    # allowedUDPPorts 留空（服务器按需添加 DNS/VoIP 等）
  };
}
