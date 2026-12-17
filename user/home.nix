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
    alacritty = {
      enable = true;
      settings = {
        # Escapes must be written "\\u001b" (literal backslash-u): home-manager
        # placeholders them through pkgs.formats.toml and restores "\u" after,
        # since the TOML generator would otherwise mangle them.
        keyboard.bindings = [
          {
            key = "Return";
            mods = "Shift";
            chars = "\\u001b[13;2u";
          }
          {
            key = "Return";
            mods = "Control";
            chars = "\\u001b\\u000d";
          }
          {
            key = "Return";
            mods = "Control|Shift";
            chars = "\\u001b[13;6u";
          }
        ];
      };
    };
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
          value = lib.getExe pkgs.alacritty;
        }
      ];
    };
    shortcuts = [
      {
        key = "Super+Return";
        action = {
          __type = "enum";
          variant = "System";
          value = [
            {
              __type = "enum";
              variant = "Terminal";
            }
          ];
        };
      }
      {
        key = "Super+d";
        action = {
          __type = "enum";
          variant = "System";
          value = [
            {
              __type = "enum";
              variant = "Launcher";
            }
          ];
        };
      }
      {
        key = "Super+space";
        action = {
          __type = "enum";
          variant = "System";
          value = [
            {
              __type = "enum";
              variant = "Launcher";
            }
          ];
        };
      }
      {
        key = "Super";
        action = {
          __type = "enum";
          variant = "Disable";
        };
      }
      {
        key = "Super+slash";
        action = {
          __type = "enum";
          variant = "Disable";
        };
      }
    ];
    idle = {
      screen_off_time = {
        __type = "optional";
        value = 1800000;
      };
      suspend_on_ac_time = {
        __type = "optional";
        value = null;
      };
    };
    configFile = {
      "com.system76.CosmicPanel" = {
        version = 1;
        entries.entries = [ "Panel" ];
      };
    };
  };
}
