# 音频配置模块（PipeWire + rtkit）
# 参考：https://nixos.wiki/wiki/PipeWire
{ pkgs, lib, ... }:

{
  # rtkit 确保音频进程以实时优先级运行
  security.rtkit.enable = true;

  # PipeWire 是现代多媒体框架，自带 PulseAudio/JACK/ALSA 兼容
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # JACK 兼容按需启用
    # jack.enable = true;
  };

  # 禁用系统级 PulseAudio，用 PipeWire 替代
  hardware.pulseaudio.enable = false;
}
