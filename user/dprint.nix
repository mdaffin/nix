{ pkgs, ... }:
{
  # Helix's markdown formatter uses this same dprint config (see editor.nix).
  programs.dprint = {
    enable = true;
    settings = {
      markdown = { };
      plugins = [
        "${pkgs.dprint-plugins.dprint-plugin-markdown}/plugin.wasm"
      ];
    };
  };

  home.packages = [
    pkgs.dprint
  ];
}
