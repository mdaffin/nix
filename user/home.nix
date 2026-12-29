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
    # 1.6.0's unit tests can't locate the bin under cargo's new build-dir
    # layout and all fail, breaking checkPhase. Upstream:
    # https://github.com/cosmic-ext-orbit/cosmic-ctl/issues/15
    cosmic-ext-ctl.package = pkgs.cosmic-ext-ctl.overrideAttrs (old: {
      doCheck = false;
    });

    imv.enable = true;
    alacritty = {
      enable = true;
      settings = {
        window.decorations = "None";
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
      "x-scheme-handler/terminal" = "Alacritty.desktop";
      "application/x-terminal-emulator" = "Alacritty.desktop";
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
    applets.time.settings.military_time = true;
    panels = [
      {
        name = "Panel";
        anchor = {
          __type = "enum";
          variant = "Top";
        };
        anchor_gap = false;
        # Installed COSMIC uses a plain `autohide` enum (Never), not the
        # optional-record shape this module models; omit the key.
        autohide = null;
        background = {
          __type = "enum";
          variant = "ThemeDefault";
        };
        margin = 0;
        output = {
          __type = "enum";
          variant = "All";
        };
        size = {
          __type = "enum";
          variant = "XS";
        };
        plugins_wings = {
          __type = "optional";
          value = {
            __type = "tuple";
            value = [
              [
                "com.system76.CosmicAppletWorkspaces"
              ]
              [
                "com.system76.CosmicAppletStatusArea"
                "com.system76.CosmicAppletTiling"
                "com.system76.CosmicAppletAudio"
                "com.system76.CosmicAppletNetwork"
                "com.system76.CosmicAppletBattery"
                "com.system76.CosmicAppletNotifications"
                "com.system76.CosmicAppletBluetooth"
                "com.system76.CosmicAppletPower"
              ]
            ];
          };
        };
      }
    ];
    compositor = {
      autotile = true;
      autotile_behavior = {
        __type = "enum";
        variant = "PerWorkspace";
      };
      descale_xwayland = {
        __type = "enum";
        variant = "fractional";
      };
      focus_follows_cursor = true;
      edge_snap_threshold = 10;
      workspaces = {
        workspace_layout = {
          __type = "enum";
          variant = "Horizontal";
        };
        workspace_mode = {
          __type = "enum";
          variant = "OutputBound";
        };
      };
      xkb_config = {
        layout = "gb";
        model = "pc104";
        options = {
          __type = "optional";
          value = "terminate:ctrl_alt_bksp,caps:escape,compose:ralt,lv3:rwin_switch";
        };
        repeat_delay = 600;
        repeat_rate = 25;
        rules = "";
        variant = "";
      };
      input_default = {
        acceleration = {
          __type = "optional";
          value = {
            profile = {
              __type = "optional";
              value = {
                __type = "enum";
                variant = "Flat";
              };
            };
            # cosmic-manager's toRON regex rejects negative floats; raw keeps -0.1.
            speed = {
              __type = "raw";
              value = "-0.1";
            };
          };
        };
      };
    };
    wallpapers = [
      {
        output = "all";
        source = {
          __type = "enum";
          variant = "Color";
          value = [
            {
              __type = "enum";
              variant = "Single";
              value = [
                {
                  __type = "tuple";
                  # Nix stringifies floats with 6 significant digits; raw keeps the exact value.
                  value = [
                    {
                      __type = "raw";
                      value = "0.105882354";
                    }
                    {
                      __type = "raw";
                      value = "0.105882354";
                    }
                    {
                      __type = "raw";
                      value = "0.105882354";
                    }
                  ];
                }
              ];
            }
          ];
        };
        filter_by_theme = false;
        filter_method = {
          __type = "enum";
          variant = "Lanczos";
        };
        rotation_frequency = 900;
        sampling_method = {
          __type = "enum";
          variant = "Alphanumeric";
        };
        scaling_mode = {
          __type = "enum";
          variant = "Zoom";
        };
      }
    ];
  };
}
