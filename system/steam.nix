{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    unrar
    steamtinkerlaunch
    protonplus
    winetricks
  ];
  programs.gamemode = {
    enable = true;
  };
  programs.gamescope = {
    enable = true;
    capSysNice = true;
  };
  programs.steam = {
    enable = true;
    protontricks.enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
    localNetworkGameTransfers.openFirewall = true;
    extraPackages = with pkgs; [ hidapi ];
  };
  hardware.steam-hardware.enable = true;

  services.pipewire.alsa.support32Bit = true;
}
