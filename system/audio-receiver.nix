_:

{
  # `unix:native` keeps the local session bus working; `tcp:4713` is how
  # clients reach it over the LAN.
  services.pipewire.extraConfig.pipewire-pulse."99-network" = {
    "pulse.properties.server.address" = [
      "unix:native"
      "tcp:4713"
    ];
  };

  services.pipewire.extraConfig.pipewire-pulse."98-zeroconf" = {
    "pulse.cmd" = [
      {
        cmd = "load-module";
        args = "module-zeroconf-publish";
        flags = [ "nofail" ];
      }
    ];
  };
}
