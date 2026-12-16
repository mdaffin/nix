{
  inputs,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./base.nix
    inputs.nix-index-database.homeModules.nix-index
    inputs.cosmic-manager.homeManagerModules.default
    ./browser.nix
    ./cli-extras.nix
    ./editor.nix
    ./dprint.nix
    ./git.nix
    ./language-servers.nix
    ./shell.nix
  ];

  home = {
    preferXdgDirectories = true;
  };

  programs = {
    imv.enable = true;
    ghostty = {
      enable = true;
      settings = {
        window-decoration = "none";
        focus-follows-mouse = true;
        font-size = 11;
        theme = "Lemon Graphite";
        gtk-wide-tabs = false;
      };
    };

    git = {
      settings.user.email = "github.palpable@so3.uk";
      settings.user.name = "nous";
      signing.format = null;
    };
  };

  services = {
    mpris-proxy.enable = true;
    # mpd.enable = true;
    playerctld.enable = true;
  };

  home.packages = with pkgs; [
    orca-slicer
    ente-desktop
    discord
    obsidian
    pavucontrol
    proton-vpn
    signal-desktop
    wl-clipboard
  ];

  xdg.desktopEntries = {
    obsidian = {
      name = "Obsidian";
      comment = "Knowledge base";
      exec = "env LD_LIBRARY_PATH=${pkgs.libGL}/lib obsidian %u";
      icon = "obsidian";
      type = "Application";
      categories = [ "Office" ];
      mimeType = [ "x-scheme-handler/obsidian" ];
    };
  };

  xdg.autostart = {
    enable = true;
    readOnly = true;
    entries = [
      "${pkgs.steam}/share/applications/steam.desktop"
    ];
  };

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "x-scheme-handler/terminal" = "com.mitchellh.ghostty.desktop";
      "application/x-terminal-emulator" = "com.mitchellh.ghostty.desktop";
    };
  };

  # cosmic-comp ignores the default-terminal mime type for its Terminal
  # system action and runs a fixed command instead, so point the action
  # straight at ghostty. It is executed via `/bin/sh -c`, hence the
  # absolute path rather than a bare `ghostty`.
  wayland.desktopManager.cosmic = {
    enable = true;
    systemActions = {
      __type = "map";
      value = [
        {
          key = {
            __type = "enum";
            variant = "Terminal";
          };
          value = lib.getExe pkgs.ghostty;
        }
      ];
    };
  };
}
